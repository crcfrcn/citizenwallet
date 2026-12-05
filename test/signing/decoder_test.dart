import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citizenwallet/signing/labels.dart' show hasFieldLabel;
// 验证载荷解码、权限审阅及SCALE边界。 / Verify load decoding, permission review and SCALE boundary.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:citizenwallet/protocol/envelope.dart';
import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/sign.dart';
import 'package:citizenwallet/signing/decoder.dart';
import 'package:citizenwallet/signing/permission.dart';
import 'package:citizenwallet/signing/registry.dart';
import 'package:citizenwallet/signing/service.dart';
import 'package:citizenwallet/wallet/sr25519.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/reference_keyring.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(
        {CitizenWalletApp.languageKey: 'zh'});
    await CitizenWalletApp.loadLanguage();
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ChainRegistry.load);
  group('decoder', _registerDecoder);
  group('scale', _registerScale);
  group('28／29号最小离线审阅', registerExchangeReview);
}

// 验证交易载荷解码、充值原文和岗位权限审阅及篡改拒绝。 / Verify transaction load decoding, recharge the original text and post permission review and tamper with rejection.

/// 公布合同的合成充值原文，供冷签审阅/字节一致性回归共用。 / Publish the original text of the synthetic recharge of the contract for cold signature review/byte consistency regression testing.
String topupText() => [
      'CitizenServe Topup',
      'service_origin=https://www.crcfrcn.com',
      'chain_genesis_hash=0x18847a5dfd263272f2e7727836fe6582f8c4463ff48609df7b96d5e4d9dd24dd',
      'account_id=0x${'04' * 32}',
      'package_id=pkg_10',
      'token=USDC',
      'network=base',
      'asset=0x833589fcd6edb6e08f4c7c32d4f71b54bda02913',
      'recv_address=0x5ce9b56b9d1812a7cf29841e21756f09ca7d223b',
      'pay_amount=10000000',
      'coin_fen=1000000',
      'config_hash=3dc64d7a33063a11ce385bb1a4f844c9d93fbc80e6734ff895de3032f407560d',
      'recovery_hash=${'01' * 32}',
      '',
    ].join('\n');

// 自助换绑公开合成样本：原账户授权与新账户call9复用同一组CID/revision/期限。 / Self-service binding public synthetic sample: the original account authorization and the new account call9 reuse the same set of CID/revision/term.
List<int> _rebindU64(BigInt value) => List<int>.generate(
    8, (i) => ((value >> (8 * i)) & BigInt.from(255)).toInt());
List<int> _rebindAccount(String value) => [
      for (var i = 2; i < value.length; i += 2)
        int.parse(value.substring(i, i + 2), radix: 16)
    ];
Uint8List cidRebindPayload({
  String? genesisHash,
  String currentAccountId =
      '0x3333333333333333333333333333333333333333333333333333333333333333',
  String newAccountId =
      '0x1111111111111111111111111111111111111111111111111111111111111111',
  BigInt? revision,
  int slot = 0,
  bool dual = false,
}) {
  const cid = 'CN951-CTZN1-539598435-2026';
  return Uint8List.fromList([
    dual ? 2 : 1,
    ..._rebindAccount(genesisHash ?? ChainConstants.genesisHash),
    cid.length << 2,
    ...cid.codeUnits,
    slot,
    ..._rebindAccount(currentAccountId),
    ..._rebindAccount(newAccountId),
    ..._rebindU64(revision ?? BigInt.from(7)),
  ]);
}

Uint8List selfRebindCall({
  BigInt? revision,
  List<int>? signature,
  int slot = 0,
  String? dualTarget,
}) {
  const cid = 'CN951-CTZN1-539598435-2026';
  return Uint8List.fromList([
    10,
    dualTarget == null ? 9 : 10,
    cid.length << 2,
    ...cid.codeUnits,
    slot,
    if (dualTarget != null) ..._rebindAccount(dualTarget),
    ..._rebindU64(revision ?? BigInt.from(7)),
    1,
    1,
    ...signature ?? List<int>.filled(64, 0xab),
  ]);
}

List<int> cidBindingPayload(
  String cid,
  int expiresAt, {
  required String signer,
  int revision = 0,
  String? genesisHash,
}) => [
  ..._rebindAccount(genesisHash ?? ChainConstants.genesisHash),
  cid.length << 2,
  ...cid.codeUnits,
  ...List<int>.filled(32, 0x44),
  ..._rebindAccount(signer),
  ...List<int>.filled(32, 0x55),
  ..._rebindU64(BigInt.from(revision)),
  ..._rebindU64(BigInt.from(expiresAt)),
];

List<int> cidRegistrarRebindPayload(
  String cid,
  int expiresAt, {
  required String signer,
  int slot = 0,
  String? genesisHash,
}) => [
  ..._rebindAccount(genesisHash ?? ChainConstants.genesisHash),
  cid.length << 2,
  ...cid.codeUnits,
  slot,
  ...List<int>.filled(32, 0x55),
  ..._rebindAccount(signer),
  ..._rebindU64(BigInt.from(7)),
  ..._rebindU64(BigInt.from(expiresAt)),
];

List<int> selfOccupyCall(String cid) => [
  10, 5,
  cid.length << 2,
  ...cid.codeUnits,
  ...List<int>.filled(32, 0xbb),
  ...List<int>.filled(32, 0xcc),
  ..._rebindU64(BigInt.from(1800000000)),
  for (final marker in [0xad, 0xbe]) ...[
    1, 1, ...List<int>.filled(64, marker),
  ],
];

