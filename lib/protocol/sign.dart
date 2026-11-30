// 定义签名请求的动作、目标账户、算法提示和待签数据载荷。 / Define the action of the signature request, the target account, the algorithm prompt and the data load to be signed.

import 'dart:convert';
import 'dart:typed_data';
import 'package:citizenwallet/protocol/envelope.dart';
import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/qr_bodies.g.dart';
import 'package:citizenwallet/wallet/mldsa.dart';

class SignRequestBody implements QrBody {
  const SignRequestBody({
    required this.action,
    required this.signerPublicKey,
    required this.payload,
    this.alg = 0,
  });

  /// 业务动作码 `a`:扫码流向以 `k` 表达,业务语义统一放这里。 / Business action code `a`: Scan the code flow to express it with `k`, and the business semantics are unified here.
  final int action;

  /// 算法提示 `g`：0 按账户选择，1 为 sr25519，2 为 ML-DSA-65。 / Algorithm prompt `g`: 0 select by account, 1 is sr25519, 2 is ML-DSA-65.
  final int alg;

  /// 目标账户 `u`：32 字节 AccountId 的 base64url 无填充编码。 / Target account `u`: 32-byte accountId's base64url without filling code.
  final String signerPublicKey;

  /// 审阅载荷 `d`:原始 review_payload bytes 的 base64url 无填充编码。 / Review load `d`: base64url of the original review_payload bytes without filling code.
  ///
  /// 普通链交易必须是可完整解码和中文展示的 review_payload；实际签名字节由 / Ordinary chain transactions must be review_payload that can be fully decoded and displayed in Chinese; the actual signature byte is
  /// 签名端按 action 重新计算，不能把 32 字节 signing bytes 冒充成这里的载荷。 / The signature end is recalculated according to action, and the 32-byte signing bytes cannot be impersonated as the load here.
  final String payload;

  Uint8List get payloadBytes =>
      GeneratedQrBodySchema.decodeBase64Url(payload, 'd');

  Uint8List get signerPublicKeyBytes => signerPublicKey.isEmpty
      ? Uint8List(0)
      : GeneratedQrBodySchema.decodeBase64Url(signerPublicKey, 'u');

  String get payloadHex => '0x${_toHex(payloadBytes)}';

  String get signerPublicKeyHex => '0x${_toHex(signerPublicKeyBytes)}';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'a': action,
        'g': alg,
        'u': signerPublicKey,
        'd': payload,
      };

  static SignRequestBody fromJson(Map<String, dynamic> data) {
    GeneratedQrBodySchema.validateBody(QrKind.signRequest.code, data);
    return SignRequestBody(
      action: data['a'] as int,
      alg: data['g'] as int,
      signerPublicKey: data['u'] as String,
      payload: data['d'] as String,
    );
  }

  static SignRequestBody fromHex({
    required int action,
    required String signerPublicKeyHex,
    required String payloadHex,
  }) {
    // 注册局占号/换绑请求按协议把 u 留空，由离线钱包选择账户后原位填授权模板零槽。 / The registry occupies the number/change the binding request to leave u blank according to the agreement, and fill in the authorization template zero slot in place after the offline wallet selects the account.
    // 测试/本地构造入口必须与 fromJson 遵守同一规则，不能强迫伪造 32 字节账户。 / The test/local construction entrance must follow the same rules as fromJson, and the 32-byte account cannot be forced to be forged.
    final signerPublicKeyBytes = signerPublicKeyHex.isEmpty &&
            QrActions.isSelfAccountDomainAction(action)
        ? Uint8List(0)
        : _strictHexBytes(
            signerPublicKeyHex,
            field: 'signer_public_key',
            expectedBytes: 32,
          );
    return SignRequestBody(
      action: action,
      signerPublicKey: _b64NoPad(signerPublicKeyBytes),
      payload: _b64NoPad(_strictHexBytes(payloadHex, field: 'payload')),
    );
  }
}

