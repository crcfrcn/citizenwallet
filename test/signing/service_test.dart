// 验证离线请求、账户绑定及重放拒绝。 / Verify offline requests, account binding and replay rejection.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'dart:typed_data';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citizenwallet/wallet/network.dart';
import 'dart:io';

import 'qr_test.dart' show roundtripColdQr;

import 'decoder_test.dart'
    show
        topupText,
        cidBindingPayload,
        cidRegistrarRebindPayload,
        cidRebindPayload,
        selfRebindCall,
        selfOccupyCall,
        exchangeCallBytes,
        exchangePayload;

import 'package:flutter_test/flutter_test.dart';
import 'package:citizenwallet/wallet/keys.dart';
import 'package:citizenwallet/signing/registry.dart';
import 'package:citizenwallet/wallet/sr25519.dart';
import 'package:citizenwallet/wallet/mldsa.dart';
import '../support/reference_keyring.dart';
import 'package:citizenwallet/signing/service.dart';
import 'package:citizenwallet/signing/decoder.dart';
import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/envelope.dart';
import 'package:citizenwallet/protocol/sign.dart';
import 'package:citizenwallet/signing/qr.dart';
import 'package:citizenwallet/storage/store.dart';
import 'package:citizenwallet/wallet/manager.dart';

/// 构造解码测试样本；正常版本统一引用钱包的唯一声明。 / Construct the decoding test sample; the normal version uniformly refers to the unique declaration of the wallet.
/// 链上载荷必须携带完整签名上下文，裸 call_data 拒签。 / The chain load must carry a complete signature context, and the naked call_data is rejected.
String signingPayloadHex(
  String callDataHex, {
  String? genesisHash,
  int specVersion = 1,
  int transactionVersion = 8,
}) {
  final genesis = _hexToBytes(genesisHash ?? ChainConstants.genesisHash);
  final tail = <int>[
    0x00, // 交易有效期采用immortal模式。 / era: immortal
    0x04, // 交易序号为1，使用Compact编码。 / Compact(nonce=1)
    0x00, // 小费为0，使用Compact编码。 / Compact(tip=0)
    0x00, // CheckMetadataHash模式为Disabled。 / CheckMetadataHash mode=Disabled
    ..._u32Le(specVersion),
    ..._u32Le(transactionVersion),
    ...genesis,
    ...genesis, // immortal模式下，起始块哈希等于创世块哈希。 / immortal: birth hash = genesis hash
    0x00, // CheckMetadataHash字段编码为Option::None。 / CheckMetadataHash Option::None
  ];
  return '0x${_toHex([..._hexToBytes(callDataHex), ...tail])}';
}

SignRequestEnvelope _buildTestRequest({
  required String requestId,
  required String signerPublicKey,
  required String payloadHex,
  required int action,
  int? expiresAt,
}) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return QrEnvelope<SignRequestBody>(
    kind: QrKind.signRequest,
    id: requestId,
    expiresAt: expiresAt ?? now + maxQrRequestLifetimeSeconds,
    body: SignRequestBody.fromHex(
      action: action,
      signerPublicKeyHex: signerPublicKey,
      payloadHex: payloadHex,
    ),
  );
}

List<int> _u64Le(int value) =>
    List<int>.generate(8, (index) => (value >> (index * 8)) & 0xff);

List<int> _u32Le(int value) =>
    List<int>.generate(4, (index) => (value >> (index * 8)) & 0xff);

List<int> _compactU32(int value) {
  if (value < 64) return <int>[value << 2];
  final encoded = (value << 2) | 1;
  return <int>[encoded & 0xff, (encoded >> 8) & 0xff];
}

List<int> _scaleString(String value) {
  final bytes = value.codeUnits;
  return <int>[..._compactU32(bytes.length), ...bytes];
}

List<int> _mlsDeviceBindPayload({
  required String cidNumber,
  required String accountId,
  required int expiresAtMillis,
}) =>
    [
      2,
      ..._scaleString(cidNumber),
      ..._scaleString('fixture-one'),
      ...List<int>.filled(32, 0x22),
      ..._scaleString(accountId),
      ..._scaleString('0x${'ab' * 32}'),
      ..._scaleString('https://registration.example.test'),
      ...List<int>.filled(32, 0x77),
      ..._u64Le(expiresAtMillis),
      0,
    ];

// 机构投票的岗位票据包含岗位码。 / A role ticket carries the voting office code.
String _institutionVote(int proposal) {
  final call = [20, 0, ..._u64Le(proposal), ..._u64Le(0), 1, ..._scaleString('LR'), 1];
  return signingPayloadHex('0x${_toHex(call)}');
}

List<int> _squareAccountActionPayload({
  required String accountId,
  required int expiresAt,
}) =>
    <int>[
      ..._scaleString('delete_account'),
      ..._scaleString(accountId),
      ..._scaleString('sqa_test'),
      ..._u64Le(expiresAt * 1000),
    ];

/// 中文注释：公民服务端独立动作在产物摘要后追加最终配置摘要； / Chinese annotation: CitizenServe independent action adds the final configuration summary after the artifacts summary;
/// 其它产品仍使用原 SCALE 发布布局和相同发布签名域。 / Other products still use the original SCALE release layout and the same release signature domain.
List<int> _publishAuthorizationPayload({
  required String product,
  required String platform,
  required int expiresAt,
}) =>
    <int>[
      ..._scaleString(product),
      ..._scaleString(platform),
      ..._scaleString('1.2.3'),
      ...List<int>.generate(20, (index) => index + 1),
      ...List<int>.generate(32, (index) => index + 21),
      if (product == 'citizenserve') ...List<int>.filled(32, 0x44),
      ..._scaleString('deployment-stable-1'),
      ..._u64Le(expiresAt),
      ...List<int>.filled(32, 0x66),
    ];

