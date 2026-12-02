// 读取本地链规并定义离线签名动作参数。 / Local chain specs and offline signing actions.

import 'dart:convert';
import 'dart:typed_data';
import 'package:citizenwallet/protocol/qr_action_registry.g.dart';
import 'package:flutter/services.dart' show rootBundle, AssetManifest;

/// CN仅为默认展示选择；身份资料读取公民链公共完整链规，不限制通用签名目标。 / CN is only the display default; complete shared chain specifications identify signing targets.
class ChainConstants {
  const ChainConstants._();
  static int get cc58Prefix => ChainRegistry.defaultNetwork.cc58Format!;
  static String get genesisHash => ChainRegistry.defaultNetwork.genesisHash!;
  static bool supportsTransactionVersion(int version) =>
      version > 0 && version < 0xffffffff;
}

class CitizenNetwork {
  const CitizenNetwork(
      {required this.id,
      required this.name,
      required this.countryCode,
      required this.cc58Format,
      this.genesisHash,
      this.tokenSymbol,
      this.tokenDecimals,
      required this.countryName});
  final String id, name, countryCode;
  final int? cc58Format;
  final String? genesisHash, tokenSymbol;
  final Map<String, String> countryName;
  final int? tokenDecimals;
  String get title => '${countryName['short_name_zh']}公民链';
  bool get hasAddressFormat => cc58Format != null;
}

/// 读取公民链唯一完整JSON的随包资源，与地址展示偏好分离。 / Read bundled copies of the chain owner’s canonical complete JSON, independently of address display preference.
class ChainRegistry {
  ChainRegistry._();
  static const defaultCountryCode = 'CN';
  static List<CitizenNetwork> _networks = const [];
  static CitizenNetwork get defaultNetwork => _networks.singleWhere(
      (network) => network.countryCode == defaultCountryCode,
      orElse: () => throw StateError('默认国家链规不可用'));
  static List<CitizenNetwork> get networks => _networks;
  static CitizenNetwork? byId(String? id) {
    for (final network in _networks) {
      if (network.id == id) return network;
    }
    return null;
  }

  static bool isGenesisHash(String? value) =>
      value != null &&
      RegExp(r'^0x[0-9a-f]{64}$').hasMatch(value) &&
      value != '0x${'0' * 64}';
  static CitizenNetwork? byGenesis(String? hash) {
    if (hash == null) return null;
    for (final network in _networks) {
      if (network.genesisHash == hash) return network;
    }
    return null;
  }

  static Future<void> load() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final files = manifest
        .listAssets()
        .where((path) =>
            path.startsWith('assets/chains/') &&
            path.endsWith('.json'))
        .toList()
      ..sort();
    if (files.isEmpty) throw const FormatException('缺少公民链完整链规资源');
    final sources = await Future.wait(files.map(rootBundle.loadString));
    loadSpecs(
        sources.map((source) => jsonDecode(source) as Map<String, dynamic>));
  }

  static void loadSpecs(Iterable<Map<String, dynamic>> specs) {
    final ids = <String>{}, prefixes = <int>{}, hashes = <String>{};
    final networks = <CitizenNetwork>[];
    for (final row in specs) {
      final properties = row['properties'] as Map<String, dynamic>;
      final id = row['id'] as String,
          country = properties['countryCode'] as String;
      final rawNames = properties['countryName'];
      const fields = {
        'full_name',
        'short_name',
        'full_name_zh',
        'short_name_zh',
        'full_name_en',
        'short_name_en'
      };
      if (rawNames is! Map<String, dynamic> ||
          rawNames.values.any((name) => name is! String)) {
        throw const FormatException('国家名称六字段无效');
      }
      final names = Map<String, String>.from(rawNames);
      if (names.length != fields.length ||
          !names.keys.toSet().containsAll(fields) ||
          names.values.any((name) =>
              name.isEmpty ||
              name.trim() != name ||
              RegExp(r'[\x00-\x1f\x7f-\x9f\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]')
                  .hasMatch(name))) {
        throw const FormatException('国家名称六字段无效');
      }
      final prefix = properties['cc58Format'] as int?;
      final genesis = properties['genesisHash'] as String?;
      final decimals = properties['tokenDecimals'] as int?;
      if (id.isEmpty ||
          !RegExp(r'^[A-Z]{2}$').hasMatch(country) ||
          !ids.add(id) ||
          prefix != null &&
              (prefix < 1 || prefix > 2027 || !prefixes.add(prefix)) ||
          genesis != null &&
              (!isGenesisHash(genesis) || !hashes.add(genesis)) ||
          decimals != null && (decimals < 0 || decimals > 255)) {
        throw const FormatException('链规参数无效');
      }
      networks.add(CitizenNetwork(
          id: id,
          name: row['name'] as String? ?? id,
          countryCode: country,
          cc58Format: prefix,
          genesisHash: genesis,
          tokenSymbol: properties['tokenSymbol'] as String?,
          tokenDecimals: decimals,
          countryName: Map.unmodifiable(names)));
    }
    networks.sort((left, right) {
      if (left.id == right.id) return 0;
      if (left.hasAddressFormat && right.hasAddressFormat) {
        return left.cc58Format!.compareTo(right.cc58Format!);
      }
      if (left.hasAddressFormat) return -1;
      if (right.hasAddressFormat) return 1;
      return left.countryCode.compareTo(right.countryCode);
    });
    _networks = List<CitizenNetwork>.unmodifiable(networks);
  }
}

