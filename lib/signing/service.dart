// 核验离线请求与解码动作，决定是否允许签名并组织确认结果。 / Verify offline requests and decoding actions, decide whether to allow signatures and organize confirmation results.

import 'dart:typed_data';
import 'package:citizen_protocol/review.dart' as protocol;
export 'package:citizen_protocol/review.dart'
    show OfflineSignVerification, SignDecisionStatus;
import 'package:citizen_protocol/review.dart'
    show OfflineSignVerification, SignDecisionStatus;

import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/storage/store.dart';
import 'package:citizenwallet/wallet/manager.dart';

import 'package:citizenwallet/signing/decoder.dart';
import 'package:citizenwallet/signing/qr.dart';

enum OfflineSignErrorCode {
  accountNotFound,
  accountMismatch,
  invalidPayload,
  contentMismatch,
  expired,
  replayed,
}

class OfflineSignException implements Exception {
  const OfflineSignException(this.code, this.message);

  final OfflineSignErrorCode code;
  final String message;

  @override
  String toString() => message;
}

/// 离线签名执行服务。 / Offline signature execution service.
class OfflineSignService {
  OfflineSignService({WalletManager? walletManager, QrSigner? signer})
      : _walletManager = walletManager ?? WalletManager(),
        _signer = signer ?? QrSigner();

  final WalletManager _walletManager;
  final QrSigner _signer;

  SignRequestEnvelope parseRequest(String raw) {
    return _signer.parseRequest(raw);
  }

  OfflineSignVerification verifyPayload(SignRequestEnvelope request,
          {String? accountId}) =>
      protocol.QrReviewService(context: walletReviewContext()).verifyPayload(
          protocol.SignReviewRequest(
              action: request.body.action,
              payloadBytes: request.body.payloadBytes,
              signerAccountId: request.body.signerPublicKeyHex,
              expiresAt: request.expiresAt,
              requestId: request.id),
          accountId: accountId);

  Future<SignResponseEnvelope> signRequestRaw({
    required String accountId,
    required String raw,
  }) async {
    final request = parseRequest(raw);
    return signParsedRequest(accountId: accountId, request: request);
  }

  /// 按账户签名。签名主体是账户（accountId），QR 请求里的 / Sign by account. The main body of the signature is the account (accountId), and the QR request
  /// `signerPublicKeyHex` 即指定该由哪个账户签，故此处只需按账户定位并逐字比对。 / `signerPublicKeyHex` specifies which account to sign, so here you only need to locate by account and compare word by word.
  Future<SignResponseEnvelope> signParsedRequest({
    required String accountId,
    required SignRequestEnvelope request,
  }) async {
    final body = request.body;
    // 签名时再次校验过期 / Check the expiration again when signing.
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if ((request.expiresAt ?? 0) <= now) {
      throw const OfflineSignException(
        OfflineSignErrorCode.expired,
        '签名请求已过期,请重新扫描',
      );
    }

    final account = await _walletManager.getAccountByAccountId(accountId);
    if (account == null) {
      throw const OfflineSignException(
        OfflineSignErrorCode.accountNotFound,
        '未找到指定账户',
      );
    }

    // 首次绑定/换绑:b.u 留空,账户由用户自选并填入授权模板的零槽,跳过 b.u 相等校验。 / First binding/rebinding: b.u leave blank, the account is selected by the user and filled in the zero slot of the authorization template, skipping b.u equal check.
    // 其余动作逐字核对所选 AccountId 与兼容字段 u，不把 PQ 账户哈希当作公钥。 / The rest of the actions check the selected AccountId word by word with the compatible field u, and do not treat the PQ account hash as a public key.
    if (!QrActions.isSelfAccountDomainAction(body.action) &&
        account.accountId != body.signerPublicKeyHex) {
      throw const OfflineSignException(
        OfflineSignErrorCode.accountMismatch,
        '签名请求指定的账户与所选账户不一致',
      );
    }

    final verification = verifyPayload(request);
    // 两色识别模型:只有 normal 绿色态才允许签名;reject 红色态绝不签名。 / Two-color identification model: only the normal green state is allowed to sign; the reject red state is never allowed to sign.
    switch (verification.status) {
      case SignDecisionStatus.normal:
        break;
      case SignDecisionStatus.reject:
        throw OfflineSignException(
          OfflineSignErrorCode.contentMismatch,
          verification.rejectReason ?? '签名请求已拒绝',
        );
    }

    final selfAccountId = QrActions.isSelfAccountDomainAction(body.action)
        ? _accountIdBytes(account.accountId)
        : null;
    final payloadBytes = QrSigner.signingBytesFor(
      body,
      selfAccountId: selfAccountId,
    );
    if (payloadBytes.isEmpty) {
      throw const OfflineSignException(
        OfflineSignErrorCode.invalidPayload,
        '签名负载为空,无法签名',
      );
    }

    final requestId = request.id!;
    final claimed = await SignedQrRequestStore.claim(
      requestId: requestId,
      expiresAt: request.expiresAt!,
    );
    if (!claimed) {
      throw const OfflineSignException(
        OfflineSignErrorCode.replayed,
        '该签名请求已处理或已过期，请生成新请求',
      );
    }

    late final List<int> signature;
    try {
      signature = await _walletManager.signForAccount(
        account.accountId,
        payloadBytes,
        transactionReview: QrActions.isChainAction(body.action) &&
                !QrActions.isRuntimeHashOnly(body.action)
            ? body.payloadBytes
            : null,
      );
    } catch (_) {
      await SignedQrRequestStore.release(requestId);
      rethrow;
    }

    final algorithm = signature.length == 64 ? 1 : 2;
    if (!protocol.SignReviewRequest(action:body.action,payloadBytes:body.payloadBytes,
        signerAccountId:body.signerPublicKeyHex,expiresAt:request.expiresAt,algorithmHint:body.alg).acceptsAlgorithm(algorithm)) {
      await SignedQrRequestStore.release(requestId);
      throw const OfflineSignException(
          OfflineSignErrorCode.accountMismatch, '签名算法与账户不一致');
    }
    return _signer.buildResponse(
      request: request,
      signatureHex: '0x${_toHex(signature)}',
      // 占号/换绑:请求 b.u 空,响应 b.u 用钱包自选账户带回,供 OnChina 取 account_id。 / Account number/change binding: request b.u empty, respond b.u to bring back with the wallet's self-selected account, for OnChina to take account_id.
      signerPublicKeyHexOverride:
          QrActions.isSelfAccountDomainAction(body.action)
              ? account.accountId
              : null,
    );
  }

  /// 把规范 AccountId 文本(0x + 64 hex)转成 32 字节,供授权模板原位填槽。 / Convert the standard AccountId text (0x + 64 hex) into 32 bytes for the authorization template to fill in the slot in place.
  Uint8List _accountIdBytes(String accountIdHex) {
    final hex = accountIdHex.startsWith('0x')
        ? accountIdHex.substring(2)
        : accountIdHex;
    final out = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  String _toHex(List<int> bytes) {
    const chars = '0123456789abcdef';
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer
        ..write(chars[(byte >> 4) & 0x0f])
        ..write(chars[byte & 0x0f]);
    }
    return buffer.toString();
  }
}
