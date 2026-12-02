// 解析登录签名请求，构造对应签名原文和响应二维码。 / Parse the login signature request and construct the corresponding original signature text and the response QR code.

import 'dart:convert';
import 'package:citizen_protocol/review.dart' as protocol;

import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/envelope.dart';

import 'package:citizenwallet/protocol/sign.dart';

import 'package:citizenwallet/signing/qr.dart';

typedef LoginSignRequestEnvelope = QrEnvelope<SignRequestBody>;
typedef LoginSignResponseEnvelope = QrEnvelope<SignResponseBody>;

/// 展示用辅助:从登录签名请求中获取人可读系统名。 / Display assistance: obtain the readable system name from the login signature request.
String loginSystemDisplayName(LoginSignRequestEnvelope c) {
  switch (_loginSystem(c).toLowerCase()) {
    case 'onchina':
      return '链上中国平台';
    default:
      return _loginSystem(c).toUpperCase();
  }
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
  QrEnvelope<QrBody> env;
  try {
    env = QrEnvelope.parse(raw);
  } on FormatException catch (e) {
    throw LoginQrException('无法解析登录二维码: ${e.message}');
  }
  if (env.kind != QrKind.signRequest) {
    throw const LoginQrException('二维码类型不是签名请求');
  }
  final body = env.body as SignRequestBody;
  if (body.action != QrActions.login) {
    throw const LoginQrException('二维码不是登录签名请求');
  }
  // 与离线签名同源校验请求 ID(字符集/长度):id 后续会裸拼进待签消息(以 `|` / Check the request ID (character set/length) with the same source as the offline signature: id will be put into the message to be signed in the future (with `|`
  // 分隔),不校验则可被注入分隔符污染字段解析。 / Separation), if it is not verified, it can be injected into the separator pollution field analysis.
  final id = env.id;
  if (id == null || !QrSigner.isValidRequestId(id)) {
    throw const LoginQrException('登录二维码请求 ID 非法');
  }

  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  if (now >= (env.expiresAt ?? 0)) {
    throw const LoginQrException('登录二维码已过期');
  }
  if (!isQrRequestExpiryValid(env.expiresAt!, now)) {
    throw const LoginQrException('登录二维码有效期过长');
  }
  _loginSystem(
    QrEnvelope<SignRequestBody>(
      kind: QrKind.signRequest,
      id: env.id,
      expiresAt: env.expiresAt,
      body: body,
    ),
  );

  return QrEnvelope<SignRequestBody>(
    kind: QrKind.signRequest,
    id: env.id,
    expiresAt: env.expiresAt,
    body: body,
  );
}

/// 构建用户签名消息(CitizenWallet 钱包用自己的私钥签这串)。 / Build a user signature message (CitizenWallet wallet uses its own private key to sign this string).
String buildSignMessage(LoginSignRequestEnvelope c, String signerPublicKey) =>
    utf8.decode(protocol.qrSigningBytes(
        protocol.SignReviewRequest(
            action: c.body.action,
            payloadBytes: c.body.payloadBytes,
            signerAccountId: c.body.signerPublicKeyHex,
            expiresAt: c.expiresAt,
            requestId: c.id),
        accountId: signerPublicKey));

/// 从签名结果构建 QR_V1 k=2 登录签名响应 envelope。 / Build QR_V1 k=2 login signature response envelope from the signature result.
LoginSignResponseEnvelope buildLoginSignResponse({
  required LoginSignRequestEnvelope request,
  required String signerPublicKey,
  required String signatureHex,
}) {
  return QrEnvelope<SignResponseBody>(
    kind: QrKind.signResponse,
    id: request.id,
    expiresAt: request.expiresAt,
    body: SignResponseBody.fromHex(
      signerPublicKeyHex: signerPublicKey,
      signatureHex: signatureHex,
    ),
  );
}

// 内部工具 / Internal tools
// 登录 payload 固定为 `system` 的 UTF-8 字节(平台系统签名已删,无 sys_sig)。 / Log in payload fixed to `system` UTF-8 bytes (the platform system signature has been deleted, no sys_sig).
String _loginSystem(LoginSignRequestEnvelope c) {
  final text = utf8.decode(c.body.payloadBytes, allowMalformed: false);
  if (text != 'onchina') {
    throw const LoginQrException('登录二维码载荷无效');
  }
  return text;
}

class LoginQrException implements Exception {
  final String message;
  const LoginQrException(this.message);
  @override
  String toString() => message;
}