// 登记离线交易解码所需的链上pallet与call索引。 / Register the on-chain pallet and call index required for offline transaction decoding.

class PalletRegistry {
  const PalletRegistry._();

  // 新坐标从公共生成表读取，不维护第二套28／29号动作表。 / Read new coordinates from the generated source instead of a second action table.
  static int get crosschainPallet =>
      GeneratedQrActionRegistry.actionCodeForKey('crosschain_send')! >> 8;
  static int get assetConversionPallet =>
      GeneratedQrActionRegistry.actionCodeForKey('swap_exact_in')! >> 8;

  // 链上交易模块（4）。 / ---- Onchain (4) ----
  static const int onchainPallet = 4;
  static const int transferWithRemarkCall = 0;

  // ---- VotingEngine (9) · 引擎核心 ---- / ---- VotingEngine (9) · Engine Core ----
  // 仅承载 lifecycle extrinsic:finalize_proposal / retry_passed_proposal / / Only carry lifecycle extrinsic:finalize_proposal / retry_passed_proposal /
  // cancel_passed_proposal。mode-specific 投票 extrinsic 在 InternalVote(20) / / cancel_passed_proposal. Mode-specific voting extrinsic in InternalVote(20) /
  // JointVote(21) sub-pallet。
  static const int votingEnginePallet = 9;

  /// `finalize_proposal(proposal_id)` — 任意人触发终态执行(无需签投票)。 / `finalize_proposal(proposal_id)` - any person triggers the final execution (no need to sign and vote).
  static const int finalizeProposalCall = 3;

  /// `retry_passed_proposal(proposal_id)` — 已通过提案的手动执行入口。 / `retry_passed_proposal(proposal_id)` — The manual execution entrance that has passed the proposal.
  static const int retryPassedProposalCall = 4;

  /// `cancel_passed_proposal(proposal_id, reason)` — 已通过但确认不可执行的提案取消入口。 / `cancel_passed_proposal(proposal_id, reason)` - the cancellation entrance of the proposal that has been approved but confirmed to be unenforceable.
  static const int cancelPassedProposalCall = 5;

  // ---- Identity (10) · 公民链上身份 ---- / ---- Identity (10) · Identity on CitizenChain ----
  static const int identityPallet = 10;

  /// `register_voting_identity(actor_cid_number, payload, citizen_signature)`。
  static const int registerVotingIdentityCall = 0;

  /// `upgrade_to_candidate_identity(actor_cid_number, payload, citizen_signature)`。
  static const int upgradeToCandidateIdentityCall = 1;

  /// `update_voting_identity(actor_cid_number, payload, citizen_signature)`。
  static const int updateVotingIdentityCall = 2;

  /// `update_candidate_identity(actor_cid_number, payload, citizen_signature)`。
  static const int updateCandidateIdentityCall = 3;