void _registerDecoder() {
  test('联系人整批删除完整审阅，签名字节与App一致', () {
    final account = '0x${'04' * 32}';
    final intent = <String, dynamic>{
      'scope': 'citizenapp.contacts.delete.v1',
      'cid_number': 'CN-owner',
      'account_id': account,
      'bind_rev': 1,
      'batch_id': 'aa' * 16,
      'contacts': [
        {'cid_number': 'CN-a', 'change_version': 1},
        {'cid_number': 'CN-b', 'change_version': 2}
      ]
    };
    final bytes = utf8.encode(jsonEncode(intent));
    final hex =
        '0x${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    final decoded = PayloadDecoder.decode(hex,
        expectedAction: 'contacts_delete',
        network: ChainRegistry.defaultNetwork);
    expect(decoded, isNotNull);
    expect(decoded!.fields['contact_list'], contains('CN-a（版本 1）'));
    expect(decoded.fields['contact_list'], contains('CN-b（版本 2）'));
    intent['contacts'] = [
      {'cid_number': 'CN-b', 'change_version': 2},
      {'cid_number': 'CN-a', 'change_version': 1}
    ];
    final invalid =
        '0x${utf8.encode(jsonEncode(intent)).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    expect(
        PayloadDecoder.decode(invalid,
            expectedAction: 'contacts_delete',
            network: ChainRegistry.defaultNetwork),
        isNull);
  });

  test('充值原文完整审阅并逐项核对可信配置', () {
    final raw = topupText(),
        hex =
            '0x${utf8.encode(raw).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    final decoded = PayloadDecoder.decode(hex,
        expectedAction: 'topup', network: ChainRegistry.defaultNetwork);
    expect(decoded!.action, 'topup');
    expect(decoded.reviewFields['pay_amount'], '10 USDC');
    expect(decoded.reviewFields['coin_fen'], '10000.00 公民币');
    expect(decoded.fields['account_id'], '0x${'04' * 32}');
  });
  test('六条准确资产和多档整数金额均可冷签审阅，新增18位与6位资产金额不混用', () {
    const rails = [
      ['USDC', 'ethereum', '0xa0b86991c6218b36c1d19d4a2e9eb0ce3606eb48', 6],
      ['USDC', 'base', '0x833589fcd6edb6e08f4c7c32d4f71b54bda02913', 6],
      ['USDC', 'bnb', '0x8ac76a51cc950d9822d68b83fe1ad97b32cd580d', 18],
      ['USDT', 'ethereum', '0xdac17f958d2ee523a2206206994597c13d831ec7', 6],
      ['USDT', 'base', '0xfde4c96c8593536e31f229ea8f37b2ada2699bb2', 6],
      ['USDT', 'bnb', '0x55d398326f99059ff775485246999027b3197955', 18],
    ];
    for (final rail in rails) {
      for (final amount in [1, 2, 10, 1000]) {
        final atomic =
            BigInt.from(amount) * BigInt.from(10).pow(rail[3] as int);
        final raw = topupText()
            .replaceFirst('package_id=pkg_10', 'package_id=pkg_$amount')
            .replaceFirst('token=USDC', 'token=${rail[0]}')
            .replaceFirst('network=base', 'network=${rail[1]}')
            .replaceFirst(
              'asset=0x833589fcd6edb6e08f4c7c32d4f71b54bda02913',
              'asset=${rail[2]}',
            )
            .replaceFirst('pay_amount=10000000', 'pay_amount=$atomic')
            .replaceFirst(
              'coin_fen=1000000',
              'coin_fen=${amount * 100000}',
            );
        final decoded = PayloadDecoder.decode(
            '0x${utf8.encode(raw).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}',
            expectedAction: 'topup',
            network: ChainRegistry.defaultNetwork);
        expect(decoded, isNotNull, reason: '${rail[0]}/${rail[1]}/$amount');
        expect(decoded!.fields['pay_amount'], atomic.toString());
        expect(decoded.reviewFields['pay_amount'], '$amount ${rail[0]}');
      }
    }
  });
  test('充值原文字段/换行/金额/收款/资产篡改均不能冷签', () {
    final raw = topupText();
    for (final bad in [
      raw.replaceAll('\n', '\r\n'),
      raw.trimRight(),
      raw.replaceFirst('package_id=pkg_10', 'package_id=pkg_0'),
      raw.replaceFirst('package_id=pkg_10', 'package_id=pkg_184467440737096'),
      '${raw}extra\n',
      raw.replaceFirst('pay_amount=10000000', 'pay_amount=10000001'),
      raw.replaceFirst('coin_fen=1000000', 'coin_fen=1'),
      raw.replaceFirst(
        '0x833589fcd6edb6e08f4c7c32d4f71b54bda02913',
        '0x${'02' * 20}',
      ),
      raw.replaceFirst(
        '0x5ce9b56b9d1812a7cf29841e21756f09ca7d223b',
        '0x${'03' * 20}',
      ),
      raw.replaceFirst('CitizenServe Topup', 'CitizenServe Other'),
    ]) {
      expect(
        PayloadDecoder.decode(
            '0x${utf8.encode(bad).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}',
            expectedAction: 'topup',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
    }
  });
  const registryActorCid = 'ZS001-FRG07-249474503-2026';
  const nrcActorCid = 'LN001-NRC0G-944805165-2026';
  String hexOf(List<int> payload) =>
      '0x${payload.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';

  String hexLower(List<int> payload) =>
      payload.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  List<int> compactU32(int value) {
    if (value < 64) return [value << 2];
    if (value < 16384) {
      final v = (value << 2) | 1;
      return [v & 0xff, (v >> 8) & 0xff];
    }
    final v = (value << 2) | 2;
    return [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff];
  }

  /// SCALE `Vec<u8>` = compact(**字节**长度) ++ utf8。 / SCALE `Vec<u8>` = compact(**byte**length) ++ utf8.
  ///
  /// 长度前缀必须走 [compactU32]:此处曾内联 `bytes.length << 2`,只覆盖 1 字节档, / The length prefix must be [compactU32]: `bytes.length << 2` has been inlined here, covering only 1 byte file,
  /// 文本超过 63 字节即编出错误前缀,基于它构造的用例会建立在非法输入上。 / If the text exceeds 63 bytes, an error prefix will be compiled, and the use case based on it will be based on illegal input.
  List<int> compactVec(String text) {
    final bytes = utf8.encode(text);
    return [...compactU32(bytes.length), ...bytes];
  }

  List<int> personalMember(
          List<int> account, String familyName, String givenName) =>
      [
        ...account,
        ...compactVec(familyName),
        ...compactVec(givenName),
      ];

  List<int> u128LeForTest(BigInt value) {
    final out = List<int>.filled(16, 0);
    var tmp = value;
    for (var i = 0; i < 16; i++) {
      out[i] = (tmp & BigInt.from(0xFF)).toInt();
      tmp = tmp >> 8;
    }
    return out;
  }

  List<int> u16Le(int value) => [value & 0xff, (value >> 8) & 0xff];

  List<int> u32Le(int value) => [
        value & 0xff,
        (value >> 8) & 0xff,
        (value >> 16) & 0xff,
        (value >> 24) & 0xff,
      ];

  List<int> u64Le(int value) {
    final out = List<int>.filled(8, 0);
    var tmp = value;
    for (var i = 0; i < 8; i++) {
      out[i] = tmp & 0xff;
      tmp >>= 8;
    }
    return out;
  }

  Map<String, dynamic> readRolePermissionFixture() {
    final candidates = [File('test/signing/permission.json')];
    final file = candidates.firstWhere((candidate) => candidate.existsSync());
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  Uint8List roleFixtureBytes(Map<String, dynamic> fixture, String name) {
    final cases = fixture['cases']! as List<dynamic>;
    final entry = cases.cast<Map<String, dynamic>>().singleWhere(
          (item) => item['name'] == name,
        );
    final hex = entry['encoded_hex']! as String;
    return Uint8List.fromList([
      for (var index = 0; index < hex.length; index += 2)
        int.parse(hex.substring(index, index + 2), radix: 16),
    ]);
  }

  test('岗位权限与 VotePlan 严格解码统一 SCALE fixture', () {
    final fixture = readRolePermissionFixture();
    final role = RolePermissionCodec.decodeRoleSubject(
      roleFixtureBytes(fixture, 'role_subject_nrc_committee'),
    )!;
    expect(role.cidNumber, nrcActorCid);
    expect(role.roleCode, 'COMMITTEE_MEMBER');

    final action = RolePermissionCodec.decodeBusinessActionId(
      roleFixtureBytes(fixture, 'business_action_resolution_issuance'),
    )!;
    expect(action.moduleTag, 'res-iss');
    expect(action.actionCode, 0);

    final permission = RolePermissionCodec.decodeRoleBusinessPermission(
      roleFixtureBytes(fixture, 'permission_resolution_issuance_propose'),
    )!;
    expect(permission.operation, RolePermissionOperation.propose);

    final personal = RolePermissionCodec.decodeAuthorizationSubject(
      roleFixtureBytes(fixture, 'authorization_personal_multisig'),
    )!;
    expect(personal.isInstitution, isFalse);
    expect(personal.personalAccountHex, '07' * 32);

    final plan = RolePermissionCodec.decodeVotePlan(
      roleFixtureBytes(fixture, 'vote_plan_resolution_issuance_joint'),
    )!;
    expect(plan.proposalOwner, 'res-iss');
    expect(plan.voterSubjects, hasLength(3));
    expect(plan.voterSubjects.last.roleSubject!.roleCode, 'DIRECTOR');
    expect(plan.votingEngine, VotingEngineKind.joint);
    expect(plan.businessObjectHash, 'ab' * 32);

    final withTrailingByte = Uint8List.fromList([
      ...roleFixtureBytes(fixture, 'vote_plan_resolution_issuance_joint'),
      0,
    ]);
    expect(RolePermissionCodec.decodeVotePlan(withTrailingByte), isNull);
  });

  // SigningPayload 扩展尾,布局与节点端 build_signing_payload / citizenapp / SigningPayload extension tail, layout and node end build_signing_payload / citizenapp
  // polkadart 编码一致:era(0x00 immortal) + Compact<nonce> + Compact<tip> / Polkadart encoding is consistent: era(0x00 immortal) + Compact<nonce> + Compact<tip>
  // + mode(0x00) + spec(4) + tx(4) + genesis(32) + birth=genesis(32) + None。
  // 真实 QR payload_hex = call_data + 本尾部;链上分支夹具必须带尾构造, / Real QR payload_hex = call_data + this tail; on-chain branch fixtures must be constructed with tail,
  // 裸 call_data 会被 decoder 的尾部校验拒绝(Reject → 红色)。 / Naked call_data will be rejected by the tail check of the decoder (Reject → red).
  final tailGenesis = List<int>.generate(32, (i) => 0x49 ^ i);
  List<int> signingTail({int nonce = 1, int tip = 0}) => [
        0x00,
        ...compactU32(nonce),
        ...compactU32(tip),
        0x00,
        1, 0, 0, 0, // 运行时规格版本：小端u32。 / spec_version u32 LE
        ...(ByteData(4)..setUint32(0, 8, Endian.little))
            .buffer
            .asUint8List(), // 唯一交易版本声明 / Unique transaction version statement
        ...tailGenesis,
        ...tailGenesis,
        0x00,
      ];

  Uint8List withSigningTail(List<int> callData, {int nonce = 1, int tip = 0}) =>
      Uint8List.fromList([...callData, ...signingTail(nonce: nonce, tip: tip)]);

  test('Runtime公私权六字段改名金标完整审阅，缺项和尾随均拒绝', () {
    final fixture =
        jsonDecode(File('test/signing/call.json').readAsStringSync())
            as Map<String, dynamic>;
    final rows =
        (fixture['institution_names'] as List).cast<Map<String, dynamic>>();
    expect(rows, hasLength(2));
    List<int> text(String value) =>
        [...compactU32(utf8.encode(value).length), ...utf8.encode(value)];
    for (final row in rows) {
      final bytes = _institutionBytes(row['expected_call_data_hex'] as String);
      final fields = Map<String, String>.from(row['fields'] as Map);
      expect(bytes.length, row['expected_byte_length']);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(bytes)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, row['name']);
      expect(decoded.fields, fields);
      expect(decoded.reviewFields, fields);
      for (final field in [
        'full_name',
        'short_name',
        'full_name_zh',
        'short_name_zh',
        'full_name_en',
        'short_name_en'
      ]) {
        expect(hasFieldLabel(field), isTrue);
        for (final bad in ['', ' name ', 'bad\nname']) {
          final call = <int>[
            bytes[0],
            bytes[1],
            ...text(fields['cid_number']!),
            for (final key in [
              'full_name',
              'short_name',
              'full_name_zh',
              'short_name_zh',
              'full_name_en',
              'short_name_en'
            ])
              ...text(key == field ? bad : fields[key]!),
            ...text(fields['actor_cid_number']!),
            ...text(fields['actor_role_code']!)
          ];
          expect(
              PayloadDecoder.decode(hexOf(withSigningTail(call)),
                  network: ChainRegistry.defaultNetwork),
              isNull,
              reason: '$field/$bad');
        }
      }
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail([...bytes, 0])),
              network: ChainRegistry.defaultNetwork),
          isNull);
    }
  });

  test('决议发行按真源读取岗位码，缺岗位的旧布局拒绝', () {
    final fixture =
        jsonDecode(File('test/signing/call.json').readAsStringSync())
            as Map<String, dynamic>;
    final row = (fixture['cases'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((v) => v['name'] == 'propose_issuance');
    final call = _institutionBytes(row['expected_call_data_hex'] as String);
    final decoded = PayloadDecoder.decode(hexOf(withSigningTail(call)),
        network: ChainRegistry.defaultNetwork);
    expect(decoded, isNotNull);
    expect(decoded!.action, 'propose_issuance');
    expect(decoded.fields['proposer_role_code'], 'COMMITTEE_MEMBER');
    final rejected = (fixture['rejected_calls'] as List)
        .cast<Map<String, dynamic>>()
        .singleWhere((v) => v['name'] == 'propose_issuance_without_role');
    expect(
        PayloadDecoder.decode(
            hexOf(withSigningTail(_institutionBytes(
                rejected['expected_call_data_hex'] as String))),
            network: ChainRegistry.defaultNetwork),
        isNull);
  });

  test('官方Utility27金标完整审阅八项及逐笔费用，非法子调用与尾随拒签', () {
    final fixture =
        jsonDecode(File('test/signing/call.json').readAsStringSync())
            as Map<String, dynamic>;
    for (final name in ['batch', 'batch_all', 'force_batch']) {
      final entry = (fixture['cases'] as List)
          .singleWhere((v) => v['name'] == name) as Map<String, dynamic>;
      final call = _institutionBytes(entry['expected_call_data_hex'] as String);
      final payload = withSigningTail(call);
      final decoded = PayloadDecoder.decode(hexOf(payload),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, name);
      expect(decoded.reviewFields['transfer_count'], '8');
      expect(decoded.reviewFields['amount_yuan'], startsWith('840.00'));
      expect(decoded.reviewFields['fee_yuan'], startsWith('8.88'));
      expect(decoded.reviewFields['transfers'], contains('第8笔'));
      expect(decoded.reviewFields['transfers'], contains('转账'));
      expect(decoded.reviewFields['transfers'], isNot(contains('...')));
      expect(payload.length, greaterThan(256));
      for (final bad in [
        Uint8List.fromList([...call, 0]),
        call.sublist(0, call.length - 1),
        Uint8List.fromList([...call.take(3), 27, ...call.skip(4)]),
        Uint8List.fromList([...call.take(2), 0x21, 0, ...call.skip(3)])
      ]) {
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(bad)),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
    }
  });

  test('删除的机构钱包call10、治理钱包枚举、登记钱包维护和动作21均拒签', () {
    final old =
        readRolePermissionFixture()['rejected_legacy'] as Map<String, dynamic>;
    final cid = old['cid_number'] as String;
    final acceptance =
        _institutionBytes(old['acceptance_payload_hex'] as String);
    expect(
        PayloadDecoder.decode(hexOf(acceptance),
            expectedAction: 'institution_wallet_accept',
            network: ChainRegistry.defaultNetwork),
        isNull);
    expect(QrActions.actionKeyForCode(21), isNull);
    final request = QrEnvelope<SignRequestBody>(
      kind: QrKind.signRequest,
      id: 'rejected-institution-wallet-21',
      expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 120,
      body: SignRequestBody(
          action: 21,
          signerPublicKey:
              base64Url.encode(List.filled(32, 4)).replaceAll('=', ''),
          payload: base64Url.encode(acceptance).replaceAll('=', '')),
    );
    expect(OfflineSignService().verifyPayload(request).canSign, isFalse);
    for (final pallet in [30, 31]) {
      for (final variant in [0, 2]) {
        final legacy = [
          pallet,
          8,
          ...compactVec(cid),
          variant,
          8,
          for (final value in [0x31, 0x32]) ...[
            ...List.filled(32, value),
            ...compactVec(''),
            ...compactVec('张'),
            ...compactVec('三'),
          ],
          if (variant == 2) ...[0, 0, 0],
          ...compactVec(cid),
          ...compactVec('RCHAIR'),
        ];
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(legacy)),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
      final self = _institutionBytes(old['self_call_hex'] as String)
        ..[0] = pallet;
      final registration = _institutionBytes(old['registry_call_hex'] as String)
        ..[0] = pallet;
      final governance = [
        pallet,
        8,
        ...compactVec(cid),
        ..._institutionBytes(old['governance_action_hex'] as String),
        ...compactVec(cid),
        ...compactVec('RCHAIR')
      ];
      for (final call in [self, registration, governance]) {
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(call)),
                network: ChainRegistry.defaultNetwork),
            isNull);
        expect(
            PayloadDecoder.decode(hexOf(call),
                network: ChainRegistry.defaultNetwork),
            isNull);
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail([...call, 0])),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
    }
  });

  test('自助换绑授权完整解码，摘要/截断/尾随/同账户/非规范CID及非法revision拒绝', () {
    final payload = cidRebindPayload();
    final decoded = PayloadDecoder.decode(hexOf(payload),
        expectedAction: 'cid_rebind', network: ChainRegistry.defaultNetwork)!;
    expect(decoded.fields['current_account_id'], '0x${'33' * 32}');
    expect(decoded.fields['new_account_id'], '0x${'11' * 32}');
    expect(decoded.fields['expected_binding_revision'], '7');
    expect(decoded.fields.containsKey('expires_at'), false);
    for (final bytes in <List<int>>[
      List.filled(32, 0),
      payload.sublist(0, payload.length - 1),
      [...payload, 0],
      [...payload, ...u64Le(1800000000)],
      cidRebindPayload(newAccountId: '0x${'33' * 32}'),
      cidRebindPayload(revision: BigInt.zero),
      cidRebindPayload(revision: (BigInt.one << 64) - BigInt.one),
      [...payload.sublist(0, 33), 0x69, 0, ...payload.sublist(34)],
    ]) {
      expect(
          PayloadDecoder.decode(hexOf(bytes),
              expectedAction: 'cid_rebind',
              network: ChainRegistry.defaultNetwork),
          isNull);
    }
    // revision跨过有符号int边界仍完整展示，不溢出或误判为负值。 / The revision crosses the signed int boundary and is still displayed intact, without overflowing or misjudging as negative values.
    final large = (BigInt.one << 63) + BigInt.one;
    expect(
        PayloadDecoder.decode(hexOf(cidRebindPayload(revision: large)),
                expectedAction: 'cid_rebind',
                network: ChainRegistry.defaultNetwork)!
            .fields['expected_binding_revision'],
        large.toString());
  });

  test('自助换绑call9必须完整消费原账户64字节签名及SigningPayload尾', () {
    final call = selfRebindCall();
    final payload = withSigningTail(call);
    final decoded = PayloadDecoder.decode(hexOf(payload),
        network: ChainRegistry.defaultNetwork)!;
    expect(decoded.action, 'self_rebind_cid_account_id');
    expect(decoded.fields['cid_number'], 'CN951-CTZN1-539598435-2026');
    expect(decoded.fields['expected_binding_revision'], '7');
    expect(decoded.fields['slot'], '1');
    for (final bad in <List<int>>[
      call,
      payload.sublist(0, payload.length - 1),
      [...payload, 0],
      withSigningTail(selfRebindCall(signature: List.filled(63, 0xab))),
      withSigningTail(selfRebindCall(revision: BigInt.zero)),
      withSigningTail([...call, 0]),
    ]) {
      expect(
          PayloadDecoder.decode(hexOf(bad),
              network: ChainRegistry.defaultNetwork),
          isNull);
    }
  });

  test('双签换绑审阅绑定槽位和新地址，拒绝无效槽位', () {
    final target = '0x${'77' * 32}';
    final authorization = cidRebindPayload(dual: true, slot: 2, newAccountId: target);
    final consent = PayloadDecoder.decode(hexOf(authorization),
        expectedAction: 'cid_rebind', network: ChainRegistry.defaultNetwork);
    expect(consent?.fields['mode'], 'dual');
    expect(consent?.fields['slot'], '3');
    final dual = PayloadDecoder.decode(
        hexOf(withSigningTail(selfRebindCall(dualTarget: target, slot: 2))),
        network: ChainRegistry.defaultNetwork);
    expect(dual?.action, 'dual_rebind_cid_account_id');
    expect(dual?.fields['new_account_id'], target);
    expect(dual?.fields['slot'], '3');
    expect(PayloadDecoder.decode(
        hexOf(withSigningTail(selfRebindCall(dualTarget: target, slot: 3))),
        network: ChainRegistry.defaultNetwork), isNull);
  });

  test('u128 提案ID完整显示，旧8字节调用继续拒签', () {
    final id = (BigInt.one << 127) + BigInt.from(19);
    final call = [20, 0, ...u128LeForTest(id), 0, 1];
    final decoded = PayloadDecoder.decode(hexOf(withSigningTail(call)),
        network: ChainRegistry.defaultNetwork);
    expect(decoded!.fields['proposal_id'], id.toString());
    expect(decoded.fields['approve'], 'true');
    expect(
        PayloadDecoder.decode(
            hexOf(withSigningTail([20, 0, ...List.filled(8, 0), 0, 1])),
            network: ChainRegistry.defaultNetwork),
        isNull);
  });

  test('表决 SCALE bool 仅接受0/1，六个解码分支拒绝2/255', () {
    final id = u128LeForTest((BigInt.one << 127) + BigInt.from(19));
    final cases = <(String, List<int>)>[
      ('internal_vote', [20, 0, ...id, 0]),
      (
        'joint_vote',
        [
          21,
          0,
          ...id,
          ...compactVec(nrcActorCid),
          ...compactVec('COMMITTEE_MEMBER')
        ]
      ),
      ('cast_referendum', [21, 1, ...id]),
      (
        'cast_representative_vote',
        [26, 1, ...id, ...compactVec('HOUSE_MEMBER')]
      ),
      ('cast_referendum_vote', [26, 2, ...id]),
      ('executive_sign', [26, 3, ...id]),
      ('override_sign', [26, 4, ...id]),
      ('guard_vote', [26, 5, ...id]),
    ];
    for (final (action, prefix) in cases) {
      for (final value in [0, 1]) {
        final decoded = PayloadDecoder.decode(
            hexOf(withSigningTail([...prefix, value])),
            expectedAction: action,
            network: ChainRegistry.defaultNetwork);
        expect(decoded, isNotNull, reason: '$action bool=$value');
        expect(decoded!.fields['approve'], (value == 1).toString());
        expect(decoded.fields['proposal_id'],
            ((BigInt.one << 127) + BigInt.from(19)).toString());
      }
      for (final value in [2, 255]) {
        expect(
          PayloadDecoder.decode(hexOf(withSigningTail([...prefix, value])),
              expectedAction: action, network: ChainRegistry.defaultNetwork),
          isNull,
          reason: '$action bool=$value',
        );
      }
    }
  });

  List<int> citizenIdentityPayloadForTest(List<int> walletBytes) => [
        ...compactVec('CTZN-430100-0001'),
        ...walletBytes,
        ...u32Le(20260630),
        ...u32Le(20360630),
        0,
        ...compactVec('43'),
        ...compactVec('0100'),
        ...compactVec('001'),
      ];

  /// 身份写入防重放两标量：expected_identity_version(8) + expires_at(8)。 / Identity write two scalars to prevent replay: expected_identity_version(8) + expires_at(8).
  /// 链端 extrinsic 里紧跟 payload，授权载荷里位于末尾，两处顺序一致。 / The chain end extrinsic closely follows the payload, and the authorization carrier is at the end, and the two places are in the same order.
  List<int> identityAuthorizationTailForTest({
    int identityVersion = 3,
    int expiresAt = 1800000000,
  }) =>
      [...u64Le(identityVersion), ...u64Le(expiresAt)];

  /// 公民实际签名覆盖的完整授权字节： / The complete authorization byte covered by the actual signature of citizens:
  /// genesis_hash(32) ++ payload ++ version(8) ++ expires_at(8)。
  List<int> citizenIdentityAuthorizationForTest(
    List<int> payloadBytes, {
    int identityVersion = 3,
    int expiresAt = 1800000000,
  }) =>
      [
        ...List<int>.filled(32, 0x11), // genesis_hash
        ...payloadBytes,
        ...identityAuthorizationTailForTest(
          identityVersion: identityVersion,
          expiresAt: expiresAt,
        ),
      ];

  List<int> candidateIdentityPayloadForTest(List<int> walletBytes) => [
        ...citizenIdentityPayloadForTest(walletBytes),
        ...compactVec('43'),
        ...compactVec('0100'),
        ...compactVec('002'),
        ...compactVec('测'),
        ...compactVec('试公民'),
        1, // CitizenSex::Female
        // CandidateIdentityPayload 的末字段为 u32 LE YYYYMMDD。 / The last field of CandidateIdentityPayload is u32 LE YYYYMMDD.
        ...u32Le(20260630),
      ];

  List<int> bytesFromHex(String hex) {
    final clean = hex.startsWith('0x') ? hex.substring(2) : hex;
    return List<int>.generate(
      clean.length ~/ 2,
      (i) => int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16),
      growable: false,
    );
  }

  // 年份边界夹具内嵌于现有测试；按原校验和规则构造，避免无效校验位掩盖年份漏洞。 / Year boundary fixtures are embedded in the existing test; construct according to the original checksum rules to avoid invalid checkbits covering up year loopholes.
  String cidForYear(String year, {bool citizen = false}) {
    final r5 = citizen ? 'CN000' : 'GD001';
    final code = citizen ? 'CTZN' : 'CGOV';
    final payload = '$r5${code}000000001$year';
    const alphabet = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    var total = 0;
    for (var i = 0; i < payload.length; i++) {
      total += (i + 1) * alphabet.indexOf(payload[i]);
    }
    final check = citizen
        ? (total % 10).toString()
        : String.fromCharCode(65 + total % 26);
    return '$r5-$code$check-000000001-$year';
  }

  test('CID u32年份沿用32字节激活和解密槽并拒绝越界写法', () {
    for (final year in [
      '0000',
      '0001',
      '2026',
      '9999',
      '10000',
      '100000',
      '4294967295',
      '4294967296',
      '02026',
      '010000'
    ]) {
      final accepted = !['4294967296', '02026', '010000'].contains(year);
      final cid = cidForYear(year);
      final bytes = utf8.encode(cid);
      final slot = [...bytes, ...List.filled(32 - bytes.length, 0)];
      final signer = List<int>.filled(32, 0x22);
      final tail = [...u64Le(123), ...List.filled(16, 0x33)];
      final activate = [
        0x47,
        0x4d,
        0x42,
        0x18,
        ...slot,
        ...InstitutionCode.codeBytes('CGOV'),
        0,
        ...signer,
        ...tail
      ];
      final decrypt = [0x47, 0x4d, 0x42, 0x19, ...slot, ...signer, ...tail];
      expect(activate, hasLength(97));
      expect(decrypt, hasLength(92));
      final activated = PayloadDecoder.decode(hexOf(activate),
          network: ChainRegistry.defaultNetwork);
      final decrypted = PayloadDecoder.decode(hexOf(decrypt),
          network: ChainRegistry.defaultNetwork);
      expect(activated?.fields['cid_number'], accepted ? cid : null,
          reason: year);
      expect(decrypted?.fields['cid_number'], accepted ? cid : null,
          reason: year);
      if (year == '4294967295') {
        expect(cid, 'GD001-CGOVU-000000001-4294967295');
        expect(bytes, hasLength(32));
        expect(activate.sublist(36, 40), InstitutionCode.codeBytes('CGOV'));
        expect(activate.sublist(41, 73), signer);
      }
    }
  });

  test('匿名自助占号的CID年份接受完整u32并拒绝歧义文本', () {
    for (final year in [
      '0000',
      '0001',
      '9999',
      '10000',
      '4294967295',
      '4294967296',
      '02026',
      '-1',
      '20A6'
    ]) {
      final cid = cidForYear(year, citizen: true);
      final decoded = PayloadDecoder.decode(
          hexOf(withSigningTail(selfOccupyCall(cid))),
          network: ChainRegistry.defaultNetwork);
      final accepted =
          ['0000', '0001', '9999', '10000', '4294967295'].contains(year);
      expect(decoded?.action, accepted ? 'self_occupy_cid' : null,
          reason: year);
      expect(decoded?.fields['cid_number'], accepted ? cid : null,
          reason: year);
    }
  });

  test('机构任职人员CID同步校验u32年份', () {
    for (final year in ['2026', '10000', '4294967295', '4294967296', '02026']) {
      final person = cidForYear(year, citizen: true);
      final cid = cidForYear('4294967295');
      final call = [
        30,
        8,
        ...compactVec(cid),
        0,
        4,
        ...compactVec('R_TEST'),
        4,
        ...compactVec(person),
        ...u32Le(0),
        ...u32Le(0),
        5,
        0,
        0,
        0,
        ...compactVec(cid),
        ...compactVec('RCHAIR')
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(call)),
          network: ChainRegistry.defaultNetwork);
      expect(
          decoded?.action,
          ['4294967296', '02026'].contains(year)
              ? null
              : 'propose_public_institution_governance',
          reason: year);
    }
  });

  test('原生政策、Configure及新增账户逐字节金标，截断和尾随拒绝', () {
    final fixture =
        jsonDecode(File('test/signing/call.json').readAsStringSync())
            as Map<String, dynamic>;
    final names = <String>{
      for (final kind in ['public', 'private'])
        'propose_${kind}_institution_policy',
      for (final kind in ['public', 'private'])
        'configure_${kind}_institution_role',
      for (final kind in ['public', 'private'])
        'add_${kind}_institution_account'
    };
    final rows = (fixture['institution_extensions'] as List)
        .cast<Map<String, dynamic>>()
        .where((r) => names.contains(r['name']));
    expect(rows, hasLength(6));
    for (final row in rows) {
      final bytes = bytesFromHex(row['expected_call_data_hex'] as String);
      expect(bytes.length, row['expected_byte_length']);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(bytes)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull, reason: row['name'] as String);
      final name = row['name'] as String;
      expect(
          decoded!.action,
          name.startsWith('configure_')
              ? name
                  .replaceFirst('configure_', 'propose_')
                  .replaceFirst('_institution_role', '_institution_governance')
              : name);
      expect(
          decoded.fields['cid_number'], (row['fields'] as Map)['cid_number']);
      if (row['call_index'] == 11) {
        expect(decoded.fields['governance_detail'], contains('multisig'));
        expect(decoded.fields['governance_detail'], contains('共同阈值改为2'));
        expect(decoded.fields['expected_state_hash'], contains('09' * 32));
        expect(decoded.fields['proposer_role_code'], 'R_GOV');
      } else if (name.startsWith('configure_')) {
        expect(decoded.fields['governance_detail'], contains('配置岗位R_POLICY'));
        expect(decoded.fields['governance_detail'], contains('有任期'));
      } else {
        expect(decoded.fields['actor_role_code'], 'R_GOV');
      }
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail([...bytes, 255])),
              network: ChainRegistry.defaultNetwork),
          isNull);
      expect(
          PayloadDecoder.decode(
              hexOf(withSigningTail(bytes.sublist(0, bytes.length - 1))),
              network: ChainRegistry.defaultNetwork),
          isNull);
    }
  });
  test('新增机构载荷经真实原生签名覆盖全部字节，篡改拒绝', () {
    final fixture =
        jsonDecode(File('test/signing/call.json').readAsStringSync())
            as Map<String, dynamic>;
    // 公开的全零合成测试向量，不引用任何用户钱包或持久密钥。 / Public all-zero synthetic test vectors do not refer to any user wallets or persistent keys.
    final vector = Uint8List(32);
    try {
      final publicKey = NativeSr25519.publicKeyOf(vector);
      for (final row in (fixture['institution_extensions'] as List)
          .cast<Map<String, dynamic>>()) {
        final payload = withSigningTail(
            bytesFromHex(row['expected_call_data_hex'] as String));
        expect(payload.length, lessThan(256));
        expect(
            PayloadDecoder.decode(hexOf(payload),
                network: ChainRegistry.defaultNetwork),
            isNotNull);
        final signature = NativeSr25519.sign(vector, payload);
        expect(NativeSr25519.verify(publicKey, signature, payload), isTrue);
        final changed = Uint8List.fromList(payload);
        changed[bytesFromHex(row['expected_call_data_hex'] as String).length -
            1] ^= 1;
        expect(NativeSr25519.verify(publicKey, signature, changed), isFalse);
      }
    } finally {
      vector.fillRange(0, vector.length, 0);
    }
  });
  test('政策拒绝空权限、零阈值、错误操作和动作混淆', () {
    final cid = 'LN001-CGOV0-944805165-2026';
    List<int> policy(
            {int operation = 0, int threshold = 2, bool empty = false}) =>
        [
          30,
          11,
          ...compactVec(cid),
          4,
          ...compactVec('R_POLICY'),
          if (empty)
            0
          else ...[4, ...compactVec('multisig'), ...u32Le(0), operation],
          1,
          ...u32Le(threshold),
          ...compactVec('R_GOV'),
          ...List<int>.filled(32, 9)
        ];
    for (final call in [
      policy(empty: true),
      policy(threshold: 0),
      policy(operation: 2)
    ]) {
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(call)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    }
    expect(
        PayloadDecoder.decode(hexOf(withSigningTail(policy())),
            expectedAction: 'propose_private_institution_policy',
            network: ChainRegistry.defaultNetwork),
        isNull);
  });

  group('PayloadDecoder', () {
    test('节点部署格式2审阅实际平台版本哈希并拒绝旧格式及坏字节', () {
      List<int> nodePayload(String version, {String platform = 'arm64'}) =>
          <int>[
            2,
            ...'citizenchain'.codeUnits,
            1,
            7,
            ...'node-01'.codeUnits,
            10,
            ...'192.0.2.10'.codeUnits,
            utf8.encode(platform).length,
            ...utf8.encode(platform),
            utf8.encode(version).length,
            ...utf8.encode(version),
            ...List<int>.filled(32, 0x22),
            ...'123456789'.codeUnits,
            ...u64Le(1800000000),
            ...List<int>.filled(32, 0x33),
          ];
      final payload = nodePayload('1.0.0');
      final decoded = PayloadDecoder.decode(hexOf(payload),
          expectedAction: 'node_deploy', network: ChainRegistry.defaultNetwork);
      expect(decoded?.action, 'node_deploy');
      expect(decoded?.fields['deployment_kind'], '权威节点');
      expect(decoded?.fields['node_id'], 'node-01');
      expect(decoded?.fields['server_ip'], '192.0.2.10');
      expect(decoded?.fields['platform'], 'arm64');
      expect(decoded?.fields['version'], '1.0.0');
      expect(decoded?.fields.containsKey('source_sha'), isFalse);
      expect(decoded?.fields.containsKey('version_tag'), isFalse);
      expect(decoded?.fields['task_id'], '123456789');
      expect(decoded?.summary, '授权部署 权威节点 node-01 到 192.0.2.10');
      expect(
          PayloadDecoder.decode(hexOf(payload),
              network: ChainRegistry.defaultNetwork),
          isNull);
      final stake = List<int>.from(payload)..[13] = 2;
      expect(
        PayloadDecoder.decode(hexOf(stake),
                expectedAction: 'node_deploy',
                network: ChainRegistry.defaultNetwork)
            ?.fields['deployment_kind'],
        '权益节点',
      );
      for (final invalid in [
        [...payload, 0],
        payload.sublist(0, payload.length - 1),
        List<int>.from(payload)..[0] = 1,
        List<int>.from(payload)..[1] = 'x'.codeUnitAt(0),
        List<int>.from(payload)..[13] = 3,
        List<int>.from(payload)..[15] = 45,
        List<int>.from(payload)..[31] = 0xff,
        [
          ...payload.sublist(0, payload.length - 32),
          ...List<int>.filled(32, 0),
        ],
      ]) {
        expect(
          PayloadDecoder.decode(hexOf(invalid),
              expectedAction: 'node_deploy',
              network: ChainRegistry.defaultNetwork),
          isNull,
        );
      }
      for (final version in [
        '1.0.0',
        '1:2.0-1',
        '1.0.0-beta',
        '安装包版本',
        'v' * 255,
      ]) {
        expect(
          PayloadDecoder.decode(hexOf(nodePayload(version)),
                  expectedAction: 'node_deploy',
                  network: ChainRegistry.defaultNetwork)
              ?.fields['version'],
          version,
        );
      }
      for (final version in ['', '1.0\n', 'v' * 256]) {
        expect(
          PayloadDecoder.decode(hexOf(nodePayload(version)),
              expectedAction: 'node_deploy',
              network: ChainRegistry.defaultNetwork),
          isNull,
        );
      }
      for (final platform in ['', 'arm 64', 'a' * 33]) {
        expect(
          PayloadDecoder.decode(hexOf(nodePayload('1.0.0', platform: platform)),
              expectedAction: 'node_deploy',
              network: ChainRegistry.defaultNetwork),
          isNull,
        );
      }
    });
    // 发布授权必须按链端定义完整消费所有 SCALE 字段；同时覆盖 action 绑定与尾字节拒绝， / The release authorization must completely consume all SCALE fields according to the chain-end definition; at the same time, the action binding and tail byte rejection must be overwritten.
    // 防止钱包把其它动作或带有未解释附加数据的载荷展示成可签名发布请求。 / Prevent the wallet from displaying other actions or loads with unexplained additional data as signature release requests.
    test('生产发布授权严格绑定产品端并拒绝错误标识与尾字节', () {
      const expiresAt = 1900000000;
      // 中文注释：发布授权中的 platform 是产品端身份；已登记产品端组合 / Chinese annotation: The platform in the release authorization is the product-side identity; the product-side combination has been registered
      // 必须逐一进入同一解码路径，任何旧标识或交叉组合都在冷钱包拒绝。 / You must enter the same decoding path one by one, and any old identification or cross-combination is rejected in the cold wallet.
      List<int> publishPayload(
        String product,
        String platform, {
        String? previous,
        bool omitCitizenserveConfig = false,
        int configByte = 0x44,
      }) {
        const versionTag = '1.2.3';
        return <int>[
          ...compactVec(product),
          ...compactVec(platform),
          ...compactVec(versionTag),
          ...List<int>.filled(20, 0x11),
          ...List<int>.filled(32, 0x22),
          if (product == 'citizenserve' && !omitCitizenserveConfig)
            ...List<int>.filled(32, configByte),
          ...compactVec(previous ?? 'deployment-previous'),
          ...u64Le(expiresAt),
          ...List<int>.filled(32, 0x33),
        ];
      }

      const validProductPlatforms = <String, List<String>>{
        'citizenapp': ['ios', 'android'],
        'citizenserve': ['cloudflare'],
        'citizenweb': ['web'],
        'tuyulove': ['ios', 'android'],
        'tuyuserve': ['cloudflare'],
        'tuyuweb': ['web'],
        'tuyubooking': ['macos', 'linux', 'windows'],
      };
      const productNamesZh = <String, String>{
        'citizenapp': '公民',
        'citizenserve': '公民服务端',
        'citizenweb': '公民官网',
        'tuyulove': '途遇',
        'tuyuserve': '途遇服务端',
        'tuyuweb': '途遇官网',
        'tuyubooking': '途遇商家端',
      };
      const platformNames = <String, String>{
        'ios': 'iOS',
        'android': 'Android',
        'cloudflare': 'Cloudflare',
        'web': 'Web',
        'macos': 'macOS',
        'linux': 'Linux',
        'windows': 'Windows',
      };
      for (final productEntry in validProductPlatforms.entries) {
        for (final platform in productEntry.value) {
          final payload = publishPayload(productEntry.key, platform);
          final action = productEntry.key == 'citizenserve'
              ? 'citizenserve_cloudflare_publish'
              : 'publish';
          final decoded = PayloadDecoder.decode(hexOf(payload),
              expectedAction: action, network: ChainRegistry.defaultNetwork);
          expect(decoded?.action, action);
          expect(decoded?.fields['product_id'], productEntry.key);
          expect(decoded?.fields['platform'], platform);
          expect(decoded?.fields['source_sha'], '0x${'11' * 20}');
          expect(decoded?.fields['artifact_sha256'], '0x${'22' * 32}');
          if (productEntry.key == 'citizenserve') {
            expect(decoded?.fields['config_sha256'], '0x${'44' * 32}');
          } else {
            expect(decoded?.fields.containsKey('config_sha256'), isFalse);
          }
          expect(decoded?.fields['expires_at'], '$expiresAt');
          expect(
            decoded?.summary,
            '授权发布 ${productNamesZh[productEntry.key]} '
            '1.2.3 到 ${platformNames[platform]}',
          );
        }
      }

      const invalidProductPlatforms = <(String, String)>[
        // 钱包自身两端已取消独立发布冷签，完整的旧请求也必须拒绝。 / The independent release of cold signatures has been canceled at both ends of the wallet itself, and the complete old request must also be rejected.
        ('citizenwallet', 'ios'),
        ('citizenwallet', 'android'),
        ('citizenweb', 'cloudflare'),
        ('citizenserve', 'web'),
        ('tuyulove', 'web'),
        ('tuyuserve', 'web'),
        ('tuyuweb', 'cloudflare'),
        ('tuyubooking', 'android'),
        ('tuyuservice', 'cloudflare'),
        ('tuyu-mobile', 'ios'),
        ('tuyu-service', 'cloudflare'),
        ('tuyu-merchant', 'macos'),
      ];
      for (final invalid in invalidProductPlatforms) {
        expect(
          PayloadDecoder.decode(hexOf(publishPayload(invalid.$1, invalid.$2)),
              expectedAction: 'publish', network: ChainRegistry.defaultNetwork),
          isNull,
        );
      }

      final payload = publishPayload('citizenweb', 'web');
      expect(
        PayloadDecoder.decode(
            hexOf(
              publishPayload(
                'citizenserve',
                'cloudflare',
                omitCitizenserveConfig: true,
              ),
            ),
            expectedAction: 'citizenserve_cloudflare_publish',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
        PayloadDecoder.decode(
            hexOf(publishPayload('citizenserve', 'cloudflare', configByte: 0)),
            expectedAction: 'citizenserve_cloudflare_publish',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
        PayloadDecoder.decode(
            hexOf(publishPayload('citizenserve', 'cloudflare', previous: '')),
            expectedAction: 'citizenserve_cloudflare_publish',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
        PayloadDecoder.decode(
            hexOf(publishPayload('citizenserve', 'cloudflare')),
            expectedAction: 'publish',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
        PayloadDecoder.decode(hexOf(publishPayload('citizenweb', 'web')),
            expectedAction: 'citizenserve_cloudflare_publish',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
        PayloadDecoder.decode(
            hexOf(publishPayload('citizenweb', 'web', previous: '')),
            expectedAction: 'publish',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
          PayloadDecoder.decode(hexOf(payload),
              network: ChainRegistry.defaultNetwork),
          isNull);
      expect(
        PayloadDecoder.decode(hexOf([...payload, 0]),
            expectedAction: 'publish', network: ChainRegistry.defaultNetwork),
        isNull,
      );
    });

    test('默认账户切换只在明确动作下严格解码完整账户顺序', () {
      final payload = <int>[
        ...List<int>.filled(32, 0x11),
        ...List<int>.filled(32, 0xaa),
        ...compactU32(3),
        ...List<int>.filled(32, 0xbb),
        ...List<int>.filled(32, 0xaa),
        ...List<int>.filled(32, 0xcc),
        ...u64Le(1900000000),
        ...List<int>.filled(16, 0xdd),
      ];

      final decoded = PayloadDecoder.decode(hexOf(payload),
          expectedAction: 'switch_default_account',
          network: ChainRegistry.defaultNetwork);

      expect(decoded?.action, 'switch_default_account');
      expect(decoded?.fields['genesis_hash'], '0x${'11' * 32}');
      expect(decoded?.fields['current_default_account_id'], '0x${'aa' * 32}');
      expect(decoded?.fields['new_default_account_id'], '0x${'bb' * 32}');
      expect(decoded?.fields['account_count'], '3');
      expect(decoded?.fields['expires_at'], '1900000000');
      expect(
        PayloadDecoder.decode(hexOf(payload),
            network: ChainRegistry.defaultNetwork),
        isNull,
        reason: '无 QR 动作上下文时禁止按结构猜测本机授权',
      );

      final duplicate = List<int>.from(payload)
        ..setRange(64 + 1 + 64, 64 + 1 + 96, List<int>.filled(32, 0xaa));
      expect(
        PayloadDecoder.decode(hexOf(duplicate),
            expectedAction: 'switch_default_account',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
    });

    test('MLS设备登记只接受动作13下的规范32字节公钥和完整载荷', () {
      const cid = 'CN220-CTZN2-198805200-2026';
      final accountId = '0x${'11' * 32}';
      final publicKey = '0x${'ab' * 32}';
      List<int> payloadFor(String key, {int revision = 3}) => <int>[
            ...compactVec(cid),
            ...u64Le(revision),
            ...compactVec(accountId),
            ...compactVec(key),
            ...u64Le(1700000000123),
          ];
      final payload = payloadFor(publicKey);
      final decoded = PayloadDecoder.decode(hexOf(payload),
          expectedAction: 'mls_device_bind',
          network: ChainRegistry.defaultNetwork);
      expect(decoded?.action, 'mls_device_bind');
      expect(decoded?.fields['cid_number'], cid);
      expect(decoded?.fields['binding_revision'], '3');
      expect(decoded?.fields['account_id'], accountId);
      expect(decoded?.fields['public_key'], publicKey);
      expect(decoded?.fields['issued_at'], '1700000000123');
      expect(
          PayloadDecoder.decode(hexOf(payload),
              network: ChainRegistry.defaultNetwork),
          isNull);
      for (final key in [
        '04${'ab' * 64}',
        '0x${'ab' * 31}',
        '0x${'ab' * 33}',
        '0x${'AB' * 32}',
        '0X${'ab' * 32}',
        '0x${'gg' * 32}',
      ]) {
        expect(
          PayloadDecoder.decode(hexOf(payloadFor(key)),
              expectedAction: 'mls_device_bind',
              network: ChainRegistry.defaultNetwork),
          isNull,
        );
      }
      expect(
        PayloadDecoder.decode(hexOf(payloadFor(publicKey, revision: 0)),
            expectedAction: 'mls_device_bind',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
        PayloadDecoder.decode(hexOf([...payload, 0]),
            expectedAction: 'mls_device_bind',
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
    });

    test('decodes transfer_with_remark (pallet=4 call=0)', () {
      final dest = ReferenceKeyring.sr25519.fromSeed(Uint8List(32));
      dest.cc58Format = 2027;
      final destBytes = dest.bytes().toList();
      const remark = '中华联邦创世';

      final payload = Uint8List.fromList([
        0x04,
        0x00,
        ...destBytes,
        ...u128LeForTest(BigInt.from(23400)),
        ...compactVec(remark),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'transfer');
      expect(decoded.fields['amount_yuan'], '234.00 元');
      expect(
        decoded.fields['recipient_account_id'],
        '0x${hexLower(destBytes)}',
      );
      expect(decoded.fields['remark'], remark);
    });

    // Phase 3(2026-04-22)「投票引擎统一入口整改」: / Phase 3 (2026-04-22) "Unified Entrance Rectification of Voting Engine":
    // 所有业务 pallet 的 vote_X 已物理删除，机构岗位选民/个人多签管理员统一走 / The vote_X of all business pallets has been physically deleted, and institutional post voters/individual multi-sign administrators will go uniformly.
    // InternalVote::cast(20.0)。

    test('decodes internal_vote (pallet=20 call=0) approve=true', () {
      // 布局：模块0x14、调用0、小端u128提案编号42、个人主体标记0，以及值为true的赞成标记。 / [0x14, 0x00, u128_le proposal_id=42, Personal=0, bool approve=true]
      final payload = Uint8List.fromList([
        0x14, 0x00,
        ...u128LeForTest(BigInt.parse("42")),
        0, // InternalVoteTicketClaim::Personal
        1, // 赞成标记为true。 / approve = true
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'internal_vote');
      expect(decoded.fields['proposal_id'], '42');
      expect(decoded.fields['approve'], 'true');
      expect(decoded.summary, contains('赞成'));
    });

    test('decodes internal_vote (pallet=20 call=0) approve=false', () {
      final payload = Uint8List.fromList([
        0x14,
        0x00,
        ...u128LeForTest(BigInt.parse("7")),
        0,
        0, // 赞成标记为false。 / approve = false
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded!.action, 'internal_vote');
      expect(decoded.fields['approve'], 'false');
      expect(decoded.summary, contains('反对'));
    });

    test('decodes joint_vote (pallet=21 call=0)', () {
      // JointVote.cast_admin = pallet 21 / call 0，投票席位由机构 CID + 岗位码标识。 / JointVote.cast_admin = pallet 21 / call 0, the voting seat is marked by the institution CID + post code.
      final payload = Uint8List.fromList([
        0x15,
        0x00,
        ...u128LeForTest(BigInt.parse("7")),
        ...compactVec(nrcActorCid),
        ...compactVec('COMMITTEE_MEMBER'),
        0,
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'joint_vote');
      expect(decoded.fields['proposal_id'], '7');
      expect(decoded.fields['cid_number'], nrcActorCid);
      expect(decoded.fields['voter_role_code'], 'COMMITTEE_MEMBER');
      expect(decoded.fields['approve'], 'false');
      expect(decoded.summary, contains('反对'));
    });

    test('decodes cast_referendum (pallet=21 call=1)', () {
      // JointVote.cast_referendum = pallet 21 / call 1,链端按账户读取公民身份。 / JointVote.cast_referendum = pallet 21 / call 1, the chain end reads citizenship by account.
      final payload = Uint8List.fromList([
        0x15, 0x01,
        ...u128LeForTest(BigInt.parse("99")),
        1, // 赞成标记为true。 / approve = true
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'cast_referendum');
      expect(decoded.fields['proposal_id'], '99');
      expect(decoded.fields['approve'], 'true');
    });

    test('JointVote 保留 call 2 空洞并拒绝旧载荷', () {
      final payload = Uint8List.fromList([
        0x15, 0x02,
        ...compactVec(nrcActorCid),
        2, // PopulationScope::City
        ...compactVec('GZ'),
        ...compactVec('001'),
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNull);
    });

    test('decodes ElectionVote 公民普选完整候选主体 (22.2)', () {
      final candidateWallet = List<int>.generate(32, (index) => index + 1);
      final payload = Uint8List.fromList([
        0x16,
        0x02,
        ...u128LeForTest(BigInt.from(101)),
        ...compactVec('GD-CTZN1-8F3A2B'),
        ...candidateWallet,
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'cast_popular_vote');
      expect(decoded.fields['proposal_id'], '101');
      expect(decoded.fields['cid_number'], 'GD-CTZN1-8F3A2B');
      expect(decoded.fields['account_id'], '0x${hexLower(candidateWallet)}');
    });

    test('decodes ElectionVote 机构岗位互选完整候选主体 (22.3)', () {
      final candidateWallet = List<int>.filled(32, 0x35);
      final payload = Uint8List.fromList([
        0x16,
        0x03,
        ...u128LeForTest(BigInt.from(102)),
        ...compactVec('COMMITTEE_MEMBER'),
        ...compactVec('GD-CTZN1-8F3A2B'),
        ...candidateWallet,
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'cast_mutual_vote');
      expect(decoded.fields['proposal_id'], '102');
      expect(decoded.fields['voter_role_code'], 'COMMITTEE_MEMBER');
      expect(decoded.fields['cid_number'], 'GD-CTZN1-8F3A2B');
      expect(decoded.fields['account_id'], '0x${hexLower(candidateWallet)}');
    });

    test('ElectionVote 拒绝旧裸钱包候选、CID 截断和尾随字段', () {
      final wallet = List<int>.filled(32, 0x22);
      final oldWalletOnly = Uint8List.fromList([
        0x16,
        0x02,
        ...u128LeForTest(BigInt.from(103)),
        ...wallet,
      ]);
      final trailing = Uint8List.fromList([
        0x16,
        0x02,
        ...u128LeForTest(BigInt.from(103)),
        ...compactVec('GD-CTZN1-8F3A2B'),
        ...wallet,
        0,
      ]);

      expect(
        PayloadDecoder.decode(hexOf(withSigningTail(oldWalletOnly)),
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(trailing)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    group('OnchainIssue(23) strict SCALE decode', () {
      final executionAccount = List<int>.generate(32, (i) => i + 1);
      final fromAccount = List<int>.filled(32, 0x31);
      final toAccount = List<int>.filled(32, 0x42);
      final reasonHash = List<int>.generate(32, (i) => 0xa0 + i);

      List<int> assetHeader(int callIndex, int assetId) => [
            0x17,
            callIndex,
            ...compactVec(registryActorCid),
            ...compactVec('ASSET_OPERATOR'),
            ...u32Le(assetId),
          ];

      test('QR action codes are the unique pallet 23 call codes', () {
        expect(QrActions.proposeAssetIssue, 0x1700);
        expect(QrActions.proposeAssetMint, 0x1701);
        expect(QrActions.proposeAssetBurn, 0x1702);
        expect(QrActions.proposeAssetClose, 0x1703);
        expect(QrActions.proposeAssetTransfer, 0x1704);
        expect(QrActions.proposeMonitorFreeze, 0x170a);
        expect(QrActions.proposeMonitorUnfreeze, 0x170b);
        expect(QrActions.proposeMonitorConfiscate, 0x170c);
        expect(QrActions.proposeMonitorForceTransfer, 0x170d);
        expect(QrActions.proposeMonitorForceClose, 0x170e);
      });

      test('call 0 decodes actor CID and execution account in exact order', () {
        final callData = <int>[
          0x17,
          0x00,
          ...compactVec(registryActorCid),
          ...compactVec('ASSET_OPERATOR'),
          ...executionAccount,
          0, // AssetClass::Plain
          ...compactVec('公民测试资产'),
          ...compactVec('CTA'),
          ...compactVec('严格 SCALE 布局测试'),
          8,
          ...u128LeForTest(BigInt.from(123456789)),
        ];
        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
            network: ChainRegistry.defaultNetwork);

        expect(decoded, isNotNull);
        expect(decoded!.action, 'propose_asset_issue');
        expect(decoded.fields['actor_cid_number'], registryActorCid);
        expect(decoded.fields['actor_role_code'], 'ASSET_OPERATOR');
        expect(
          decoded.fields['execution_account_id'],
          '0x${hexLower(executionAccount)}',
        );
        expect(decoded.fields['asset_class'], 'Plain');
        expect(decoded.fields['asset_name'], '公民测试资产');
        expect(decoded.fields['asset_symbol'], 'CTA');
        expect(decoded.fields['asset_description'], '严格 SCALE 布局测试');
        expect(decoded.fields['decimals'], '8');
        expect(decoded.fields['initial_supply_raw'], '123456789');
        expect(
          QrActions.fromDecodedAction(decoded.action),
          QrActions.proposeAssetIssue,
        );
      });

      test('calls 1..4 decode every business field', () {
        final cases = <({
          List<int> callData,
          String action,
          int qrAction,
          Map<String, String> expected,
        })>[
          (
            callData: [
              ...assetHeader(1, 7),
              ...toAccount,
              ...u128LeForTest(BigInt.from(101)),
            ],
            action: 'propose_asset_mint',
            qrAction: QrActions.proposeAssetMint,
            expected: {
              'asset_id': '7',
              'recipient_account_id': '0x${hexLower(toAccount)}',
              'amount_raw': '101',
            },
          ),
          (
            callData: [
              ...assetHeader(2, 8),
              ...fromAccount,
              ...u128LeForTest(BigInt.from(202)),
            ],
            action: 'propose_asset_burn',
            qrAction: QrActions.proposeAssetBurn,
            expected: {
              'asset_id': '8',
              'sender_account_id': '0x${hexLower(fromAccount)}',
              'amount_raw': '202',
            },
          ),
          (
            callData: [...assetHeader(3, 9)],
            action: 'propose_asset_close',
            qrAction: QrActions.proposeAssetClose,
            expected: {'asset_id': '9'},
          ),
          (
            callData: [
              ...assetHeader(4, 10),
              ...fromAccount,
              ...toAccount,
              ...u128LeForTest(BigInt.from(303)),
            ],
            action: 'propose_asset_transfer',
            qrAction: QrActions.proposeAssetTransfer,
            expected: {
              'asset_id': '10',
              'sender_account_id': '0x${hexLower(fromAccount)}',
              'recipient_account_id': '0x${hexLower(toAccount)}',
              'amount_raw': '303',
            },
          ),
        ];

        for (final item in cases) {
          final decoded = PayloadDecoder.decode(
              hexOf(withSigningTail(item.callData)),
              network: ChainRegistry.defaultNetwork);
          expect(decoded, isNotNull, reason: item.action);
          expect(decoded!.action, item.action);
          expect(decoded.fields['actor_cid_number'], registryActorCid);
          expect(decoded.fields['actor_role_code'], 'ASSET_OPERATOR');
          for (final field in item.expected.entries) {
            expect(decoded.fields[field.key], field.value, reason: item.action);
          }
          expect(QrActions.fromDecodedAction(item.action), item.qrAction);
        }
      });

      test('calls 10..14 decode every monitor field', () {
        final cases = <({
          List<int> callData,
          String action,
          int qrAction,
          Map<String, String> expected,
        })>[
          (
            callData: [...assetHeader(10, 11), ...toAccount, ...reasonHash],
            action: 'propose_monitor_freeze',
            qrAction: QrActions.proposeMonitorFreeze,
            expected: {
              'asset_id': '11',
              'account_id': '0x${hexLower(toAccount)}',
            },
          ),
          (
            callData: [...assetHeader(11, 12), ...toAccount, ...reasonHash],
            action: 'propose_monitor_unfreeze',
            qrAction: QrActions.proposeMonitorUnfreeze,
            expected: {
              'asset_id': '12',
              'account_id': '0x${hexLower(toAccount)}',
            },
          ),
          (
            callData: [
              ...assetHeader(12, 13),
              ...toAccount,
              ...u128LeForTest(BigInt.from(404)),
              ...reasonHash,
            ],
            action: 'propose_monitor_confiscate',
            qrAction: QrActions.proposeMonitorConfiscate,
            expected: {
              'asset_id': '13',
              'account_id': '0x${hexLower(toAccount)}',
              'amount_raw': '404',
            },
          ),
          (
            callData: [
              ...assetHeader(13, 14),
              ...fromAccount,
              ...toAccount,
              ...u128LeForTest(BigInt.from(505)),
              ...reasonHash,
            ],
            action: 'propose_monitor_force_transfer',
            qrAction: QrActions.proposeMonitorForceTransfer,
            expected: {
              'asset_id': '14',
              'sender_account_id': '0x${hexLower(fromAccount)}',
              'recipient_account_id': '0x${hexLower(toAccount)}',
              'amount_raw': '505',
            },
          ),
          (
            callData: [...assetHeader(14, 15), ...reasonHash],
            action: 'propose_monitor_force_close',
            qrAction: QrActions.proposeMonitorForceClose,
            expected: {'asset_id': '15'},
          ),
        ];

        for (final item in cases) {
          final decoded = PayloadDecoder.decode(
              hexOf(withSigningTail(item.callData)),
              network: ChainRegistry.defaultNetwork);
          expect(decoded, isNotNull, reason: item.action);
          expect(decoded!.action, item.action);
          expect(decoded.fields['actor_cid_number'], registryActorCid);
          expect(decoded.fields['actor_role_code'], 'ASSET_OPERATOR');
          expect(decoded.fields['reason_hash'], '0x${hexLower(reasonHash)}');
          for (final field in item.expected.entries) {
            expect(decoded.fields[field.key], field.value, reason: item.action);
          }
          expect(QrActions.fromDecodedAction(item.action), item.qrAction);
        }
      });

      test(
        'rejects truncated, trailing, invalid enum and AccountId-only layouts',
        () {
          final validIssue = <int>[
            0x17,
            0,
            ...compactVec(registryActorCid),
            ...compactVec('ASSET_OPERATOR'),
            ...executionAccount,
            0,
            ...compactVec('资产'),
            ...compactVec('ASSET'),
            ...compactVec('说明'),
            8,
            ...u128LeForTest(BigInt.one),
          ];
          final truncated = validIssue.sublist(0, validIssue.length - 1);
          final trailing = [...validIssue, 0xff];
          final invalidClass = [...validIssue]..[2 +
              compactVec(registryActorCid).length +
              compactVec('ASSET_OPERATOR').length +
              32] = 2;
          final accountIdOnly = <int>[
            0x17,
            0,
            ...executionAccount,
            0,
            ...compactVec('资产'),
            ...compactVec('ASSET'),
            ...compactVec('说明'),
            8,
            ...u128LeForTest(BigInt.one),
          ];

          for (final rejected in [
            truncated,
            trailing,
            invalidClass,
            accountIdOnly,
          ]) {
            expect(
              PayloadDecoder.decode(hexOf(withSigningTail(rejected)),
                  network: ChainRegistry.defaultNetwork),
              isNull,
            );
          }
        },
      );
    });

    test('decodes raw citizen identity payload', () {
      final wallet = List<int>.generate(32, (i) => i + 1);
      final payload = citizenIdentityAuthorizationForTest(
        citizenIdentityPayloadForTest(wallet),
      );
      final decoded = PayloadDecoder.decode(hexOf(payload),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'citizen_identity');
      expect(decoded.fields['cid_number'], 'CTZN-430100-0001');
      expect(decoded.fields['account_id'], '0x${hexLower(wallet)}');
      expect(decoded.reviewFields['residence'], '43 / 0100 / 001');
    });

    test('decodes raw candidate citizen identity payload', () {
      final wallet = List<int>.generate(32, (i) => i + 1);
      final payload = citizenIdentityAuthorizationForTest(
        candidateIdentityPayloadForTest(wallet),
      );
      final decoded = PayloadDecoder.decode(hexOf(payload),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'citizen_candidate_identity');
      expect(decoded.fields['cid_number'], 'CTZN-430100-0001');
      expect(decoded.fields['account_id'], '0x${hexLower(wallet)}');
      expect(decoded.reviewFields['identity_level'], '参选身份');
      expect(decoded.reviewFields['birth_place'], '43 / 0100 / 002');
      expect(decoded.reviewFields['family_name'], '测');
      expect(decoded.reviewFields['given_name'], '试公民');
      expect(decoded.reviewFields['citizen_sex'], '女');
      expect(decoded.fields['birth_date'], '20260630');
      expect(decoded.reviewFields['birth_date'], '2026-06-30');
    });

    test('decodes register_voting_identity raw call data', () {
      final wallet = List<int>.generate(32, (i) => i + 1);
      final payload = citizenIdentityPayloadForTest(wallet);
      final callData = [
        0x0a,
        0x00,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...payload,
        ...identityAuthorizationTailForTest(),
        ...compactU32(64),
        ...List<int>.filled(64, 0xaa),
      ];

      final decoded = PayloadDecoder.decode(hexOf(callData),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'register_voting_identity');
      expect(decoded.fields['actor_cid_number'], registryActorCid);
      expect(decoded.fields['account_id'], '0x${hexLower(wallet)}');
      expect(decoded.summary, contains('CTZN-430100-0001'));
    });

    test('decodes register_voting_identity with signing tail', () {
      final wallet = List<int>.generate(32, (i) => i + 1);
      final payload = citizenIdentityPayloadForTest(wallet);
      final callData = [
        0x0a,
        0x00,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...payload,
        ...identityAuthorizationTailForTest(),
        ...compactU32(64),
        ...List<int>.filled(64, 0xaa),
      ];

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'register_voting_identity');
      expect(decoded.reviewFields['actor_cid_number'], registryActorCid);
    });

    test('decodes upgrade_to_candidate_identity raw call data', () {
      final wallet = List<int>.generate(32, (i) => i + 1);
      final payload = candidateIdentityPayloadForTest(wallet);
      final callData = [
        0x0a,
        0x01,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...payload,
        ...identityAuthorizationTailForTest(),
        ...compactU32(64),
        ...List<int>.filled(64, 0xaa),
      ];

      final decoded = PayloadDecoder.decode(hexOf(callData),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'upgrade_to_candidate_identity');
      expect(decoded.fields['actor_cid_number'], registryActorCid);
      expect(decoded.fields['account_id'], '0x${hexLower(wallet)}');
      expect(decoded.reviewFields['identity_level'], '参选身份');
      expect(decoded.reviewFields['family_name'], '测');
      expect(decoded.reviewFields['given_name'], '试公民');
      expect(decoded.fields['birth_date'], '20260630');
      expect(decoded.reviewFields['birth_date'], '2026-06-30');
    });

    test(
      'decodes update identity calls and revoke_identity with actor CID',
      () {
        final wallet = List<int>.generate(32, (i) => i + 1);
        final votingCall = [
          0x0a,
          0x02,
          ...compactVec(registryActorCid),
          ...compactVec('REGISTRAR'),
          ...citizenIdentityPayloadForTest(wallet),
          ...identityAuthorizationTailForTest(),
          ...compactU32(64),
          ...List<int>.filled(64, 0xaa),
        ];
        final candidateCall = [
          0x0a,
          0x03,
          ...compactVec(registryActorCid),
          ...compactVec('REGISTRAR'),
          ...candidateIdentityPayloadForTest(wallet),
          ...identityAuthorizationTailForTest(),
          ...compactU32(64),
          ...List<int>.filled(64, 0xbb),
        ];
        final revokeCall = [
          0x0a,
          0x04,
          ...compactVec(registryActorCid),
          ...compactVec('REGISTRAR'),
          ...compactVec('CTZN-430100-0001'),
        ];
        expect(
          PayloadDecoder.decode(hexOf(withSigningTail(votingCall)),
                  network: ChainRegistry.defaultNetwork)
              ?.action,
          'update_voting_identity',
        );
        expect(
          PayloadDecoder.decode(hexOf(withSigningTail(candidateCall)),
                  network: ChainRegistry.defaultNetwork)
              ?.action,
          'update_candidate_identity',
        );
        final revoke = PayloadDecoder.decode(hexOf(withSigningTail(revokeCall)),
            network: ChainRegistry.defaultNetwork);
        expect(revoke?.action, 'revoke_identity');
        expect(revoke?.fields['actor_cid_number'], registryActorCid);
      },
    );

    test('严格解码首次绑定/换绑授权模板并原位填入账户', () {
      const cid = 'CTZN-430100-0001';
      final occupyTemplate = Uint8List.fromList([
        ...List<int>.filled(32, 0x44),
        ...compactVec(cid),
        ...List<int>.filled(32, 0),
        ...u64Le(0),
        ...u64Le(1800000000),
      ]);
      final occupy = PayloadDecoder.readCidOccupyAuthorizationTemplate(
        occupyTemplate,
      );
      expect(occupy?.cidNumber, cid);
      expect(occupy?.expectedBindingRevision, 0);
      expect(occupy?.expiresAt, 1800000000);
      final selectedAccount = Uint8List.fromList(List<int>.filled(32, 0xaa));
      final materialized = occupy?.materialize(selectedAccount);
      expect(materialized, isNotNull);
      expect(
        materialized!.sublist(
          32 + compactVec(cid).length,
          32 + compactVec(cid).length + 32,
        ),
        selectedAccount,
      );

      final rebindTemplate = Uint8List.fromList([
        ...List<int>.filled(32, 0x44),
        ...compactVec(cid),
        ...List<int>.filled(32, 0x55),
        ...List<int>.filled(32, 0),
        ...u64Le(7),
        ...u64Le(1800000000),
      ]);
      final rebind = PayloadDecoder.readCidRebindAuthorizationTemplate(
        rebindTemplate,
      );
      expect(rebind?.currentAccountId, '0x${'55' * 32}');
      expect(rebind?.expectedBindingRevision, 7);
      expect(rebind?.materialize(selectedAccount), isNotNull);
      expect(
        rebind?.materialize(Uint8List.fromList(List<int>.filled(32, 0x55))),
        isNull,
      );

      // 非零账户槽、尾字节和错误 revision 都必须 fail-closed。 / Non-zero account slots, tail bytes and error revision must fail-closed.
      final nonZeroSlot = Uint8List.fromList(occupyTemplate)
        ..[32 + compactVec(cid).length] = 1;
      expect(
        PayloadDecoder.readCidOccupyAuthorizationTemplate(nonZeroSlot),
        isNull,
      );
      expect(
        PayloadDecoder.readCidOccupyAuthorizationTemplate(
          Uint8List.fromList([...occupyTemplate, 0xff]),
        ),
        isNull,
      );
      final zeroRevisionRebind = Uint8List.fromList(rebindTemplate);
      final revisionOffset = 32 + compactVec(cid).length + 32 + 32;
      zeroRevisionRebind.setRange(
        revisionOffset,
        revisionOffset + 8,
        List<int>.filled(8, 0),
      );
      expect(
        PayloadDecoder.readCidRebindAuthorizationTemplate(zeroRevisionRebind),
        isNull,
      );

      // CID 最大 32 字节，只允许单字节 Compact(mode 0)；等值的 mode 1 / CID up to 32 bytes, only single-byte Compact(mode 0); equivalent mode 1
      // 非规范编码也必须拒绝，避免同一授权语义出现多种可签字节。 / Non-standard coding must also be rejected to avoid multiple signature sections in the same authorization semantics.
      final nonCanonicalCompact = Uint8List.fromList([
        ...occupyTemplate.sublist(0, 32),
        (cid.length << 2) | 1,
        0,
        ...occupyTemplate.sublist(33),
      ]);
      expect(
        PayloadDecoder.readCidOccupyAuthorizationTemplate(nonCanonicalCompact),
        isNull,
      );
      final nonCanonicalRebindCompact = Uint8List.fromList([
        ...rebindTemplate.sublist(0, 32),
        (cid.length << 2) | 1,
        0,
        ...rebindTemplate.sublist(33),
      ]);
      expect(
        PayloadDecoder.readCidRebindAuthorizationTemplate(
          nonCanonicalRebindCompact,
        ),
        isNull,
      );
    });

    test('decodes occupy_cid raw call data (pallet=10 call=6, 占即绑)', () {
      final accountId = List<int>.filled(32, 0xbb);
      final signature = List<int>.filled(64, 0xcc);
      final callData = [
        0x0a,
        0x06,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...compactVec('CTZN-430100-0001'),
        ...accountId,
        ...List<int>.filled(32, 0x44),
        ...List<int>.filled(32, 0x55),
        ...u64Le(1800000000),
        for (var index = 0; index < 3; index++) ...[
          ...compactU32(64), ...signature,
        ],
      ];

      final decoded = PayloadDecoder.decode(hexOf(callData),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'occupy_cid');
      expect(decoded.fields['actor_cid_number'], registryActorCid);
      expect(decoded.fields['cid_number'], 'CTZN-430100-0001');
      expect(decoded.fields['account_id'], '0x${hexLower(accountId)}');
      expect(decoded.fields['expected_binding_revision'], '0');
      expect(decoded.fields['expires_at'], '1800000000');
      expect(decoded.reviewFields['account_id'], '0x${hexLower(accountId)}');
      expect(decoded.summary, contains('CTZN-430100-0001'));
    });

    test('decodes occupy_cid with signing tail (pallet=10 call=6)', () {
      final accountId = List<int>.filled(32, 0xbb);
      final signature = List<int>.filled(64, 0xcc);
      final callData = [
        0x0a,
        0x06,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...compactVec('CTZN-430100-0001'),
        ...accountId,
        ...List<int>.filled(32, 0x44),
        ...List<int>.filled(32, 0x55),
        ...u64Le(1800000000),
        for (var index = 0; index < 3; index++) ...[
          ...compactU32(64), ...signature,
        ],
      ];

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'occupy_cid');
      expect(decoded.reviewFields['actor_cid_number'], registryActorCid);
      expect(decoded.reviewFields['cid_number'], 'CTZN-430100-0001');
    });

    test('decodes revoke_cid raw call data (pallet=10 call=8)', () {
      // 注册局吊销,逐字节对齐 onchina encode_revoke_cid_call: / Revocation by the registry, byte-by-byte alignment onchina encode_revoke_cid_call:
      // [10][8] actor_cid_number + cid_number。
      final callData = [
        0x0a,
        0x08,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...compactVec('CTZN-430100-0001'),
      ];

      final decoded = PayloadDecoder.decode(hexOf(callData),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'revoke_cid');
      expect(decoded.fields['actor_cid_number'], registryActorCid);
      expect(decoded.fields['cid_number'], 'CTZN-430100-0001');
      expect(decoded.summary, contains('CTZN-430100-0001'));
    });

    test('decodes revoke_cid with signing tail (pallet=10 call=8)', () {
      final callData = [
        0x0a,
        0x08,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...compactVec('CTZN-430100-0001'),
      ];

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'revoke_cid');
      expect(decoded.reviewFields['cid_number'], 'CTZN-430100-0001');
    });

    test(
      'decodes admin_rebind_cid_account_id and rejects obsolete call 5 layout',
      () {
        // 链上 call 7 = admin_rebind_cid_account_id；已删除的旧批量绑定调用不得恢复。 / On-chain call 7 = admin_rebind_cid_account_id; deleted old batch binding calls cannot be restored.
        // CID 后的槽位为第二副账户。 / Slot after the CID selects the second backup.
        final accountId = List<int>.filled(32, 0x11);
        final signature = List<int>.filled(64, 0xdd);
        final rebindCall = [
          0x0a,
          0x07,
          ...compactVec(registryActorCid),
          ...compactVec('REGISTRAR'),
          ...compactVec('CTZN-430100-0001'),
          2,
          ...accountId,
          ...u64Le(7),
          ...u64Le(1800000000),
          ...compactU32(64),
          ...signature,
        ];
        final decoded = PayloadDecoder.decode(
            hexOf(withSigningTail(rebindCall)),
            network: ChainRegistry.defaultNetwork);
        expect(decoded?.action, 'admin_rebind_cid_account_id');
        expect(decoded?.fields['actor_cid_number'], registryActorCid);
        expect(decoded?.fields['cid_number'], 'CTZN-430100-0001');
        expect(decoded?.fields['new_account_id'], '0x${hexLower(accountId)}');
        expect(decoded?.fields['slot'], '3');
        expect(decoded?.fields['expected_binding_revision'], '7');
        expect(decoded?.fields['expires_at'], '1800000000');

        // 旧省份快照布局不是当前 self_occupy_cid 的单 CID 参数，必须继续拒绝。 / The snapshot layout of the old province is not a single CID parameter of the current self_occupy_cid and must continue to be rejected.
        final snapshotCall = [
          0x0a,
          0x05,
          1, // 省级 / Province
          ...compactVec('GZ'),
        ];
        expect(
          PayloadDecoder.decode(hexOf(withSigningTail(snapshotCall)),
              network: ChainRegistry.defaultNetwork),
          isNull,
        );
      },
    );

    test('cast_referendum 夹带旧凭证字段时拒绝解码', () {
      // 当前投票只携带 proposal_id + approve，旧凭证尾必须拒绝。 / The current vote only carries proposal_id + approve, and the old voucher tail must be rejected.
      final payload = Uint8List.fromList([
        0x15, 0x01,
        ...u128LeForTest(BigInt.parse("99")),
        ...List.filled(32, 0),
        0,
        0,
        1, // 只到 approve,长度 = 45。 / Only to approve, length = 45.
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNull, reason: '投票不得夹带旧凭证字段');
    });

    test('decodes finalize_proposal (pallet=9 call=3)', () {
      final payload =
          Uint8List.fromList([0x09, 0x03, ...u128LeForTest(BigInt.from(15))]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded!.action, 'finalize_proposal');
      expect(decoded.fields['proposal_id'], '15');
    });

    test('Revive35所有入口均拒绝原生冷签，零字节SetOrigin不增添二维码尾字段', () {
      // pallet35 已由链端登记，但本钱包没有 Ethereum 账户或授权签名协议。 / Pallet35 has been registered by the chain end, but this wallet does not have an Ethereum account or authorized signature agreement.
      for (final call in [0, 1, 4, 7, 10, 11, 12, 13]) {
        final payload = withSigningTail([35, call, 0]);
        expect(
            PayloadDecoder.decode(hexOf(payload),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
      // 原生扩展的字节金标继续只有 era/nonce/tip/mode、版本、两个hash和None。 / The native extension byte golden fixtures continues to be only era/nonce/tip/mode, version, two hash and None.
      expect(signingTail(), hasLength(77));
      expect(signingTail().take(4), [0, 4, 0, 0]);
    });

    test('returns null for unknown pallet', () {
      expect(
          PayloadDecoder.decode('0xff01',
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('returns null for too-short input', () {
      expect(
          PayloadDecoder.decode('0x02', network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('decodes onchina_confirm with CC58 review fields', () {
      final actor = '0x${List.filled(32, '11').join()}';
      final target = '0x${List.filled(32, '22').join()}';
      const actorCidNumber = 'GD001-FRG0M-000000001-2026';
      final payload = jsonEncode({
        'domain': 'onchina_admin_governance',
        'qr_proto': 'QR_V1',
        'action_id': 'admin-action-test',
        'action_type': 'PASSKEY_REGISTER',
        'actor_cid_number': actorCidNumber,
        'account_id': actor,
        'actor_province_name': '广东省',
        'target': target,
        'request_hash': '0x${List.filled(32, '33').join()}',
        'before_hash': 'none',
        'after_hash': '0x${List.filled(32, '44').join()}',
        'expires_at': 1779984120,
      });

      final decoded = PayloadDecoder.decode(hexOf(utf8.encode(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'onchina_confirm');
      expect(decoded.fields['action_type'], '更新 Passkey');
      expect(decoded.reviewFields['actor_cid_number'], actorCidNumber);
      expect(decoded.reviewFields['actor_province_name'], '广东省');
      expect(decoded.reviewFields['account_id'], actor);
      expect(decoded.reviewFields['target'], target);
      expect(decoded.reviewFields.containsKey('payload_hash'), isFalse);
    });

    test('decodes onchina admin action labels', () {
      final actor = '0x${List.filled(32, '11').join()}';
      final target = '0x${List.filled(32, '22').join()}';
      const actorCidNumber = 'GD001-FRG0M-000000001-2026';
      final cases = {
        'INSTITUTION_CREATE': '创建机构',
        'INSTITUTION_UPDATE': '更新机构',
        'INSTITUTION_CREATE_ACCOUNT': '新增机构账户',
      };

      for (final entry in cases.entries) {
        final payload = jsonEncode({
          'domain': 'onchina_admin_governance',
          'qr_proto': 'QR_V1',
          'action_id': 'admin-action-${entry.key}',
          'action_type': entry.key,
          'actor_cid_number': actorCidNumber,
          'account_id': actor,
          'actor_province_name': '广东省',
          'target': target,
          'request_hash': '0x${List.filled(32, '33').join()}',
          'before_hash': 'none',
          'after_hash': '0x${List.filled(32, '44').join()}',
          'expires_at': 1779984120,
        });

        final decoded = PayloadDecoder.decode(hexOf(utf8.encode(payload)),
            network: ChainRegistry.defaultNetwork);

        expect(decoded, isNotNull);
        expect(decoded!.fields['action_type'], entry.value);
      }
    });

    test('rejects legacy onchina admin action without actor CID', () {
      final payload = jsonEncode({
        'domain': 'onchina_admin_governance',
        'qr_proto': 'QR_V1',
        'action_type': 'CREATE_ADMIN',
        'actor_public_key': '0x${List.filled(32, '11').join()}',
        'actor_province_name': '广东省',
        'target': '0x${List.filled(32, '22').join()}',
        'before_hash': 'none',
        'after_hash': '0x${List.filled(32, '44').join()}',
      });

      expect(
          PayloadDecoder.decode(hexOf(utf8.encode(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test(
      'decodes clearing bank binding and switching with institution CID',
      () {
        const currentBankCid = 'AH001-SCB0N-202605010-2026';
        const newBankCid = 'GD001-SCB0N-202605011-2026';
        final bind = PayloadDecoder.decode(
            hexOf(withSigningTail([19, 30, ...compactVec(currentBankCid)])),
            network: ChainRegistry.defaultNetwork);
        final switching = PayloadDecoder.decode(
            hexOf(withSigningTail([19, 33, ...compactVec(newBankCid)])),
            network: ChainRegistry.defaultNetwork);

        expect(bind?.action, 'bind_clearing_bank');
        expect(bind?.fields, {'bank_cid_number': currentBankCid});
        expect(switching?.action, 'switch_clearing_bank');
        expect(switching?.fields, {'new_bank_cid_number': newBankCid});
      },
    );

    test(
      'decodes clearing bank deposit and withdrawal without bank account',
      () {
        final deposit = PayloadDecoder.decode(
            hexOf(withSigningTail([19, 31, ...compactU32(12345)])),
            network: ChainRegistry.defaultNetwork);
        final withdrawal = PayloadDecoder.decode(
            hexOf(withSigningTail([19, 32, ...compactU32(500)])),
            network: ChainRegistry.defaultNetwork);

        expect(deposit?.action, 'deposit_clearing_bank');
        expect(deposit?.fields, {'amount_yuan': '123.45 元'});
        expect(withdrawal?.action, 'withdraw_clearing_bank');
        expect(withdrawal?.fields, {'amount_yuan': '5.00 元'});
      },
    );

    test('decodes clearing bank register node call', () {
      const cidNumber = 'AH001-SZG1Z-883241719-2026';
      const peerId = '12D3KooWABCDEFG1234567890abcdefghijk';
      const domain = 'l2.example.com';
      final payload = Uint8List.fromList([
        19,
        50,
        ...compactVec(cidNumber),
        ...compactVec('CLEARING_OPERATOR'),
        ...compactVec(peerId),
        ...compactVec(domain),
        ...u16Le(9944),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'register_clearing_bank');
      expect(decoded.fields['actor_cid_number'], cidNumber);
      expect(decoded.fields['peer_id'], peerId);
      expect(decoded.fields['rpc_domain'], domain);
      expect(decoded.fields['rpc_port'], '9944');
    });

    test('decodes clearing bank endpoint update call', () {
      const cidNumber = 'AH001-SZG1Z-883241719-2026';
      const domain = 'new-l2.example.com';
      final payload = Uint8List.fromList([
        19,
        51,
        ...compactVec(cidNumber),
        ...compactVec('CLEARING_OPERATOR'),
        ...compactVec(domain),
        ...u16Le(443),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'update_clearing_bank_endpoint');
      expect(decoded.fields['actor_cid_number'], cidNumber);
      expect(decoded.fields['new_domain'], domain);
      expect(decoded.fields['new_port'], '443');
    });

    test('decodes clearing bank unregister call', () {
      const cidNumber = 'AH001-SZG1Z-883241719-2026';
      final payload = Uint8List.fromList([
        19,
        52,
        ...compactVec(cidNumber),
        ...compactVec('CLEARING_OPERATOR'),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'unregister_clearing_bank');
      expect(decoded.fields['actor_cid_number'], cidNumber);
    });

    test(
      'decodes clearing bank fee proposal with CID and institution account',
      () {
        final institutionAccount = List<int>.filled(32, 0x55);
        final payload = [
          19,
          40,
          ...compactVec(nrcActorCid),
          ...compactVec('CLEARING_OPERATOR'),
          ...institutionAccount,
          ...u32Le(35),
        ];
        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork);
        expect(decoded?.action, 'propose_l2_fee_rate');
        expect(decoded?.fields['actor_cid_number'], nrcActorCid);
        expect(
          decoded?.fields['institution_account_id'],
          '0x${hexLower(institutionAccount)}',
        );
        expect(decoded?.fields['new_rate_bp'], '35');
      },
    );

    test('decodes Address calls with actor CID', () {
      final catalogHash = List<int>.filled(32, 0x77);
      final catalog = [
        33,
        0,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...compactVec('2026.07'),
        ...catalogHash,
      ];
      final address = [
        33,
        3,
        ...compactVec(registryActorCid),
        ...compactVec('REGISTRAR'),
        ...compactVec('GD'),
        ...compactVec('001'),
        ...compactVec('001001'),
        ...compactVec('ROAD'),
        ...compactVec('88'),
        ...compactVec('一号楼'),
      ];
      final catalogDecoded = PayloadDecoder.decode(
          hexOf(withSigningTail(catalog)),
          network: ChainRegistry.defaultNetwork);
      expect(catalogDecoded?.action, 'set_address_catalog_version');
      expect(catalogDecoded?.fields['actor_cid_number'], registryActorCid);
      final addressDecoded = PayloadDecoder.decode(
          hexOf(withSigningTail(address)),
          network: ChainRegistry.defaultNetwork);
      expect(addressDecoded?.action, 'set_address');
      expect(addressDecoded?.fields['address_local_no'], '88');
      expect(addressDecoded?.fields['address_detail'], '一号楼');
    });

    test('decodes clearing bank decrypt challenge', () {
      const cidNumber = 'AH001-SZG1Z-883241719-2026';
      final idBytes = List<int>.filled(32, 0);
      final rawId = ascii.encode(cidNumber);
      for (var i = 0; i < rawId.length; i++) {
        idBytes[i] = rawId[i];
      }
      final payload = Uint8List.fromList([
        // 二进制前缀 GMB || 0x19。 / Binary prefix GMB || 0x19.
        0x47, 0x4D, 0x42, 0x19,
        ...idBytes,
        ...List<int>.filled(32, 0xAA),
        1,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        ...List<int>.filled(16, 0xBB),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(payload),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'clearing_decrypt');
      expect(decoded.fields['cid_number'], cidNumber);
      expect(decoded.summary, '清算解密授权 - $cidNumber');
    });

    test('rejects legacy 48-byte clearing bank decrypt challenge', () {
      const cidNumber = 'AH001-SZG1Z-883241719-2026';
      final idBytes = List<int>.filled(48, 0);
      final rawId = ascii.encode(cidNumber);
      for (var i = 0; i < rawId.length; i++) {
        idBytes[i] = rawId[i];
      }
      final payload = Uint8List.fromList([
        0x47,
        0x4D,
        0x42,
        0x19,
        ...idBytes,
        ...List<int>.filled(32, 0xAA),
        ...List<int>.filled(8, 0),
        ...List<int>.filled(16, 0xBB),
      ]);

      expect(
        PayloadDecoder.decode(hexOf(payload),
            network: ChainRegistry.defaultNetwork),
        isNull,
        reason: '目标态只接受协议单源定义的 32B 机构 CID 槽位',
      );
    });

    test('decodes propose_sweep_to_main CID + institution account', () {
      final institutionAccount = List<int>.filled(32, 0x66);
      const amount = 10000;
      final amountBytes = List<int>.filled(16, 0);
      amountBytes[0] = amount & 0xff;
      amountBytes[1] = (amount >> 8) & 0xff;

      final payload = Uint8List.fromList([
        0x11,
        0x02,
        ...compactVec(nrcActorCid),
        ...compactVec('COMMITTEE_MEMBER'),
        ...institutionAccount,
        ...amountBytes,
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_sweep_to_main');
      expect(decoded.fields['actor_cid_number'], nrcActorCid);
      expect(
        decoded.fields['institution_account_id'],
        '0x${hexLower(institutionAccount)}',
      );
      expect(
        decoded.fields['operation_fee_payer_description'],
        '$nrcActorCid 的链上费用账户',
      );
      expect(
        decoded.fields['execution_fee_payer_description'],
        '$nrcActorCid 的链上费用账户',
      );
      expect(decoded.fields['amount_yuan'], '100.00 元');
    });

    test('rejects legacy 48-byte sweep account payload', () {
      final legacySubject = List<int>.filled(48, 0);
      final amountBytes = List<int>.filled(16, 0);
      amountBytes[0] = 0x10;

      final payload = Uint8List.fromList([
        0x11,
        0x02,
        ...legacySubject,
        ...amountBytes,
      ]);

      expect(
        PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork),
        isNull,
        reason: '目标态只接受机构多签 AccountId32,不兼容旧 48B 主体',
      );
    });

    test('decodes propose_transfer for institution CID + account', () {
      final institutionAccount = List<int>.filled(32, 0x66);
      final beneficiary = List<int>.filled(32, 0x44);
      final payload = Uint8List.fromList([
        0x11,
        0x00,
        0x01, // 操作人CID存在，编码为Option::Some。 / Option::Some(actor_cid_number)
        ...compactVec(nrcActorCid),
        0x01, // 提案人岗位码存在，编码为Option::Some。 / Option::Some(proposer_role_code)
        ...compactVec('COMMITTEE_MEMBER'),
        ...institutionAccount,
        ...beneficiary,
        ...u128LeForTest(BigInt.from(12345)),
        0x10,
        ...utf8.encode('test'),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_transfer');
      expect(decoded.fields['actor_cid_number'], nrcActorCid);
      expect(decoded.fields['proposer_role_code'], 'COMMITTEE_MEMBER');
      expect(
        decoded.fields['institution_account_id'],
        '0x${hexLower(institutionAccount)}',
      );
      expect(
        decoded.fields['operation_fee_payer_description'],
        '$nrcActorCid 的链上费用账户',
      );
      expect(
        decoded.fields['execution_fee_payer_description'],
        '$nrcActorCid 的链上费用账户',
      );
      expect(decoded.fields['amount_yuan'], '123.45 元');
      expect(decoded.fields['remark'], 'test');
    });

    test('rejects legacy 48-byte transfer account payload', () {
      // 旧布局 [org:u8][subject:48B]，目标态 Option<CID> + AccountId32 不兼容。 / Old layout [org:u8][subject:48B], the target state Option<CID> + AccountId32 is not compatible.
      final payload = Uint8List.fromList([
        0x11,
        0x00,
        0x02,
        ...List<int>.filled(48, 0x22),
        ...List<int>.filled(32, 0x44),
        ...u128LeForTest(BigInt.one),
        0x00,
      ]);

      expect(
        PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork),
        isNull,
        reason: '目标态只接受机构多签 AccountId32,不兼容旧 48B 主体',
      );
    });

    test('Compact encoding mode 1 (two-byte)', () {
      final dest = ReferenceKeyring.sr25519.fromSeed(Uint8List(32));
      dest.cc58Format = 2027;
      final destBytes = dest.bytes().toList();
      final remark = List.filled(64, 'a').join();
      final remarkBytes = utf8.encode(remark);

      final payload = Uint8List.fromList([
        0x04,
        0x00,
        ...destBytes,
        ...u128LeForTest(BigInt.from(234)),
        ...compactU32(remarkBytes
            .length), // 对数值64进行Compact编码，使用双字节模式。 / Compact(64) two-byte mode
        ...remarkBytes,
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.fields['amount_yuan'], '2.34 元');
      expect(decoded.fields['remark'], remark);
    });
    // Phase 3(2026-04-22)新增:8 个 execute / cleanup / cancel 类 call。 / Phase 3 (2026-04-22) New: 8 execute / cleanup / cancel calls.
    // 链端签名统一 `fn <name>(origin, proposal_id: u128)`, / Chain signature unified `fn <name>(origin, proposal_id: u128)`,
    // 冷钱包走通用 _decodeProposalIdOnly 解码器。 / Cold wallet goes to the general _decodeProposalIdOnly decoder.
    //
    // 所有分支的 fields 按 Registry 统一为 / The fields of all branches are unified according to the Registry.
    //   { proposal_id: <decimal string> }
    // 保证节点 Tauri UI / citizenapp 发出的手动兜底 QR 在冷钱包走 🟢 绿色。 / Ensure manual fallback QR requests produced by the node's Tauri UI or CitizenApp receive the green signing decision in the cold wallet.
    Uint8List buildProposalIdPayload(int palletIdx, int callIdx, int id) {
      return Uint8List.fromList(
          [palletIdx, callIdx, ...u128LeForTest(BigInt.from(id))]);
    }

    String encodeHex(Uint8List bytes) =>
        '0x${bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';

    test('decodes retry_passed_proposal (pallet=9 call=4)', () {
      // Phase 4(2026-05-02): 业务 pallet 的 execute_xxx wrapper 全部物理删除, / Phase 4(2026-05-02): All execute_xxx wrapper of business pallet is physically deleted,
      // 手动重试统一收口至 VotingEngine::retry_passed_proposal(9.4)。 / Manually retry to unify the port to VotingEngine::retry_passed_proposal(9.4).
      final payload = buildProposalIdPayload(0x09, 0x04, 100);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'retry_passed_proposal');
      expect(decoded.fields['proposal_id'], '100');
      expect(decoded.summary, contains('#100'));
    });

    test(
      'decodes cancel_passed_proposal with empty reason (pallet=9 call=5)',
      () {
        // SCALE布局：模块0x09、调用0x05、小端u128提案编号，以及以Compact<u32>编码的0。 / SCALE: [0x09][0x05][proposal_id u128_le][Compact<u32> 0]
        final builder = BytesBuilder()
          ..add([0x09, 0x05])
          ..add(
            Uint8List.fromList(
              buildProposalIdPayload(0x09, 0x05, 401).sublist(2, 18),
            ),
          )
          ..add([
            0x00
          ]); // Compact<u32> 0 (空 reason) / Compact<u32> 0 (empty reason)
        final payload = builder.toBytes();
        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork);
        expect(decoded, isNotNull);
        expect(decoded!.action, 'cancel_passed_proposal');
        expect(decoded.fields['proposal_id'], '401');
        expect(decoded.fields['reason'], '');
      },
    );

    test(
      'decodes cancel_passed_proposal with utf8 reason (pallet=9 call=5)',
      () {
        final reason = utf8.encode('密钥不可执行');
        // 以Compact<u32>编码原因长度；较小长度使用单字节模式，编码值为len<<2。 / Compact<u32> for reason length (small => single byte mode, len << 2)
        final compactLen = reason.length << 2;
        final builder = BytesBuilder()
          ..add([0x09, 0x05])
          ..add(
            Uint8List.fromList(
              buildProposalIdPayload(0x09, 0x05, 402).sublist(2, 18),
            ),
          )
          ..add([compactLen])
          ..add(reason);
        final payload = builder.toBytes();
        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork);
        expect(decoded, isNotNull);
        expect(decoded!.action, 'cancel_passed_proposal');
        expect(decoded.fields['proposal_id'], '402');
        expect(decoded.fields['reason'], '密钥不可执行');
      },
    );

    test('decodes both GRANDPA key change paths', () {
      final newPublicKey = List<int>.generate(32, (index) => index + 1);
      final common = <int>[
        ...compactVec(nrcActorCid),
        ...compactVec('COMMITTEE_MEMBER'),
        ...newPublicKey,
        ...u64Le(7),
        ...u32Le(1234),
      ];
      final emergency = PayloadDecoder.decode(
          hexOf(
            withSigningTail([
              0x0f,
              0x00,
              ...common,
              ...List<int>.filled(64, 0x11),
            ]),
          ),
          network: ChainRegistry.defaultNetwork);
      expect(emergency, isNotNull);
      expect(emergency!.action, 'propose_emergency_grandpa_key_recovery');
      expect(emergency.fields['actor_role_code'], 'COMMITTEE_MEMBER');
      expect(emergency.fields['proof_nonce'], '7');
      expect(emergency.fields['proof_expires_at'], '1234');

      final routine = PayloadDecoder.decode(
          hexOf(
            withSigningTail([
              0x0f,
              0x01,
              ...common,
              ...List<int>.filled(64, 0x22),
              ...List<int>.filled(64, 0x33),
            ]),
          ),
          network: ChainRegistry.defaultNetwork);
      expect(routine, isNotNull);
      expect(routine!.action, 'schedule_grandpa_key_rotation');
      expect(routine.fields['new_public_key'], hexOf(newPublicKey));
    });

    test('rejects deleted business wrappers (pallet=17/13/12/15)', () {
      // Phase 4 物理删除的 call_index 不应再被解码识别。 / Phase 4 Physically deleted call_index should no longer be decoded and recognized.
      final cases = <List<int>>[
        [0x11, 0x03], // Multisig模块17的执行转账调用。 / Multisig(17) execute_transfer
        [0x11, 0x04], // execute_safety_fund_transfer
        [0x11, 0x05], // execute_sweep_to_main
        [0x0d, 0x01], // Destroy模块13的执行销毁调用。 / Destroy(13) execute_destroy
        [
          0x0c,
          0x01
        ], // Upgrade(12) call_index=1 留洞;冷钱包不解码协议升级 / Upgrade(12) call_index=1 leave a hole; cold wallet does not decode the protocol upgrade
        [0x0f, 0x02], // cancel_failed_replace_grandpa_key
      ];
      for (final c in cases) {
        final payload = buildProposalIdPayload(c[0], c[1], 999);
        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork);
        expect(
          decoded,
          isNull,
          reason: 'pallet=${c[0]} call=${c[1]} 应已废弃,decoder 拒绝',
        );
      }
    });

    test('decodes personal propose_admin_set_change only', () {
      final account = List<int>.generate(32, (i) => 0x80 + i);
      for (final item in [
        (7, 3, 'PMUL', 2, 2, 'propose_personal_admin_set_change'),
      ]) {
        final adminAccounts = List<List<int>>.generate(
          item.$4,
          (i) => List<int>.filled(32, 0x11 + i),
        );
        final payload = Uint8List.fromList([
          item.$1,
          item.$2,
          ...InstitutionCode.codeBytes(item.$3),
          ...account,
          item.$4 << 2, // 对管理员列表长度进行Compact编码。 / Compact(admins.length)
          for (var i = 0; i < adminAccounts.length; i++)
            ...personalMember(
              adminAccounts[i],
              i == 0 ? '张' : '管理',
              i == 0 ? '三' : '员',
            ),
          ...u32Le(item.$5),
        ]);

        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork);

        expect(decoded, isNotNull);
        expect(decoded!.action, item.$6);
        expect(
          decoded.fields['institution_code'],
          InstitutionCode.codeLabel(item.$3),
        );
        expect(decoded.fields['account_id'], '0x${hexLower(account)}');
        expect(jsonDecode(decoded.fields['admins']!) as List<dynamic>, [
          {
            'account_id': '0x${hexLower(adminAccounts[0])}',
            'family_name': '张',
            'given_name': '三',
          },
          {
            'account_id': '0x${hexLower(adminAccounts[1])}',
            'family_name': '管理',
            'given_name': '员',
          },
        ]);
        expect(decoded.reviewFields['admins'], contains('张三('));
        expect(decoded.reviewFields['admins'], contains('管理员('));
        expect(decoded.reviewFields['new_threshold'], '${item.$5}/${item.$4}');
        expect(decoded.summary, contains('管理员集合变更'));
      }

      final admin1 = List<int>.filled(32, 0x11);
      final admin2 = List<int>.filled(32, 0x22);
      final personalPayload = Uint8List.fromList([
        0x07,
        0x00,
        ...InstitutionCode.codeBytes('PMUL'),
        ...account,
        0x08,
        ...admin1,
        ...admin2,
        ...u32Le(2),
      ]);
      expect(
        PayloadDecoder.decode(hexOf(withSigningTail(personalPayload)),
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
    });

    test('rejects propose_admin_set_change without new_threshold', () {
      final account = List<int>.generate(32, (i) => 0x80 + i);
      final payload = Uint8List.fromList([
        0x07,
        0x03,
        ...InstitutionCode.codeBytes('PMUL'),
        ...account,
        0x08,
        ...personalMember(List<int>.filled(32, 0x11), '张', '三'),
        ...personalMember(List<int>.filled(32, 0x22), '李', '四'),
      ]);

      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('rejects propose_admin_set_change with trailing bytes', () {
      final account = List<int>.generate(32, (i) => 0x80 + i);
      final payload = Uint8List.fromList([
        0x07,
        0x03,
        ...InstitutionCode.codeBytes('PMUL'),
        ...account,
        0x08,
        ...personalMember(List<int>.filled(32, 0x11), '张', '三'),
        ...personalMember(List<int>.filled(32, 0x22), '李', '四'),
        ...u32Le(2),
        0xff,
      ]);

      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('accepts personal admin change threshold one of three', () {
      final account = List<int>.generate(32, (i) => 0x80 + i);
      final payload = Uint8List.fromList([
        0x07, 0x03,
        ...InstitutionCode.codeBytes('PMUL'),
        ...account,
        0x0c, // 对数值3进行Compact编码。 / Compact(3)
        ...personalMember(List<int>.filled(32, 0x11), '张', '三'),
        ...personalMember(List<int>.filled(32, 0x22), '李', '四'),
        ...personalMember(List<int>.filled(32, 0x33), '王', '五'),
        ...u32Le(1),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.reviewFields['new_threshold'], '1/3');
      for (final threshold in [0, 4]) {
        final invalid = Uint8List.fromList(
            [...payload.take(payload.length - 4), ...u32Le(threshold)]);
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(invalid)),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
    });

    test('rejects propose_admin_set_change legacy pure-account layout', () {
      final account = List<int>.filled(32, 0x80);
      final payload = <int>[
        0x07,
        0x03,
        ...InstitutionCode.codeBytes('PMUL'),
        ...account,
        ...compactU32(2),
        ...List<int>.filled(32, 0x11),
        ...List<int>.filled(32, 0x22),
        ...u32Le(2),
      ];
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('rejects propose_admin_set_change legacy combined-name layout', () {
      final account = List<int>.filled(32, 0x80);
      final payload = <int>[
        0x07,
        0x03,
        ...InstitutionCode.codeBytes('PMUL'),
        ...account,
        ...compactU32(2),
        ...compactVec('张三'),
        ...List<int>.filled(32, 0x11),
        ...compactVec('李四'),
        ...List<int>.filled(32, 0x22),
        ...u32Le(2),
      ];
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('rejects propose_admin_set_change duplicate account_id', () {
      final account = List<int>.filled(32, 0x80);
      final duplicate = List<int>.filled(32, 0x11);
      final payload = <int>[
        0x07,
        0x03,
        ...InstitutionCode.codeBytes('PMUL'),
        ...account,
        ...compactU32(2),
        ...personalMember(duplicate, '张', '三'),
        ...personalMember(duplicate, '李', '四'),
        ...u32Le(2),
      ];
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('rejects propose_admin_set_change malformed UTF-8 name', () {
      final account = List<int>.filled(32, 0x80);
      final payload = <int>[
        0x07,
        0x03,
        ...InstitutionCode.codeBytes('PMUL'),
        ...account,
        ...compactU32(2),
        ...List<int>.filled(32, 0x11),
        ...compactU32(1),
        0xff,
        ...compactVec('三'),
        ...personalMember(List<int>.filled(32, 0x22), '李', '四'),
        ...u32Le(2),
      ];
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('rejects closed 29.0 with otherwise valid personal members', () {
      final payload = [
        0x1d,
        0x00,
        ...InstitutionCode.codeBytes('PMUL'),
        ...List<int>.filled(32, 0x80),
        ...compactU32(2),
        ...personalMember(List<int>.filled(32, 0x11), '张', '三'),
        ...personalMember(List<int>.filled(32, 0x22), '李', '四'),
        ...u32Le(2)
      ];
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('rejects deleted institution admin change call', () {
      final account = List<int>.generate(32, (i) => 0x40 + i);
      final payload = Uint8List.fromList([
        0x0c, 0x00,
        ...InstitutionCode.codeBytes(
            'NRC'), // 国家储委会固定治理档 19/13 / Fixed governance file of the National Reserve Commission 19/13
        ...account,
        0x4c, // 对数值19进行Compact编码。 / Compact(19)
        for (var i = 0; i < 19; i++) ...List<int>.filled(32, i + 1),
        ...u32Le(12),
      ]);

      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('decodes CID-level admin activation payload', () {
      const cidNumber = 'GD001-CGOVM-000000001-2026';
      final cidBytes = utf8.encode(cidNumber);
      final cidSlot = <int>[
        ...cidBytes,
        ...List<int>.filled(32 - cidBytes.length, 0),
      ];
      final signerPublicKey = List<int>.filled(32, 0xaa);
      final payload = Uint8List.fromList([
        // 二进制前缀 GMB || 0x18。 / Binary prefix GMB || 0x18.
        0x47, 0x4D, 0x42, 0x18,
        ...cidSlot,
        ...InstitutionCode.codeBytes('CGOV'),
        0x00, // 主体类别为公权机构。 / kind = PublicInstitution
        ...signerPublicKey,
        1, 0, 0, 0, 0, 0, 0, 0, // 时间戳：小端u64。 / timestamp u64 LE
        ...List<int>.filled(16, 0),
      ]);

      final decoded = PayloadDecoder.decode(encodeHex(payload),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNotNull);
      expect(decoded!.action, 'role_access');
      expect(decoded.fields['cid_number'], cidNumber);
      expect(decoded.fields['institution_code'], 'CGOV');
      expect(
        decoded.fields['signer_public_key'],
        '0x${hexLower(signerPublicKey)}',
      );
      expect(decoded.fields.containsKey('account_id'), isFalse);
      expect(decoded.reviewFields['cid_number'], cidNumber);
      expect(
        decoded.reviewFields['signer_public_key'],
        '0x${hexLower(signerPublicKey)}',
      );
    });

    test('rejects legacy account-shaped admin activation payload', () {
      final account = List<int>.generate(32, (i) => 0x20 + i);
      final payload = Uint8List.fromList([
        0x47,
        0x4D,
        0x42,
        0x18,
        ...account,
        ...InstitutionCode.codeBytes('CGOV'),
        0x00,
        ...List<int>.filled(32, 0xaa),
        1,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        ...List<int>.filled(16, 0),
      ]);

      expect(
          PayloadDecoder.decode(encodeHex(payload),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('rejects admin activation when CID and institution code mismatch', () {
      const cidNumber = 'LN001-NRC0G-944805165-2026';
      final cidBytes = utf8.encode(cidNumber);
      final payload = Uint8List.fromList([
        0x47,
        0x4D,
        0x42,
        0x18,
        ...cidBytes,
        ...List<int>.filled(32 - cidBytes.length, 0),
        ...InstitutionCode.codeBytes('CGOV'),
        0x00,
        ...List<int>.filled(32, 0xaa),
        1,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        ...List<int>.filled(16, 0),
      ]);

      expect(
          PayloadDecoder.decode(encodeHex(payload),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('admin activation accepts both explicit unincorporated routes', () {
      const cidNumber = 'GD001-SFGT1-000000001-2026';
      final cidBytes = utf8.encode(cidNumber);
      for (final kind in const [0, 1]) {
        final payload = Uint8List.fromList([
          0x47,
          0x4D,
          0x42,
          0x18,
          ...cidBytes,
          ...List<int>.filled(32 - cidBytes.length, 0),
          ...InstitutionCode.codeBytes('SFGT'),
          kind,
          ...List<int>.filled(32, 0xaa),
          1,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          ...List<int>.filled(16, 0),
        ]);

        expect(
            PayloadDecoder.decode(encodeHex(payload),
                network: ChainRegistry.defaultNetwork),
            isNotNull);
      }
    });

    test(
      'rejects personal multisig admin activation as institution payload',
      () {
        const cidNumber = 'GD001-PMUL1-000000001-2026';
        final cidBytes = utf8.encode(cidNumber);
        final payload = Uint8List.fromList([
          0x47,
          0x4D,
          0x42,
          0x18,
          ...cidBytes,
          ...List<int>.filled(32 - cidBytes.length, 0),
          ...InstitutionCode.codeBytes('PMUL'),
          0x02,
          ...List<int>.filled(32, 0xaa),
          1,
          0,
          0,
          0,
          0,
          0,
          0,
          0,
          ...List<int>.filled(16, 0),
        ]);

        expect(
            PayloadDecoder.decode(encodeHex(payload),
                network: ChainRegistry.defaultNetwork),
            isNull);
      },
    );

    test('rejects institution-account admin set change calls', () {
      final account = List<int>.generate(32, (i) => 0x30 + i);
      final admin1 = List<int>.filled(32, 0x44);
      final admin2 = List<int>.filled(32, 0x55);

      for (final item in const [(0x1b, 'CGOV'), (0x1c, 'SFLP')]) {
        final payload = Uint8List.fromList([
          item.$1,
          0x00,
          ...InstitutionCode.codeBytes(item.$2),
          ...account,
          0x08,
          ...admin1,
          ...admin2,
          ...u32Le(2),
        ]);

        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork);

        expect(decoded, isNull);
      }
    });

    test('rejects legacy 48-byte admin account payload', () {
      // 旧布局 [org:u8][subject:48B]。新布局 [institution_code:4B][account:32B], / Old layout [org:u8][subject:48B]. New layout [institution_code:4B][account:32B],
      // 48B 主体下偏移全部错位 → 签名尾校验失败 → null。 / 48B All offsets under the subject are misaligned → signature tail check failure → null.
      final legacySubject = List<int>.filled(48, 0x66);
      final admin1 = List<int>.filled(32, 0x11);
      final admin2 = List<int>.filled(32, 0x22);

      final payload = Uint8List.fromList([
        0x0c,
        0x00,
        0x04,
        ...legacySubject,
        0x08,
        ...admin1,
        ...admin2,
        ...u32Le(2),
      ]);

      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('PublicEntity 保留 call 4 空洞并拒绝旧载荷', () {
      final payload = buildProposalIdPayload(0x1e, 0x04, 500);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNull);
    });

    test('decodes public institution close action', () {
      // 机构关闭提案只携带机构 CID、岗位码、机构账户和受益账户。 / The agency closure proposal only carries the institution CID, job code, institution account and beneficiary account.
      final institutionAccount = List<int>.filled(32, 0x11);
      final beneficiary = List<int>.filled(32, 0x22);
      final payload = <int>[
        0x1e,
        0x01, // 公权机构模块的关闭公权机构提案调用。 / PublicEntity.propose_close_public_institution
        ...compactVec(registryActorCid),
        ...compactVec('RLEGAL'),
        ...institutionAccount,
        ...beneficiary,
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_close_public_institution');
      expect(decoded.fields['actor_cid_number'], registryActorCid);
      expect(
        decoded.fields['institution_account_id'],
        '0x${hexLower(institutionAccount)}',
      );
      expect(
        decoded.fields['beneficiary_account_id'],
        '0x${hexLower(beneficiary)}',
      );
    });

    test('rejects unknown out-of-range pallet index', () {
      // 新号表 pallet 连续 0..34(SquarePost=34);0x23=35 不存在 → decoder 拒签。 / New pallet consecutive 0..34(SquarePost=34);0x23=35 does not exist → decoder rejects signature.
      // (旧“淘汰机构生命周期 pallet 17”已随连续化消失,17 现为 Multisig。) / (The old "elimination institution lifecycle pallet 17" has disappeared with the continuity, and 17 is now Multisig.)
      final payload = Uint8List.fromList([
        0x23,
        0x01,
        ...List<int>.filled(32, 0x11),
        ...List<int>.filled(32, 0x22),
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNull);
    });

    test('decodes SquarePost platform price proposal with Chinese fields', () {
      const actorCid = 'GD001-SFGQ0-000000001-2026';
      final payload = <int>[
        34,
        5,
        ...compactVec(actorCid),
        ...compactVec('GENESIS_PRODUCT_MANAGER'),
        1,
        ...u128LeForTest(BigInt.from(123456)),
      ];
      final decoded = PayloadDecoder.decode(hexOf(payload),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_set_platform_price');
      expect(decoded.fields['actor_cid_number'], actorCid);
      expect(decoded.fields['membership_level'], '民主会员');
      expect(decoded.fields['new_price_fen'], contains('123456 分'));
    });

    test('strictly decodes all Hot/Cold SquarePost wallet calls', () {
      const creatorCid = 'CN220-CTZN2-198805200-2026';
      final calls = <({List<int> callData, String action})>[
        (
          callData: [
            34,
            0,
            ...compactVec('post-1'),
            1,
            ...List<int>.filled(32, 0x22),
            ...compactVec('receipt-1'),
          ],
          action: 'publish_post',
        ),
        (
          callData: [34, 1, 0, 0, 2, ...u128LeForTest(BigInt.from(599900))],
          action: 'subscribe',
        ),
        (callData: [34, 2, 1, ...compactVec(creatorCid)], action: 'cancel'),
        (
          callData: [
            34,
            3,
            ...compactU32(1),
            ...compactVec('t1'),
            ...compactVec('核心支持者'),
            ...compactU32(2),
            0,
            ...u128LeForTest(BigInt.from(990)),
            2,
            ...u128LeForTest(BigInt.from(9990)),
          ],
          action: 'set_creator_plans',
        ),
        (
          callData: [
            34,
            4,
            1,
            ...compactVec(creatorCid),
            1,
            ...compactVec('t1'),
            1,
            ...u128LeForTest(BigInt.from(2990)),
          ],
          action: 'change_subscription_plan',
        ),
        (
          callData: [34, 6, ...compactVec('t1'), ...compactVec('铁杆粉丝')],
          action: 'update_creator_tier_name',
        ),
      ];

      for (final item in calls) {
        final decoded = PayloadDecoder.decode(
            hexOf(withSigningTail(item.callData)),
            network: ChainRegistry.defaultNetwork);
        expect(decoded?.action, item.action, reason: item.action);
      }
    });

    test(
      'rejects malformed SquarePost wallet calls instead of changing route',
      () {
        const creatorCid = 'CN220-CTZN2-198805200-2026';
        final issuerPlanMismatch = [
          34,
          1,
          0, // 平台发行方 / Platform issuer
          1, // 创作者套餐 / Creator plan
          ...compactVec('t1'),
          0,
          ...u128LeForTest(BigInt.one),
        ];
        final duplicatePeriod = [
          34,
          3,
          ...compactU32(1),
          ...compactVec('t1'),
          ...compactVec('支持者'),
          ...compactU32(2),
          0,
          ...u128LeForTest(BigInt.one),
          0,
          ...u128LeForTest(BigInt.from(2)),
        ];
        final emptyReceipt = [
          34,
          0,
          ...compactVec('post-1'),
          0,
          ...List<int>.filled(32, 0x11),
          ...compactU32(0),
        ];
        expect(
          PayloadDecoder.decode(hexOf(withSigningTail(issuerPlanMismatch)),
              network: ChainRegistry.defaultNetwork),
          isNull,
        );
        expect(
          PayloadDecoder.decode(hexOf(withSigningTail(duplicatePeriod)),
              network: ChainRegistry.defaultNetwork),
          isNull,
        );
        expect(
          PayloadDecoder.decode(hexOf(withSigningTail(emptyReceipt)),
              network: ChainRegistry.defaultNetwork),
          isNull,
        );
        expect(
          PayloadDecoder.decode(hexOf([34, 2, 1, ...compactVec(creatorCid)]),
              network: ChainRegistry.defaultNetwork),
          isNull,
          reason: '钱包账户冷签必须携带完整 SigningPayload 尾',
        );
      },
    );

    test('rejects invalid SquarePost platform price proposal payloads', () {
      const actorCid = 'GD001-SFGQ0-000000001-2026';
      List<int> call(int level, BigInt price) => <int>[
            34,
            5,
            ...compactVec(actorCid),
            ...compactVec('GENESIS_PRODUCT_MANAGER'),
            level,
            ...u128LeForTest(price),
          ];
      expect(
          PayloadDecoder.decode(hexOf(call(3, BigInt.one)),
              network: ChainRegistry.defaultNetwork),
          isNull);
      expect(
          PayloadDecoder.decode(hexOf(call(0, BigInt.zero)),
              network: ChainRegistry.defaultNetwork),
          isNull);
      expect(
        PayloadDecoder.decode(hexOf([...call(2, BigInt.one), 0xff]),
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
      expect(
        PayloadDecoder.decode(hexOf(call(2, BigInt.one)..removeLast()),
            network: ChainRegistry.defaultNetwork),
        isNull,
      );
    });

    test('decodes personal close action as propose_close_personal', () {
      final payload = Uint8List.fromList([
        0x07, 0x01, // 个人账户模块的关闭提案调用。 / Personal.propose_close
        ...List<int>.filled(32, 0x33),
        ...List<int>.filled(32, 0x44),
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_close_personal');
      expect(decoded.fields.keys.toList(), [
        'account_id',
        'beneficiary_account_id',
      ]);
    });
    // 协议升级 propose_runtime_upgrade / developer_direct_upgrade 的 SCALE decoder 已删 / The SCALE decoder of protocol upgrade propose_runtime_upgrade / developer_direct_upgrade has been deleted
    // (call_data 含 600KB+ WASM,塞不进 QR;server 在 QR 里只放 32 字节 blake2 / (call_data contains 600KB+ WASM, can't be stuffed into QR; server only puts 32 bytes in QR blake2
    // 哈希,decoder 路径不可达)。改走 OfflineSignService 的"哈希直签例外"。 / Hash, decoder path is unreachable). Change the "Hash Direct Signature Exception" of OfflineSignService.
    // 相关回归测试见 citizenwallet/test/signing/service_test.dart。 / For related regression tests, see citizenwallet/test/signing/service_test.dart.
    test('已关闭的机构直接创建 call 5 必须拒绝解码', () {
      for (final pallet in [0x1e, 0x1f]) {
        final payload = Uint8List.fromList([
          pallet,
          0x05,
          ...compactVec('AH001-SCB0N-202605010-2026'),
        ]);
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(payload)),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
    });

    const personCid = 'CN220-CTZN2-198805200-2026';
    const otherPersonCid = 'CN951-CTZN1-539598435-2026';
    List<int> roleCall({
      int pallet = 30,
      bool registration = true,
      bool initial = true,
      List<String> persons = const [personCid, otherPersonCid],
      int seats = 2,
      int source = 1,
      List<int> reference = const [],
      int status = 0,
      int start = 0,
      int end = 0,
      bool term = false,
      int permissionOperation = 0,
      int mutation = 0,
      int? threshold = 2,
      List<int>? legal,
      bool oldVariant = false,
      bool oldWallet = false,
    }) {
      final targets = [
        ...compactU32(persons.length),
        for (final person in persons) ...[
          if (oldWallet) ...List.filled(32, 0x31) else ...compactVec(person),
          ...u32Le(start),
          ...u32Le(end),
          source,
          ...compactU32(reference.length),
          ...reference,
          status,
        ],
      ];
      return [
        pallet,
        registration ? 9 : 8,
        ...compactVec(nrcActorCid),
        if (oldVariant) 1,
        if (initial) ...[
          4,
          mutation,
          ...compactVec('财务岗'),
          term ? 1 : 0,
          ...u32Le(seats),
          4,
          ...compactVec('res-iss'),
          ...u32Le(0),
          permissionOperation,
          ...targets,
          0,
        ] else ...[
          0,
          4,
          ...compactVec('R_EXISTING'),
          ...targets
        ],
        if (!registration) ...legal ?? [0],
        ...compactVec(registration ? registryActorCid : nrcActorCid),
        ...compactVec('RCHAIR'),
        if (registration) ...[
          ...List.filled(32, 0xab),
          threshold == null ? 0 : 1,
          if (threshold != null) ...u32Le(threshold),
        ],
      ];
    }

    test('现行公私权call8/9逐字节匹配独立调用fixture并完整展示席位、权限、人员CID', () {
      final fixture =
          jsonDecode(File('test/signing/call.json').readAsStringSync())
              as Map<String, dynamic>;
      for (final row in (fixture['cases'] as List)
          .cast<Map<String, dynamic>>()
          .where((row) =>
              [30, 31].contains(row['pallet_index']) &&
              [8, 9].contains(row['call_index']) &&
              !row['name'].toString().startsWith('configure_'))) {
        final registration = row['call_index'] == 9;
        final call = roleCall(
            pallet: row['pallet_index'] as int,
            registration: registration,
            source: registration ? 1 : 5);
        expect(hexOf(call), row['expected_call_data_hex']);
        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(call)),
            network: ChainRegistry.defaultNetwork)!;
        expect(decoded.action, row['name']);
        expect(
            decoded.fields.containsKey('institution_action_variant'), isFalse);
        expect(decoded.fields.containsKey('wallet_revision'), isFalse);
        final detail = decoded.reviewFields['governance_detail']!;
        expect(detail, contains('财务岗'));
        expect(detail, contains('席位2'));
        expect(detail, contains('res-iss / 业务0 / 发起'));
        expect(detail, contains(personCid));
        expect(detail, contains(otherPersonCid));
        expect(detail, contains('任期0—0'));
        expect(decoded.fields['actor_cid_number'],
            registration ? registryActorCid : nrcActorCid);
        if (registration) {
          expect(decoded.fields['initial_threshold'], '2');
          expect(decoded.fields['expected_state_hash'], '0x${'ab' * 32}');
          expect(decoded.fields['actor_role_code'], 'RCHAIR');
        }
        expect(
            PayloadDecoder.decode(hexOf(call),
                network: ChainRegistry.defaultNetwork),
            isNull);
        for (var cut = 0; cut < call.length; cut++) {
          expect(
              PayloadDecoder.decode(
                  hexOf(withSigningTail(call.sublist(0, cut))),
                  network: ChainRegistry.defaultNetwork),
              isNull,
              reason: '${row['name']} cut=$cut');
        }
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail([...call, 0])),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
    });

    test('公权只接受CTZN，私权接受CTZN/NATP，机构CID和SMTP均拒绝', () {
      for (final code in ['CTZN', 'NATP', 'SMTP', 'NRC0']) {
        final person = 'CN220-${code}2-198805200-2026';
        for (final pallet in [30, 31]) {
          final decoded = PayloadDecoder.decode(
              hexOf(
                  withSigningTail(roleCall(pallet: pallet, persons: [person]))),
              network: ChainRegistry.defaultNetwork);
          expect(decoded != null,
              code == 'CTZN' || (code == 'NATP' && pallet == 31),
              reason: '$pallet $code');
        }
      }
    });

    test('任职按人员CID去重，跨岗位可复用；不接受旧账户字节槽', () {
      expect(
          PayloadDecoder.decode(
              hexOf(withSigningTail(roleCall(persons: [personCid, personCid]))),
              network: ChainRegistry.defaultNetwork),
          isNull);
      expect(
          PayloadDecoder.decode(
              hexOf(withSigningTail(roleCall(oldWallet: true))),
              network: ChainRegistry.defaultNetwork),
          isNull);
      final target = [
        ...compactVec(personCid),
        ...u32Le(0),
        ...u32Le(0),
        5,
        0,
        0
      ];
      final call = [
        30,
        8,
        ...compactVec(nrcActorCid),
        0,
        8,
        for (final role in ['R_A', 'R_B']) ...[
          ...compactVec(role),
          4,
          ...target
        ],
        0,
        ...compactVec(nrcActorCid),
        ...compactVec('RCHAIR')
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(call)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.fields['governance_detail'], contains('R_A'));
      expect(decoded.fields['governance_detail'], contains('R_B'));
      final duplicateRole = [
        30,
        8,
        ...compactVec(nrcActorCid),
        0,
        8,
        for (var i = 0; i < 2; i++) ...[...compactVec('R_A'), 4, ...target],
        0,
        ...compactVec(nrcActorCid),
        ...compactVec('RCHAIR')
      ];
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(duplicateRole)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('治理法代只含姓名和人员CID；解除、岗位改名和删除严格读取', () {
      final base = [30, 8, ...compactVec(nrcActorCid)];
      final tail = [...compactVec(nrcActorCid), ...compactVec('RCHAIR')];
      for (final legal in [
        [1, 1],
        [
          1,
          0,
          ...compactVec('张'),
          ...compactVec('三'),
          ...compactVec(personCid)
        ],
      ]) {
        final call = [...base, 0, 0, ...legal, ...tail];
        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(call)),
            network: ChainRegistry.defaultNetwork)!;
        expect(decoded.fields['governance_detail'],
            contains(legal.length == 2 ? '解除法定代表人' : personCid));
        expect(
            PayloadDecoder.decode(
                hexOf(withSigningTail(
                    [...base, 0, 0, ...legal, ...List.filled(32, 7), ...tail])),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
      for (final mutation in [
        [1, ...compactVec('R_A'), ...compactVec('新岗位')],
        [2, ...compactVec('R_A')],
      ]) {
        final call = [...base, 4, ...mutation, 0, 0, ...tail];
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(call)),
                network: ChainRegistry.defaultNetwork),
            isNotNull);
      }
      for (final invalid in [
        [...base, 0, 0, 0, ...tail],
        [...base, 0, 0, 2, ...tail],
        [...base, 0, 0, 1, 2, ...tail],
        [
          ...base,
          0,
          0,
          1,
          0,
          0,
          ...compactVec('三'),
          ...compactVec(personCid),
          ...tail
        ],
        [
          ...base,
          0,
          0,
          1,
          0,
          ...compactVec('张'),
          ...compactVec('三'),
          ...compactVec('CN220-SMTP2-198805200-2026'),
          ...tail
        ],
      ]) {
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(invalid)),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
    });

    test('登记拒绝非法来源、状态、席位、任期、权限与初始化阈值，拒绝旧治理前缀', () {
      final invalid = [
        roleCall(source: 5),
        roleCall(source: 6),
        roleCall(reference: [1]),
        roleCall(status: 1),
        roleCall(seats: 0),
        roleCall(seats: 1990),
        roleCall(seats: 1),
        roleCall(start: 1),
        roleCall(term: true),
        roleCall(term: true, start: 10, end: 9),
        roleCall(permissionOperation: 2),
        roleCall(mutation: 1),
        roleCall(mutation: 2),
        roleCall(threshold: null),
        roleCall(threshold: 1),
        roleCall(initial: false, threshold: 2),
        roleCall(initial: false, threshold: null, source: 5),
        roleCall(oldVariant: true),
      ];
      for (var i = 0; i < invalid.length; i++) {
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(invalid[i])),
                network: ChainRegistry.defaultNetwork),
            isNull,
            reason: 'case $i');
      }
      expect(
          PayloadDecoder.decode(
              hexOf(withSigningTail(roleCall(term: true, start: 1, end: 2))),
              network: ChainRegistry.defaultNetwork),
          isNotNull);
    });

    test('后续登记保留原来源引用并完整展示，法代Option不属于登记结构', () {
      for (var source = 0; source <= 5; source++) {
        final call = roleCall(
            initial: false,
            threshold: null,
            source: source,
            reference: [0xff, 0, 0x80, 0x7f]);
        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(call)),
            network: ChainRegistry.defaultNetwork)!;
        expect(decoded.fields['initial_threshold'], 'none');
        expect(decoded.reviewFields['initial_threshold'], '沿用现有机构阈值');
        expect(
            decoded.reviewFields['governance_detail'], contains('R_EXISTING'));
        expect(
            decoded.reviewFields['governance_detail'], contains('0xff00807f'));
        expect(decoded.reviewFields['governance_detail'], contains(personCid));
      }
      final call = roleCall();
      final actionEnd = call.length -
          compactVec(registryActorCid).length -
          compactVec('RCHAIR').length -
          37;
      expect(
          PayloadDecoder.decode(
              hexOf(withSigningTail(
                  [...call.take(actionEnd), 0, ...call.skip(actionEnd)])),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test(
      'decodes current propose_create_personal with regular_threshold field',
      () {
        final name = utf8.encode('家庭基金');
        final admins = [
          personalMember(List<int>.filled(32, 0x11), '张', '三'),
          personalMember(List<int>.filled(32, 0x22), '李', '四'),
          personalMember(List<int>.filled(32, 0x33), '管理', '员'),
        ];
        final payload = Uint8List.fromList([
          0x07,
          0x00,
          (name.length << 2) & 0xff,
          ...name,
          (admins.length << 2) & 0xff,
          ...admins.expand((admin) => admin),
          ...u32Le(3),
          ...u128LeForTest(BigInt.from(12345)),
        ]);

        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork);

        expect(decoded, isNotNull);
        expect(decoded!.action, 'propose_create_personal');
        expect(decoded.fields['account_name'], '家庭基金');
        expect(decoded.reviewFields['admins'], contains('张三('));
        expect(decoded.reviewFields['admins'], contains('管理员('));
        expect(decoded.fields['admins_len'], '3');
        expect(decoded.fields['regular_threshold'], '3/3');
        expect(decoded.fields['create_threshold'], '3/3');
        expect(decoded.fields['amount_yuan'], '123.45 元');
        expect(decoded.fields.containsKey('threshold'), isFalse);
      },
    );

    test('rejects propose_create_personal without regular_threshold', () {
      final name = utf8.encode('家庭基金');
      final admins = [
        personalMember(List<int>.filled(32, 0x11), '张', '三'),
        personalMember(List<int>.filled(32, 0x22), '李', '四'),
        personalMember(List<int>.filled(32, 0x33), '王', '五'),
      ];
      final payload = Uint8List.fromList([
        0x07,
        0x00,
        (name.length << 2) & 0xff,
        ...name,
        (admins.length << 2) & 0xff,
        ...admins.expand((admin) => admin),
        ...u128LeForTest(BigInt.from(12345)),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNull);
    });

    test(
      'accepts personal ordinary threshold below majority but rejects zero and overflow',
      () {
        final name = utf8.encode('家庭基金');
        final admins = [
          personalMember(List<int>.filled(32, 0x11), '张', '三'),
          personalMember(List<int>.filled(32, 0x22), '李', '四'),
          personalMember(List<int>.filled(32, 0x33), '王', '五'),
          personalMember(List<int>.filled(32, 0x44), '赵', '六'),
        ];
        final payload = Uint8List.fromList([
          0x07,
          0x00,
          (name.length << 2) & 0xff,
          ...name,
          (admins.length << 2) & 0xff,
          ...admins.expand((admin) => admin),
          ...u32Le(2),
          ...u128LeForTest(BigInt.from(12345)),
        ]);

        final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
            network: ChainRegistry.defaultNetwork);

        expect(decoded, isNotNull);
        expect(decoded!.fields['regular_threshold'], '2/4');
        expect(decoded.fields['create_threshold'], '4/4');
        for (final threshold in [0, 5]) {
          final invalid = Uint8List.fromList([
            ...payload.take(payload.length - 20),
            ...u32Le(threshold),
            ...payload.skip(payload.length - 16)
          ]);
          expect(
              PayloadDecoder.decode(hexOf(withSigningTail(invalid)),
                  network: ChainRegistry.defaultNetwork),
              isNull);
        }
      },
    );

    test('rejects propose_create_personal with admins_len and threshold', () {
      final name = utf8.encode('家庭基金');
      final admins = [List<int>.filled(32, 0x11), List<int>.filled(32, 0x22)];
      final payload = Uint8List.fromList([
        0x07,
        0x00,
        (name.length << 2) & 0xff,
        ...name,
        2,
        0,
        0,
        0,
        (admins.length << 2) & 0xff,
        ...admins.expand((admin) => admin),
        2,
        0,
        0,
        0,
        ...u128LeForTest(BigInt.from(111)),
      ]);

      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);

      expect(decoded, isNull);
    });
    // 跨端 call data 字节一致性金标： / Cross-end call data byte consistency golden fixtures:
    // 当前金标固化公民账户投票交易与发行提案交易，统一真源在 / At present, golden fixtures solidifies citizen account voting transactions and issuance proposal transactions, and the unified true source is in
    // test/signing/（冻结自 runtime fixture），钱包与链协议 / Test/signing/ (freeze from runtime fixture), wallet and chain protocol
    // 三处必须产出同一序列。 / Three places must produce the same sequence.
    // 任何一端编码漂移 → 这里直接断言失败。 / Any end of the code drift → here directly assertions fail.
    Map<String, dynamic> readFixture() {
      final candidates = [File('test/signing/call.json')];
      final file = candidates.firstWhere(
        (candidate) => candidate.existsSync(),
        orElse: () => candidates.first,
      );
      final raw = file.readAsStringSync();
      return jsonDecode(raw) as Map<String, dynamic>;
    }

    test('call data 金标 cast_referendum：decoder 解出账户投票字段', () {
      final fixture = readFixture();
      final caseEntry = (fixture['cases'] as List).firstWhere(
        (e) => e['name'] == 'cast_referendum',
      );
      final hex = caseEntry['expected_call_data_hex'] as String;
      expect(caseEntry['pallet_index'], 21);
      expect(caseEntry['call_index'], 1);
      expect(hex.toLowerCase().startsWith('0x1501'), isTrue);
      // fixture 固化的是纯 call_data,真实 QR 还带签名扩展尾。 / The fixture is pure call_data, and the real QR also has a signature extension tail.
      final decoded = PayloadDecoder.decode(
          hexOf(withSigningTail(bytesFromHex(hex))),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'cast_referendum');
      expect(decoded.fields['proposal_id'], '99');
      expect(decoded.fields['approve'], 'true');
    });

    // 历史协议升级 decoder 用例已删除：同上，SCALE decoder 不得处理已移除的调用。 / The historical protocol upgrade decoder use case has been deleted: same as above, SCALE decoder shall not process removed calls.
    // 整体下线,fixture 走 OfflineSignService.verifyPayload 的哈希直签例外。 / The whole is offline, and the fixture goes to the hash direct signing exception of OfflineSignService.verifyPayload.

    test('decodes propose_issuance (pallet=8 call=0) 当前字段', () {
      final reason = utf8.encode('紧急救灾');
      final totalFen =
          BigInt.from(50000000); // 金额为500_000.00 GMB。 / 500_000.00 GMB
      final totalLe = List<int>.filled(16, 0);
      var tmp = totalFen;
      for (var i = 0; i < 16; i++) {
        totalLe[i] = (tmp & BigInt.from(0xFF)).toInt();
        tmp = tmp >> 8;
      }
      // allocations: 2 项, 每项 32B + 16B = 48B / Allocations: 2 items, each 32B + 16B = 48B
      final alloc1 = [
        ...List<int>.filled(32, 0xA1),
        ...List<int>.filled(16, 0x00),
      ];
      final alloc2 = [
        ...List<int>.filled(32, 0xA2),
        ...List<int>.filled(16, 0x00),
      ];
      final payload = Uint8List.fromList([
        0x08, 0x00, // 模块索引为8，调用索引为0。 / pallet=8 call=0
        ...compactVec(nrcActorCid),
        ...compactVec('COMMITTEE_MEMBER'),
        (reason.length << 2) & 0xff,
        ...reason,
        ...totalLe,
        // 分配列表包含2项。 / allocations Vec count=2
        (2 << 2) & 0xff,
        ...alloc1,
        ...alloc2,
      ]);
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(payload)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_issuance');
      expect(decoded.fields['actor_cid_number'], nrcActorCid);
      expect(decoded.fields['proposer_role_code'], 'COMMITTEE_MEMBER');
      expect(decoded.fields['reason'], '紧急救灾');
      expect(decoded.fields['allocation_count'], '2');
      expect(decoded.fields.containsKey('eligible_total'), isFalse);
    });

    test('rejects propose_issuance without proposer_role_code', () {
      final reason = utf8.encode('旧载荷');
      final payload = Uint8List.fromList([
        0x08,
        0x00,
        ...compactVec(nrcActorCid),
        (reason.length << 2) & 0xff,
        ...reason,
        ...List<int>.filled(16, 0),
        0x00,
      ]);

      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(payload)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });
    // 签名扩展尾校验(2026-06-10):真实 QR payload_hex = call_data + 扩展尾。 / Signature extended tail verification (2026-06-10): real QR payload_hex = call_data + extended tail.
    // 历史 bug:84080b6a 把多个分支改成"严格到尾"却没算扩展尾, / Historical bug: 84080b6a Change multiple branches to "strict to the end" but do not include the extended tail,
    // 国家储委会转账提案等 9 类提案扫码必红。本组用例锁死两端约定: / 9 types of proposals, such as the transfer proposal of the National Reserve Commission, must be popular by scanning the code. The use case of this group locks the agreement at both ends:
    // 带合法尾 → 解码成功;裸 call_data / 篡改尾 → null(红色拒签)。 / With legal tail → decoding successful; naked call_data / tamper tail → null (red rejection).
    List<int> buildNrcTransferCallData() => [
          0x11, 0x00,
          0x01, // 机构字段存在，编码为Some。 / institution Some
          ...compactVec(nrcActorCid),
          0x01, // 提案人岗位码存在，编码为Some。 / proposer_role_code Some
          ...compactVec('COMMITTEE_MEMBER'),
          ...List<int>.filled(32, 0x66), // funding_account_id
          ...List<int>.filled(32, 0x44), // 受益人 / beneficiary
          ...u128LeForTest(BigInt.from(12345)),
          0x00, // remark 空 Vec / Remark empty Vec
        ];

    test('decodes 国家储委会 propose_transfer 带真实签名扩展尾', () {
      final decoded = PayloadDecoder.decode(
          hexOf(withSigningTail(buildNrcTransferCallData())),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_transfer');
      expect(decoded.fields['actor_cid_number'], nrcActorCid);
      expect(
        decoded.fields['institution_account_id'],
        '0x${hexLower(List<int>.filled(32, 0x66))}',
      );
      expect(decoded.fields['amount_yuan'], '123.45 元');
      expect(decoded.fields['remark'], '');
    });

    test('propose_transfer 大 nonce(两字节 Compact)尾部同样接受', () {
      final decoded = PayloadDecoder.decode(
          hexOf(withSigningTail(buildNrcTransferCallData(), nonce: 1000)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_transfer');
    });

    test('rejects 裸 call_data(无签名扩展尾)', () {
      expect(
        PayloadDecoder.decode(hexOf(buildNrcTransferCallData()),
            network: ChainRegistry.defaultNetwork),
        isNull,
        reason: '真实 SigningPayload 必带扩展尾,裸 call_data 拒签',
      );
    });

    test('rejects 非零 tip 的签名扩展尾', () {
      final payload = withSigningTail(buildNrcTransferCallData(), tip: 1);
      expect(
        PayloadDecoder.decode(hexOf(payload),
            network: ChainRegistry.defaultNetwork),
        isNull,
        reason: 'tip 不属于五类交易费，冷钱包必须在签名前拒绝非零 tip',
      );
    });

    test('rejects 篡改的签名扩展尾', () {
      final callData = buildNrcTransferCallData();
      final good = withSigningTail(callData);

      // 交易有效期不是immortal模式（0x00）。 / era ≠ immortal(0x00)
      final badEra = Uint8List.fromList(good);
      badEra[callData.length] = 0x15;
      expect(
          PayloadDecoder.decode(hexOf(badEra),
              network: ChainRegistry.defaultNetwork),
          isNull);

      // immortal 下 birth hash 必等于 genesis hash / Immortal birth hash must be equal to genesis hash
      final badBirth = Uint8List.fromList(good);
      badBirth[badBirth.length - 2] ^= 0xff;
      expect(
          PayloadDecoder.decode(hexOf(badBirth),
              network: ChainRegistry.defaultNetwork),
          isNull);

      // call_data 与尾部之间夹带多余字节 / There are extra bytes between call_data and the tail
      expect(
        PayloadDecoder.decode(hexOf([...callData, 0xee, ...signingTail()]),
            network: ChainRegistry.defaultNetwork),
        isNull,
      );

      // 尾部末尾多挂字节 / Multi-hang bytes at the end of the tail
      expect(
          PayloadDecoder.decode(hexOf([...good, 0x00]),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });
  });

  // 立法院 Legislation(25) + 立法投票 LegislationVote(26),布局逐字段对齐 / Legislative Yuan Legislation(25) + Legislative Voting LegislationVote(26), layout field-by-field alignment
  // citizenchain runtime + citizenapp legislation_codec。夹具必须带签名扩展尾。 / Citizenchain runtime + citizenapp legislation_codec. Fixtures must have a signature extension tail.
  group('立法 pallet 解码(Legislation 25 / LegislationVote 26)', () {
    const firstHouseCid = 'ZS001-NLG0H-100000001-2026';
    const secondHouseCid = 'ZS001-NLG0H-100000002-2026';
    const executiveCid = 'ZS001-PRS0G-100000003-2026';
    const legislatureCid = 'ZS001-PLG0H-100000004-2026';
    const proposerRoleCode = 'REPRESENTATIVE';

    // 一章一节一条无款的最小章节树。 / One chapter, one section, the smallest chapter tree without a paragraph.
    List<int> minimalChapters() => [
          ...compactU32(1), // 1 章 / Chapter 1
          ...u32Le(1), // 章编号 / Chapter.number
          ...compactVec('总则'), // 章标题 / Chapter.title
          0x00, // 无章英文标题：Chapter.title_en=None。 / Chapter.title_en None
          ...compactU32(1), // 1 节 / 1 section
          ...u32Le(1), // 节编号 / Section.number
          ...compactVec('第一节'), // 节标题 / Section.title
          0x00, // 无节英文标题：Section.title_en=None。 / Section.title_en None
          ...compactU32(1), // 1 条 / 1 article
          ...u32Le(1), // 条编号 / Article.number
          ...compactVec('第一条'), // 条标题 / Article.title
          0x00, // 无条英文标题：Article.title_en=None。 / Article.title_en None
          ...compactVec('正文内容'), // 条正文 / Article.body
          0x00, // 无条英文正文：Article.body_en=None。 / Article.body_en None
          ...compactU32(0), // 0 款 / 0 style
        ];

    test('decodes propose_enact_law (25.0)', () {
      final callData = [
        25, 0,
        1, // 法律层级为全国性法律：tier=National(1)。 / tier = National(1)
        0, 0, 0, 0, // 全国地域固定四零字节 / National geographical fixed 40 bytes
        ...compactU32(2), // houses 2 项 / Houses 2 items
        ...compactVec(firstHouseCid),
        ...compactVec(secondHouseCid),
        ...compactVec(nrcActorCid),
        ...compactVec(proposerRoleCode),
        ...compactVec(executiveCid),
        0x00, // 无立法机构：legislature=None。 / legislature None
        2, // 投票类型为重大案：vote_type=Major(2)。 / vote_type = Major(2)
        ...compactVec('教育法'), // 标题。 / title
        0x00, // 无英文标题：title_en=None。 / title_en None
        ...minimalChapters(),
        ...u64Le(
            5000), // effective_at: unix 毫秒 / effective_at: unix milliseconds
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_enact_law');
      expect(decoded.fields['title'], '教育法');
      expect(decoded.fields['tier'], '国家级');
      expect(decoded.fields['scope_code'], 'CN');
      expect(decoded.fields['vote_type'], '重要案');
      expect(decoded.fields['chapter_count'], '1');
      expect(decoded.fields['article_count'], '1');
      expect(decoded.fields['effective_at'], '5000');
      expect(decoded.fields['houses'], '$firstHouseCid、$secondHouseCid');
      expect(decoded.fields['actor_cid_number'], nrcActorCid);
      expect(decoded.fields['proposer_role_code'], proposerRoleCode);
      expect(decoded.fields['executive_cid_number'], executiveCid);

      // 复用相同载荷，只替换固定地域槽；院序列和后续字段位置必须保持。 / Reuse the same load and only replace the fixed geographical slot; the position of the courtyard sequence and subsequent fields must be maintained.
      for (final entry in [
        (2, [71, 68, 0, 0], 'GD'),
        (3, [71, 68, 1, 0], 'GD001'),
        (3, [71, 90, 1, 0], 'GZ001'),
        (3, [71, 68, 231, 3], 'GD999'),
      ]) {
        final regional = List<int>.of(callData)..[2] = entry.$1;
        regional.setRange(3, 7, entry.$2);
        final result = PayloadDecoder.decode(hexOf(withSigningTail(regional)),
            network: ChainRegistry.defaultNetwork);
        expect(result?.fields['scope_code'], entry.$3);
        expect(result?.fields['houses'], decoded.fields['houses']);
        expect(result?.fields['effective_at'], '5000');
      }
      for (final entry in [
        (
          1,
          [71, 68, 0, 0]
        ), // 全国不能携省码。 / You can't carry the provincial code all over the country.
        (
          2,
          [0, 0, 0, 0]
        ), // 省级不能回退为全国。 / A provincial scope must never fall back to nationwide.
        (2, [103, 100, 0, 0]), // 小写省码拒绝。 / Reject the small code.
        (
          2,
          [71, 68, 1, 0]
        ), // 省级不携市号。 / The provincial level does not carry the city number.
        (
          3,
          [71, 68, 232, 3]
        ), // 超出原三位市号形状。 / It exceeds the shape of the original three cities.
      ]) {
        final invalid = List<int>.of(callData)..[2] = entry.$1;
        invalid.setRange(3, 7, entry.$2);
        expect(
            PayloadDecoder.decode(hexOf(withSigningTail(invalid)),
                network: ChainRegistry.defaultNetwork),
            isNull);
      }
    });

    test('rejects propose_enact_law with tier=Constitution(0)', () {
      final callData = [
        25, 0,
        0, // tier = Constitution(0) → 立法入口禁止新立宪法 / Tier = Constitution(0) → Legislative entrance prohibits the establishment of a new constitution
        ...u32Le(0),
        ...compactU32(1),
        ...compactVec(firstHouseCid),
        ...compactVec(nrcActorCid),
        ...compactVec(proposerRoleCode),
        ...compactVec(executiveCid),
        0x00,
        0,
        ...compactVec('宪法'),
        0x00,
        ...minimalChapters(),
        ...u64Le(1),
      ];
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(callData)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('rejects propose_enact_law with out-of-range vote_type', () {
      final callData = [
        25, 0,
        1,
        ...u32Le(0),
        ...compactU32(1),
        ...compactVec(firstHouseCid),
        ...compactVec(nrcActorCid),
        ...compactVec(proposerRoleCode),
        ...compactVec(executiveCid),
        0x00,
        9, // 非法 vote_type / Illegal vote_type
        ...compactVec('法'),
        0x00,
        ...minimalChapters(),
        ...u64Le(1),
      ];
      expect(
          PayloadDecoder.decode(hexOf(withSigningTail(callData)),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('decodes propose_amend_law (25.1)', () {
      final callData = [
        25, 1,
        ...u64Le(42), // law_id
        ...compactVec(nrcActorCid),
        ...compactVec(proposerRoleCode),
        ...compactVec(executiveCid),
        0x01,
        ...compactVec(
            legislatureCid), // 存在立法机构：legislature=Some。 / legislature Some
        4, // 投票类型为特别案：vote_type=Special(4)。 / vote_type = Special(4)
        ...compactVec('修订版'),
        0x00,
        ...minimalChapters(),
        ...u64Le(7777),
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_amend_law');
      expect(decoded.fields['law_id'], '42');
      expect(decoded.fields['title'], '修订版');
      expect(decoded.fields['vote_type'], '特别案（强制公投）');
      expect(decoded.fields['effective_at'], '7777');
      expect(decoded.fields['actor_cid_number'], nrcActorCid);
      expect(decoded.fields['proposer_role_code'], proposerRoleCode);
      expect(decoded.fields['executive_cid_number'], executiveCid);
      expect(decoded.fields['legislature_cid_number'], legislatureCid);
    });

    test('decodes propose_repeal_law (25.2)', () {
      final callData = [
        25, 2,
        ...u64Le(7), // law_id
        ...compactVec(nrcActorCid),
        ...compactVec(proposerRoleCode),
        ...compactVec(executiveCid),
        0x00, // 无立法机构：legislature=None。 / legislature None
        0, // 投票类型为普通案：vote_type=Regular(0)。 / vote_type = Regular(0)
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'propose_repeal_law');
      expect(decoded.fields['law_id'], '7');
      expect(decoded.fields['vote_type'], '常规案');
      expect(decoded.fields['actor_cid_number'], nrcActorCid);
      expect(decoded.fields['proposer_role_code'], proposerRoleCode);
      expect(decoded.fields['executive_cid_number'], executiveCid);
    });

    test('LegislationVote 保留 call 0 空洞并拒绝旧载荷', () {
      final callData = [
        26, 0,
        3, // PopulationScope::Town
        ...compactVec('GZ'),
        ...compactVec('001'),
        ...compactVec('001001'),
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNull);
    });

    test('decodes cast_representative_vote (26.1)', () {
      final callData = [
        26,
        1,
        ...u128LeForTest(BigInt.from(99)),
        ...compactVec('SENATOR'),
        0x01
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'cast_representative_vote');
      expect(decoded.fields['proposal_id'], '99');
      expect(decoded.fields['voter_role_code'], 'SENATOR');
      expect(decoded.fields['approve'], 'true');
    });

    test('decodes cast_referendum_vote (26.2)', () {
      final callData = [
        26, 2,
        ...u128LeForTest(BigInt.from(55)), // proposal_id
        0x00, // 赞成标记为false。 / approve = false
      ];
      final decoded = PayloadDecoder.decode(hexOf(withSigningTail(callData)),
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'cast_referendum_vote');
      expect(decoded.fields['proposal_id'], '55');
      expect(decoded.fields['approve'], 'false');
    });

    test(
        'decodes executive_sign (26.3) / override_sign (26.4) / guard_vote (26.5)',
        () {
      final exec = PayloadDecoder.decode(
          hexOf(
              withSigningTail([26, 3, ...u128LeForTest(BigInt.from(1)), 0x01])),
          network: ChainRegistry.defaultNetwork);
      expect(exec?.action, 'executive_sign');
      final override = PayloadDecoder.decode(
          hexOf(
              withSigningTail([26, 4, ...u128LeForTest(BigInt.from(2)), 0x00])),
          network: ChainRegistry.defaultNetwork);
      expect(override?.action, 'override_sign');
      final guard = PayloadDecoder.decode(
          hexOf(
              withSigningTail([26, 5, ...u128LeForTest(BigInt.from(3)), 0x01])),
          network: ChainRegistry.defaultNetwork);
      expect(guard?.action, 'guard_vote');
    });

    test('rejects 裸 call_data 无签名尾(立法投票)', () {
      expect(
          PayloadDecoder.decode(
              hexOf([26, 1, ...u128LeForTest(BigInt.from(1)), 0x01]),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });
  });

  // 二进制前缀域金标：冷钱包 decode() 必须能解析对应的链上构造结果。 / Binary prefix domain golden fixtures: Cold wallet decode() must be able to parse the corresponding on-chain construction results.
  // 用相同 4B 前缀(GMB||0x18 / GMB||0x19)构造的 payload。fixture 是 Rust 切片 / Payload constructed with the same 4B prefix (GMB||0x18 / GMB||0x19). Fixture is Rust slice
  // 导出的副本(canonical 真源 primitives/tests/fixtures),四方逐字节锁步。 / The exported copy (canonical true source primitives/tests/fixtures), four-way byte-by-byte lock step.
  group('二进制前缀域金标(node/citizenapp 构造 ↔ 冷钱包 decode 锁步)', () {
    final file = File(
      'test/signing/binary.json',
    );
    if (!file.existsSync()) {
      throw StateError('缺少链端权威金标：test/signing/binary.json');
    }
    final root = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    final vectors = (root['vectors'] as List).cast<Map<String, dynamic>>();
    final byTag = {for (final v in vectors) v['op_tag'] as String: v};

    test(
      'ROLE_ACCESS fixture payload → decode 解出 role_access',
      () {
        final v = byTag['0x18']!;
        final inputs = v['sample_inputs'] as Map<String, dynamic>;
        final decoded = PayloadDecoder.decode('0x${v['payload_hex']}',
            network: ChainRegistry.defaultNetwork);
        expect(decoded, isNotNull);
        expect(decoded!.action, 'role_access');
        // institution_code = "NRC"(fixture sample),kind=0 与 NRC 固定治理码匹配。 / institution_code = "NRC"(fixture sample),kind=0 matches the NRC fixed governance code.
        expect(decoded.fields['institution_code'], isNotEmpty);
        expect(decoded.fields['cid_number'], inputs['cid_number']);
        expect(decoded.fields.containsKey('account_id'), isFalse);
      },
    );

    test(
        'CLEARING_DECRYPT fixture payload → decode 解出 clearing_decrypt + cid_number',
        () {
      final v = byTag['0x19']!;
      final inputs = v['sample_inputs'] as Map<String, dynamic>;
      final decoded = PayloadDecoder.decode('0x${v['payload_hex']}',
          network: ChainRegistry.defaultNetwork);
      expect(decoded, isNotNull);
      expect(decoded!.action, 'clearing_decrypt');
      expect(decoded.fields['cid_number'], inputs['cid_number']);
    });
  });
}

Uint8List _institutionBytes(String value) {
  final raw = value.replaceFirst('0x', '');
  return Uint8List.fromList(List.generate(raw.length ~/ 2,
      (i) => int.parse(raw.substring(i * 2, i * 2 + 2), radix: 16)));
}

// 用链端黄金向量验证SCALE解码及截断、超长和尾随数据拒绝。 / Use the chain-end gold vector to verify SCALE decoding and truncation, over-long and tailing data rejection.

// SCALE **解码**金标锁(citizenwallet ⇔ citizenchain)。 / SCALE **decoding** golden fixtures lock (citizenwallet ⇔ citizenchain).
//
// 本测试读取本仓镜像；镜像更新必须与公民链公开真源一致。 / This test reads the mirror image of this warehouse; the mirror image update must be consistent with the original source of CitizenChain.
//
// 为什么解码方向必须单独锁:编码错会签出链端不认的交易,当场失败; / Why the decoding direction must be locked separately: coding error will sign out the unrecognized transaction at the chain end and fail on the spot;
// 解码错则是**冷钱包给用户展示的交易内容与实际要签的不符**——用户在错误信息下 / The decoding error means that ** the transaction content displayed by the cold wallet to the user does not match the actual one to be signed ** - the user is under the error message
// 按下签名。后者危险一个量级,而 citizenwallet 正是唯一的出签设备。 / Press the signature button. The latter is a magnitude more dangerous, and citizenwallet is the only visa-issing device.
//
// 关键设计:payload 的长度前缀字节**直接取自真源 hex**(parity-scale-codec 生成), / Key design: the length prefix byte of payload** is directly taken from the real source hex** (parity-scale-codec generation),
// 本文件不做任何 compact 编码。这样测的是「解码器能否正确解析链端真值」, / This document does not do any compact coding. In this way, it is tested whether the decoder can correctly parse the true value of the chain end.
// 而不是「解码器与本测试的编码实现是否自洽」。 / Instead of "whether the decoder is in harmony with the coding implementation of this test".
//
// 真源:citizenchain/runtime/primitives/tests/fixtures/scale.json / Source: citizenchain/runtime/primitives/tests/fixtures/scale.json
// 生成器:citizenchain/runtime/primitives/tests/scale_codec_golden.rs / Generator: citizenchain/runtime/primitives/tests/scale_codec_golden.rs

const String _vectorsPath = 'test/signing/scale.json';

/// transfer_with_remark 的 pallet/call 索引(与本文件其余解码用例同源)。 / The pallet/call indices for transfer_with_remark share the same source as the other decoder tests in this file.
const List<int> _transferCallPrefix = [0x04, 0x00];

Uint8List _hexToBytes(String hex) {
  final clean = hex.toLowerCase().replaceFirst('0x', '');
  final out = Uint8List(clean.length ~/ 2);
  for (var i = 0; i < out.length; i += 1) {
    out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

String _hexOf(List<int> payload) =>
    '0x${payload.map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';

List<int> _u128Le(BigInt value) {
  final out = List<int>.filled(16, 0);
  var tmp = value;
  for (var i = 0; i < 16; i++) {
    out[i] = (tmp & BigInt.from(0xFF)).toInt();
    tmp = tmp >> 8;
  }
  return out;
}

/// compact 编码,仅供**构造非法输入**用(fail-closed 用例)。 / Compact coding, only for **construction illegal input** (fail-closed use case).
/// 合法路径一律直接使用真源 hex,不经过本函数。 / All legal paths use the true source hex directly without going through this function.
List<int> _compactU32(int value) {
  if (value < 64) return [value << 2];
  if (value < 16384) {
    final v = (value << 2) | 1;
    return [v & 0xff, (v >> 8) & 0xff];
  }
  final v = (value << 2) | 2;
  return [v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff];
}

void _registerScale() {
  final tailGenesis = List<int>.generate(32, (i) => 0x49 ^ i);
  List<int> signingTail() => [
        0x00,
        ..._compactU32(1), // 交易序号 / nonce
        ..._compactU32(0), // 小费 / tip
        0x00,
        1, 0, 0, 0, // 运行时规格版本：小端u32。 / spec_version u32 LE
        ...(ByteData(4)..setUint32(0, 8, Endian.little))
            .buffer
            .asUint8List(), // 唯一交易版本声明 / Unique transaction version statement
        ...tailGenesis,
        ...tailGenesis,
        0x00,
      ];

  final dest = ReferenceKeyring.sr25519.fromSeed(Uint8List(32));
  dest.cc58Format = 2027;
  // 参考密钥对的 bytes() 返回 Uint8List；在测试边界 / The reference key pair returns Uint8List from bytes(); at the test boundary,
  // 明确收敛为字节列表，避免非法载荷夹具被推断成 List<dynamic>。 / Clearly converge into a byte list to avoid illegal load fixtures being inferred into List<dynamic>.
  final List<int> destBytes = dest.bytes().cast<int>();

  /// 用**给定的原始 remark 段字节**拼一笔完整的 transfer payload。 / Spell a complete transfer payload with **given original remark segment byte**.
  /// remarkSegment 应为 `compact(len) ++ utf8`,合法路径下直接来自真源 hex。 / remarkSegment should be `compact(len) ++ utf8`, which comes directly from the real source hex under the legal path.
  String buildTransfer(List<int> remarkSegment) => _hexOf([
        ..._transferCallPrefix,
        ...destBytes,
        ..._u128Le(BigInt.from(23400)),
        ...remarkSegment,
        ...signingTail(),
      ]);

  final file = File(_vectorsPath);
  final canonical = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final stringVectors =
      (canonical['scale_string'] as List).cast<Map<String, dynamic>>();

  group('SCALE 解码与已验真链端镜像一致', () {
    test('真源向量可读且非空', () {
      // 读成空数组时下面的循环一条用例都不生成而整体显示通过,这条挡住金标静默失效。 / When read as an empty array, none of the following loop use cases is generated and the whole is displayed as a pass, which blocks the golden fixtures silent invalidation.
      expect(file.existsSync(), isTrue,
          reason: '真源不可达,cwd=${Directory.current.path}');
      expect(stringVectors, isNotEmpty);
    });

    for (final vector in stringVectors) {
      final value = vector['value'] as String;
      final utf8Len = vector['utf8_len'] as int;
      final label = value.length > 20 ? '${value.substring(0, 20)}…' : value;

      test('解码链端编码的 remark(${jsonEncode(label)},$utf8Len 字节)', () {
        // 长度前缀 + 内容整段来自真源,本测试不做任何 compact 编码。 / The length prefix + the whole content segment comes from the real source, and this test does not do any compact coding.
        final decoded = PayloadDecoder.decode(
            buildTransfer(_hexToBytes(vector['hex'] as String)),
            network: ChainRegistry.defaultNetwork);

        expect(decoded, isNotNull, reason: '解码器拒绝了链端合法编码');
        expect(decoded!.action, 'transfer');
        // remark 出现在 summary 的「，备注：」之后;空串时不带该后缀。 / Remark appears after the ", note:" of summary; the suffix is not added when the string is empty.
        if (value.isEmpty) {
          expect(decoded.summary.contains('备注'), isFalse,
              reason: '空 remark 不应产生备注后缀');
        } else {
          expect(decoded.summary.contains(value), isTrue,
              reason: '解出的 remark 与链端原文不一致(长度前缀解析错误?)');
        }
      });
    }
  });

  group('解码器 fail-closed 边界', () {
    // 真源向量只覆盖合法编码。非法长度前缀必须整笔拒绝,不得截断出一段"看起来正常" / True source vectors only cover the legal code. Illegal length prefixes must be rejected as a whole, and a paragraph of "looks normal" must not be truncated.
    // 的 remark —— 那会让用户看到与实际签名内容不符的交易摘要。 / The remark - it will allow users to see the transaction summary that does not match the actual signature content.
    test('声明长度超过剩余字节时整笔拒绝', () {
      // 声明 200 字节但只给 4 字节内容。 / Declare 200 bytes but only give 4 bytes of content.
      final bogus = [..._compactU32(200), 0x61, 0x62, 0x63, 0x64];
      expect(
          PayloadDecoder.decode(buildTransfer(bogus),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('两字节档前缀被截断时整笔拒绝', () {
      // 64 字节档的前缀是 2 字节(0x01 0x01),这里只给第一个字节后即结束 remark 段。 / The prefix of the 64-byte file is 2 bytes (0x01 0x01). Here, only the first byte is given to end the remark segment.
      final truncated = [0x01];
      expect(
          PayloadDecoder.decode(buildTransfer(truncated),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });

    test('声明长度 0 但尾部不是合法签名尾时拒绝', () {
      // remark 段声明 0 字节,随后塞入非签名尾的垃圾字节。 / The remark segment declares 0 bytes, and then stuffs the non-signature ending junk byte.
      final badTail = [
        ..._transferCallPrefix,
        ...destBytes,
        ..._u128Le(BigInt.from(23400)),
        ..._compactU32(0),
        0xde,
        0xad,
        0xbe,
        0xef,
      ];
      expect(
          PayloadDecoder.decode(_hexOf(badTail),
              network: ChainRegistry.defaultNetwork),
          isNull);
    });
  });
}

List<Map<String, dynamic>> exchangeReviewVectors() {
  // 钱包审阅场景由本产品持有，公共call.json始终与协议所有者原件相同。
  return const [
    {
      "name": "crosschain_send",
      "action_code": 7170,
      "expected_call_data_hex":
          "0x1c02bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb18847a5dfd263272f2e7727836fe6582f8c4463ff48609df7b96d5e4d9dd24ddababababababababababababababababababababababababababababababababa08601000000000000000000000000000038d360ba010000",
      "expected_byte_length": 122
    },
    {
      "name": "transfer_foreign",
      "action_code": 7174,
      "expected_call_data_hex":
          "0x1c06ccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccabababababababababababababababababababababababababababababababab0000a0dec5adc9353600000000000000",
      "expected_byte_length": 82
    },
    {
      "name": "swap_exact_in",
      "action_code": 7427,
      "expected_call_data_hex":
          "0x1d030800012a0000001027000000000000000000000000000001000000000000000000000000000000abababababababababababababababababababababababababababababababab01",
      "expected_byte_length": 74
    },
    {
      "name": "swap_exact_out",
      "action_code": 7428,
      "expected_call_data_hex":
          "0x1d0408012a00000000e803000000000000000000000000000010270000000000000000000000000000abababababababababababababababababababababababababababababababab01",
      "expected_byte_length": 74
    }
  ];
}

List<int> exchangeCallBytes(String action) {
  final raw = exchangeReviewVectors()
          .singleWhere((row) => row['name'] == action)['expected_call_data_hex']
      as String;
  return [
    for (var i = 2; i < raw.length; i += 2)
      int.parse(raw.substring(i, i + 2), radix: 16)
  ];
}

String exchangePayload(List<int> call, {String? genesis, int tip = 0}) {
  final hash = genesis ?? ChainConstants.genesisHash;
  final root = [
    for (var i = 2; i < hash.length; i += 2)
      int.parse(hash.substring(i, i + 2), radix: 16)
  ];
  final bytes = [
    ...call,
    0,
    4,
    tip << 2,
    0,
    1,
    0,
    0,
    0,
    8,
    0,
    0,
    0,
    ...root,
    ...root,
    0
  ];
  return '0x${bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join()}';
}

void registerExchangeReview() {
  test('四个动作按独立调用字节金标完整解码，字段均有中文名', () {
    final vectors = exchangeReviewVectors();
    expect(vectors, hasLength(4));
    for (final row in vectors) {
      final call = exchangeCallBytes(row['name'] as String);
      expect(call.length, row['expected_byte_length']);
      expect((call[0] << 8) | call[1], row['action_code']);
      final decoded = PayloadDecoder.decode(exchangePayload(call));
      expect(decoded, isNotNull);
      expect(decoded!.action, row['name']);
      for (final key in decoded.reviewFields.keys) {
        expect(hasFieldLabel(key), isTrue, reason: key);
      }
      expect(decoded.reviewFields['offline_scope'], contains('不表示链上状态'));
    }
  });
  test('28号本币使用本地发行精度，未知发行链不猜精度', () {
    final native = PayloadDecoder.decode(
        exchangePayload(exchangeCallBytes('crosschain_send')))!;
    expect(native.fields['amount_raw'], '100000');
    expect(native.reviewFields['transfer_amount'], contains('1000.00'));
    expect(native.reviewFields['transfer_amount'], contains('GMB'));
    expect(native.reviewFields['transfer_fee_notice'], contains('离线未核验'));
    final foreign = PayloadDecoder.decode(
        exchangePayload(exchangeCallBytes('transfer_foreign')))!;
    expect(foreign.reviewFields['transfer_amount'],
        contains('1000000000000000000000 最小单位'));
    expect(foreign.reviewFields['transfer_amount'], contains('精度未确定'));
  });
  test('29号外来编号保留最小单位，精确区分最少到账和最大支出', () {
    final input = PayloadDecoder.decode(
        exchangePayload(exchangeCallBytes('swap_exact_in')))!;
    expect(input.reviewFields['output_asset'], contains('编号42'));
    expect(input.reviewFields['amount_out_min'], contains('1 最小单位'));
    expect(input.reviewFields['swap_fee_notice'], contains('实际执行费率离线未核验'));
    final output = PayloadDecoder.decode(
        exchangePayload(exchangeCallBytes('swap_exact_out')))!;
    expect(output.reviewFields['amount_in_max'], contains('10000 最小单位'));
    expect(output.reviewFields['amount_out'], contains('10'));
    expect(output.reviewFields, isNot(contains('amount_out_min')));
  });
  test('未知执行链显示签入创世哈希和原始数量，不冒用CN精度', () {
    final unknown = '0x${'99' * 32}';
    final decoded = PayloadDecoder.decode(
        exchangePayload(exchangeCallBytes('swap_exact_in'), genesis: unknown))!;
    expect(decoded.reviewFields['execution_chain'], contains(unknown));
    expect(decoded.reviewFields['amount_in'], contains('10000 最小单位'));
    expect(decoded.reviewFields['amount_in'], isNot(contains('GMB')));
  });
  test('截断、夹字节、裸调用、32B哈希、非零tip和未登记操作均不解析', () {
    for (final name in [
      'crosschain_send',
      'transfer_foreign',
      'swap_exact_in',
      'swap_exact_out'
    ]) {
      final call = exchangeCallBytes(name);
      for (final malformed in [
        call.sublist(0, call.length - 1),
        [...call, 0]
      ]) {
        expect(PayloadDecoder.decode(exchangePayload(malformed)), isNull);
      }
      expect(
          PayloadDecoder.decode(
              '0x${call.map((v) => v.toRadixString(16).padLeft(2, '0')).join()}'),
          isNull);
      expect(PayloadDecoder.decode(exchangePayload(call, tip: 1)), isNull);
    }
    expect(PayloadDecoder.decode('0x${'00' * 32}'), isNull);
    for (final index in [0, 1, 2, 5]) {
      final call = exchangeCallBytes('swap_exact_in')..[1] = index;
      expect(PayloadDecoder.decode(exchangePayload(call)), isNull);
    }
    final raw = exchangeCallBytes('swap_exact_in');
    raw[2] = 12;
    expect(PayloadDecoder.decode(exchangePayload(raw)), isNull);
    final badTag = exchangeCallBytes('swap_exact_in');
    badTag[3] = 2;
    expect(PayloadDecoder.decode(exchangePayload(badTag)), isNull);
    final dead = exchangeCallBytes('swap_exact_in');
    dead[dead.length - 1] = 0;
    expect(PayloadDecoder.decode(exchangePayload(dead)), isNull);
  });
  test('零金额、零限额与同链伪跨链拒绝，完整u128和u64边界不截断', () {
    final zero = exchangeCallBytes('swap_exact_in');
    for (var i = 9; i < 25; i++) {
      zero[i] = 0;
    }
    expect(PayloadDecoder.decode(exchangePayload(zero)), isNull);
    final limit = exchangeCallBytes('swap_exact_out');
    for (var i = 25; i < 41; i++) {
      limit[i] = 0;
    }
    expect(PayloadDecoder.decode(exchangePayload(limit)), isNull);
    final self = exchangeCallBytes('crosschain_send');
    final hash = ChainConstants.genesisHash;
    for (var i = 0; i < 32; i++) {
      self[2 + i] = int.parse(hash.substring(2 + i * 2, 4 + i * 2), radix: 16);
    }
    expect(PayloadDecoder.decode(exchangePayload(self)), isNull);
    final max = exchangeCallBytes('crosschain_send');
    for (var i = 98; i < 122; i++) {
      max[i] = 255;
    }
    final decoded = PayloadDecoder.decode(exchangePayload(max))!;
    expect(decoded.fields['amount_raw'],
        ((BigInt.one << 128) - BigInt.one).toString());
    expect(
        decoded.reviewFields['expires_at'], contains('18446744073709551615'));
  });
}