String _b64NoPad(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

List<int> _strictHexBytes(
  String input, {
  required String field,
  int? expectedBytes,
}) {
  if (!input.startsWith('0x')) {
    throw FormatException('$field 必须以小写 0x 开头');
  }
  final text = input.substring(2);
  if (text.isEmpty ||
      text.length.isOdd ||
      !RegExp(r'^[0-9a-f]+$').hasMatch(text)) {
    throw FormatException('$field 必须是小写偶数字节十六进制');
  }
  final bytes = List<int>.generate(
    text.length ~/ 2,
    (i) => int.parse(text.substring(i * 2, i * 2 + 2), radix: 16),
    growable: false,
  );
  if (expectedBytes != null && bytes.length != expectedBytes) {
    throw FormatException('$field 必须是 $expectedBytes 字节');
  }
  return bytes;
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

// 定义签名响应的签名账户和原始签名字节载荷。 / Define the signature account and the original signature byte load of the signature response.

class SignResponseBody implements QrBody {
  const SignResponseBody({
    required this.signerPublicKey,
    required this.signature,
    this.pqPublicKey,
  });

  /// 签名账户 `u`：32 字节 AccountId 的 base64url 无填充编码。 / Signature account `u`: 32-byte accountId's base64url without filling code.
  final String signerPublicKey;

  /// 原始签名 `s`：sr 为 64 字节，PQ 为 3309 字节，base64url 无填充。 / The original signature `s`: sr is 64 bytes, PQ is 3309 bytes, and base64url is not filled.
  final String signature;
  final String? pqPublicKey;

  Uint8List get signerPublicKeyBytes =>
      GeneratedQrBodySchema.decodeBase64Url(signerPublicKey, 'u');

  Uint8List get signatureBytes =>
      GeneratedQrBodySchema.decodeBase64Url(signature, 's');

  String get signerPublicKeyHex => '0x${_responseToHex(signerPublicKeyBytes)}';

  String get signatureHex => '0x${_responseToHex(signatureBytes)}';

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
        'u': signerPublicKey,
        's': signature,
        if (pqPublicKey != null) 'q': pqPublicKey,
      };

  static SignResponseBody fromJson(Map<String, dynamic> data) {
    GeneratedQrBodySchema.validateBody(QrKind.signResponse.code, data);
    return SignResponseBody(
      signerPublicKey: data['u'] as String,
      signature: data['s'] as String,
      pqPublicKey: data['q'] as String?,
    );
  }

  static SignResponseBody fromHex({
    required String signerPublicKeyHex,
    required String signatureHex,
  }) {
    final parts = NativeMldsa.decodeSignature(
        _responseStrictHexBytes(signatureHex, field: 'signature'));
    return SignResponseBody(
      signerPublicKey: _responseB64NoPad(_responseStrictHexBytes(signerPublicKeyHex,
          field: 'signer_account_id', expectedBytes: 32)),
      signature: _responseB64NoPad(parts.signature),
      pqPublicKey: parts.publicKey == null ? null : _responseB64NoPad(parts.publicKey!),
    );
  }
}

String _responseB64NoPad(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

List<int> _responseStrictHexBytes(
  String input, {
  required String field,
  int? expectedBytes,
}) {
  if (!input.startsWith('0x')) {
    throw FormatException('$field 必须以小写 0x 开头');
  }
  final text = input.substring(2);
  if (text.isEmpty ||
      text.length.isOdd ||
      !RegExp(r'^[0-9a-f]+$').hasMatch(text)) {
    throw FormatException('$field 必须是小写偶数字节十六进制');
  }
  if (expectedBytes == null &&
      text.length >
          (NativeMldsa.publicBytes + NativeMldsa.signatureBytes) * 2) {
    throw FormatException('$field 超过原生接口输入上限');
  }
  final bytes = List<int>.generate(
    text.length ~/ 2,
    (i) => int.parse(text.substring(i * 2, i * 2 + 2), radix: 16),
    growable: false,
  );
  if (expectedBytes != null && bytes.length != expectedBytes) {
    throw FormatException('$field 必须是 $expectedBytes 字节');
  }
  return bytes;
}

String _responseToHex(List<int> bytes) {
  const chars = '0123456789abcdef';
  final buffer = StringBuffer();
  for (final byte in bytes) {
    buffer
      ..write(chars[(byte >> 4) & 0x0f])
      ..write(chars[byte & 0x0f]);
  }
  return buffer.toString();
}