  /// `revoke_identity(actor_cid_number, cid_number)`。
  static const int revokeIdentityCall = 4;

  /// `self_occupy_cid(cid_number)`；绑定账户签完整交易，自付费并取得匿名身份。 / `self_occupy_cid(cid_number)`; bind the account to sign the complete transaction, pay for it yourself and obtain an anonymous identity.
  static const int selfOccupyCidCall = 5;

  /// `occupy_cid(actor_cid_number, actor_role_code, cid_number, account_id, expires_at, citizen_signature)`
  /// — 注册局代办「占即绑」；内层 citizen_signature 由用户选择的新账户签名， / — The registry office handles "occupy and bind"; the inner citizen_signature is signed by the new account selected by the user,
  /// 外层 extrinsic 才由注册局管理员账户签名。 / The outer layer extrinsic is signed by the administrator account of the registry.
  static const int occupyCidCall = 6;

  /// `admin_rebind_cid_account_id(actor_cid_number, actor_role_code, cid_number, new_account_id,
  /// expected_binding_revision, expires_at, new_account_signature)`
  /// — 注册局按匿名/实名辖区规则为 CID 换绑钱包账户。链上 call 7 由已删的批量占号顶替。 / — The registry changes the wallet account for CID according to the rules of anonymous/real-name jurisdiction. On-chain call 7 is replaced by a deleted batch account.
  static const int adminRebindCidAccountIdCall = 7;

  /// `revoke_cid(actor_cid_number, cid_number)`
  /// — 注册局吊销 CID 号(墓碑,永不复用；外层 extrinsic 由注册局管理员签名)。 / - The registry cancels the CID number (tombstone, never reused; the outer layer extrinsic is signed by the administrator of the registry).
  static const int revokeCidCall = 8;

  /// 匿名公民号自助换绑；新账户签交易，原账户授权由Runtime独立验签。 / Anonymous citizen account self-service binding; new account signing transaction, the original account is authorized by Runtime independent signature verification.
  static const int selfRebindCidAccountIdCall = 9;

  // ---- InternalVote sub-pallet (20) · 内部投票管理员一人一票 ---- / ---- InternalVote sub-pallet (20) · One vote per person for internal voting administrator ----
  static const int internalVotePallet = 20;

  /// `cast(proposal_id, approve)`。
  static const int internalVoteCall = 0;

  // ---- JointVote sub-pallet (21) · 联合投票(内部投票阶段 + 联合公投)---- / ---- JointVote sub-pallet (21) · Joint voting (internal voting stage + joint referendum)----
  static const int jointVotePallet = 21;

  /// `cast_role_vote(proposal_id, cid_number, voter_role_code, approve)` — 联合投票岗位投票阶段。 / `cast_role_vote(proposal_id, cid_number, voter_role_code, approve)` - the voting stage of the joint voting post.
  static const int jointVoteCall = 0;

  /// `cast_referendum(proposal_id, approve)` — 联合公投阶段,链上按账户读取公民身份。 / `cast_referendum(proposal_id, approve)` - In the joint referendum stage, citizens are read by account on the chain.
  static const int castReferendumCall = 1;

  // call_index 2 永久留洞：联合提案创建时由引擎内联生成全国人口快照。 / call_index 2 Permanent hole: When the joint proposal is created, the engine inline generates a snapshot of the national population.

  // ---- ElectionVote sub-pallet (22) · 普选/互选投票 ---- / ---- ElectionVote sub-pallet (22) · Universal sufrage/mutual voting ----
  static const int electionVotePallet = 22;

  /// `cast_popular_vote(proposal_id, candidate_subject)`。
  static const int castPopularVoteCall = 2;

  /// `cast_mutual_vote(proposal_id, voter_role_code, candidate_subject)`。
  static const int castMutualVoteCall = 3;

  // ---- 业务 pallet:仅承载提案创建入口 ---- / ---- Business pallet: only carry the proposal creation entrance ----
  //
  // 投票统一走 `InternalVote(20).cast(0)`,手动重试/取消统一走 / Vote to go `InternalVote(20).cast(0)`, manually retry/cancel the unified go
  // `VotingEngine(9).retry_passed_proposal(4)` / `cancel_passed_proposal(5)`。

