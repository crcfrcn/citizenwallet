// 核验离线请求与解码动作，决定是否允许签名并组织确认结果。 / Verify offline requests and decoding actions, decide whether to allow signatures and organize confirmation results.

import 'dart:typed_data';
import 'dart:convert';

import 'package:citizenwallet/signing/registry.dart';
import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/envelope.dart';
import 'package:citizenwallet/storage/store.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:citizenwallet/signing/labels.dart';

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

/// 离线签名验证结果。 / Offline signature verification results.
class OfflineSignVerification {
  const OfflineSignVerification({
    required this.decoded,
    required this.status,
    required this.actionLabel,
    this.rejectReason,
    this.network,
    this.recipientNetwork,
  });

  final DecodedPayload? decoded;
  final SignDecisionStatus status;
  final String? actionLabel;
  final String? rejectReason;
  final CitizenNetwork? network;

  /// 跨链接收地址按目标链资料显示；未知时保留账户hex。 / Cross-chain receivers use destination metadata, retaining account hex when unknown.
  final CitizenNetwork? recipientNetwork;

  bool get canSign => status == SignDecisionStatus.normal;
}

/// 公民钱包扫码签名只允许两种终态。 / CitizenWallet scan signature only allows two final states.
///
/// normal = 绿色,允许签名；reject = 红色,禁止签名。 / Normal = green, signature allowed; reject = red, signature is prohibited.
/// 不再保留“动作不匹配/解码失败”等独立状态,原因统一放入 rejectReason。 / Independent states such as "action mismatch/decoding failure" are no longer retained, and the reason is uniformly put into rejectReason.
enum SignDecisionStatus { normal, reject }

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
    final body = request.body;
    // 审阅页也核对所选账户，避免直到确认签名才发现错账户。 / Check the selected account during review, before confirmation.
    if (accountId != null &&
        !QrActions.isSelfAccountDomainAction(body.action) &&
        accountId != body.signerPublicKeyHex) {
      return const OfflineSignVerification(
          decoded: null,
          status: SignDecisionStatus.reject,
          actionLabel: null,
          rejectReason: '签名请求指定的账户与所选账户不一致，已拒绝签名');
    }
    final qrActionLabel = actionLabelForQrAction(body.action);
    if (qrActionLabel == null) {
      return const OfflineSignVerification(
        decoded: null,
        status: SignDecisionStatus.reject,
        actionLabel: null,
        rejectReason: '未登记的签名动作，已拒绝签名',
      );
    }

    // Runtime 升级只在 QR 中携带 32B 待签摘要,原始 WASM call_data 留在生成端 session。 / The Runtime upgrade only carries the 32B to-sign summary in the QR, and the original WASM call_data is left in the generation session.
    if (QrActions.isRuntimeHashOnly(body.action)) {
      if (body.payloadBytes.length == 32) {
        return OfflineSignVerification(
          decoded: null,
          status: SignDecisionStatus.normal,
          actionLabel: qrActionLabel,
        );
      }
      return OfflineSignVerification(
        decoded: null,
        status: SignDecisionStatus.reject,
        actionLabel: qrActionLabel,
        rejectReason: 'Runtime 升级签名载荷必须是 32 字节哈希，已拒绝签名',
      );
    }

    // 注册局首次绑定/换绑域签名：严格解析完整授权模板，外层 e 必须等于模板 / The first binding/rebinding domain signature of the registry: strictly parse the complete authorization template, and the outer layer e must be equal to the template.
    // expires_at；账户槽只能由当前所选账户原位替换。 / expires_at; the account slot can only be replaced by the currently selected account in place.
    if (QrActions.isSelfAccountDomainAction(body.action)) {
      final isOccupy = body.action == QrActions.citizenOccupy;
      final authorization = isOccupy
          ? PayloadDecoder.readCidOccupyAuthorizationTemplate(body.payloadBytes)
          : PayloadDecoder.readCidRebindAuthorizationTemplate(
              body.payloadBytes,
            );
      if (authorization == null) {
        return OfflineSignVerification(
          decoded: null,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '占号/换绑签名载荷无法解码，已拒绝签名',
        );
      }
      if (!ChainRegistry.isGenesisHash(authorization.genesisHash)) {
        return OfflineSignVerification(
          decoded: null,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '签名载荷创世哈希格式无效，已拒绝签名',
        );
      }
      if (request.expiresAt != authorization.expiresAt) {
        return OfflineSignVerification(
          decoded: null,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '二维码过期时间与授权载荷不一致，已拒绝签名',
        );
      }
      final fields = <String, String>{
        'genesis_hash': authorization.genesisHash,
        'cid_number': authorization.cidNumber,
        if (authorization.currentAccountId != null)
          'current_account_id': authorization.currentAccountId!,
        'expected_binding_revision':
            authorization.expectedBindingRevision.toString(),
        'expires_at': authorization.expiresAt.toString(),
      };
      final decodedDomain = DecodedPayload(
        action: isOccupy ? 'citizen_occupy' : 'citizen_rebind',
        summary: isOccupy
            ? '注册局首次绑定,把 CID ${authorization.cidNumber} 绑定到你的账户'
            : '注册局换绑,把 CID ${authorization.cidNumber} 绑定到你的新账户',
        fields: fields,
        reviewFields: fields,
      );
      for (final fieldKey in decodedDomain.reviewFields.keys) {
        if (!hasFieldLabel(fieldKey)) {
          return OfflineSignVerification(
            decoded: decodedDomain,
            status: SignDecisionStatus.reject,
            actionLabel: qrActionLabel,
            rejectReason: '签名字段缺少中文名称，已拒绝签名',
          );
        }
      }
      return OfflineSignVerification(
        decoded: decodedDomain,
        status: SignDecisionStatus.normal,
        actionLabel: qrActionLabel,
        network: ChainRegistry.byGenesis(authorization.genesisHash),
      );
    }

    // 目标链来自请求本身；绝不从账户地址显示设置推断。 / Resolve from request, never display preference.
    final payloadContext = QrActions.isChainAction(body.action)
        ? PayloadDecoder.readSigningPayloadContext(body.payloadBytes)
        : null;
    CitizenNetwork? network =
        ChainRegistry.byGenesis(payloadContext?.genesisHash);
    var decoded = PayloadDecoder.decode(body.payloadHex,
        expectedAction: QrActions.actionKeyForCode(body.action),
        network: network);
    final domainGenesis = decoded?.fields['genesis_hash'] ??
        decoded?.fields['chain_genesis_hash'];
    if (network == null && domainGenesis != null) {
      network = ChainRegistry.byGenesis(domainGenesis);
      if (network != null) {
        decoded = PayloadDecoder.decode(body.payloadHex,
            expectedAction: QrActions.actionKeyForCode(body.action),
            network: network);
      }
    }

    if (body.action == QrActions.topup &&
        decoded != null &&
        decoded.fields['account_id'] != body.signerPublicKeyHex) {
      return OfflineSignVerification(
        decoded: decoded,
        status: SignDecisionStatus.reject,
        actionLabel: qrActionLabel,
        rejectReason: '充值目标账户与签名账户不一致，已拒绝签名',
      );
    }
    if (decoded != null &&
        decoded.fields.containsKey('recipient_account_ids')) {
      final accounts =
          jsonDecode(decoded.fields['recipient_account_ids']!) as List;
      if (accounts.contains(body.signerPublicKeyHex)) {
        return OfflineSignVerification(
            decoded: decoded,
            status: SignDecisionStatus.reject,
            actionLabel: qrActionLabel,
            rejectReason: '收款账户不能与付款账户相同，已拒绝签名');
      }
    }
    if (decoded == null) {
      return OfflineSignVerification(
        decoded: null,
        status: SignDecisionStatus.reject,
        actionLabel: qrActionLabel,
        rejectReason: body.payloadBytes.length == 32 &&
                QrActions.isChainAction(body.action)
            ? '普通链交易不能只签 32 字节哈希，已拒绝签名'
            : '签名载荷无法解码，已拒绝签名',
      );
    }

    // 同钱包兑换到账不能转给别人；跨链同账户转账属于不同账本，允许。 / Same-wallet swaps cannot redirect proceeds; identical accounts across different ledgers are allowed.
    if (const {'swap_exact_in', 'swap_exact_out'}.contains(decoded.action) &&
        decoded.fields['recipient_account_id'] != body.signerPublicKeyHex) {
      return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '兑换收款账户必须是当前签名账户');
    }

    if ((body.action == QrActions.cidRebind ||
            body.action == QrActions.selfRebindCidAccountId) &&
        (request.expiresAt ?? 0) <=
            DateTime.now().millisecondsSinceEpoch ~/ 1000) {
      return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '二维码已过期，已拒绝签名');
    }

    // 自助换绑不携带链上期限；二维码会话仍由parseRequest与签名前复核到期时间。 / Self-service binding does not carry an on-chain period; the QR code session is still reviewed by parseRequest and the expiration time before signing.
    if (body.action == QrActions.cidRebind &&
        decoded.fields['current_account_id'] != body.signerPublicKeyHex) {
      return OfflineSignVerification(
        decoded: decoded,
        status: SignDecisionStatus.reject,
        actionLabel: qrActionLabel,
        rejectReason: '换绑授权的当前账户与签名账户不一致，已拒绝签名',
      );
    }

    if (QrActions.isChainAction(body.action)) {
      final signingContext = PayloadDecoder.readSigningPayloadContext(
        body.payloadBytes,
      );
      if (signingContext == null) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '链上交易必须携带完整 SigningPayload，已拒绝裸 call data',
        );
      }
      if (!ChainRegistry.isGenesisHash(signingContext.genesisHash)) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '交易创世哈希格式无效，已拒绝签名',
        );
      }
      if (!ChainConstants.supportsTransactionVersion(
        signingContext.transactionVersion,
      )) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '交易格式版本不受当前钱包支持，请升级公民钱包',
        );
      }
      final contextFields = <String, String>{
        // 自助占号的 RuntimeCall 不含账户参数；外层请求指定实际签名/绑定账户。 / RuntimeCall of self-occupying number does not include account parameters; the outer request specifies the actual signature/binding account.
        // signParsedRequest 仍须逐字比较用户所选账户，展示不能代替该校验。 / signParsedRequest still needs to compare the user's selected account word by word, and the display cannot replace the verification.
        if (const {
          'transfer',
          'batch',
          'batch_all',
          'force_batch',
          'crosschain_send',
          'transfer_foreign',
          'swap_exact_in',
          'swap_exact_out'
        }.contains(decoded.action))
          'account_id': body.signerPublicKeyHex,
        if (decoded.action == 'self_occupy_cid')
          'account_id': body.signerPublicKeyHex,
        // call9的新账户来自交易origin，不能伪造为call参数或展示旧账户。 / The new account of call9 comes from the transaction origin and cannot be forged as a call parameter or display the old account.
        if (decoded.action == 'self_rebind_cid_account_id')
          'new_account_id': body.signerPublicKeyHex,
        'genesis_hash': signingContext.genesisHash,
        'spec_version': signingContext.specVersion.toString(),
        'transaction_version': signingContext.transactionVersion.toString(),
      };
      decoded = DecodedPayload(
        action: decoded.action,
        summary: decoded.summary,
        fields: <String, String>{...decoded.fields, ...contextFields},
        reviewFields: <String, String>{
          ...decoded.reviewFields,
          ...contextFields,
        },
      );
    } else {
      // 自定义签名域保留原请求创世哈希，不套用中国链或地址显示网络。 / Preserve the request genesis.
      final payloadGenesisHash = decoded.fields['genesis_hash'];
      if (payloadGenesisHash != null &&
          !ChainRegistry.isGenesisHash(payloadGenesisHash)) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '签名载荷创世哈希格式无效，已拒绝签名',
        );
      }
    }

    if (body.action == QrActions.roleAccess ||
        body.action == QrActions.clearingDecrypt ||
        body.action == QrActions.onchinaConfirm) {
      final field = body.action == QrActions.onchinaConfirm
          ? 'account_id'
          : 'signer_public_key';
      if (decoded.fields[field] != body.signerPublicKeyHex ||
          (body.action == QrActions.onchinaConfirm &&
              decoded.fields['expires_at'] != request.expiresAt.toString())) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '授权账户或期限与签名请求不符，已拒绝签名',
        );
      }
    }
    if (body.action == QrActions.contactsDelete &&
        decoded.fields['account_id'] != body.signerPublicKeyHex) {
      return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '联系人删除账户与签名请求不一致，已拒绝签名');
    }
    if (body.action == QrActions.switchDefaultAccount) {
      final payloadSigner = decoded.fields['current_default_account_id'];
      final payloadExpiresAt = int.tryParse(decoded.fields['expires_at'] ?? '');
      if (payloadSigner != body.signerPublicKeyHex ||
          payloadExpiresAt != request.expiresAt) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '原默认账户或过期时间与签名请求不一致，已拒绝签名',
        );
      }
    }
    if (body.action == QrActions.mlsDeviceBind) {
      final payloadSigner = decoded.fields['account_id'];
      final issuedAtMillis = int.tryParse(decoded.fields['issued_at'] ?? '');
      if (payloadSigner != body.signerPublicKeyHex ||
          issuedAtMillis == null ||
          request.expiresAt !=
              issuedAtMillis ~/ 1000 + maxQrRequestLifetimeSeconds) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: 'MLS登记账户或签发时间与签名请求不一致，已拒绝签名',
        );
      }
    }
    if (body.action == QrActions.squareAccountAction) {
      final payloadSigner = decoded.fields['account_id'];
      final payloadExpiresAt = int.tryParse(decoded.fields['expires_at'] ?? '');
      final envelopeExpiresAt = request.expiresAt;
      final expiryMatches = payloadExpiresAt != null &&
          envelopeExpiresAt != null &&
          (payloadExpiresAt == envelopeExpiresAt ||
              payloadExpiresAt == envelopeExpiresAt * 1000);
      if (payloadSigner != body.signerPublicKeyHex || !expiryMatches) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '广场动作账户或过期时间与签名请求不一致，已拒绝签名',
        );
      }
    }
    if (body.action == QrActions.publish ||
        body.action == QrActions.citizenserveCloudflarePublish ||
        body.action == QrActions.nodeDeploy) {
      final payloadExpiresAt = int.tryParse(decoded.fields['expires_at'] ?? '');
      if (payloadExpiresAt != request.expiresAt) {
        return OfflineSignVerification(
          decoded: decoded,
          status: SignDecisionStatus.reject,
          actionLabel: qrActionLabel,
          rejectReason: '生产批准过期时间与签名请求不一致，已拒绝签名',
        );
      }
    }

    final decodedActionLabel = actionLabelForDecodedAction(decoded.action);
    if (decodedActionLabel == null) {
      return OfflineSignVerification(
        decoded: decoded,
        status: SignDecisionStatus.reject,
        actionLabel: qrActionLabel,
        rejectReason: '签名动作缺少中文名称，已拒绝签名',
      );
    }

    final decodedAction = QrActions.fromDecodedAction(decoded.action);
    if (decodedAction == 0) {
      return OfflineSignVerification(
        decoded: decoded,
        status: SignDecisionStatus.reject,
        actionLabel: qrActionLabel,
        rejectReason: '签名动作未登记，已拒绝签名',
      );
    }
    if (decodedAction != body.action) {
      return OfflineSignVerification(
        decoded: decoded,
        status: SignDecisionStatus.reject,
        actionLabel: qrActionLabel,
        rejectReason: '签名动作和载荷内容不匹配，已拒绝签名',
      );
    }

    String? missingField;
    for (final fieldKey in decoded.reviewFields.keys) {
      if (!hasFieldLabel(fieldKey)) {
        missingField = fieldKey;
        break;
      }
    }
    if (missingField != null) {
      return OfflineSignVerification(
        decoded: decoded,
        status: SignDecisionStatus.reject,
        actionLabel: decodedActionLabel,
        rejectReason: '签名字段缺少中文名称，已拒绝签名',
      );
    }

    return OfflineSignVerification(
      decoded: decoded,
      status: SignDecisionStatus.normal,
      actionLabel: decodedActionLabel,
      network: network,
      recipientNetwork: decoded.action == 'crosschain_send'
          ? ChainRegistry.byGenesis(decoded.fields['destination_genesis_hash'])
          : network,
    );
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
    if (body.alg != 0 && body.alg != algorithm) {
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