// 与共享协议及控制台使用同一公开样例；仅替换本轮期限，不要求Tag或源码提交。 / Use the same public sample as the shared protocol and console; only replace the period of this round, and no Tag or source code submission is required.
List<int> _nodeDeployPayload(int expiresAt) => <int>[
      2,
      ...'citizenchain'.codeUnits,
      1,
      7,
      ...'node-01'.codeUnits,
      10,
      ...'192.0.2.10'.codeUnits,
      5,
      ...'arm64'.codeUnits,
      5,
      ...'1.0.0'.codeUnits,
      ...List<int>.filled(32, 0x22),
      ...'123456789'.codeUnits,
      ..._u64Le(expiresAt),
      ...List<int>.filled(32, 0x33),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(
        {CitizenWalletApp.languageKey: 'zh'});
    await CitizenWalletApp.loadLanguage();
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ChainRegistry.load);
  TestWidgetsFlutterBinding.ensureInitialized();
  test('联系人整批删除完整审阅，签名字节与App一致', () {
    final account = '0x${'04' * 32}';
    final intent = <String, dynamic>{
      'scope': 'citizenapp.contacts.delete.v1',
      'cid_number': 'CN-owner',
      'account_id': account,
      'batch_id': 'aa' * 16,
      'contacts': [
        {'cid_number': 'CN-a', 'change_version': 1},
        {'cid_number': 'CN-b', 'change_version': 2}
      ]
    };
    final bytes = utf8.encode(jsonEncode(intent));
    final hex =
        '0x${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    final request = _buildTestRequest(
        requestId: QrSigner.generateRequestId(),
        signerPublicKey: account,
        payloadHex: hex,
        action: QrActions.contactsDelete);
    expect(OfflineSignService().verifyPayload(request).canSign, isTrue);
    expect(QrSigner.signingBytesFor(request.body), bytes);
    final wrong = _buildTestRequest(
        requestId: QrSigner.generateRequestId(),
        signerPublicKey: '0x${'05' * 32}',
        payloadHex: hex,
        action: QrActions.contactsDelete);
    expect(OfflineSignService().verifyPayload(wrong).canSign, isFalse);
  });

  test('充值签名指定账户须与原文目标相同，未知动作不能冒用', () {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final service = OfflineSignService();
    for (final account in ['0x${'04' * 32}', '0x${'05' * 32}']) {
      final body = SignRequestBody.fromHex(
        action: QrActions.topup,
        signerPublicKeyHex: account,
        payloadHex:
            '0x${utf8.encode(topupText()).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}',
      );
      final request = QrEnvelope<SignRequestBody>(
        kind: QrKind.signRequest,
        id: QrSigner.generateRequestId(),
        expiresAt: now + maxQrRequestLifetimeSeconds,
        body: body,
      );
      expect(
        service.verifyPayload(request).canSign,
        account == '0x${'04' * 32}',
      );
    }
  });

  // 闭环仅交换公开QR原文；没有显式现场时明确跳过。 / Exchange public QR text only; require an explicit isolated test session.
  test('隔离节点实际请求经原生二维码及钱包真实签名返回节点', () async {
    final directory =
        Directory(Platform.environment['CITIZENWALLET_COLD_TEST_DIR']!);
    await WalletIsar.instance.resetForTest();
    SharedPreferences.setMockInitialValues({});
    final managers = [_FakeWalletManager(), _FakeWalletManager(pq: true)];
    final accounts = [
      for (final manager in managers) await manager.ensureAccount()
    ];
    File('${directory.path}/accounts.json').writeAsStringSync(
        jsonEncode({'sr': accounts[0].accountId, 'pq': accounts[1].accountId}));
    final handled = <String>{};
    final actions = <String>{};
    final deadline = DateTime.now().add(const Duration(minutes: 12));
    while (!File('${directory.path}/done').existsSync() &&
        !File('${directory.path}/abort').existsSync()) {
      if (DateTime.now().isAfter(deadline)) fail('节点闭环未结束');
      for (final input in directory
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.request.json'))) {
        if (!handled.add(input.path)) continue;
        try {
          final qr = QrSigner();
          final request =
              qr.parseRequest(roundtripColdQr(input.readAsStringSync()));
          final index = accounts.indexWhere(
              (a) => a.accountId == request.body.signerPublicKeyHex);
          expect(index, greaterThanOrEqualTo(0));
          final service = OfflineSignService(walletManager: managers[index]);
          final result = service.verifyPayload(request,
              accountId: accounts[index].accountId);
          expect(result.canSign, isTrue, reason: result.rejectReason);
          final action = result.decoded!.action;
          actions.add('$index/$action');
          expect(
              action,
              isIn([
                'crosschain_send',
                'transfer_foreign',
                'swap_exact_in',
                'swap_exact_out'
              ]));
          expect(result.decoded!.reviewFields['offline_scope'],
              contains('不表示链上状态'));
          final response = await service.signParsedRequest(
              accountId: accounts[index].accountId, request: request);
          final encoded = roundtripColdQr(qr.encodeResponse(response));
          final body = (jsonDecode(encoded) as Map<String, dynamic>)['b']
              as Map<String, dynamic>;
          expect(body.keys.toSet(), index == 0 ? {'u', 's'} : {'u', 's', 'q'});
          await expectLater(
              service.signParsedRequest(
                  accountId: accounts[index].accountId, request: request),
              throwsA(isA<OfflineSignException>()));
          File(input.path.replaceFirst('.request.json', '.review.json'))
              .writeAsStringSync(jsonEncode(result.decoded!.reviewFields));
          final output =
              input.path.replaceFirst('.request.json', '.response.json');
          File('$output.partial').writeAsStringSync(encoded);
          File('$output.partial').renameSync(output);
        } catch (e) {
          File(input.path.replaceFirst('.request.json', '.error'))
              .writeAsStringSync('$e');
          rethrow;
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }
    if (File('${directory.path}/abort').existsSync()) fail('节点闭环失败，不能记为完整验收通过');
    for (final algorithm in [0, 1]) {
      for (final action in [
        'crosschain_send',
        'transfer_foreign',
        'swap_exact_in',
        'swap_exact_out'
      ]) {
        expect(actions, contains('$algorithm/$action'));
      }
    }
    await WalletIsar.instance.resetForTest();
  },
      skip: !Platform.environment.containsKey('CITIZENWALLET_COLD_TEST_DIR')
          ? '需显式提供隔离闭环现场'
          : false,
      timeout: const Timeout(Duration(minutes: 13)));

  group('OfflineSignService', () {
    late _FakeWalletManager walletManager;
    late OfflineSignService service;
    late Account signingAccount;

    setUp(() async {
      await WalletIsar.instance.resetForTest();
      walletManager = _FakeWalletManager();
      service = OfflineSignService(walletManager: walletManager);
      signingAccount = await walletManager.ensureAccount();
    });

    tearDown(() => WalletIsar.instance.resetForTest());

    for (final pq in [false,true]) {
      test('资金授权和普通付款审阅及回签防重 pq=$pq', () async {
        SharedPreferences.setMockInitialValues({});
        final input = jsonDecode(File('test/signing/domain.json').readAsStringSync()) as Map;
        final manager = _FakeWalletManager(pq: pq);
        final account = (await manager.ensureAccount()).accountId;
        final funding = OfflineSignService(walletManager: manager);
        var checked = 0;
        for (final row in [...input['vectors'], ...input['mandate_vectors'], ...input['payment_vectors']]) {
          final action = const {'0x27':33,'0x29':35}[row['op_tag']];
          if (action == null) continue;
          final bytes = Uint8List.fromList(_hexToBytes(row['scale_payload_hex']));
          final deadline = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 240;
          bytes.setRange(0,32,_hexToBytes(ChainRegistry.defaultNetwork.genesisHash!));
          // 仅替换公开样例中的付款账户、目标链和时间，保留银行与收款人。
          final offset = action == 33 ? 86 : 59;
          expect(bytes.sublist(offset,offset+32), List.filled(32,0xa1));
          bytes.setRange(offset,offset+32,_hexToBytes(account));
          final validityOffset = bytes.length - 8 - (action == 33 ? 57 : 40);
          final times = ByteData.sublistView(bytes);
          times.setUint64(validityOffset, deadline * 1000, Endian.little);
          times.setUint64(bytes.length - 8, (deadline + 86400) * 1000, Endian.little);
          SignRequestEnvelope make(int code, {List<int>? data, int? expires}) => _buildTestRequest(
              requestId: QrSigner.generateRequestId(), signerPublicKey: account,
              payloadHex: '0x${_toHex(data ?? bytes)}', action: code, expiresAt: expires ?? deadline);
          final request = make(action);
          final verification = funding.verifyPayload(request,accountId:account);
          expect(verification.canSign,isTrue,reason:verification.rejectReason);
          final fields = verification.decoded!.reviewFields;
          expect(verification.entries.map((e) => e.key), containsAll(fields.keys));
          expect(verification.entries.map((e) => e.key).toSet(), hasLength(verification.entries.length));
          expect(fields.containsKey('citizenpay_expected_signer'),isFalse);
          expect(fields.containsKey('request_id'),action==35);
          expect(fields.containsKey('authorization_id'),action!=35);
          if (action==35) {
            expect(fields['funding_scope'], contains('仅本次付款'));
            expect(fields['offbank_cid_number']!=fields['recipient_offbank_cid'],row['name']=='cross_offbank');
          } else if(action==33) {
            expect(fields['immediate'],row['name']=='personal_deferred'?'否':'是');
            expect(fields['funding_scope'],contains('可撤销'));
          }
          for(final bad in [
            for (final code in [33,34,35]) if (code!=action) make(code),
            make(action,expires:deadline+1),make(action,data:bytes.sublist(0,32)),
            make(action,data:[...bytes,0]),make(action,data:bytes.sublist(1)),
            make(action,data:Uint8List.fromList(bytes)..fillRange(0,32,0)),
            make(action,data:Uint8List.fromList(bytes)..[39]=0),
            make(action,data:Uint8List.fromList(bytes)..[offset]^=1),
            if (action==33) make(action,data:Uint8List.fromList(bytes)..[validityOffset-1]=2),
            // 授权号或请求号紧邻截止时间，授权另含一字节首笔标记。
            make(action, data: Uint8List.fromList(bytes)
              ..fillRange(validityOffset - (action == 33 ? 33 : 32),
                  validityOffset - (action == 33 ? 1 : 0), 0)),
            make(action, data: bytes.sublist(0, bytes.length - 1)),
            if (action == 35) make(action, data: Uint8List.fromList(bytes)..[offset + 33] = 0),
          ]) {
            expect(funding.verifyPayload(bad).canSign,isFalse);
          }
          final start = validityOffset - (action == 33 ? 65 : 64);
          expect(funding.verifyPayload(make(action,data:Uint8List.fromList(bytes)
              ..fillRange(start,start+16,0))).canSign,isFalse);
          expect(funding.verifyPayload(make(action,data:Uint8List.fromList(bytes)
              ..fillRange(start,start+32,255))).canSign,isFalse);
          expect(manager.signCallCount, checked);
          final response=await funding.signParsedRequest(accountId:account,request:request);
          expect(response.id,request.id);
          expect(response.expiresAt,deadline);
          final message=QrSigner.signingBytesFor(request.body,expiresAt:deadline);
          final altered=Uint8List.fromList(message)..[0]^=1;
          if(pq) {
            final public=base64Url.decode(base64Url.normalize(response.body.pqPublicKey!));
            expect(NativeMldsa.verify(public,response.body.signatureBytes,message),isTrue);
            expect(NativeMldsa.verify(public,response.body.signatureBytes,altered),isFalse);
          } else {
            expect(_verifySr25519(signerPublicKeyHex:account,message:message,signatureHex:response.body.signatureHex),isTrue);
            expect(_verifySr25519(signerPublicKeyHex:account,message:altered,signatureHex:response.body.signatureHex),isFalse);
          }
          await expectLater(funding.signParsedRequest(accountId:account,request:request),
              throwsA(isA<OfflineSignException>()));
          checked++;
        }
        expect(checked,5);
        expect(manager.signCallCount, checked);
      });
    }

    test('公民付单笔付款绑定付款账户与收款主体', () async {
      SharedPreferences.setMockInitialValues({});
      final root = jsonDecode(File('test/signing/call.json').readAsStringSync())
          as Map<String, dynamic>;
      final rows = (root['citizenpay'] as List).cast<Map<String, dynamic>>();
      for (final row in rows) {
        final action = row['action'] as String;
        final call = _hexToBytes(row['expected_call_data_hex'] as String);
        expect(action, 'citizenpay_once');
        call.setRange(2, 34, _hexToBytes(signingAccount.accountId));
        final request = _buildTestRequest(
          requestId: QrSigner.generateRequestId(),
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex('0x${_toHex(call)}',
              specVersion: 13, transactionVersion: 12),
          action: QrActions.fromDecodedAction(action),
        );
        final verification = service.verifyPayload(request, accountId: signingAccount.accountId);
        expect(verification.status, SignDecisionStatus.normal,
            reason: verification.rejectReason);
        expect(verification.decoded!.reviewFields['recipient_account_id'],
            row['recipient_account_id']);
        expect(verification.decoded!.reviewFields['recipient_cid_number'],
            row['recipient_cid']);
        final response = await service.signParsedRequest(
            accountId: signingAccount.accountId, request: request);
        expect(_verifySr25519(
            signerPublicKeyHex: signingAccount.accountId,
            message: _messageForRequest(request),
            signatureHex: response.body.signatureHex), isTrue);
      }

      final call = _hexToBytes(rows.first['expected_call_data_hex'] as String);
      final wrongPayer = _buildTestRequest(
        requestId: QrSigner.generateRequestId(),
        signerPublicKey: signingAccount.accountId,
        payloadHex: signingPayloadHex('0x${_toHex(call)}'),
        action: 0x1700,
      );
      expect(service.verifyPayload(wrongPayer).status, SignDecisionStatus.reject);
    });

    test('按链端公民付金标核验两种签名及载荷防篡改', () async {
      SharedPreferences.setMockInitialValues({});
      final fixture = jsonDecode(File('test/signing/call.json').readAsStringSync()) as Map;
      final rows = (fixture['citizenpay'] as List).cast<Map<String, dynamic>>().where((row) => row['action'] == 'citizenpay_once');
      expect(rows, isNotEmpty);
      for (final pq in [false, true]) {
        final manager = pq ? _FakeWalletManager(pq: true) : walletManager;
        final account = await manager.ensureAccount();
        final paymentService = OfflineSignService(walletManager: manager);
        for (final row in rows) {
          final action = row['action'] as String;
          final call = _hexToBytes(row['expected_call_data_hex'] as String);
          call.setRange(2, 34, _hexToBytes(account.accountId));
          final request = _buildTestRequest(
            requestId: QrSigner.generateRequestId(),
            signerPublicKey: account.accountId,
            payloadHex: signingPayloadHex('0x${_toHex(call)}'),
            action: QrActions.fromDecodedAction(action),
          );
          final decoded = paymentService.verifyPayload(request, accountId: account.accountId);
          expect(decoded.canSign, isTrue, reason: decoded.rejectReason);
          expect(decoded.decoded!.reviewFields['recipient_cid_number'], row['recipient_cid']);
          final response = await paymentService.signParsedRequest(accountId: account.accountId, request: request);
          final original = _messageForRequest(request);
          call[call.length - 1] ^= 1;
          final changed = NativeMldsa.reviewMessage(
            _hexToBytes(account.accountId), _hexToBytes(signingPayloadHex('0x${_toHex(call)}')),
          );
          if (pq) {
            final public = base64Url.decode(base64Url.normalize(response.body.pqPublicKey!));
            expect(NativeMldsa.verify(public, response.body.signatureBytes, original), isTrue);
            expect(NativeMldsa.verify(public, response.body.signatureBytes, changed), isFalse);
          } else {
            expect(_verifySr25519(signerPublicKeyHex: account.accountId, message: original,
                signatureHex: response.body.signatureHex), isTrue);
            expect(_verifySr25519(signerPublicKeyHex: account.accountId, message: changed,
                signatureHex: response.body.signatureHex), isFalse);
          }
        }
      }
    });

    test('普通钱包不能直接签署 Root 费率上限', () {
      final request = _buildTestRequest(
        requestId: QrSigner.generateRequestId(),
        signerPublicKey: signingAccount.accountId,
        payloadHex: signingPayloadHex('0x130623000000'),
        action: 0x1306,
      );
      expect(service.verifyPayload(request).status, SignDecisionStatus.reject);
    });

    test('旧清算动作全部拒签', () {
      for (final index in [30, 31, 32, 33, 34, 40, 41, 50, 51, 52]) {
        final request = _buildTestRequest(
          requestId: QrSigner.generateRequestId(),
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex('0x${_toHex([19, index, 4])}'),
          action: 0x1300 + index,
        );
        expect(service.verifyPayload(request).status, SignDecisionStatus.reject);
      }
    });

    test('拒绝冒用公民付出款编号及未登记编号的错误载荷', () {
      for (final index in [1, 2, 3, 4, 5]) {
        final request = _buildTestRequest(
          requestId: QrSigner.generateRequestId(),
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex('0x${_toHex([23, index, 0xff])}'),
          action: 0x1700 + index,
        );
        expect(service.verifyPayload(request).status, SignDecisionStatus.reject);
      }
    });

    test('28／29已登记完整动作绿色，真实签名绑定原载荷而不添加协议字段', () async {
      SharedPreferences.setMockInitialValues({});
      for (final action in [
        'crosschain_send',
        'transfer_foreign',
        'swap_exact_in',
        'swap_exact_out'
      ]) {
        final call = exchangeCallBytes(action);
        final offset = action == 'crosschain_send'
            ? 66
            : action == 'transfer_foreign'
                ? 34
                : 41;
        final receiver = _hexToBytes(signingAccount.accountId);
        for (var i = 0; i < 32; i++) {
          call[offset + i] = receiver[i];
        }
        final request = _buildTestRequest(
            requestId: QrSigner.generateRequestId(),
            signerPublicKey: signingAccount.accountId,
            payloadHex: exchangePayload(call),
            action: QrActions.fromDecodedAction(action));
        final parsed = service
            .parseRequest(roundtripColdQr(QrSigner().encodeRequest(request)));
        final verification =
            service.verifyPayload(parsed, accountId: signingAccount.accountId);
        expect(verification.status, SignDecisionStatus.normal,
            reason: verification.rejectReason);
        expect(verification.decoded!.reviewFields['offline_scope'],
            contains('不表示链上状态'));
        final response = await service.signParsedRequest(
            accountId: signingAccount.accountId, request: parsed);
        final returned = SignResponseBody.fromJson(
            (jsonDecode(roundtripColdQr(QrSigner().encodeResponse(response)))
                as Map<String, dynamic>)['b'] as Map<String, dynamic>);
        expect(returned.signerPublicKeyHex, signingAccount.accountId);
        expect(returned.pqPublicKey, isNull);
        expect(
            _verifySr25519(
                signerPublicKeyHex: signingAccount.accountId,
                message: _messageForRequest(request),
                signatureHex: returned.signatureHex),
            isTrue);
        expect(response.body.signerPublicKeyHex, signingAccount.accountId);
        await expectLater(
            service.signParsedRequest(
                accountId: signingAccount.accountId, request: request),
            throwsA(isA<OfflineSignException>()));
      }
    });
    test('四个登记动作复用真实ML-DSA签名响应，篡改载荷不能通过验签', () async {
      final manager = _FakeWalletManager(pq: true);
      final account = await manager.ensureAccount();
      final pqService = OfflineSignService(walletManager: manager);
      for (final action in [
        'crosschain_send',
        'transfer_foreign',
        'swap_exact_in',
        'swap_exact_out'
      ]) {
        final call = exchangeCallBytes(action);
        final offset = action == 'crosschain_send'
            ? 66
            : action == 'transfer_foreign'
                ? 34
                : 41;
        call.setRange(offset, offset + 32, _hexToBytes(account.accountId));
        final request = _buildTestRequest(
            requestId: QrSigner.generateRequestId(),
            signerPublicKey: account.accountId,
            payloadHex: exchangePayload(call),
            action: QrActions.fromDecodedAction(action));
        final parsed = pqService
            .parseRequest(roundtripColdQr(QrSigner().encodeRequest(request)));
        expect(
            pqService
                .verifyPayload(parsed, accountId: account.accountId)
                .canSign,
            isTrue);
        final response = await pqService.signParsedRequest(
            accountId: account.accountId, request: parsed);
        final returned = SignResponseBody.fromJson(
            (jsonDecode(roundtripColdQr(QrSigner().encodeResponse(response)))
                as Map<String, dynamic>)['b'] as Map<String, dynamic>);
        expect(returned.signerPublicKeyHex, account.accountId);
        expect(returned.pqPublicKey, isNotNull);
        final public =
            base64Url.decode(base64Url.normalize(returned.pqPublicKey!));
        final signature = returned.signatureBytes;
        expect(signature, hasLength(NativeMldsa.signatureBytes));
        expect('0x${_toHex(NativeMldsa.accountId(public))}', account.accountId);
        expect(
            NativeMldsa.verify(public, signature, _messageForRequest(request)),
            isTrue);
        call[offset - 1] ^= 1;
        final changed = NativeMldsa.reviewMessage(
            _hexToBytes(account.accountId), _hexToBytes(exchangePayload(call)));
        expect(NativeMldsa.verify(public, signature, changed), isFalse);
      }
    });

    test('兑换不能把免费入口收款改给别人，动作错配、异常和裸调用红拒签', () {
      final call = exchangeCallBytes('swap_exact_in');
      SignRequestEnvelope request(List<int> bytes, int action) =>
          _buildTestRequest(
              requestId: QrSigner.generateRequestId(),
              signerPublicKey: signingAccount.accountId,
              payloadHex: exchangePayload(bytes),
              action: action);
      expect(
          service
              .verifyPayload(
                  request(call, QrActions.fromDecodedAction('swap_exact_in')))
              .status,
          SignDecisionStatus.reject);
      final own = _hexToBytes(signingAccount.accountId);
      for (var i = 0; i < 32; i++) {
        call[41 + i] = own[i];
      }
      expect(
          service
              .verifyPayload(
                  request(call, QrActions.fromDecodedAction('swap_exact_in')))
              .status,
          SignDecisionStatus.normal);
      expect(
          service
              .verifyPayload(
                  request(call, QrActions.fromDecodedAction('swap_exact_out')))
              .status,
          SignDecisionStatus.reject);
      expect(
          service
              .verifyPayload(request(
                  [...call, 0], QrActions.fromDecodedAction('swap_exact_in')))
              .status,
          SignDecisionStatus.reject);
      expect(service.verifyPayload(request(call, 0x1d00)).status,
          SignDecisionStatus.reject);
    });
    test('跨链未知目标显示原始账户hex，不能套用发送链地址前缀', () {
      final call = exchangeCallBytes('crosschain_send');
      final request = _buildTestRequest(
          requestId: QrSigner.generateRequestId(),
          signerPublicKey: signingAccount.accountId,
          payloadHex: exchangePayload(call),
          action: QrActions.fromDecodedAction('crosschain_send'));
      final result = service.verifyPayload(request);
      expect(result.status, SignDecisionStatus.normal);
      expect(result.network, ChainRegistry.defaultNetwork);
      expect(result.recipientNetwork, isNull);
      final receiver = result.decoded!.fields['recipient_account_id']!;
      expect(
          result.entries.singleWhere((e) => e.key == 'recipient_account_id').value,
          receiver);
    });

    test('地址显示网络不会限制其他链的真实签名，空登记参数不套中国默认值', () async {
      await ChainRegistry.load();

      SharedPreferences.setMockInitialValues({});
      final unitedStates = ChainRegistry.byId('citizenchain-us')!;
      final originalId = signingAccount.accountId;
      const callData =
          '0x0400aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa0100000000000000000000000000000000';
      for (final display in [ChainRegistry.defaultNetwork, unitedStates]) {
        await AddressDisplayNetwork.select(display);
        expect(signingAccount.accountId, originalId);
        for (final genesis in [ChainConstants.genesisHash, '0x${'99' * 32}']) {
          final request = _buildTestRequest(
              requestId: QrSigner.generateRequestId(),
              signerPublicKey: originalId,
              payloadHex: signingPayloadHex(callData,
                  genesisHash: genesis, transactionVersion: 19),
              action: QrActions.transferWithRemark);
          final verification = service.verifyPayload(request);
          expect(verification.canSign, isTrue);
          expect(verification.decoded!.fields['genesis_hash'], genesis);
          if (genesis != ChainConstants.genesisHash) {
            expect(verification.network, isNull);
            expect(verification.decoded!.summary, contains('最小单位'));
            expect(verification.decoded!.summary, isNot(contains('元')));
          }
          final response = await service.signParsedRequest(
              accountId: originalId, request: request);
          expect(
              _verifySr25519(
                  signerPublicKeyHex: originalId,
                  message: _messageForRequest(request),
                  signatureHex: response.body.signatureHex),
              isTrue);
        }
      }
      AddressDisplayNetwork.selected.value = ChainRegistry.defaultNetwork;
    });

    test('官方Utility27完整审阅与真实签名绑定全部子项，模式篡改拒签', () async {
      final fixture =
          jsonDecode(File('test/signing/call.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final name in ['batch', 'batch_all', 'force_batch']) {
        final entry = (fixture['cases'] as List)
            .singleWhere((v) => v['name'] == name) as Map<String, dynamic>;
        final payload = signingPayloadHex(
            entry['expected_call_data_hex'] as String,
            specVersion: 9);
        final request = _buildTestRequest(
            requestId: 'utility-$name',
            signerPublicKey: signingAccount.accountId,
            payloadHex: payload,
            action: QrActions.fromDecodedAction(name));
        final verification = service.verifyPayload(request);
        expect(verification.status, SignDecisionStatus.normal);
        expect(verification.decoded!.reviewFields['account_id'],
            signingAccount.accountId);
        expect(
            verification.decoded!.reviewFields['transfers'], contains('第8笔'));
        final response = await service.signParsedRequest(
            accountId: signingAccount.accountId, request: request);
        expect(
            _verifySr25519(
                signerPublicKeyHex: signingAccount.accountId,
                message: _messageForRequest(request),
                signatureHex: response.body.signatureHex),
            isTrue);
        final wrong = _buildTestRequest(
            requestId: 'wrong-$name',
            signerPublicKey: signingAccount.accountId,
            payloadHex: payload,
            action: QrActions.fromDecodedAction(
                name == 'batch_all' ? 'force_batch' : 'batch_all'));
        expect(service.verifyPayload(wrong).status, SignDecisionStatus.reject);
        final bare = _buildTestRequest(
            requestId: 'bare-$name',
            signerPublicKey: signingAccount.accountId,
            payloadHex: entry['expected_call_data_hex'] as String,
            action: QrActions.fromDecodedAction(name));
        expect(service.verifyPayload(bare).status, SignDecisionStatus.reject);
      }
      expect(walletManager.signCallCount, 3);
    });

    test('两阶段冷签完整审阅并真实验签，旧动作/错账户/过期/尾随与重放均拒绝', () async {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final targetSeed = Uint8List.fromList(List.filled(32, 3));
      final targetId = '0x${_toHex(NativeSr25519.publicKeyOf(targetSeed))}';
      final authorization = cidRebindPayload(
          currentAccountId: signingAccount.accountId, newAccountId: targetId);
      SignRequestEnvelope request(List<int> bytes,
              {int? action, String? signer, int? end}) =>
          _buildTestRequest(
            requestId: QrSigner.generateRequestId(),
            signerPublicKey: signer ?? signingAccount.accountId,
            payloadHex: '0x${_toHex(bytes)}',
            action: action ?? QrActions.cidRebind,
            expiresAt: end ?? now + maxQrRequestLifetimeSeconds,
          );
      final first = request(authorization);
      expect(service.verifyPayload(first).canSign, true);
      final originalDigest = QrSigner.signingBytesFor(first.body);
      for (final bad in [
        request(List.filled(32, 0xab), action: 17),
        request(originalDigest),
        request([...authorization, 0]),
        request(authorization, signer: targetId),
        request(authorization, end: now - 1),
        request([...authorization, ..._u64Le(now - 1)]),
        request(cidRebindPayload(
            currentAccountId: signingAccount.accountId,
            newAccountId: signingAccount.accountId)),
        request(cidRebindPayload(
            genesisHash: '0x${'00' * 32}',
            currentAccountId: signingAccount.accountId,
            newAccountId: targetId)),
      ]) {
        expect(service.verifyPayload(bad).canSign, false);
        await expectLater(
            service.signParsedRequest(
                accountId: signingAccount.accountId, request: bad),
            throwsA(isA<OfflineSignException>()));
      }
      expect(walletManager.signCallCount, 0);
      final firstResponse = await service.signParsedRequest(
          accountId: signingAccount.accountId, request: first);
      expect(
          _verifySr25519(
              signerPublicKeyHex: signingAccount.accountId,
              message: originalDigest,
              signatureHex: firstResponse.body.signatureHex),
          true);
      expect(first.body.payloadBytes, authorization);
      await expectLater(
          service.signParsedRequest(
              accountId: signingAccount.accountId, request: first),
          throwsA(isA<OfflineSignException>()));
      expect(walletManager.signCallCount, 1);

      final targetManager = _FakeWalletManager();
      targetManager._miniSecretHex = _toHex(targetSeed);
      targetManager._account = Account(
          masterId: targetId,
          accountIndex: 0,
          accountId: targetId,
          accountName: '目标账户');
      final secondService = OfflineSignService(walletManager: targetManager);
      final call = selfRebindCall(
          signature: _hexToBytes(firstResponse.body.signatureHex));
      final second = request(
          _hexToBytes(signingPayloadHex('0x${_toHex(call)}')),
          action: QrActions.selfRebindCidAccountId,
          signer: targetId);
      final decision = secondService.verifyPayload(second);
      expect(decision.canSign, true);
      expect(decision.decoded!.reviewFields['new_account_id'], targetId);
      expect(decision.decoded!.reviewFields['cid_number'],
          'CN951-CTZN1-539598435-2026');
      await expectLater(
          secondService.signParsedRequest(
              accountId: signingAccount.accountId, request: second),
          throwsA(isA<OfflineSignException>()));
      expect(targetManager.signCallCount, 0);
      final secondResponse = await secondService.signParsedRequest(
          accountId: targetId, request: second);
      expect(
          _verifySr25519(
              signerPublicKeyHex: targetId,
              message: _messageForRequest(second),
              signatureHex: secondResponse.body.signatureHex),
          true);
      expect(targetManager.signCallCount, 1);
      for (final bad in [
        request(call,
            action: QrActions.selfRebindCidAccountId, signer: targetId),
        request([...second.body.payloadBytes, 0],
            action: QrActions.selfRebindCidAccountId, signer: targetId)
      ]) {
        expect(secondService.verifyPayload(bad).canSign, false);
        await expectLater(
            secondService.signParsedRequest(accountId: targetId, request: bad),
            throwsA(isA<OfflineSignException>()));
      }
      expect(targetManager.signCallCount, 1);
    });

    test('充值冷签真实签完整13行原文，并拒绝重复签同一请求', () async {
      final text = topupText().replaceFirst(
        'account_id=0x${'04' * 32}',
        'account_id=${signingAccount.accountId}',
      );
      final raw = Uint8List.fromList(utf8.encode(text));
      final request = _buildTestRequest(
        requestId: QrSigner.generateRequestId(),
        signerPublicKey: signingAccount.accountId,
        payloadHex: '0x${_toHex(raw)}',
        action: QrActions.topup,
        expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + maxQrRequestLifetimeSeconds,
      );
      expect(service.verifyPayload(request).canSign, true);
      final response = await service.signParsedRequest(
        accountId: signingAccount.accountId,
        request: request,
      );
      expect(walletManager.signCallCount, 1);
      expect(
        _verifySr25519(
          signerPublicKeyHex: response.body.signerPublicKeyHex,
          message: raw,
          signatureHex: response.body.signatureHex,
        ),
        true,
      );
      await expectLater(
        service.signParsedRequest(
          accountId: signingAccount.accountId,
          request: request,
        ),
        throwsA(isA<OfflineSignException>()),
      );
      expect(walletManager.signCallCount, 1);
    });
    test('首次绑定和注册局换绑审阅明确账户、槽位和防重放字段', () {
      final expiresAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 + maxQrRequestLifetimeSeconds;
      const cid = 'CN220-CTZN2-198805200-2026';
      final signer = signingAccount.accountId;
      final occupyRequest = _buildTestRequest(
        requestId: 'offline-cid-occupy-template',
        signerPublicKey: signer,
        payloadHex: '0x${_toHex(cidBindingPayload(cid, expiresAt, signer: signer))}',
        action: QrActions.citizenOccupy,
        expiresAt: expiresAt,
      );
      final occupy = service.verifyPayload(occupyRequest);
      expect(occupy.status, SignDecisionStatus.normal);
      expect(
        occupy.decoded?.fields['genesis_hash'],
        ChainConstants.genesisHash,
      );
      expect(occupy.decoded?.fields['mode'], 'occupy');
      expect(occupy.decoded?.fields['expires_at'], expiresAt.toString());
      expect(occupy.decoded?.fields['backup_accounts'], '$signer / 0x${'55' * 32}');

      final rebindRequest = _buildTestRequest(
        requestId: 'offline-cid-rebind-template',
        signerPublicKey: signer,
        payloadHex: '0x${_toHex(cidRegistrarRebindPayload(cid, expiresAt, signer: signer, slot: 2))}',
        action: QrActions.citizenRebind,
        expiresAt: expiresAt,
      );
      final rebind = service.verifyPayload(rebindRequest);
      expect(rebind.status, SignDecisionStatus.normal);
      expect(rebind.decoded?.fields['current_account_id'], '0x${'55' * 32}');
      expect(rebind.decoded?.fields['expires_at'], expiresAt.toString());
      expect(rebind.decoded?.fields['new_account_id'], signer);
      expect(rebind.decoded?.fields['slot'], '3');
    });

    test('域签名拒绝已过期的链上授权和已废弃的 CID-only 载荷', () {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final signer = signingAccount.accountId;
      const cid = 'CN220-CTZN2-198805200-2026';
      final mismatch = _buildTestRequest(
        requestId: 'offline-cid-expiry-mismatch',
        signerPublicKey: signer,
        payloadHex: '0x${_toHex(cidBindingPayload(cid, now - 1, signer: signer))}',
        action: QrActions.citizenOccupy,
        expiresAt: now + maxQrRequestLifetimeSeconds,
      );
      expect(service.verifyPayload(mismatch).status, SignDecisionStatus.reject);
      expect(service.verifyPayload(mismatch).rejectReason, contains('有效期'));

      final legacy = _buildTestRequest(
        requestId: 'offline-cid-legacy-payload',
        signerPublicKey: signer,
        payloadHex: '0x${_toHex([cid.length << 2, ...cid.codeUnits])}',
        action: QrActions.citizenOccupy,
        expiresAt: now + maxQrRequestLifetimeSeconds,
      );
      expect(service.verifyPayload(legacy).status, SignDecisionStatus.reject);
    });

    test('发布授权严格绑定外层期限、使用 0x24 域且同一请求只能签一次', () async {
      final expiresAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 + maxQrRequestLifetimeSeconds;
      final payload = _publishAuthorizationPayload(
        product: 'citizenserve',
        platform: 'cloudflare',
        expiresAt: expiresAt,
      );
      final request = _buildTestRequest(
        requestId: 'offline-publish-authorization',
        signerPublicKey: signingAccount.accountId,
        payloadHex: '0x${_toHex(payload)}',
        action: QrActions.citizenserveCloudflarePublish,
        expiresAt: expiresAt,
      );

      final verification = service.verifyPayload(request);
      expect(verification.status, SignDecisionStatus.normal);
      expect(verification.actionLabel, '公民服务端 Cloudflare 发布授权');
      expect(verification.decoded?.fields['config_sha256'], '0x${'44' * 32}');
      expect(verification.decoded?.fields['product_id'], 'citizenserve');
      expect(verification.decoded?.fields['platform'], 'cloudflare');
      expect(
        verification.decoded?.fields['previous_deployment_id'],
        'deployment-stable-1',
      );
      expect(verification.decoded?.summary, '授权发布 公民服务端 1.2.3 到 Cloudflare');

      final response = await service.signParsedRequest(
        accountId: signingAccount.accountId,
        request: request,
      );
      expect(
        _verifySr25519(
          signerPublicKeyHex: response.body.signerPublicKeyHex,
          message: _messageForRequest(request),
          signatureHex: response.body.signatureHex,
        ),
        isTrue,
      );
      await expectLater(
        service.signParsedRequest(
          accountId: signingAccount.accountId,
          request: request,
        ),
        throwsA(
          isA<OfflineSignException>().having(
            (error) => error.code,
            'code',
            OfflineSignErrorCode.replayed,
          ),
        ),
      );

      final mismatch = _buildTestRequest(
        requestId: 'offline-publish-expiry-mismatch',
        signerPublicKey: signingAccount.accountId,
        payloadHex: '0x${_toHex(payload)}',
        action: QrActions.citizenserveCloudflarePublish,
        expiresAt: expiresAt - 1,
      );
      expect(service.verifyPayload(mismatch).status, SignDecisionStatus.reject);
      expect(service.verifyPayload(mismatch).rejectReason, contains('过期时间'));
    });

    test('退役的节点部署请求码 16 无法签名', () async {
      final expiresAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 + maxQrRequestLifetimeSeconds;
      final payload = _nodeDeployPayload(expiresAt);
      final request = _buildTestRequest(
        requestId: 'offline-node-deploy-authorization',
        signerPublicKey: signingAccount.accountId,
        payloadHex: '0x${_toHex(payload)}',
        action: 16,
        expiresAt: expiresAt,
      );
      expect(service.verifyPayload(request).status, SignDecisionStatus.reject);
      await expectLater(
        service.signParsedRequest(accountId: signingAccount.accountId, request: request),
        throwsA(isA<OfflineSignException>()),
      );
    });

    test('MLS设备登记检查账户及签名封套不得延长授权', () async {
      const cid = 'CN220-CTZN2-198805200-2026';
      final issuedAtMillis = DateTime.now().millisecondsSinceEpoch;
      final expiresAtMillis = issuedAtMillis +
          maxQrRequestLifetimeSeconds * 1000;
      final payload = _mlsDeviceBindPayload(
        cidNumber: cid,
        accountId: signingAccount.accountId,
        expiresAtMillis: expiresAtMillis,
      );
      final request = _buildTestRequest(
        requestId: 'offline-mls-device-bind',
        signerPublicKey: signingAccount.accountId,
        payloadHex: '0x${_toHex(payload)}',
        action: QrActions.mlsDeviceBind,
        expiresAt: expiresAtMillis ~/ 1000,
      );

      final verification = service.verifyPayload(request);
      expect(verification.status, SignDecisionStatus.normal, reason: verification.rejectReason);
      expect(verification.actionLabel, 'MLS设备登记');
      expect(verification.decoded?.fields['cid_number'], cid);
      final response = await service.signParsedRequest(
        accountId: signingAccount.accountId,
        request: request,
      );
      expect(
        _verifySr25519(
          signerPublicKeyHex: response.body.signerPublicKeyHex,
          message: _messageForRequest(request),
          signatureHex: response.body.signatureHex,
        ),
        isTrue,
      );

      // 短授权仅供反例，外层即使在二维码协议窗口内也不能延长内层授权。
      final shortAuthorization = _mlsDeviceBindPayload(
        cidNumber: cid,
        accountId: signingAccount.accountId,
        expiresAtMillis: issuedAtMillis + 60 * 1000,
      );
      for (final seconds in [61, 120, 299]) {
        final mismatchedExpiry = _buildTestRequest(
          requestId: 'offline-mls-device-bind-expiry-$seconds',
          signerPublicKey: signingAccount.accountId,
          payloadHex: '0x${_toHex(shortAuthorization)}',
          action: QrActions.mlsDeviceBind,
          expiresAt: issuedAtMillis ~/ 1000 + seconds,
        );
        expect(
          service.verifyPayload(mismatchedExpiry).status,
          SignDecisionStatus.reject,
          reason: '钱包授权有效60秒，拒绝$seconds秒',
        );
      }
      final wrongAccount = _buildTestRequest(
        requestId: 'offline-mls-device-bind-account',
        signerPublicKey: signingAccount.accountId,
        payloadHex: '0x${_toHex(_mlsDeviceBindPayload(
          cidNumber: cid,
          accountId: '0x${'11' * 32}',
          expiresAtMillis: expiresAtMillis,
        ))}',
        action: QrActions.mlsDeviceBind,
        expiresAt: expiresAtMillis ~/ 1000,
      );
      expect(service.verifyPayload(wrongAccount).status,
          SignDecisionStatus.reject);
    });

    test('副账户按指定账户签署补绑授权，主账户不能替副账户授权', () async {
      final expiresAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 + maxQrRequestLifetimeSeconds;
      const cid = 'CN220-CTZN2-198805200-2026';
      final signer = signingAccount.accountId;
      final payload = cidBindingPayload(cid, expiresAt, signer: signer, addBackups: true);
      final request = _buildTestRequest(
        requestId: 'offline-cid-occupy-sign',
        signerPublicKey: signer,
        payloadHex: '0x${_toHex(payload)}',
        action: QrActions.citizenOccupy,
        expiresAt: expiresAt,
      );
      final main = _buildTestRequest(
        requestId: 'offline-cid-owner-cannot-consent',
        signerPublicKey: '0x${'44' * 32}',
        payloadHex: request.body.payloadHex,
        action: QrActions.citizenOccupy,
        expiresAt: expiresAt,
      );
      expect(service.verifyPayload(main).canSign, isFalse);
      final response = await service.signParsedRequest(
        accountId: signingAccount.accountId,
        request: request,
      );
      expect(response.body.signerPublicKeyHex, signingAccount.accountId);
      expect(request.body.payloadBytes, payload);
      final signingBytes = QrSigner.signingBytesFor(request.body);
      expect(
        _verifySr25519(
          signerPublicKeyHex: response.body.signerPublicKeyHex,
          message: signingBytes,
          signatureHex: response.body.signatureHex,
        ),
        isTrue,
      );
    });

    test('signParsedRequest should sign normal internal_vote (统一入口)', () async {
      final payloadHex = _institutionVote(1);
      final request = _buildTestRequest(
        requestId: 'offline-req-test-0001',
        signerPublicKey: signingAccount.accountId,
        payloadHex: payloadHex,
        action: QrActions.internalVote,
      );

      final response = await service.signParsedRequest(
        accountId: signingAccount.accountId,
        request: request,
      );

      expect(walletManager.signCallCount, 1);
      expect(response.id, request.id);
      expect(response.body.signerPublicKeyHex, signingAccount.accountId);
      expect(
        _verifySr25519(
          signerPublicKeyHex: response.body.signerPublicKeyHex,
          message: _messageForRequest(request),
          signatureHex: response.body.signatureHex,
        ),
        isTrue,
      );
    });

    test('非法表决bool即使携带合法签名尾也拒签且不调用签名器', () async {
      final id = List<int>.filled(16, 0)..[0] = 1;
      final cases = <(int, List<int>)>[
        (QrActions.internalVote, [20, 0, ...id, 1, ..._scaleString('LR')]),
        (
          QrActions.jointVote,
          [
            21,
            0,
            ...id,
            ..._scaleString('LN001-NRC0G-944805165-2026'),
            ..._scaleString('COMMITTEE_MEMBER')
          ]
        ),
        (QrActions.castReferendum, [22, 4, ...id]),
        (
          QrActions.castRepresentativeVote,
          [26, 1, ...id, ..._scaleString('HOUSE_MEMBER')]
        ),
        (QrActions.castLegislationReferendum, [26, 2, ...id]),
        (QrActions.executiveSign, [26, 3, ...id]),
        (QrActions.overrideSign, [26, 4, ...id]),
        (QrActions.guardVote, [26, 5, ...id]),
      ];
      for (var index = 0; index < cases.length; index++) {
        final (action, prefix) = cases[index];
        for (final value in [2, 255]) {
          final request = _buildTestRequest(
            requestId: 'invalid-vote-bool-$index-$value',
            signerPublicKey: signingAccount.accountId,
            payloadHex: signingPayloadHex('0x${_toHex([...prefix, value])}'),
            action: action,
          );
          expect(
              service.verifyPayload(request).status, SignDecisionStatus.reject);
          await expectLater(
            service.signParsedRequest(
                accountId: signingAccount.accountId, request: request),
            throwsA(isA<OfflineSignException>()),
          );
        }
      }
      expect(walletManager.signCallCount, 0);
    });

    test('同一请求 id 到期前只能签名一次', () async {
      final payloadHex = _institutionVote(1);
      final request = _buildTestRequest(
        requestId: 'offline-replay-test-0001',
        signerPublicKey: signingAccount.accountId,
        payloadHex: payloadHex,
        action: QrActions.internalVote,
      );

      await service.signParsedRequest(
        accountId: signingAccount.accountId,
        request: request,
      );

      expect(
        () => service.signParsedRequest(
          accountId: signingAccount.accountId,
          request: request,
        ),
        throwsA(
          isA<OfflineSignException>().having(
            (e) => e.code,
            'code',
            OfflineSignErrorCode.replayed,
          ),
        ),
      );
      expect(walletManager.signCallCount, 1);
    });

    test('signParsedRequest 拒绝 action 与 payload 不一致', () async {
      // decode 成功但 QR action 和 decoded.action 不一致 → 红色拒签。 / Decode is successful, but QR action and decoded.action are inconsistent → red visa refusal.
      final payloadHex = _institutionVote(7);
      expect(PayloadDecoder.decode(payloadHex)?.action, 'internal_vote');
      final request = _buildTestRequest(
        requestId: 'offline-req-test-action-mismatch',
        signerPublicKey: signingAccount.accountId,
        payloadHex: payloadHex,
        action: QrActions.jointVote,
      );

      expect(
        () => service.signParsedRequest(
          accountId: signingAccount.accountId,
          request: request,
        ),
        throwsA(
          isA<OfflineSignException>().having(
            (e) => e.code,
            'code',
            OfflineSignErrorCode.contentMismatch,
          ),
        ),
      );
      expect(walletManager.signCallCount, 0);
    });

    test('verifyPayload decodes transfer payload', () {
      // 链上带备注转账调用：模块索引为4，调用索引为0。 / Onchain::transfer_with_remark: pallet=4, call=0。
      // beneficiary 32B, amount u128_le, remark 空 Vec。 / Beneficiary 32B, amount u128_le, remark empty Vec.
      final request = _buildTestRequest(
        requestId: 'offline-req-test-known',
        signerPublicKey: signingAccount.accountId,
        // 调用数据依次为模块04、调用00、32字节目标账户、小端u128数值1和空字节向量，对应0.01 GMB。 / call_data: [04][00][dest 32B][u128_le(1)][Vec(0)] → 0.01 GMB
        payloadHex: signingPayloadHex(
          '0x0400aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa0100000000000000000000000000000000',
        ),
        action: QrActions.transferWithRemark,
      );

      final verification = service.verifyPayload(request);
      expect(verification.status, SignDecisionStatus.normal);
      expect(verification.canSign, isTrue);
      expect(verification.actionLabel, '转账');
      expect(verification.decoded, isNotNull);
      expect(verification.decoded!.action, 'transfer');
      expect(
        verification.decoded!.reviewFields['genesis_hash'],
        ChainConstants.genesisHash,
      );
      expect(verification.decoded!.reviewFields['spec_version'], '1');
      expect(
        verification.decoded!.reviewFields['transaction_version'],
        8.toString(),
      );
    });

    test('各链创世与交易版本独立，仍拒绝无效版本和不完整载荷', () {
      const callData =
          '0x0400aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa0100000000000000000000000000000000';

      SignDecisionStatus verify(String payloadHex) => service
          .verifyPayload(
            _buildTestRequest(
              requestId: 'offline-chain-context-${payloadHex.hashCode}',
              signerPublicKey: signingAccount.accountId,
              payloadHex: payloadHex,
              action: QrActions.transferWithRemark,
            ),
          )
          .status;

      expect(
        verify(signingPayloadHex(callData, transactionVersion: 8)),
        SignDecisionStatus.normal,
      );
      expect(
        verify(signingPayloadHex(callData, genesisHash: '0x${'99' * 32}')),
        SignDecisionStatus.normal,
      );
      // 钱包以已部署链为准，候选版本不得在Runtime生效前取得签名资格。 / The wallet is subject to the deployed chain, and the candidate version shall not be signed before Runtime takes effect.
      for (final version in [0, 0xffffffff]) {
        expect(
          verify(signingPayloadHex(callData, transactionVersion: version)),
          SignDecisionStatus.reject,
        );
      }
      expect(verify(callData), SignDecisionStatus.reject);

      final highSpec = service.verifyPayload(
        _buildTestRequest(
          requestId: 'offline-chain-high-spec',
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex(
            callData,
            specVersion: 9876,
          ),
          action: QrActions.transferWithRemark,
        ),
      );
      expect(highSpec.status, SignDecisionStatus.normal);
      expect(highSpec.decoded?.reviewFields['spec_version'], '9876');
      expect(
        highSpec.decoded?.reviewFields['transaction_version'],
        8.toString(),
      );
      expect(walletManager.signCallCount, 0);
    });

    test('自助占号完整审阅CID和签名账户，版本不固定为中国链', () {
      const cid = 'CN739-CTZN3-996321164-2026';
      final callData = '0x${_toHex(selfOccupyCall(cid))}';
      for (final version in [0, 6, 7, 8, 9, 0xffffffff]) {
        final request = _buildTestRequest(
          requestId: 'offline-cid-version-$version',
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex(
            callData,
            specVersion: 7,
            transactionVersion: version,
          ),
          action: QrActions.fromDecodedAction('self_occupy_cid'),
        );
        final verification = service.verifyPayload(request);
        expect(
          verification.status,
          ChainConstants.supportsTransactionVersion(version)
              ? SignDecisionStatus.normal
              : SignDecisionStatus.reject,
        );
        if (version == 8) {
          expect(verification.decoded!.reviewFields['cid_number'], cid);
          expect(
            verification.decoded!.reviewFields['account_id'],
            signingAccount.accountId,
          );
          expect(verification.decoded!.reviewFields['spec_version'], '7');
          expect(verification.decoded!.reviewFields['transaction_version'],
              8.toString());
        }
      }
      expect(walletManager.signCallCount, 0);
    });

    test('未登记调用及冒用已登记动作均拒签', () {
      for (final action in [0xff00, QrActions.transferWithRemark]) {
        final request = _buildTestRequest(
          requestId: 'unknown-call-$action',
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex('0xff0000'),
          action: action,
        );
        final verification = service.verifyPayload(request);
        expect(verification.status, SignDecisionStatus.reject);
        expect(verification.canSign, isFalse);
      }
      expect(walletManager.signCallCount, 0);
    });

    test('verifyPayload 拒绝普通链交易 32 字节 hash-only payload', () {
      final request = _buildTestRequest(
        requestId: 'offline-req-test-hash-only-reject',
        signerPublicKey: signingAccount.accountId,
        payloadHex:
            '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        action: QrActions.privateInstitutionGovernance,
      );

      final verification = service.verifyPayload(request);

      expect(verification.status, SignDecisionStatus.reject);
      expect(verification.canSign, isFalse);
      expect(verification.actionLabel, '发起私权机构治理');
      expect(verification.rejectReason, contains('普通链交易不能只签 32 字节哈希'));
    });

    for (final variant in [0, 2]) {
      test('旧机构完整名册动作$variant不能解码或签名', () async {
        const cid = 'GZ018-SFGYR-201206100-2026';
        final call = <int>[
          31,
          8,
          ..._scaleString(cid),
          variant,
          4,
          ...List<int>.filled(32, 0x11),
          0,
          ..._scaleString('F'),
          ..._scaleString('G'),
          if (variant == 2) ...[
            4,
            1,
            ..._scaleString('R_GOV'),
            ..._scaleString('Renamed'),
            0,
            0
          ],
          ..._scaleString(cid),
          ..._scaleString('R_GOV'),
        ];
        final request = _buildTestRequest(
          requestId: 'retired-institution-action-$variant',
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex('0x${_toHex(call)}'),
          action: QrActions.privateInstitutionGovernance,
        );
        final verified = service.verifyPayload(request);
        expect(verified.status, SignDecisionStatus.reject);
        expect(verified.decoded, isNull);
        expect(verified.canSign, isFalse);
        expect(verified.rejectReason, contains('无法解码'));
        await expectLater(
          service.signParsedRequest(
              accountId: signingAccount.accountId, request: request),
          throwsA(isA<OfflineSignException>().having((error) => error.code,
              'code', OfflineSignErrorCode.contentMismatch)),
        );
        expect(walletManager.signCallCount, 0);
      });
    }

    // 固定公开合成载荷，验证新动作可签及旧格式/伪装/错误链不能被放行。 / Fixed public composite payload, verify that the new action can be signed and the old format/camouflage/error chain cannot be released.
    for (final kind in ['CTZN', 'NATP']) {
      test('verifyPayload 严格支持自助注册 $kind CID', () {
        final cid = 'CN202-$kind${kind == 'CTZN' ? 6 : 9}-123456789-1234';
        final call = selfOccupyCall(cid);
        final request = _buildTestRequest(
          requestId: 'self-occupy-$kind',
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex('0x${_toHex(call)}'),
          action: 0x0a05,
        );
        final verified = service.verifyPayload(request);
        expect(verified.canSign, isTrue);
        expect(verified.actionLabel, '自助注册CID');
        expect(verified.decoded?.fields['cid_number'], cid);
        expect(
          verified.decoded?.reviewFields['account_id'],
          signingAccount.accountId,
        );
      });
    }
    for (final variant in [
      'bare',
      'truncated',
      'extra',
      'old',
      'invalid_chain',
      'wrong_version',
      'wrong_action',
      'wrong_type',
      'noncanonical',
      'wrong_checksum',
    ]) {
      test('verifyPayload 自助注册拒绝 $variant 载荷', () {
        const cid = 'CN202-CTZN6-123456789-1234';
        var call = selfOccupyCall(cid);
        if (variant == 'wrong_checksum') {
          call = selfOccupyCall('CN202-CTZN7-123456789-1234');
        }
        if (variant == 'extra') call.add(0);
        if (variant == 'old') {
          call = [10, 5, ..._scaleString(cid), ..._u64Le(1800000000), ...List.filled(64, 1)];
        }
        if (variant == 'wrong_type') {
          call = selfOccupyCall('CN202-SMTP6-123456789-1234');
        }
        if (variant == 'noncanonical') {
          call = [10, 5, (cid.length << 2) | 1, 0, ...call.skip(3)];
        }
        var payload = signingPayloadHex(
          '0x${_toHex(call)}',
          genesisHash: variant == 'invalid_chain'
              ? '0x${'00' * 32}'
              : ChainConstants.genesisHash,
          transactionVersion: variant == 'wrong_version' ? 0 : 8,
        );
        if (variant == 'bare') payload = '0x${_toHex(call)}';
        if (variant == 'truncated') {
          payload = payload.substring(0, payload.length - 2);
        }
        final request = _buildTestRequest(
          requestId: 'self-occupy-reject-$variant',
          signerPublicKey: signingAccount.accountId,
          payloadHex: payload,
          action: variant == 'wrong_action' ? 0x0a06 : 0x0a05,
        );
        expect(service.verifyPayload(request).canSign, isFalse);
      });
    }

    // 新动作沿用签名主体、时效和防重放校验，拒绝时不能触发密钥签名。 / The new action follows the signature subject, time limit and anti-replay verification, and the key signature cannot be triggered when rejected.
    for (final invalid in ['expired', 'wrong_account']) {
      test('signParsedRequest 自助注册拒绝 $invalid', () async {
        final request = _buildTestRequest(
          requestId: 'self-occupy-sign-$invalid',
          signerPublicKey: invalid == 'wrong_account'
              ? '0x${'aa' * 32}'
              : signingAccount.accountId,
          payloadHex: signingPayloadHex(
            '0x${_toHex(selfOccupyCall('CN202-CTZN6-123456789-1234'))}',
          ),
          action: 0x0a05,
          expiresAt: invalid == 'expired'
              ? DateTime.now().millisecondsSinceEpoch ~/ 1000 - 1
              : null,
        );
        await expectLater(
          service.signParsedRequest(
            accountId: signingAccount.accountId,
            request: request,
          ),
          throwsA(
            isA<OfflineSignException>().having(
              (e) => e.code,
              'code',
              invalid == 'expired'
                  ? OfflineSignErrorCode.expired
                  : OfflineSignErrorCode.accountMismatch,
            ),
          ),
        );
        expect(walletManager.signCallCount, 0);
      });
    }
    test('公私权岗位治理和登记完整冷签，经真实原生验签并拒绝重放和错动作', () async {
      final fixture =
          jsonDecode(File('test/signing/call.json').readAsStringSync())
              as Map<String, dynamic>;
      final governance = (fixture['cases'] as List)
          .cast<Map<String, dynamic>>()
          .where((row) => [30, 31].contains(row['pallet_index']))
          .toList();
      final registrations =
          (fixture['institution_registrations'] as List).cast<Map<String, dynamic>>();
      expect(governance.map((row) => (row['pallet_index'], row['call_index'])),
          unorderedEquals([(30, 4), (31, 4)]));
      expect(registrations.map((row) => (row['pallet_index'], row['call_index'])),
          unorderedEquals([(30, 0), (31, 0), (31, 0)]));
      for (final row in [...governance, ...registrations]) {
        final action = QrActions.chain(
            row['pallet_index'] as int, row['call_index'] as int);
        final request = _buildTestRequest(
          requestId: 'institution-roles-${row['name']}',
          signerPublicKey: signingAccount.accountId,
          payloadHex:
              signingPayloadHex(row['expected_call_data_hex'] as String),
          action: action,
        );
        final verification = service.verifyPayload(request);
        expect(verification.canSign, isTrue, reason: verification.rejectReason);
        final review = verification.decoded!.reviewFields;
        if (row['call_index'] == 0) {
          final fields = row['fields'] as Map<String, dynamic>;
          expect(review, containsPair('representative_person_cid',
              fields['representative_person_cid']));
          expect(review, containsPair('actor_cid_number',
              fields['actor_cid_number']));
        } else {
          expect(review['governance_detail'],
              contains('CN220-CTZN2-198805200-2026'));
        }
        final response = await service.signParsedRequest(
            accountId: signingAccount.accountId, request: request);
        expect(
            _verifySr25519(
                signerPublicKeyHex: response.body.signerPublicKeyHex,
                message: _messageForRequest(request),
                signatureHex: response.body.signatureHex),
            isTrue);
        await expectLater(
            service.signParsedRequest(
                accountId: signingAccount.accountId, request: request),
            throwsA(isA<OfflineSignException>()
                .having((e) => e.code, 'code', OfflineSignErrorCode.replayed)));
        final mismatch = _buildTestRequest(
          requestId: 'institution-roles-mismatch-${row['name']}',
          signerPublicKey: signingAccount.accountId,
          payloadHex: request.body.payloadHex,
          action: action ^ 1,
        );
        expect(service.verifyPayload(mismatch).canSign, isFalse);
      }
      expect(walletManager.signCallCount, governance.length + registrations.length);
    });

    test('岗位访问冷签原始97字节，拒绝错误账户和交叉动作', () async {
      const cid = 'LN001-NRC0G-944805165-2026';
      final cidSlot = Uint8List(32)..setAll(0, utf8.encode(cid));
      final action = QrActions.roleAccess;
      final payload = <int>[
        0x47,
        0x4d,
        0x42,
        0x18,
        ...cidSlot,
        78, 82, 67, 0, 0,
        ..._hexToBytes(signingAccount.accountId),
        ..._u64Le(123),
        ...List.filled(16, 8)
      ];
      final request = _buildTestRequest(
          requestId: 'binary-role-domain-$action',
          signerPublicKey: signingAccount.accountId,
          payloadHex: '0x${_toHex(payload)}',
          action: action);
      final verification = service.verifyPayload(request);
      expect(verification.canSign, isTrue, reason: verification.rejectReason);
      expect(verification.decoded!.fields['signer_public_key'],
          signingAccount.accountId);
      final invalidCode = Uint8List.fromList(payload)..[39] = 48;
      expect(
          service
              .verifyPayload(_buildTestRequest(
                requestId: 'binary-role-invalid-code',
                signerPublicKey: signingAccount.accountId,
                payloadHex: '0x${_toHex(invalidCode)}',
                action: action,
              ))
              .canSign,
          isFalse);
      expect(QrSigner.signingBytesFor(request.body), orderedEquals(payload));
      final response = await service.signParsedRequest(
          accountId: signingAccount.accountId, request: request);
      expect(
          _verifySr25519(
              signerPublicKeyHex: response.body.signerPublicKeyHex,
              message: Uint8List.fromList(payload),
              signatureHex: response.body.signatureHex),
          isTrue);
      final changed = Uint8List.fromList(payload)..[3] ^= 1;
      expect(
          _verifySr25519(
              signerPublicKeyHex: response.body.signerPublicKeyHex,
              message: changed,
              signatureHex: response.body.signatureHex),
          isFalse);
      final mismatch = _buildTestRequest(
          requestId: 'binary-role-wrong-account-$action',
          signerPublicKey: '0x${'11' * 32}',
          payloadHex: request.body.payloadHex,
          action: action);
      expect(service.verifyPayload(mismatch).canSign, isFalse);
      final wrongAction = _buildTestRequest(
          requestId: 'binary-role-wrong-action-$action',
          signerPublicKey: signingAccount.accountId,
          payloadHex: request.body.payloadHex,
          action: QrActions.onstateConfirm);
      expect(service.verifyPayload(wrongAction).canSign, isFalse);
      expect(walletManager.signCallCount, 1);
    });

    test('链上中国确认使用真实account_id字段与原0x20域，旧管理员入口拒签', () async {
      final expiry = DateTime.now().millisecondsSinceEpoch ~/ 1000 + maxQrRequestLifetimeSeconds;
      final payload = <String, Object>{
        'domain': 'onstate_admin_governance',
        'qr_proto': 'QR_V1',
        'action_id': 'onstate-confirm-real-wire',
        'action_type': 'INSTITUTION_CREATE_ACCOUNT',
        'account_id': signingAccount.accountId,
        'actor_cid_number': 'ZS001-FRG07-249474503-2026',
        'actor_province_name': '中枢省',
        'target': 'LN001-NRC0G-944805165-2026',
        'request_hash': '0x${'ab' * 32}',
        'before_hash': 'none',
        'after_hash': '0x${'cd' * 32}',
        'expires_at': expiry,
      };
      SignRequestEnvelope request(String id) => _buildTestRequest(
          requestId: id,
          signerPublicKey: signingAccount.accountId,
          payloadHex: '0x${_toHex(utf8.encode(jsonEncode(payload)))}',
          action: QrActions.onstateConfirm,
          expiresAt: expiry);
      final valid = request('onstate-confirm-signed');
      final checked = service.verifyPayload(valid);
      expect(checked.canSign, isTrue, reason: checked.rejectReason);
      expect(checked.decoded!.reviewFields['account_id'],
          signingAccount.accountId);
      final response = await service.signParsedRequest(
          accountId: signingAccount.accountId, request: valid);
      expect(
          _verifySr25519(
              signerPublicKeyHex: response.body.signerPublicKeyHex,
              message: QrSigner.signingBytesFor(valid.body),
              signatureHex: response.body.signatureHex),
          isTrue);
      payload['account_id'] = '0x${'11' * 32}';
      expect(service.verifyPayload(request('onstate-wrong-account')).canSign,
          isFalse);
      payload['account_id'] = signingAccount.accountId;
      for (final old in ['CREATE_ADMIN', 'UPDATE_ADMIN', 'DELETE_ADMIN']) {
        payload['action_type'] = old;
        expect(service.verifyPayload(request('onstate-rejected-$old')).canSign,
            isFalse);
      }
      payload['action_type'] = 'INSTITUTION_CREATE_ACCOUNT';
      payload['actor_public_key'] = payload.remove('account_id')!;
      expect(
          service.verifyPayload(request('onstate-legacy-public-key')).canSign,
          isFalse);
    });

    test('signParsedRequest 自助注册签完整载荷且拒绝重放', () async {
      final request = _buildTestRequest(
        requestId: 'self-occupy-signed-once',
        signerPublicKey: signingAccount.accountId,
        payloadHex: signingPayloadHex(
          '0x${_toHex(selfOccupyCall('CN202-CTZN6-123456789-1234'))}',
        ),
        action: 0x0a05,
      );
      final response = await service.signParsedRequest(
        accountId: signingAccount.accountId,
        request: request,
      );
      expect(response.body.signerPublicKeyHex, signingAccount.accountId);
      expect(
        _verifySr25519(
          signerPublicKeyHex: signingAccount.accountId,
          message: _messageForRequest(request),
          signatureHex: response.body.signatureHex,
        ),
        isTrue,
      );
      await expectLater(
        service.signParsedRequest(
          accountId: signingAccount.accountId,
          request: request,
        ),
        throwsA(
          isA<OfflineSignException>().having(
            (e) => e.code,
            'code',
            OfflineSignErrorCode.replayed,
          ),
        ),
      );
      expect(walletManager.signCallCount, 1);
    });

    test('伪装为已登记转账动作的Revive载荷不能调用签名器', () async {
      for (final call in [0, 1, 4, 7, 10, 11]) {
        final request = _buildTestRequest(
          requestId: 'offline-revive-$call',
          signerPublicKey: signingAccount.accountId,
          payloadHex: signingPayloadHex(
            '0x23${call.toRadixString(16).padLeft(2, '0')}00',
          ),
          action: 0x0400,
        );
        expect(
          service.verifyPayload(request).status,
          SignDecisionStatus.reject,
        );
        await expectLater(
          service.signParsedRequest(
            accountId: signingAccount.accountId,
            request: request,
          ),
          throwsA(isA<OfflineSignException>()),
        );
      }
      expect(walletManager.signCallCount, 0);
    });

    test('verifyPayload 拒绝未登记 action', () {
      final request = _buildTestRequest(
        requestId: 'offline-req-test-unknown-action',
        signerPublicKey: signingAccount.accountId,
        payloadHex: signingPayloadHex('0x1400010000000000000001'),
        action: 0x7fff,
      );

      final verification = service.verifyPayload(request);

      expect(verification.status, SignDecisionStatus.reject);
      expect(verification.actionLabel, isNull);
      expect(verification.rejectReason, contains('未登记的签名动作'));
    });

    test('verifyPayload 允许 Cold 对同账户广场动作按 0x1D 域签名', () {
      final expiresAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 + maxQrRequestLifetimeSeconds;
      final request = _buildTestRequest(
        requestId: 'offline-req-test-square-action',
        signerPublicKey: signingAccount.accountId,
        payloadHex:
            '0x${_toHex(_squareAccountActionPayload(accountId: signingAccount.accountId, expiresAt: expiresAt))}',
        action: QrActions.squareAccountAction,
        expiresAt: expiresAt,
      );

      final verification = service.verifyPayload(request);

      expect(verification.status, SignDecisionStatus.normal);
      expect(verification.canSign, isTrue);
      expect(verification.actionLabel, '广场账户动作签名');
      expect(
        verification.decoded?.fields['account_id'],
        signingAccount.accountId,
      );
      expect(QrSigner.signingBytesFor(request.body), hasLength(32));
    });

    test('verifyPayload 拒绝广场动作载荷账户与请求签名账户不一致', () {
      final expiresAt = DateTime.now().millisecondsSinceEpoch ~/ 1000 + maxQrRequestLifetimeSeconds;
      final request = _buildTestRequest(
        requestId: 'offline-req-square-account-mismatch',
        signerPublicKey: signingAccount.accountId,
        payloadHex:
            '0x${_toHex(_squareAccountActionPayload(accountId: '0x${'ab' * 32}', expiresAt: expiresAt))}',
        action: QrActions.squareAccountAction,
        expiresAt: expiresAt,
      );

      final verification = service.verifyPayload(request);

      expect(verification.status, SignDecisionStatus.reject);
      expect(verification.rejectReason, contains('账户或过期时间'));
    });

    test('signParsedRequest should reject wrong signer public key', () async {
      final request = _buildTestRequest(
        requestId: 'offline-req-test-0002',
        signerPublicKey:
            '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        payloadHex: '0x0102',
        action: QrActions.login,
      );

      expect(
        () => service.signParsedRequest(
          accountId: signingAccount.accountId,
          request: request,
        ),
        throwsA(
          isA<OfflineSignException>().having(
            (e) => e.code,
            'code',
            OfflineSignErrorCode.accountMismatch,
          ),
        ),
      );
    });

    test('signParsedRequest should reject unknown account', () async {
      final request = _buildTestRequest(
        requestId: 'offline-req-test-unknown-account',
        signerPublicKey: signingAccount.accountId,
        payloadHex:
            _institutionVote(1),
        action: QrActions.internalVote,
      );

      expect(
        () => service.signParsedRequest(
          accountId:
              '0xbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb0',
          request: request,
        ),
        throwsA(
          isA<OfflineSignException>().having(
            (e) => e.code,
            'code',
            OfflineSignErrorCode.accountNotFound,
          ),
        ),
      );
    });
  });
}