  // ---- Multisig (17) ----
  // call_index 3/4/5 留洞不复用。 / call_index 3/4/5 Leave a hole and do not reuse.
  static const int multisigPallet = 17;
  static const int proposeTransferCall = 0;
  static const int proposeSafetyFundCall = 1;
  static const int proposeSweepCall = 2;

  // ---- 协议升级 Upgrade (12) ---- / ---- Protocol Upgrade (12) ----
  static const int upgradePallet = 12;
  static const int proposeRuntimeUpgradeCall = 0;
  static const int developerDirectUpgradeCall = 2;

  // ---- PublicEntity (30) / PrivateEntity (31) ----
  // 公权机构与私权机构登记管理分别由两个 pallet 承载。 / The registration and management of public authorities and private authorities is carried by two pallets respectively.
  static const int publicEntityPallet = 30;
  static const int privateEntityPallet = 31;
  static const int proposeCloseInstitutionCall = 1;
  // call_index 4 永久留洞：机构 pending 状态由投票引擎终态回调清理。 / call_index 4 permanent hole: the pending status of the institution is cleaned up by the voting engine's final callback.

  // call_index 5 永久关闭：普通机构创建必须改由业务模块提交包含初始岗位、权限、 / call_index 5 Permanently closed: The creation of ordinary institutions must be submitted by the business module, including the initial position, permissions,
  // 任职和投票规则的原子结果，不保留旧直接创建载荷。 / The atomic result of appointment and voting rules; do not retain the old direct-creation payload.
  static const int updateInstitutionInfoCall = 6;
  static const int addInstitutionAccountCall = 7;
  static const int proposeInstitutionGovernanceCall = 8;
  static const int registerInstitutionRolesCall = 9;

  /// 普通机构原生权限及共同阈值政策。 / The original authority and common threshold policy of ordinary institutions.
  static const int proposeInstitutionPolicyCall = 11;

  // ---- Personal (7) · 个人多签生命周期与成员治理 ---- / ---- Personal (7) · Personal multi-sign lifecycle and member governance ----
  // 个人多签独立 pallet,MODULE_TAG = b"per-mgmt", / Individual multi-sign independent pallet,MODULE_TAG = b"per-mgmt",
  // ACTION enum 独立命名空间(ACTION_CREATE=0/ACTION_CLOSE=1)。 / ACTION enum independent namespace (ACTION_CREATE=0/ACTION_CLOSE=1).
  // propose_create(account_name, admins, regular_threshold, amount):
  // admins_len由名单长度派生，普通阈值允许1..N，创建仍须全员通过。 / Admins_len is derived from the length of the list, and the ordinary threshold allows 1.. N, the creation still needs to be approved by all employees.
  static const int personalPallet = 7;
  static const int proposeCreatePersonalCall = 0;
  static const int proposeClosePersonalCall = 1;
  // call_index 2 永久留洞：个人多签 pending 状态由投票引擎终态回调清理。 / call_index 2 permanent hole: the pending status of the individual's multiple signatures is cleaned up by the voting engine's final callback.

  static const int proposePersonalAdminSetChangeCall = 3;
  // pallet 29 已关闭，不保留个人成员调用入口。 / Pallet 29 has been closed, and the individual member call entrance is not retained.

  // ---- Destroy (13) ----
  // call_index 1 留洞不复用。 / call_index 1 Leave a hole and do not reuse.
  static const int destroyPallet = 13;
  static const int proposeDestroyCall = 0;

  static bool isPersonalAdminSetChangeCall(int palletIndex, int callIndex) {
    return palletIndex == personalPallet &&
        callIndex == proposePersonalAdminSetChangeCall;
  }

  // GRANDPA密钥模块（15）。 / ---- GrandpaKey (15) ----
  static const int grandpaKeyPallet = 15;
  static const int proposeEmergencyGrandpaKeyRecoveryCall = 0;
  static const int scheduleGrandpaKeyRotationCall = 1;

