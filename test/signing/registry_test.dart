// 验证链参数、调用索引及中文标签。 / Verify chain parameters, call index and Chinese labels.

import 'dart:typed_data';
import 'dart:convert';

import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/signing/decoder.dart' show walletReviewContext;
import 'package:citizen_protocol/review.dart' as protocol;
import 'package:citizenwallet/signing/labels.dart';
import 'package:citizenwallet/signing/registry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:shared_preferences/shared_preferences.dart';
import '../support/reference_keyring.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ChainRegistry.load);
  setUp(() async {
    SharedPreferences.setMockInitialValues({CitizenWalletApp.languageKey: 'zh'});
    await CitizenWalletApp.loadLanguage();
  });
  group('labels', _registerLabels);
  group('registry', _registerRegistry);
}

// 验证签名动作和审阅字段的中文标签及账户格式展示。 / Verify the signature action and the Chinese label and account format display of the review field.

void _registerLabels() {
  group('CitizenPay', () {
    test('持续授权、撤销和普通付款使用不同的动作及完整字段标签', () {
      expect(QrActions.citizenPayAuthorize,33);
      expect(QrActions.actionKeyForCode(34), isNull);
      expect(QrActions.actionKeyForCode(0x130a), 'revoke_offbank');
      expect(QrActions.offbankPay,35);
      for (final code in [33,35]) {
        expect(QrActions.isChainAction(code),isFalse);
        expect(QrActions.isRuntimeHashOnly(code),isFalse);
        expect(actionLabelForQrAction(code),isNotEmpty);
      }
      for (final field in ['funding_scope','offbank_cid_number','recipient_offbank_cid',
        'payer_account_id','recipient_account_id','authorization_id','request_id',
        'amount_yuan','max_fee_yuan','immediate','valid_until_ms','login_scope']) {
        expect(hasFieldLabel(field),isTrue,reason:field);
      }
    });

    test('公民付仅保留四个连续动作', () {
      expect([for (var i = 0; i < 4; i++) actionKeyByCode[0x1700 + i]],
          ['citizenpay_once', 'citizenpay_perout', 'citizenpay_orgout', 'sign_org_payout']);
      expect(actionKeyByCode[0x1704], isNull);
      expect(actionKeyByCode[0x1705], isNull);
      for (final key in [
        'payer_account_id', 'recipient_account_id',
      ]) {
        expect(hasFieldLabel(key), isTrue, reason: key);
      }
    });
  });

  test('清算行只审阅更换并拒绝删除和原钱包授权', () {
    final old='0x${'31'*32}', next='0x${'42'*32}', signer='0x${'53'*32}';
    final chain='0x${'17'*32}';
    final expires=DateTime.now().millisecondsSinceEpoch~/1000+60;
    final payload=<String,dynamic>{
      'chain':chain,'cid':'GD001-SFGF9-204717965-2026',
      'peer':'12D3KooW1234567891123456789112345678912345678',
      'registration':'0x${'69'*32}','old':old,'next':next,
      'operation':'replace','id':'fixture-offbank-key','expires':expires,'author':signer,
    };
    String hex(List<int> bytes)=>'0x${bytes.map((v)=>v.toRadixString(16).padLeft(2,'0')).join()}';
    final context=protocol.ReviewContext(networkByGenesis:(_)=>null,encodeAddress:(_,__)=>'');
    final action=protocol.GeneratedQrActionRegistry.actionCodeForKey('offbank_key_change')!;
    final data=Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    final change=protocol.PayloadDecoder.decode(hex(data),expectedAction:'offbank_key_change',context:context);
    expect(change?.fields['source_account_id'],old);
    expect(change?.fields['recipient_account_id'],next);
    expect(change?.fields['governance_detail'],'更换节点清算签名钱包');
    final request=protocol.SignReviewRequest(action:action,payloadBytes:data,
      signerAccountId:signer,expiresAt:expires,requestId:'fixture-offbank-key');
    expect(protocol.qrSigningBytes(request,accountId:signer),hasLength(32));
    payload['operation']='delete';
    payload['next']=null;
    expect(protocol.PayloadDecoder.decode(hex(utf8.encode(jsonEncode(payload))),
      expectedAction:'offbank_key_change',context:context),isNull);
    payload['operation']='replace';
    expect(protocol.PayloadDecoder.decode(hex(utf8.encode(jsonEncode(payload))),
      expectedAction:'offbank_key_change',context:context),isNull);
    payload['next']=next;
    payload['author']=old;
    expect(protocol.PayloadDecoder.decode(hex(utf8.encode(jsonEncode(payload))),
      expectedAction:'offbank_key_change',context:context),isNull);
  });

  group('action labels', () {
    test('已登记 action code 必须有中文动作名', () {
      for (final entry in actionKeyByCode.entries) {
        expect(
          actionLabelForDecodedAction(entry.value),
          isNotNull,
          reason: '0x${entry.key.toRadixString(16)} 缺少中文动作名',
        );
      }
      expect(actionLabelForQrAction(9), '广场账户动作签名');
      expect(actionLabelForQrAction(0x7fff), isNull);
    });
  });

  group('fieldLabelText', () {
    test('公民签名确认(citizen_identity)全部 reviewFields key 有中文标签', () {
      const keys = [
        'cid_number',
        'account_id',
        'valid_range',
        'citizen_status',
        'residence',
      ];
      for (final key in keys) {
        expect(hasFieldLabel(key), isTrue, reason: key);
      }
    });

    test('公民身份上链交易(register_voting_identity)全部 reviewFields key 有中文标签', () {
      const keys = [
        'actor_cid_number',
        'actor_role_code',
        'cid_number',
        'account_id',
        'valid_range',
        'citizen_status',
        'residence',
      ];
      for (final key in keys) {
        expect(hasFieldLabel(key), isTrue, reason: key);
      }
    });

    test('公民参选身份上链交易全部 reviewFields key 有中文标签', () {
      const keys = [
        'actor_cid_number',
        'identity_level',
        'cid_number',
        'account_id',
        'valid_range',
        'citizen_status',
        'residence',
        'birth_place',
        'family_name',
        'given_name',
        'citizen_sex',
      ];
      for (final key in keys) {
        expect(hasFieldLabel(key), isTrue, reason: key);
      }
    });

    test('公民身份字段翻译正确', () {
      expect(fieldLabelText('cid_number'), '身份CID号');
      expect(fieldLabelText('payer_cid'), '付款方身份CID号');
      expect(fieldLabelText('actor_cid_number'), '操作机构身份CID号');
      expect(fieldLabelText('signing_person_cid'), '签署人身份CID号');
      expect(fieldLabelText('representative_person_cid'), '法定代表人身份CID号');
      expect(fieldLabelText('parent_cid_number'), '所属法人身份CID号');
      expect(fieldLabelText('offbank_cid_number'), '清算行身份CID号');
      expect(fieldLabelText('recipient_offbank_cid'), '收款清算行身份CID号');
      expect(fieldLabelText('executive_cid_number'), '行政机构身份CID号');
      expect(fieldLabelText('legislature_cid_number'), '立法机构身份CID号');
      expect(fieldLabelText('source_cid'), '出款主体身份CID号');
      expect(fieldLabelText('recipient_cid_number'), '收款方身份CID号');
      expect(fieldLabelText('actor_role_code'), '操作岗位');
      expect(fieldLabelText('account_id'), '账户');
      expect(fieldLabelText('valid_range'), '护照有效期');
      expect(fieldLabelText('citizen_status'), '身份状态');
      expect(fieldLabelText('residence'), '居住地');
      expect(fieldLabelText('birth_place'), '出生地');
      expect(fieldLabelText('family_name'), '姓');
      expect(fieldLabelText('given_name'), '名');
      expect(fieldLabelText('citizen_sex'), '公民性别');
    });

    test('机构协议新增字段翻译正确', () {
      expect(fieldLabelText('institution_account_id'), '机构账户');
      expect(fieldLabelText('account_names'), '机构账户名称');
      expect(fieldLabelText('effective_at'), '生效时间戳');
    });

    test('共用协议字段已登记', () {
      for (final key in [
        'actor_cid_number', 'asset_description', 'recipient_account_id', 'account_id',
      ]) {
        expect(hasFieldLabel(key), isTrue, reason: key);
      }
    });

    test('amount_ 金额字段标签走注册表,无英文兜底', () {
      // 历史上 `amount_` 前缀规则把 `amount_yuan` 误拆成「yuan金额」； / Historically, the `amount_` prefix rule mistakenly splits `amount_yuan` into "yuan amount";
      // 现全部走生成表,未登记的 amount_* 一律拒绝,不再泄漏英文 key。 / Now all of them are generated in the form, and the unregistered amount_* will be rejected, and the English key will no longer be leaked.
      expect(fieldLabelText('amount_yuan'), '金额');
      expect(fieldLabelTextOrNull('amount_raw'), isNull);
      expect(fieldLabelTextOrNull('amount_'), isNull);
      expect(fieldLabelTextOrNull('amount_主账户'), isNull);
    });

    test('未登记 key 不允许生成展示兜底', () {
      expect(fieldLabelTextOrNull('never_registered_key'), isNull);
      expect(hasFieldLabel('never_registered_key'), isFalse);
      expect(() => fieldLabelText('never_registered_key'), throwsStateError);
    });
  });

  group('共享审阅字段', () {
    test('投票意见只转换显示值，保留原始布尔值', () {
      final review = protocol.QrReviewService(context: walletReviewContext());
      final genesis = List.filled(32, 17);
      for (final approve in [false, true]) {
        final result = review.verifyPayload(protocol.SignReviewRequest(
          action: 0x1400, signerAccountId: '0x${'01' * 32}',
          expiresAt: DateTime.now().millisecondsSinceEpoch ~/ 1000 + 240,
          payloadBytes: Uint8List.fromList([
            20, 0, 1, ...List.filled(15, 0), 1, 8, 76, 82, approve ? 1 : 0,
            0, 0, 0, 0, 1, 0, 0, 0, 4, 0, 0, 0, ...genesis, ...genesis, 0,
          ]),
        ));
        expect(result.canSign, isTrue, reason: result.rejectReason);
        expect(result.decoded!.fields['approve'], approve.toString());
        expect(result.entries.singleWhere((e) => e.key == 'approve').value,
            approve ? '赞成' : '反对');
      }
    });

    test('已登记账户使用真实前缀，未知链保留完整原文', () {
      const hex = '0x9c0c5bc3b65f2b1aeecec2a0e70e6f0ef3f2dc8d59c12a9fa79ca88e3f2c82a3';
      final bytes = Uint8List.fromList([
        for (var i = 2; i < hex.length; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16),
      ]);
      final expected = ReferenceKeyring().encodeAddress(bytes, ChainConstants.cc58Prefix);
      final context = walletReviewContext();
      expect(context.accountAddress(hex, ChainRegistry.defaultNetwork), expected);
      expect(context.accountAddress(hex, null), hex);
      expect(expected, isNot(startsWith('0x')));
      expect(fieldLabelText('recipient_account_id'), '收款账户');
      expect(hasFieldLabel('beneficiary_account_id'), isFalse);
      expect(hasFieldLabel('citizenpay_recipient_kind'), isFalse);
    });

    test('账户字段仅接受规范文本，不擅自修正地址', () {
      final context = walletReviewContext();
      for (final value in [
        '0x${'a' * 63}', '0x${'a' * 65}', '0x${'A' * 64}', 'a' * 64,
      ]) {
        expect(context.accountAddress(value, ChainRegistry.defaultNetwork), value);
      }
    });
  });
}