bool _verifySr25519({
  required String signerPublicKeyHex,
  required Uint8List message,
  required String signatureHex,
}) {
  // 与生产同一条原生路径（全仓 sr25519 唯一实现）。 / The same native path as the production (the only implementation of the whole warehouse sr25519).
  try {
    return NativeSr25519.verify(
      _hexToBytes(signerPublicKeyHex),
      _hexToBytes(signatureHex),
      message,
    );
  } on Object {
    return false;
  }
}

List<int> _hexToBytes(String input) {
  final text = (input.startsWith('0x') || input.startsWith('0X'))
      ? input.substring(2)
      : input;
  if (text.isEmpty || text.length.isOdd) return const <int>[];
  return List<int>.generate(
    text.length ~/ 2,
    (i) => int.parse(text.substring(i * 2, i * 2 + 2), radix: 16),
    growable: false,
  );
}

String _toHex(List<int> bytes) {
  const chars = '0123456789abcdef';
  final buf = StringBuffer();
  for (final b in bytes) {
    buf
      ..write(chars[(b >> 4) & 0x0f])
      ..write(chars[b & 0x0f]);
  }
  return buf.toString();
}

/// 假 WalletManager:按账户提供签名（不触存储/生物识别）。 / Fake WalletManager: Provide signatures by account (non-touch storage/biometrics).
class _FakeWalletManager extends WalletManager {
  _FakeWalletManager({this.pq = false});
  final bool pq;
  static const int _cc58 = 2027;
  static const String _mnemonic =
      'bottom drive obey lake curtain smoke basket hold race lonely fit walk';