  // ---- FullnodeIssue (6) · 有意不登记 ---- / ---- FullnodeIssue (6) · Intentionally not to register ----
  // 链端 pallet_index=6 承载 bind_reward_account(0) / rebind_reward_account(1), / Chain end pallet_index=6 carry bind_reward_account(0) / rebind_reward_account(1),
  // 由矿工(citizenchain 桌面全节点)用其 PoW 热钥自签绑定奖励账户,不经冷钱包扫码冷签。 / The miner (citizenchain desktop full node) uses its PoW hot key to self-sign and bind the reward account, and scan the code without the cold wallet.
  // 故此处刻意不登记该 pallet/call——冷钱包扫到它会按两色严格模式判为无法识别而红拒(拒签), / Therefore, deliberately do not register the pallet/call here - the cold wallet scans that it will be judged as unrecognizable according to the two-color strict mode and red refusal (reject),
  // 属预期行为(冷钱包不签矿工绑定交易),不是遗漏。 / It is an expected behavior (the cold wallet does not sign the miner binding transaction), which is not an omission.

  // ---- ResolutionIssue (8) ----
  static const int resolutionIssuePallet = 8;
  static const int proposeIssuanceCall = 0;

  // ---- OnchainIssue (23) · 链上发行代币(Plain FT) ---- / ---- OnchainIssue (23) · Plain FT ----
  // call_index 5..=9 / 15+ 留洞不复用(永久 ABI)。 / call_index 5.. =9 / 15+ Leave a hole and do not reuse (permanent ABI).
  // 业务调用走 propose_X(InternalVote),监管调用走 propose_monitor_X(JointVote)。 / Business calls go to propose_X (InternalVote), and regulatory calls go to propose_monitor_X(JointVote).
  // 十个调用都以 actor_cid_number 开头；仅 propose_issue 紧随 / Ten calls begin with actor_cid_number; only propose_issue follows
  // execution_account_id，机构身份不得从该账户反推。 / execution_account_id, the institutional identity shall not be pushed back from the account.
  // 投票/重试/取消统一走 InternalVote(20)/JointVote(21)/VotingEngine(9.4/9.5)。 / Vote/retry/cancel unified InternalVote(20)/JointVote(21)/VotingEngine(9.4/9.5).
  static const int onchainIssuePallet = 23;
  // 业务 propose / Business propose
  static const int proposeIssueCall = 0;
  static const int proposeMintCall = 1;
  static const int proposeBurnCall = 2;
  static const int proposeCloseAssetCall = 3;
  static const int proposeAssetTransferCall = 4;
  // 监管 propose(NRC,JointVote) / Supervision propose(NRC,JointVote)
  static const int proposeMonitorFreezeCall = 10;
  static const int proposeMonitorUnfreezeCall = 11;
  static const int proposeMonitorConfiscateCall = 12;
  static const int proposeMonitorForceTransferCall = 13;
  static const int proposeMonitorForceCloseCall = 14;

  // ---- Legislation (25) · 立法院(立法/修法/废法发起)---- / ---- Legislation (25) · Legislative Yuan (Initiated by Legislation/Amendment/Abolition)----
  // 法律结构化上链(章>节>条>款),发起类提案 QR 由节点端生成,冷钱包仅解码核对。 / Legally structured on-chain (chapter>section>article>section), the QR of initiating proposals is generated by the node end, and the cold wallet is only decoded and checked.
  // 投票/签署统一走 LegislationVote(26),本 pallet 仅承载 3 条 propose_X。 / Vote/sign unified LegislationVote(26), this pallet only carries 3 propose_X.
  static const int legislationPallet = 25;
  static const int proposeEnactLawCall = 0;
  static const int proposeAmendLawCall = 1;
  static const int proposeRepealLawCall = 2;

  // ---- LegislationVote (26) · 立法专属投票引擎 ---- / ---- LegislationVote (26) · Legislative exclusive voting engine ----
  // 立法投票阶段：代表机构表决 / 特别案公投 / 行政签署 / 三人会签 / 护宪终审。 / Legislative voting stage: voting by the representative body / referendum on special cases / administrative signature / three-person signature / constitutional protection final judgment.
  static const int legislationVotePallet = 26;
  // call_index 0 永久留洞：特别案提案创建时由引擎按 actor CID 内联生成快照。 / call_index 0 permanent hole: When the special case proposal is created, the engine generates a snapshot according to the actor CID inline.
  static const int castRepresentativeVoteCall = 1;
  static const int castLegislationReferendumCall = 2;
  static const int executiveSignCall = 3;
  static const int overrideSignCall = 4;
  static const int guardVoteCall = 5;

