// 验证登录请求、响应关联及有效期。 / Verify the login request, response association and validity period.

import 'dart:convert';
import 'dart:io';
import 'package:citizenwallet/signing/registry.dart';
import 'package:citizenwallet/signing/qr.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:shared_preferences/shared_preferences.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ChainRegistry.load);
  setUp(() async {
    SharedPreferences.setMockInitialValues({CitizenWalletApp.languageKey: 'zh'});
    await CitizenWalletApp.loadLanguage();
  });
  test('银行登录原文与共享金标一致，真实会话绑定目标链和银行', () {
    final row = jsonDecode(File('test/signing/domain.json').readAsStringSync())['offbank_login'] as Map;
    final system = row['system'] as String;
    final id = row['login_id'] as String;
    final body = SignRequestBody.fromHex(action: QrActions.login,
      signerPublicKeyHex:row['wallet'], payloadHex:'0x${utf8.encode(system).map((b)=>b.toRadixString(16).padLeft(2,'0')).join()}');
    final message = QrSigner.signingBytesFor(body,requestId:id,expiresAt:row['expires_at_ms'] ~/ 1000);
    expect(message.map((b)=>b.toRadixString(16).padLeft(2,'0')).join(),row['message_hex']);
    expect(QrSigner.signingBytesFor(body),isEmpty);
    final target = 'offbank/${ChainRegistry.defaultNetwork.genesisHash}/${system.split('/').last}';
    final login = parseLoginSignRequest(_loginRaw(id,system:target));
    final entries = loginReview(login).entries;
    expect(entries.singleWhere((e) => e.key == 'login_scope').value,'仅查询和准备办理');
    expect(entries.singleWhere((e) => e.key == 'offbank_cid_number').value,target.split('/').last);
    expect(buildSignMessage(login,login.body.signerPublicKeyHex),contains('|$target|'));
    for (final invalid in [
      _loginRaw(id.toUpperCase(),system:target),
      _loginRaw(id,system:'$target/'),
      _loginRaw(id,system:target.replaceFirst('SFGF','CTZN')),
      _loginRaw(id,system:target.replaceFirst(ChainRegistry.defaultNetwork.genesisHash!, '0x${'00'*32}')),
      _loginRaw(id,system:'https://offbank.example'),
    ]) {
      expect(()=>parseLoginSignRequest(invalid),throwsA(isA<LoginQrException>()));
    }
  });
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
      expect(loginReview(request).entries.singleWhere((e) => e.key == 'system').value, name);
      expect(buildSignMessage(request, account),
          'QR_V1|2|$id|$system|${request.expiresAt}|${account.substring(2)}');
    }
    expect(
      () => parseLoginSignRequest(_loginRaw(id, system: 'https://private.crcfrcn.com/')),
      throwsA(isA<LoginQrException>()),
    );
  });

  test('切换语言只改变登录审阅文字，原文和账户不变', () async {
    final request = parseLoginSignRequest(_loginRaw('offline-req-test-0001'));
    final account = request.body.signerPublicKeyHex;
    final before = buildSignMessage(request, account);
    await CitizenWalletApp.selectLanguage('en');
    final rows = loginReview(request).entries;
    expect(rows.singleWhere((e) => e.key == 'system').value, 'OnState platform');
    expect(rows.singleWhere((e) => e.key == 'signer_public_key').value, account);
    expect(buildSignMessage(request, account), before);
    expect(() => loginReview(request, accountId: '0x${'01' * 32}'),
        throwsA(isA<LoginQrException>()));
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