  Account? _account;
  String? _miniSecretHex;
  int signCallCount = 0;

  Future<Account> ensureAccount() async {
    final existing = _account;
    if (existing != null) {
      return existing;
    }
    final miniSecret = await WalletMiniSecret.fromMnemonic(_mnemonic);
    final pair =
        ReferenceKeyring.sr25519.fromSeed(Uint8List.fromList(miniSecret));
    pair.cc58Format = _cc58;
    // 中文注释：测试账户公钥与签名必须走生产唯一的原生 schnorrkel 实现； / Chinese annotation: The test account public key and signature must be implemented by producing the unique native schnorrkel;
    // 禁止用第三方纯 Dart keyring 出签、再拿原生实现验签形成双口径夹具。 / It is forbidden to sign with third-party pure Dart keyring, and then take the native signature verification to form double-caliber fixtures.
    final accountId =
        '0x${_toHex(pq ? NativeMldsa.accountId(NativeMldsa.publicKey(miniSecret)) : NativeSr25519.publicKeyOf(miniSecret))}';
    _miniSecretHex = _toHex(miniSecret);
    _account = Account(
      masterId: accountId,
      accountIndex: 0,
      accountId: accountId,
      accountName: '账户0',
    );
    return _account!;
  }

  @override
  Future<Account?> getAccountByAccountId(String accountId) async {
    final account = await ensureAccount();
    return account.accountId == accountId ? account : null;
  }