  // ---- Offchain (19) · 清算行 L2 体系 ---- / ---- Offchain (19) · Clearing line L2 system ----
  static const int offchainPallet = 19;
  static const int bindClearingBankCall = 30;
  static const int depositCall = 31;
  static const int withdrawCall = 32;
  static const int switchBankCall = 33;
  static const int submitOffchainBatchCall = 34;
  static const int proposeL2FeeRateCall = 40;
  static const int setMaxL2FeeRateCall = 41;
  static const int registerClearingBankCall = 50;
  static const int updateClearingBankEndpointCall = 51;
  static const int unregisterClearingBankCall = 52;

  // ---- Address (33) · 注册局地址目录 ---- / ---- Address (33) · Registry Address Catalog ----
  static const int addressPallet = 33;
  static const int setAddressCatalogVersionCall = 0;
  static const int setAddressNameCall = 1;
  static const int removeAddressNameCall = 2;
  static const int setAddressCall = 3;
  static const int removeAddressCall = 4;

  // Revive(35) 不登记冷签动作。现有 sr25519/QR_V1 不能提交 Ethereum 包装或 / Revive(35) does not register the cold signature action. The existing sr25519/QR_V1 cannot be submitted to Ethereum packaging or
  // SetOrigin 转换入口；普通 call/upload/map_account 亦不属于本钱包签名范围。 / SetOrigin conversion entrance; ordinary call/upload/map_account is also not within the scope of this wallet signature.
  // 未识别请求必须红色拒签，禁止仅因存在 pallet35 就按原生交易签名。 / Unidentified requests must be rejected in red, and it is forbidden to sign according to the original transaction just because of the existence of pallet35.

  // ---- Square (34) · 广场发布与会员订阅 ---- / ---- Square (34) · Square Release and Member Subscription ----
  static const int squarePallet = 34;
  static const int publishPostCall = 0;
  static const int subscribeCall = 1;
  static const int cancelSubscriptionCall = 2;
  static const int setCreatorPlansCall = 3;
  static const int changeSubscriptionPlanCall = 4;
  static const int proposeSetPlatformPriceCall = 5;
  static const int updateCreatorTierNameCall = 6;
}

// 表示并分类公民链机构码，供离线治理权限审阅使用。 / Indicate and classify the CitizenChain institution code for offline governance authority review.

/// 机构码(CID institution_code)冷钱包端表示与治理分类，由本文件 InstitutionCode 定义。 / InstitutionCode in this file defines the cold-wallet representation and governance classification of CID institution_code values.
///
/// (铁律): / (Iron Law):
/// 本文件逐字镜像链端 `primitives::cid::code`(同一套 104 码)。链上治理用 / This file mirrors the chain terminal `primitives::cid::code` (the same set of 104 codes). For on-chain management
/// 4 字节 `institution_code`([u8;4] 原始码字节,3 字符码右补 `0`)。 / 4 bytes `institution_code`([u8;4] source code byte, 3 character code right supplement `0`).
/// 冷钱包离线解码用本文件的纯函数从机构码派生治理分类 / Cold wallet offline decoding uses the pure function of this file to derive governance classification from the institutional code.
/// (是不是固定治理档 / 个人多签 / 机构账户),绝不另立第二套分类。 / (Is it a fixed governance file/individual multi-signature/institutional account), never set up a second set of classification.
///
/// 字节表示:机构码是 3~4 个大写 ASCII 字符,统一用 4 字节,3 字符码右补 `0`: / Byte representation: The institutional code is 3 to 4 capital ASCII characters, 4 bytes are uniformly used, and the 3 character code is right supplemented with `0`:
///   NRC → [78,82,67,0]  CGOV → [67,71,79,86]  PMUL → [80,77,85,76]
class InstitutionCode {
  const InstitutionCode._();
  // 治理相关机构码常量(4 字节,3 字符码末位补 0) / Governance-related institutional code constants (4 bytes, 3 character code last bit supplement 0)
  /// 国家储委会(固定治理档)。"NRC\0"。 / National Reserve Commission (fixed governance file). NRC\0".
  static const List<int> nrc = [78, 82, 67, 0];

