// 解析登录签名请求，构造对应签名原文和响应二维码。 / Parse the login signature request and construct the corresponding original signature text and the response QR code.

import 'dart:convert';
import 'package:citizenwallet/signing/decoder.dart' show walletReviewContext;
import 'package:citizen_protocol/review.dart' as protocol;

import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/envelope.dart';

import 'package:citizenwallet/protocol/sign.dart';

import 'package:citizenwallet/signing/qr.dart';

typedef LoginSignRequestEnvelope = QrEnvelope<SignRequestBody>;
typedef LoginSignResponseEnvelope = QrEnvelope<SignResponseBody>;

/// 系统识别、银行 CID、链和登录编号均由共享协议核对。
protocol.OfflineSignVerification loginReview(LoginSignRequestEnvelope request,
    {String? accountId}) {
  final body = request.body;
  if (body.action != QrActions.login || isLoginSignRequestExpired(request)) {
    throw const LoginQrException('登录请求无效或已过期');
  }
  final result = protocol.QrReviewService(context: walletReviewContext()).verifyPayload(
    protocol.SignReviewRequest(action: body.action, payloadBytes: body.payloadBytes,
      signerAccountId: body.signerPublicKeyHex, requestId: request.id,
      expiresAt: request.expiresAt, algorithmHint: body.alg),
    accountId: accountId ?? body.signerPublicKeyHex,
  );
  final decoded = result.decoded;
  if (!result.canSign || result.entries.isEmpty || decoded == null || decoded.action != 'login') {
    throw LoginQrException(result.rejectReason ?? '登录二维码载荷无效');
  }
  return result;
}

bool isLoginSignRequestExpired(LoginSignRequestEnvelope c) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return now >= (c.expiresAt ?? 0);
}

/// 登录请求的目标 AccountId 必须与当前选中账户完全一致。 / The target AccountId of the login request must be exactly the same as the currently selected account.
///
/// 兼容字段 u 表示 AccountId，不表示完整 PQ 公钥；双方文本都必须已经是 / The compatible field u indicates AccountId, not the complete PQ public key; both texts must already be
/// 小写 `0x` 加 64 位十六进制，不在安全边界内做补前缀、大小写转换或 trim。 / Small `0x` plus 64-bit hexadecimal, do not do supplementary prefixes, case conversion or trim within the security boundary.
bool loginRequestTargetsAccountId(
  LoginSignRequestEnvelope request,
  String accountId,
) {
  if (!RegExp(r'^0x[0-9a-f]{64}$').hasMatch(accountId)) {
    return false;
  }
  return request.body.signerPublicKeyHex == accountId;
}

/// 解析登录签名请求 envelope。 / Parse the login signature request envelope.
LoginSignRequestEnvelope parseLoginSignRequest(String raw) {
  // 封套、请求编号和有效期与普通签名共用同一入口。
  try {
    final request = QrSigner().parseRequest(raw);
    loginReview(request);
    return request;
  } on QrSignException catch (error) {
    throw LoginQrException(error.message);
  }
}

String buildSignMessage(LoginSignRequestEnvelope c, String signerPublicKey) {
  if (!loginRequestTargetsAccountId(c, signerPublicKey)) {
    throw const LoginQrException('登录账户不匹配');
  }
  loginReview(c);
  final bytes = QrSigner.signingBytesFor(c.body, requestId: c.id, expiresAt: c.expiresAt);
  if (bytes.isEmpty) throw const LoginQrException('登录原文无效');
  return utf8.decode(bytes);
}

/// 从签名结果构建 QR_V1 k=2 登录签名响应 envelope。 / Build QR_V1 k=2 login signature response envelope from the signature result.
LoginSignResponseEnvelope buildLoginSignResponse({
  required LoginSignRequestEnvelope request,
  required String signerPublicKey,
  required String signatureHex,
}) {
  final proof = SignResponseBody.fromHex(
    signerPublicKeyHex: signerPublicKey, signatureHex: signatureHex,
  );
  if (!loginRequestTargetsAccountId(request, signerPublicKey) ||
      !protocol.SignReviewRequest(action:request.body.action,
          signerAccountId:signerPublicKey,payloadBytes:request.body.payloadBytes,
          algorithmHint:request.body.alg,requestId:request.id,expiresAt:request.expiresAt)
        .acceptsAlgorithm(proof.pqPublicKey == null ? 1 : 2)) {
    throw const LoginQrException('登录签名账户或算法不匹配');
  }
  return QrEnvelope<SignResponseBody>(
    kind: QrKind.signResponse,
    id: request.id,
    expiresAt: request.expiresAt,
    body: proof,
  );
}

class LoginQrException implements Exception {
  final String message;
  const LoginQrException(this.message);
  @override
  String toString() => message;
}