  @override
  Future<Uint8List> signForAccount(String accountId, Uint8List payload,
      {Uint8List? transactionReview, int? expiresAt}) async {
    signCallCount += 1;
    final account = await ensureAccount();
    if (accountId != account.accountId) {
      throw const WalletAuthException('未找到指定账户');
    }
    final message = transactionReview == null
        ? payload
        : NativeMldsa.reviewMessage(_hexToBytes(accountId), transactionReview);
    if (pq) {
      final signed = NativeMldsa.sign(_hexToBytes(_miniSecretHex!), message);
      return NativeMldsa.encodeSignature(signed.publicKey, signed.signature);
    }
    return NativeSr25519.sign(_hexToBytes(_miniSecretHex!), message);
  }
}

// 使用同一公开核心核对链交易摘要，业务域签名与hash-only升级请求保持原字节。 / Using the same public core check chain transaction summary, the business domain signature and hash-only upgrade request keep the original byte.
Uint8List _messageForRequest(SignRequestEnvelope request) {
  final body = request.body;
  if (QrActions.isChainAction(body.action) &&
      !QrActions.isRuntimeHashOnly(body.action)) {
    return NativeMldsa.reviewMessage(
        _hexToBytes(body.signerPublicKeyHex), body.payloadBytes);
  }
  return QrSigner.signingBytesFor(body);
}