  /// 省公民储备委员会(固定治理档)。"PRC\0"。 / Provincial Citizen Reserve Committee (fixed governance file). PRC\0".
  static const List<int> prc = [80, 82, 67, 0];

  /// 省公民储备银行(固定治理档)。"PRB\0"。 / Provincial Citizen Reserve Bank (fixed governance file)." PRB\0".
  static const List<int> prb = [80, 82, 66, 0];

  /// 个人多签账户(不发号,仅链上/后端分类常量)。"PMUL"。 / Individual multi-sign account (no number, only on-chain/back-end classification constant). PMUL".
  static const List<int> pmul = [80, 77, 85, 76];
  // 字节 ↔ 字符串 / Byte ↔ String
  /// 取前 4 字节,去掉尾部 0 字节,UTF-8 → 大写字符串。 / Take the first 4 bytes, remove the last 0 bytes, UTF-8 → capital string.
  static String codeToString(List<int> bytes) {
    var end = bytes.length < 4 ? bytes.length : 4;
    while (end > 0 && bytes[end - 1] == 0) {
      end--;
    }
    if (end == 0) return '';
    return utf8
        .decode(bytes.sublist(0, end), allowMalformed: true)
        .toUpperCase();
  }

  /// 字符串机构码 → 4 字节(右补 0,超 4 截断)。 / String mechanism code → 4 bytes (right supplement 0, more than 4 truncated).
  static List<int> codeBytes(String code) {
    final raw = utf8.encode(code.toUpperCase());
    final out = Uint8List(4);
    for (var i = 0; i < 4 && i < raw.length; i++) {
      out[i] = raw[i];
    }
    return out;
  }

  // 机构码分类清单(与链端 PUBLIC/PRIVATE/UNINCORPORATED 同源) / Organization code classification list (same source as the chain-end PUBLIC/PRIVATE/UNINCORPORATED)
  /// 公权法人机构码(A 国家级 38 + B 省级 17 + C 市级 17 + D 镇级 14 + 公立大学/学校 2)= 88。 / Public legal person code (A national level 38 + B provincial level 17 + C municipal level 17 + D town level 14 + public university/school 2) = 88.
  static const Set<String> _publicLegalCodes = <String>{
    // A 国家级单体(38) / A National Monomer (38)
    'PRS', 'FSC', 'FIB', 'FSS', 'FPR', 'FRG', 'MFA', 'MDF',
    'ARM', 'NAV', 'AIR', 'SPF', 'JOS', 'ARC', 'NVC', 'AFC',
    'SFC', 'MHS', 'NGB', 'NGC', 'MCW', 'FDA', 'MHU', 'MAG',
    'MCM', 'MFT', 'MEN', 'MTR', 'NLG', 'NSN', 'NRP', 'NJD',
    'NSP', 'FAC', 'FAU', 'FIV', 'NED', 'NRC',
    // B 省级类型(17) / B Provincial type (17)
    'PGV', 'PLG', 'PSN', 'PRP', 'PJD', 'PSP', 'PRC', 'PRB',
    'PDF', 'PHS', 'PCW', 'PHU', 'PAG', 'PCM', 'PFT', 'PEN',
    'PTR',
    // C 市级类型(17) / C Municipal type (17)
    'CGOV', 'CLEG', 'CSUP', 'CJUD', 'CEDU', 'CSLF', 'CDEF', 'CHSC', 'CCWF',
    'CHUD', 'CAGR', 'CCOM', 'CFIN', 'CENR', 'CTRN', 'CREG', 'CPOL',
    // D 镇级类型(14) / D Town-level type (14)
    'TGOV', 'TCWF', 'THUD', 'TAGR', 'TFIN', 'TDEF', 'THSC', 'TCOM', 'TENR',
    'TTRN', 'TPOL', 'TSLF', 'TSUP', 'TJUD',
    // 公立大学 / 公立学校 / Public universities / public schools
    'GUN', 'GSCH',
  };

