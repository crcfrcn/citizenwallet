// 验证登录请求、响应关联及有效期。 / Verify the login request, response association and validity period.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/envelope.dart';
import 'package:citizenwallet/protocol/sign.dart';
import 'package:citizenwallet/signing/login.dart';

String _loginRaw(String id, {int? expiresAt, String system = 'onstate'}) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return QrEnvelope<SignRequestBody>(
    kind: QrKind.signRequest,
    id: id,
    expiresAt: expiresAt ?? now + maxQrRequestLifetimeSeconds,
    body: SignRequestBody.fromHex(
      action: QrActions.login,
      signerPublicKeyHex: '0x${'ab' * 32}',
      payloadHex: '0x${utf8.encode(system).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join()}',
    ),
  ).toRawJson();
}

void main() {
  test('所有临时签名共用600秒上限及过期边界', () {
    const now = 1800000000;
    expect(maxQrRequestLifetimeSeconds, 600);
    expect(isQrRequestExpiryValid(now + 600, now), true);
    expect(isQrRequestExpiryValid(now + 601, now), false);
    expect(isQrRequestExpiryValid(now, now), false);
    expect(isQrRequestExpiryValid(now - 1, now), false);
  });

  test('扫码审核显示实际应用名称并绑定签名原文', () {
    const id = 'offline-req-test-0001';
    final account = '0x${'ab' * 32}';
    for (final (system, name) in [
      ('onstate', '链上中国平台'),
      ('https://private.crcfrcn.com', '私权机构工作台'),
      ('https://personal.crcfrcn.com', '个人应用'),
    ]) {
      final request = parseLoginSignRequest(_loginRaw(id, system: system));
      expect(loginSystemDisplayName(request), name);
      expect(buildSignMessage(request, account),
          'QR_V1|2|$id|$system|${request.expiresAt}|${account.substring(2)}');
    }
    expect(
      () => parseLoginSignRequest(_loginRaw(id, system: 'https://private.crcfrcn.com/')),
      throwsA(isA<LoginQrException>()),
    );
  });

  group('parseLoginSignRequest 请求 id 校验', () {
    test('合法 id 通过并回传', () {
      final env = parseLoginSignRequest(_loginRaw('offline-req-test-0001'));
      expect(env.id, 'offline-req-test-0001');
      expect(env.body.action, QrActions.login);
    });

    test('id 含非法字符(竖线)被拒', () {
      expect(
        () => parseLoginSignRequest(_loginRaw('abcdef|1234567890ab')),
        throwsA(isA<LoginQrException>()),
      );
    });

    test('id 过短被拒(< 16)', () {
      expect(
        () => parseLoginSignRequest(_loginRaw('short')),
        throwsA(isA<LoginQrException>()),
      );
    });

    test('拒绝远未来期限，避免永久保留已签请求', () {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      expect(
        () => parseLoginSignRequest(
          _loginRaw(
            'offline-req-test-0002',
            expiresAt: now + maxQrRequestLifetimeSeconds + 1,
          ),
        ),
        throwsA(isA<LoginQrException>()),
      );
    });
  });
}