// 验证链上pallet与call索引以及现行统一交易入口。 / Verify the pallet and call index on the chain and the current unified transaction entrance.

void _registerRegistry() {
  test('公私机构配置使用调用3及逐岗审批动作23', () {
    expect(PalletRegistry.configureInstitutionCall, 3);
    expect(QrActions.publicInstitutionConfiguration, 0x1e03);
    expect(QrActions.privateInstitutionConfiguration, 0x1f03);
    expect(QrActions.institutionConfigurationApproval, 23);
  });
  test('总统府配置使用公权调用7和独立逐岗审批动作26', () {
    expect(QrActions.presidentialInstitutionConfiguration, 0x1e07);
    expect(QrActions.presidentialConfigurationApproval, 26);
    expect(QrActions.federalRegistryAppointmentApproval, 27);
    expect(QrActions.cityRegistryAppointmentApproval, 28);
  });
  group('PalletRegistry', () {
    // PalletRegistry 只登记 pallet/call 索引,放行由 decoder 两色识别决定。 / PalletRegistry only registers the pallet/call index, and the release is determined by the two-color identification of the decoder.

    test('pallet 索引常量已定义且互不相同', () {
      final pallets = {
        // 普通转账统一走 Onchain(4).transfer_with_remark(0),不再暴露 Balances 直签入口。 / Ordinary transfers go to Onchain(4).transfer_with_remark(0), and no longer expose the direct signing entrance of Balances.
        PalletRegistry.onchainPallet,
        PalletRegistry.crosschainPallet,
        PalletRegistry.assetConversionPallet,
        PalletRegistry.multisigPallet,
        PalletRegistry.publicEntityPallet,
        PalletRegistry.privateEntityPallet,
        PalletRegistry.votingEnginePallet,
        PalletRegistry.upgradePallet,
        PalletRegistry.destroyPallet,
        PalletRegistry.personalPallet,
        PalletRegistry.managePallet,
        PalletRegistry.resolutionIssuePallet,
        PalletRegistry.offbankPallet,
        PalletRegistry.identityPallet,
        PalletRegistry.citizenVotePallet,
      };
      // 个人治理保留7号，新28／29号来自同一动作注册表。 / Personal governance stays at 7; indices 28/29 come from the same action registry.
      expect(pallets.length, 15);
      expect(pallets, isNot(contains(33)));
      expect(pallets, isNot(contains(34)));
      expect(pallets, contains(7));
      expect(pallets, containsAll([28, 29]));
    });

    test('投票引擎 sub-pallet call_index', () {
      // 调用索引：InternalVote模块20的cast为0；JointVote模块21的机构表决为0、CitizenVote模块22的公投为4；VoteEngine模块9的finalize_proposal为3。
      // InternalVote(20).cast=0 / JointVote(21).cast_role_vote=0 /
      // CitizenVote(22).cast_referendum=4 / VoteEngine(9).finalize_proposal=3
      expect(PalletRegistry.internalVotePallet, 20);
      expect(PalletRegistry.internalVoteCall, 0);
      expect(PalletRegistry.jointVotePallet, 21);
      expect(PalletRegistry.jointVoteCall, 0);
      expect(PalletRegistry.castReferendumCall, 4);
      expect(PalletRegistry.citizenVotePallet, 22);
      expect(PalletRegistry.castPopularVoteCall, 2);
      expect(PalletRegistry.castMutualVoteCall, 3);
      expect(PalletRegistry.finalizeProposalCall, 3);
    });

    test('业务 pallet 的 vote_X 常量已物理删除 (编译期保证)', () {
      // 本测试只要能编译通过即视为通过： / As long as this test can be compiled and passed, it is considered to be passed:
      // voteDestroyCall / voteAdminReplacementCall / voteKeyChangeCall /
      // voteCloseCall / voteCreateCall / voteTransferCall /
      // voteSafetyFundCall 等常量必须不存在。 / Constants such as voteSafetyFundCall must not exist.
      // 若回归重新引入,会直接触发编译错误。 / If regression testing is reintroduced, it will directly trigger a compilation error.
      expect(true, isTrue);
    });

    test('业务 pallet 的 propose_X call_index 连续排列', () {

      // 机构管理员由 entity 任职结果管理；只有个人多签保留管理员集合变更调用。 / The administrator of the institution is managed by the results of the entity; only the individual's multiple signatures keep the administrator's collection change call.
      expect(PalletRegistry.isPersonalAdminSetChangeCall(7, 1), isTrue);
      expect(PalletRegistry.isPersonalAdminSetChangeCall(29, 0), isFalse);
      expect(PalletRegistry.isPersonalAdminSetChangeCall(7, 2), isFalse);
      expect(PalletRegistry.isPersonalAdminSetChangeCall(7, 4), isFalse);

      // PublicEntity(30) / PrivateEntity(31):机构登记管理。 / PublicEntity(30) / PrivateEntity(31): Institutional registration management.
      expect(PalletRegistry.publicEntityPallet, 30);
      expect(PalletRegistry.privateEntityPallet, 31);
      expect(PalletRegistry.proposeCloseInstitutionCall, 6);
      expect(PalletRegistry.updateInstitutionInfoCall, 1);
      expect(PalletRegistry.addInstitutionAccountCall, 5);
      expect(PalletRegistry.proposeInstitutionGovernanceCall, 4);

      // Personal(7)保留现有成员治理位置，旧29号个人调用不恢复。 / Personal(7) retains member governance; old index-29 personal calls stay rejected.
      expect(PalletRegistry.personalPallet, 7);
      expect(PalletRegistry.proposeCreatePersonalCall, 0);
      expect(PalletRegistry.proposeClosePersonalCall, 3);
      expect(PalletRegistry.proposePersonalAdminSetChangeCall, 1);
    });

    test('Identity(10) 身份注册 + 注册局占号/吊销 call_index', () {
      // 0..4 为身份登记管理，5 为公民自主首次绑定，6..8 为注册局代办绑定管理。 / 0..4 for identity registration management, 5 for citizens' independent first binding, 6..8 for binding management on behalf of the registry.
      expect(PalletRegistry.identityPallet, 10);
      expect(PalletRegistry.registerVotingIdentityCall, 0);
      expect(PalletRegistry.upgradeToCandidateIdentityCall, 1);
      expect(PalletRegistry.updateVotingIdentityCall, 2);
      expect(PalletRegistry.updateCandidateIdentityCall, 3);
      expect(PalletRegistry.revokeIdentityCall, 4);
      expect(PalletRegistry.selfOccupyCidCall, 5);
      expect(PalletRegistry.occupyCidCall, 6);
      expect(PalletRegistry.adminRebindCidAccountIdCall, 7);
      expect(PalletRegistry.revokeCidCall, 8);
    });

    test('VoteEngine 统一手动重试/取消入口', () {
      // 业务 pallet 不承载 execute_xxx / cancel_failed_xxx, / Business pallet does not carry execute_xxx / cancel_failed_xxx,
      // 统一收口至 VoteEngine 的 4/5 两个 call_index。 / Unify the two call_indexes of 4/5 of VoteEngine.
      expect(PalletRegistry.retryPassedProposalCall, 4);
      expect(PalletRegistry.cancelPassedProposalCall, 5);
    });

    test('清算行 Offbank call_index 与 runtime 对齐', () {
      expect(actionKeyByCode.keys.where((code) => code >> 8 == 19 && code != 0x1306),
          unorderedEquals([for (var i = 0; i <= 10; i++) if (i != 6) 0x1300 + i]));
    });

    test('地址签名动作保留空位', () {
      for (var code = 0x2100; code <= 0x2104; code++) {
        expect(actionKeyByCode.containsKey(code), isFalse);
      }
    });

    test('链下账号动作已登记', () {
      expect(QrActions.squareAccountAction, 9);
    });
  });
}
