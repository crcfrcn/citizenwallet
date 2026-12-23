// 核验离线请求与解码动作，决定是否允许签名并组织确认结果。 / Verify offline requests and decoding actions, decide whether to allow signatures and organize confirmation results.

import 'package:citizen_protocol/review.dart' as protocol;
export 'package:citizen_protocol/review.dart'
    show OfflineSignVerification, SignDecisionStatus;
import 'package:citizen_protocol/review.dart'
    show OfflineSignVerification, SignDecisionStatus;

import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/storage/store.dart';
import 'package:citizenwallet/wallet/manager.dart';

import 'package:citizenwallet/signing/decoder.dart';
import 'package:citizenwallet/signing/labels.dart' show actionKeyByCode, hasFieldLabel;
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
          {String? accountId}) {
    final action = request.body.action;
    final module = action >> 8;
    const rejected = OfflineSignVerification(
        decoded: null, status: SignDecisionStatus.reject, actionLabel: null,
        rejectReason: '付款或清算请求与当前协议不符，请重新生成');
    if (!PayloadDecoder.supportsAction(action)) {
      return rejected;
    }
    final result = protocol.QrReviewService(context: walletReviewContext()).verifyPayload(
          protocol.SignReviewRequest(
              action: request.body.action,
              payloadBytes: request.body.payloadBytes,
              signerAccountId: request.body.signerPublicKeyHex,
              expiresAt: request.expiresAt,
              requestId: request.id,
              algorithmHint: request.body.alg),
          accountId: accountId);
    // 仅 Runtime 升级允许只审阅摘要，付款、清算及独立出款批准必须可逐字段展示。
    if (result.canSign && (result.entries.isEmpty ||
        (result.decoded == null && !QrActions.isRuntimeHashOnly(action)))) {
      return rejected;
    }
    // 资金请求必须完整展示共享协议的审阅结果，缺项或混入其他动作字段均拒签。
    final funding = action == QrActions.offbankPay ||
        action == QrActions.citizenPayAuthorize ||
        action == QrActions.citizenPayCancel;
    if ((funding || module == 19 || module == 23 ||
        action == QrActions.citizenPayPayoutApproval) && result.canSign &&
        (result.decoded == null || result.actionLabel == null ||
         result.decoded!.action != actionKeyByCode[action] ||
         result.decoded!.reviewFields.isEmpty ||
         !result.decoded!.reviewFields.keys.every(hasFieldLabel))) {
      return rejected;
    }
    if (funding && result.canSign) {
      final fields = result.decoded!.reviewFields;
      final requiredFields =
          protocol.GeneratedQrActionRegistry.requiredFieldsByCode[action];
      final visible = result.entries.map((entry) => entry.key).toSet();
      if (requiredFields == null || fields.length != requiredFields.length ||
          !visible.containsAll(requiredFields) ||
          requiredFields.any((key) => (fields[key] ?? '').trim().isEmpty)) {
        return rejected;
      }
    }
    return result;
  }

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

    // 每个请求均指定签名账户。 / Every request identifies its signing account.
    if (account.accountId != body.signerPublicKeyHex) {
      throw const OfflineSignException(
        OfflineSignErrorCode.accountMismatch,
        '签名请求指定的账户与所选账户不一致',
      );
    }

    final verification = verifyPayload(request, accountId: account.accountId);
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

    final payloadBytes = QrSigner.signingBytesFor(body,
        requestId: request.id, expiresAt: request.expiresAt);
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
        expiresAt: request.expiresAt,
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
      // 已产生签名，不允许同一请求再触发一次签名。
      throw const OfflineSignException(
          OfflineSignErrorCode.accountMismatch, '签名算法与账户不一致');
    }
    if (DateTime.now().millisecondsSinceEpoch ~/ 1000 >= request.expiresAt!) {
      throw const OfflineSignException(OfflineSignErrorCode.expired, '签名请求已过期，请重新扫描');
    }
    return _signer.buildResponse(
      request: request,
      signatureHex: '0x${_toHex(signature)}',
    );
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