  /// 私权法人机构码(有限合伙/股权/股份/公益/注册协会 + 私立/教会大学/学校)= 9。 / Private legal person code (limited partnership/equity/shares/public welfare/registered association + private/church university/school) = 9.
  static const Set<String> _privateLegalCodes = <String>{
    'SFLP',
    'SFGQ',
    'SFGF',
    'SFGY',
    'SFAS',
    'SUN',
    'JUN',
    'SFSC',
    'JSCH',
  };

  /// 非法人机构码(个体经营/无限合伙/非法人组织)= 3。 / Unincorporated organization code (self-employed/unlimited partnership/unincorporated organization) = 3.
  static const Set<String> _unincorporatedCodes = <String>{
    'SFGT',
    'SFGP',
    'UNIN',
  };
  // 治理策略派生(纯函数,冷钱包唯一分类来源) / Derivation of governance strategy (pure function, the only classification source of cold wallet)
  /// 是否为固定治理档机构码(国家储委会/省储委会/省储行/联邦注册局/国家司法院)。 / Whether it is a fixed governance file institution code (National Reserve Commission/Provincial Reserve Bank/Provincial Reserve Bank/Federal Registry/National Court of Justice).
  static bool isFixedGovernance(String code) {
    return code == 'NRC' ||
        code == 'PRC' ||
        code == 'PRB' ||
        code == 'FRG' ||
        code == 'NJD';
  }

  /// 是否为个人多签账户机构码(PMUL)。 / Whether to sign the account institution code (PMUL) for an individual.
  static bool isPersonal(String code) {
    return code == 'PMUL';
  }

  /// 是否为公权法人机构码。 / Whether it is a public legal entity code.
  static bool isPublicLegal(String code) => _publicLegalCodes.contains(code);

  /// 是否为私权法人机构码。 / Whether it is a private legal person code.
  static bool isPrivateLegal(String code) => _privateLegalCodes.contains(code);

  /// 是否为非法人机构码。 / Whether it is an unincorporated institution code.
  static bool isUnincorporated(String code) =>
      _unincorporatedCodes.contains(code);

  /// 是否为机构账户机构码(公权/私权/非法人法人实体,经实体生命周期模块注册多签)。 / Whether it is an institutional account institution code (public rights/private rights/incorporated legal entities, registered through the entity lifecycle module).
  ///
  /// 个人/个人多签不算机构账户; / Individual/personal multi-signature does not count as an institutional account;
  /// 固定治理档(NRC/PRC/PRB/FRG/NJD)是 china 内建创世账户,走固定治理路径,也不算机构账户。 / Fixed governance file (NRC/PRC/PRB/FRG/NJD) is a china built-in Genesis account. If you take a fixed governance path, it is not an institutional account.
  static bool isInstitution(String code) {
    if (isFixedGovernance(code)) return false;
    return isPublicLegal(code) ||
        isPrivateLegal(code) ||
        _unincorporatedCodes.contains(code);
  }

  /// 是否为注册多签动态阈值账户机构码(个人多签 或 机构账户)。 / Whether it is a registered multi-sign dynamic threshold account institution code (individual multi-sign or institutional account).
  /// 固定治理档不在内。镜像链端 `is_registered_multisig_code`。 / The fixed governance file is not in it. Mirror chain terminal `is_registered_multisig_code`.
  static bool isRegisteredMultisig(String code) {
    return isPersonal(code) || isInstitution(code);
  }

  /// 机构码人机展示标签:固定治理档/个人多签特化为中文名,其余返回码字符串本身。 / Organization code man-machine display label: fixed governance file/personal multi-sign specialization into Chinese name, and the rest returns the code string itself.
  static String codeLabel(String code) {
    switch (code) {
      case 'NRC':
        return '国家储委会';
      case 'PRC':
        return '省储委会';
      case 'PRB':
        return '省储行';
      case 'FRG':
        return '联邦注册局';
      case 'NJD':
        return '国家司法院';
      case 'PMUL':
        return '个人多签';
      default:
        return code;
    }
  }
}
