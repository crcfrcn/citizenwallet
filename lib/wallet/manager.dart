// 管理钱包及账户的创建、导入、派生、签名和硬件机密清理。 / Manage the creation, import, derivative, signature and hardware confidential cleaning of wallets and accounts.

import 'dart:convert';
import 'dart:typed_data';

import 'package:bip39_mnemonic/bip39_mnemonic.dart' as bip39m;
import 'package:citizen_protocol/review.dart' as protocol;
import 'package:citizenwallet/security/vault.dart';
import 'package:citizenwallet/wallet/keys.dart';
import 'package:isar_community/isar.dart';
import 'package:citizenwallet/protocol/cc58.dart';
import 'package:citizenwallet/wallet/sr25519.dart';
import 'package:citizenwallet/wallet/mldsa.dart';
import 'package:citizenwallet/wallet/network.dart';
import 'package:citizenwallet/storage/store.dart';
import 'package:citizenwallet/protocol/qr.dart';
import 'package:citizenwallet/protocol/envelope.dart' show isQrRequestExpiryValid;
import 'package:citizenwallet/signing/qr.dart';
import 'package:citizenwallet/signing/decoder.dart' show walletReviewContext;

/// 钱包（master）：一套助记词 = 一个种子 = 一个 master，其下派生多个账户。 / Wallet (master): a set of mnemonic phrase = a seed = a master, which derives multiple accounts.
class Wallet {
  const Wallet({
    required this.walletIndex,
    required this.walletName,
    required this.masterId,
    this.sortOrder = 0,
  });

  final int walletIndex;
  final String walletName;

  /// 主指纹 = 账户0（`//0`）的 accountId，唯一标识一套助记词。 / Main fingerprint = accountId of account 0 (`//0`), which uniquely identifies a set of mnemonic phrase.
  final String masterId;

  final int sortOrder;
}

/// 账户：钱包下按派生序号展开的一对公私钥。 / Account: a pair of public private keys unfolded by derivative serial number under the wallet.
/// 全部 `//index` 硬派生（含账户0 = `//0`，无 bare 根）；每账户密钥独立、单向。 / All `//index` hard derivatives (including account 0 = `//0`, no bare root); each account key is independent and one-way.
class Account {
  const Account({
    required this.masterId,
    required this.accountIndex,
    required this.accountId,
    required this.accountName,
  });

  final String masterId;
  final int accountIndex;

  /// 固定 32 字节 AccountId：sr 为公钥原字节，PQ 为公钥的域隔离哈希。 / Fixed 32-byte AccountId: sr is the original byte of public key, PQ is the domain isolation hash of public key.
  final String accountId;
  final String accountName;

  /// CC58 仅在展示和二维码边界由 AccountId 按本链前缀编码。 / CC58 is only encoded by AccountId according to the prefix of this chain at the display and QR code boundaries.
  String get cc58Address => encodeCc58Address(
        WalletManager._hexToBytes(accountId),
        AddressDisplayNetwork.selected.value.cc58Format!,
      );

  /// 展示用派生路径：`//index`（含账户0 = `//0`）。 / Display the derived path: `//index` (including account 0 = `//0`).
  String get derivationPath => '//$accountIndex';
}

class WalletCreationResult {
  const WalletCreationResult({
    required this.wallet,
    required this.primaryAccount,
    required this.mnemonic,
  });

  final Wallet wallet;

  /// 账户0（`//0`），创建/导入后即存在。 / Account 0 (`//0`) exists after creation/import.
  final Account primaryAccount;

  /// 助记词（创建时一次性展示；同时按钱包加密存储，供钱包详情备份查看）。 / Mnemonic phrase (one-time display at the time of creation; at the same time, it is encrypted and stored according to the wallet for backup and viewing of wallet details).
  final String mnemonic;
}

class WalletSignResult {
  const WalletSignResult({
    required this.signerPublicKey,
    required this.alg,
    required this.signatureHex,
  });

  /// 响应 u 的兼容字段名，内容始终为 AccountId，不承载完整 PQ 公钥。 / The compatible field name in response to u is always AccountId and does not carry the complete PQ public key.
  final String signerPublicKey;
  final String alg;
  final String signatureHex;
}

/// 登录 QR 签名原文中的一次性请求边界。 / Log in to the one-time request boundary in the original QR signature.
///
/// 登录页面保持任务前 UI 不变；一次性占位与墙钟校验下沉到唯一的 UTF-8 / The login page keeps the UI unchanged before the task; one-time placeholder and wall clock verification sink to the only UTF-8
/// 签名入口，确保生物识别和私钥调用前已经拒绝过期或重复请求。 / Sign the entrance to ensure that the expired or duplicate requests have been rejected before the biometric and private key call.
class _LoginSignatureClaim {
  const _LoginSignatureClaim({
    required this.requestId,
    required this.expiresAt,
  });

  final String requestId;
  final int expiresAt;
}

class WalletAuthException implements Exception {
  const WalletAuthException(this.message);
  final String message;

  @override
  String toString() => 'WalletAuthException: $message';
}

/// 钱包机密清理未全部完成；数据库事实行会保留，确保下次仍能定位并重试清理。 / The confidential cleaning of the wallet has not been completed; the database will be kept to ensure that it can still be located and tried to clean up again next time.
class WalletLocalCleanupException implements Exception {
  const WalletLocalCleanupException(this.message);
  final String message;

  @override
  String toString() => 'WalletLocalCleanupException: $message';
}

/// 钱包页面统一的用户可见错误文案边界。 / The unified user-visible error copy boundary of the wallet page.
///
/// 明确的业务异常保留原文；未知的运行时、平台或编程错误一律收敛为中性提示，禁止把 / Clear business abnormalities retain the original text; unknown runtime, platform or programming errors are all converged into neutral prompts, and it is forbidden to
/// `Unsupported operation`、类名、通道错误码等内部实现细节直接展示给用户。 / `Unsupported operation`, class name, channel error code and other internal implementation details are directly displayed to the user.
String walletErrorMessage(Object error) {
  if (error is WalletAuthException) return error.message;
  if (error is WalletLocalCleanupException) return error.message;
  final text = error.toString();
  const exceptionPrefix = 'Exception: ';
  if (text.startsWith(exceptionPrefix)) {
    return text.substring(exceptionPrefix.length);
  }
  return '钱包操作失败，请重试';
}

/// 钱包管理（HD model B：一套助记词 → 多账户，全 `//index` 硬派生，无 bare 根）。 / Wallet management (HD model B: a set of mnemonic phrase → multi-account, full `//index` hard derivative, no bare root).
///
/// **冷钱包存种子**：本设备是冷签保管方，按钱包(master)将 master [MiniSecretKey] / **Cold wallet deposit seeds**: This device is a cold sign custodian, according to the wallet (master) will master [MiniSecretKey]
/// 与助记词存入共享硬件严档，做冷签与备份。账户不单独持久化密钥： / Deposit with mnemonic phrase to share the hardware strict file, do cold signature and backup. The account does not have a separate persistence key:
/// 签名 / 私钥导出时按 accountIndex 从种子**现场派生**、用后即弃。每账户 child / When the signature / private key is exported, it is derived from the seed ** workspace according to accountIndex, and it is discarded after use. Each account child
/// [MiniSecretKey] 单向硬派生，导出单账户私钥只暴露该账户；助记词是钱包级根备份。 / [MiniSecretKey] One-way hard derivative, export single account private key only exposes the account; mnemonic phrase is a wallet-level root backup.
///
/// 派生金标（冷热共享单源）：`test/wallet/keys_test.dart`，钉死 / Derivation golden vectors shared by hot and cold wallets are in test/wallet/keys_test.dart; they verify that
/// `fromSeed(childMiniSecret) == <助记词>//index` 逐字节相等。 / `fromSeed(childMiniSecret) == < mnemonic phrase >//index` is equal by byte.
class WalletManager {
  static final RegExp _accountIdPattern = RegExp(r'^0x[0-9a-f]{64}$');
  static final WalletSecureKeys _secretStore = WalletSecureKeys();

  // ── 查询 ── / ── Inquiry ──
  Future<List<Wallet>> getWallets() async {
    final isar = await WalletIsar.instance.db();
    final rows = await isar.walletEntitys.where().sortBySortOrder().findAll();
    return rows.map(_toWallet).toList();
  }

  /// 某钱包下全部账户，按 accountIndex 升序。 / All accounts in a wallet are ascended by accountIndex.
  Future<List<Account>> getAccounts(String masterId) async {
    final isar = await WalletIsar.instance.db();
    final rows = await isar.accountEntitys
        .filter()
        .masterIdEqualTo(masterId)
        .sortByAccountIndex()
        .findAll();
    return rows.map(_toAccount).toList();
  }

  Future<Account?> getAccountByAccountId(String accountId) async {
    final isar = await WalletIsar.instance.db();
    final row = await isar.accountEntitys
        .filter()
        .accountIdEqualTo(accountId)
        .findFirst();
    return row == null ? null : _toAccount(row);
  }

  // ── 创建 / 导入 / 加账户 ── / ── Create / Import / Add Account ──
  /// 新建钱包：生成助记词 → 派生经典、量子账户0（`//0`）→ 存 master 种子 + 助记词。 / Create a new wallet: generate mnemonic phrase → derived classic, quantum account 0 (`//0`) → store master seed + mnemonic phrase.
  ///
  /// [wordCount] 助记词个数，12（默认）、18 或 24。助记词同时一次性返回展示。 / [wordCount] Number of mnemonic phrase, 12 (default), 18 or 24. Mnemonic phrase returns to display at the same time.
  Future<WalletCreationResult> createWallet({
    int wordCount = 12,
    String password = '',
  }) async {
    // Release 会移除 assert，必须在生成熵前执行真实闭集校验。 / Release will remove assert, and the real closed set check must be performed before generating entropy.
    if (wordCount != 12 && wordCount != 18 && wordCount != 24) {
      throw ArgumentError.value(wordCount, 'wordCount', '助记词数量只能为 12、18 或 24');
    }
    final mnemonic = bip39m.Mnemonic.generate(
      bip39m.Language.english,
      // 18 词使用现有依赖的 192 位熵长度；12/24 词仍走原有映射。 / 18 words use the 192-bit entropy length of the existing dependence; 12/24 words still follow the original mapping.
      length: wordCount == 24
          ? bip39m.MnemonicLength.words24
          : wordCount == 18
              ? bip39m.MnemonicLength.words18
              : bip39m.MnemonicLength.words12,
    ).sentence;
    return _establishWallet(mnemonic, password: password);
  }

  /// 导入钱包：校验助记词 → 派生经典、量子账户0（`//0`）→ 存 master 种子 + 助记词。 / Import wallet: check mnemonic phrase → derived classic, quantum account 0 (`//0`) → deposit master seed + mnemonic phrase.
  Future<WalletCreationResult> importWallet(
    String mnemonic, {
    String password = '',
  }) async {
    final trimmed = mnemonic.trim();
    // 导入仅接受产品提供的三种词数；不能只依赖页面输入限制或 BIP-39 库的可用长度。 / Import only the three words provided by the product; you can't just rely on page input restrictions or the available length of the BIP-39 library.
    final wordCount =
        trimmed.isEmpty ? 0 : trimmed.split(RegExp(r'\s+')).length;
    if (wordCount != 12 && wordCount != 18 && wordCount != 24) {
      throw Exception('助记词必须为 12、18 或 24 个单词');
    }
    if (!_isValidMnemonic(trimmed)) {
      throw Exception('助记词无效，请检查拼写和空格');
    }
    return _establishWallet(trimmed, password: password);
  }

  Future<WalletCreationResult> _establishWallet(
    String mnemonic, {
    String password = '',
  }) async {
    // 创建前先确认设备具备强生物识别和硬件金库；硬件私钥永不落入 Dart 层。 / Before creating, make sure that the device has strong biometric identification and hardware vault; the hardware private key will never fall into the Dart layer.
    await _ensureHardwareAvailable();
    final seed = await WalletMiniSecret.fromMnemonic(
      mnemonic,
      password: password,
    );
    try {
      // 同一助记词下分别派生两种账户0，开发期仍以经典账户作为钱包指纹。 / Under the same mnemonic phrase, two accounts 0 are derived respectively, and the classic account is still used as the wallet fingerprint during the development period.
      final quantum = _deriveAccount(seed, 0, pq: true);
      final classical =
          NativeMldsa.defaultAlgorithm == 1 ? _deriveAccount(seed, 0) : null;
      final masterId = classical ?? quantum;
      final result = await _appendWalletAtomic(
        masterId: masterId,
        classical: classical,
        quantum: quantum,
      );
      try {
        await _writeMasterMiniSecretKey(masterId, seed);
        await _writeMasterMnemonic(masterId, mnemonic);
        await _verifyWalletSecretsPersisted(masterId);
      } catch (writeError, writeStackTrace) {
        // 任一写入失败时仍逐项清密文与硬件 KEK；只有全部清理和回读通过后才删事实行。 / When any writing fails, the text and hardware KEK are still cleared one by one; only after all the cleanup and readback are passed can the fact lines be deleted.
        // 清理失败优先显式暴露并保留事实行，禁止吞异常后留下不可定位的机密残留。 / Cleanup failure gives priority to explicit exposure and retention of facts, and it is forbidden to swallow abnormally and leave unlocable confidential residues.
        try {
          await _deleteWalletInternal(masterId);
        } on WalletLocalCleanupException {
          rethrow;
        }
        Error.throwWithStackTrace(writeError, writeStackTrace);
      }
      return WalletCreationResult(
        wallet: result.$1,
        primaryAccount: result.$2,
        mnemonic: mnemonic,
      );
    } finally {
      _zeroList(seed);
    }
  }

  /// 账户序号上界（`//index` 的 index 最大值;账户0 为创建时主账户）。 / The upper limit of the account serial number (the maximum index value of `//index`; account 0 is the main account at the time of creation).
  // 本产品独立维护可选派生范围；仅保存实际选择的账户，不预生成整个范围。 / This product independently maintains the optional derived range; only save the actual selected account, and does not pre-generate the entire range.
  static const int maxAccountIndex = 19890604;

  /// 在指定钱包下新增账户：读存储种子，派生 `//index`（不产生新助记词）。 / Add a new account under the specified wallet: read the storage seed and derive `//index` (no new mnemonic phrase).
  ///
  /// [index] 为空 = 添加所选签名方式的下一个序号;非空 = 指定序号(`1..maxAccountIndex`, / [Index] Empty = add the next serial number of the selected signature method; non-empty = specified serial number (`1..maxAccountIndex`,
  /// 用于恢复非连续账户 / 加别处已注资的特定账户)。序号可非连续。校验先于读种子。 / Used to recover non-continuous accounts / specific accounts that have been injected in other places). The serial number can be non-continuous. Verification predes reading the seeds.
  Future<Account> addAccount(String masterId, {int? index, bool? pq}) async {
    final usePq = pq ?? (NativeMldsa.defaultAlgorithm == 2);
    if (!usePq && NativeMldsa.defaultAlgorithm == 2) {
      throw const WalletAuthException('运行期仅支持量子账户派生');
    }
    // 非法显式序号在读取种子前拒绝；事务内仍复核范围和重复以保护最终写入。 / The illegal explicit serial number is rejected before reading the seed; the scope and repetition are still reviewed in the transaction to protect the final writing.
    if (index != null && (index < 1 || index > maxAccountIndex)) {
      throw const WalletAuthException('账户序号需在 1–$maxAccountIndex');
    }
    final isar = await WalletIsar.instance.db();
    final wallet =
        await isar.walletEntitys.filter().masterIdEqualTo(masterId).findFirst();
    if (wallet == null) {
      throw const WalletAuthException('未找到钱包');
    }
    final seed = await _readMasterMiniSecretKey(masterId);
    if (seed == null) {
      throw const WalletAuthException('密钥不可用，请重新导入钱包');
    }
    try {
      late AccountEntity entity;
      await isar.writeTxn(() async {
        final query = isar.accountEntitys.filter().masterIdEqualTo(masterId);
        final accounts = index == null
            ? await query.findAll()
            : await query.accountIndexEqualTo(index).findAll();
        // 签名来源由本钱包的真实派生公钥判断，不按名称或钱包指纹推断。 / The source of the signature is judged by the real derived public key of this wallet, and it is not inferred by name or wallet fingerprint.
        final classicIds = <int, String>{};
        final existing = accounts
            .where((account) {
              final classic = classicIds.putIfAbsent(account.accountIndex,
                  () => _deriveAccount(seed, account.accountIndex));
              return (account.accountId != classic) == usePq;
            })
            .map((account) => account.accountIndex)
            .toSet();
        final int targetIndex;
        if (index == null) {
          final maxIndex = existing.fold<int>(-1, (m, i) => i > m ? i : m);
          targetIndex = maxIndex + 1;
          if (targetIndex > maxAccountIndex) {
            throw const WalletAuthException('已达账户序号上限 $maxAccountIndex');
          }
        } else {
          if (index < 1 || index > maxAccountIndex) {
            throw const WalletAuthException('账户序号需在 1–$maxAccountIndex');
          }
          if (existing.contains(index)) {
            throw WalletAuthException('${usePq ? '量子' : '经典'}账户$index 已存在');
          }
          targetIndex = index;
        }

        final derived = _deriveAccount(seed, targetIndex, pq: usePq);
        entity = AccountEntity()
          ..masterId = masterId
          ..accountIndex = targetIndex
          ..accountId = derived
          ..accountName = '${usePq ? '量子' : '经典'}账户$targetIndex';
        await isar.accountEntitys.put(entity);
      });
      return _toAccount(entity);
    } finally {
      _zeroList(seed);
    }
  }

  // ── 删除 ── / ── Delete ──
  /// 删除整只钱包：连带其全部账户、master [MiniSecretKey]、助记词与硬件 KEK。 / Delete the whole wallet: including all its accounts, master [MiniSecretKey], mnemonic phrase and hardware KEK.
  Future<void> deleteWallet(String masterId) async {
    // 创建失败回滚可能已删掉 master 密文但硬件 KEK 清理失败；此时允许从保留的 / Creation failure rollback may have deleted the master cidtext but the hardware KEK cleaning failed; at this time, it is allowed to be retained from
    // 事实行重试剩余清理。正常钱包仍必须以硬件解封完成真实生物识别。 / The fact line retrys to clean up the rest. Normal wallets still need to be unblocked by hardware to complete real biometric identification.
    if (await _secretStore.containsMasterMiniSecretKey(masterId)) {
      await _verifyMasterAccess(masterId);
    }
    await _deleteWalletInternal(masterId);
  }

  /// 无认证的删钱包实现（供显式删除与创建失败回滚复用，避免二次弹窗）。 / Unauthenticated wallet deletion implementation (for explicit deletion and creation failure rollback reuse to avoid secondary pop-up windows).
  ///
  /// 每个机密清理项独立执行并回读，某一步失败也不跳过后续步骤；只有全部清理成功 / Each confidential cleaning item is executed and read back independently, and the failure of one step does not skip the next step; only when all of them are cleaned up successfully
  /// 才删除 Isar 事实行。失败时保留事实行，确保仍能定位 masterId 并继续重试。 / Then delete the fact line of Isar. Keep the fact line when it fails to ensure that the masterId can still be located and continue to try again.
  Future<void> _deleteWalletInternal(String masterId) async {
    final failures = <Object>[];
    await _attemptCleanup(
      failures,
      () => _secretStore.deleteMasterMiniSecretKey(masterId),
    );
    await _attemptCleanup(
      failures,
      () => _secretStore.deleteMnemonic(masterId),
    );
    await _attemptCleanup(
      failures,
      () => _secretStore.deleteHardwareKey(masterId),
    );
    await _attemptCleanup(failures, () async {
      if (await _secretStore.containsMasterMiniSecretKey(masterId)) {
        throw StateError('master MiniSecretKey 密文仍存在');
      }
    });
    await _attemptCleanup(failures, () async {
      if (await _secretStore.containsMnemonic(masterId)) {
        throw StateError('助记词密文仍存在');
      }
    });
    await _attemptCleanup(failures, () async {
      if (await _secretStore.containsHardwareKey(masterId)) {
        throw StateError('钱包硬件 KEK 仍存在');
      }
    });
    if (failures.isNotEmpty) {
      throw WalletLocalCleanupException(
        '钱包机密清理有 ${failures.length} 项失败，数据库事实已保留，请重试',
      );
    }

    final isar = await WalletIsar.instance.db();
    await isar.writeTxn(() async {
      await isar.accountEntitys.filter().masterIdEqualTo(masterId).deleteAll();
      final wallet = await isar.walletEntitys
          .filter()
          .masterIdEqualTo(masterId)
          .findFirst();
      if (wallet != null) {
        await isar.walletEntitys.delete(wallet.id);
      }
    });
  }

  /// 删除单个账户；若删空该钱包全部账户则连带删钱包与密钥。删前强制认证。 / Delete a single account; if all the accounts of the wallet are deleted, the wallet and key will be deleted together. Compulsory authentication before deletion.
  ///
  /// 账户0 是 master 锚点:尚有兄弟账户时禁止单独删账户0(否则 masterId 悬空、 / Account 0 is the master anchor point: it is forbidden to delete account 0 separately when there is still a brother account (otherwise the masterId is suspended,
  /// addAccount 只 max+1 无法重建、重导入又被查重挡住),须改删整只钱包。 / addAccount only max+1 can't be rebuilt, re-imported and blocked by checking), the whole wallet must be deleted.
  Future<void> deleteAccount(String accountId) async {
    final isar = await WalletIsar.instance.db();
    final existing = await isar.accountEntitys
        .filter()
        .accountIdEqualTo(accountId)
        .findFirst();
    if (existing == null) {
      throw Exception('未找到账户');
    }
    await _verifyMasterAccess(existing.masterId);
    late String masterId;
    var deleteWallet = false;
    await isar.writeTxn(() async {
      // 查找、计数和删除必须处于同一事务，避免并发删账户时留下无账户钱包。 / Lookup, counting, and deletion must occur in the same transaction to prevent concurrent account deletion from leaving an accountless wallet.
      final acct = await isar.accountEntitys
          .filter()
          .accountIdEqualTo(accountId)
          .findFirst();
      if (acct == null) {
        throw Exception('未找到账户');
      }
      masterId = acct.masterId;
      final accountCount =
          await isar.accountEntitys.filter().masterIdEqualTo(masterId).count();
      if (acct.accountIndex == 0 && accountCount > 1) {
        throw Exception('账户0是钱包锚点,请删除整个钱包');
      }
      deleteWallet = accountCount == 1;
      if (!deleteWallet) {
        await isar.accountEntitys.delete(acct.id);
      }
    });
    if (deleteWallet) {
      await _deleteWalletInternal(masterId);
    }
  }

  // ── 更新 ── / ── Update ──
  static const int maxWalletNameLength = 10;

  // 寻址单源用 masterId(稳定主键;walletIndex 是可复用槽位,删钱包后会被 / Address single source masterId (stable primary key; walletIndex is a reusable slot. After deleting the wallet, it will be
  // 新钱包重占,拿它定位有指向另一只钱包的窗口)。删除/查账户/签名已按 masterId, / The new wallet is reoccupied, and there is a window pointing to another wallet with it). Delete/check account/signature according to masterId,
  // 改名/重排同口径。 / Change the name/re-place the same caliber.
  Future<void> renameWallet(String masterId, String walletName) async {
    final nextName = walletName.trim();
    if (nextName.isEmpty) {
      throw Exception('钱包名称不能为空');
    }
    if (nextName.runes.length > maxWalletNameLength) {
      throw Exception('钱包名称最多$maxWalletNameLength个字');
    }
    final isar = await WalletIsar.instance.db();
    final row =
        await isar.walletEntitys.filter().masterIdEqualTo(masterId).findFirst();
    if (row == null) {
      throw Exception('未找到钱包');
    }
    await isar.writeTxn(() async {
      row.walletName = nextName;
      await isar.walletEntitys.put(row);
    });
  }

  static const int maxAccountNameLength = 10;

  /// 重命名账户(仅改显示名,不动任何密钥)。按 accountId 定位。 / Rename the account (only change the display name, do not move any key). Locate by accountId.
  Future<void> renameAccount(String accountId, String accountName) async {
    final nextName = accountName.trim();
    if (nextName.isEmpty) {
      throw Exception('账户名称不能为空');
    }
    if (nextName.runes.length > maxAccountNameLength) {
      throw Exception('账户名称最多$maxAccountNameLength个字');
    }
    final isar = await WalletIsar.instance.db();
    final row = await isar.accountEntitys
        .filter()
        .accountIdEqualTo(accountId)
        .findFirst();
    if (row == null) {
      throw Exception('未找到账户');
    }
    await isar.writeTxn(() async {
      row.accountName = nextName;
      await isar.accountEntitys.put(row);
    });
  }

  /// 批量更新钱包排序。[masterIds] 顺序即新 sortOrder。 / Batch update the wallet sorting. [ masterIds] The order is the new sortOrder.
  Future<void> reorderWallets(List<String> masterIds) async {
    final isar = await WalletIsar.instance.db();
    await isar.writeTxn(() async {
      for (var i = 0; i < masterIds.length; i++) {
        final row = await isar.walletEntitys
            .filter()
            .masterIdEqualTo(masterIds[i])
            .findFirst();
        if (row != null) {
          row.sortOrder = i;
          await isar.walletEntitys.put(row);
        }
      }
    });
  }

  // ── 签名（按账户；读种子现场派生，签名完成立即清零可控密钥缓冲）── / ── Signature (by account; read the seed workspace derived, and the controllable key buffer will be cleared immediately after the signature is completed) ──
  Future<Uint8List> signForAccount(String accountId, Uint8List payload,
          {Uint8List? transactionReview, int? expiresAt}) =>
      _signWithAccount(accountId, payload,
          transactionReview: transactionReview, expiresAt: expiresAt);

  Future<WalletSignResult> signUtf8ForAccount(
    String accountId,
    String message,
  ) async {
    final loginClaim = _parseLoginSignatureClaim(
      accountId: accountId,
      message: message,
    );
    if (loginClaim != null) {
      final claimed = await SignedQrRequestStore.claim(
        requestId: loginClaim.requestId,
        expiresAt: loginClaim.expiresAt,
      );
      if (!claimed) {
        throw const WalletAuthException('该登录请求已处理或已过期，请重新扫描');
      }
    }

    final messageBytes = Uint8List.fromList(utf8.encode(message));
    try {
      final signature = await _signWithAccount(
        accountId,
        messageBytes,
        expiresAt: loginClaim?.expiresAt,
      );
      return WalletSignResult(
        signerPublicKey: accountId,
        alg: signature.length == 64 ? 'sr25519' : 'ml-dsa-65',
        signatureHex: '0x${_toHex(signature.toList(growable: false))}',
      );
    } catch (_) {
      if (loginClaim != null) {
        await SignedQrRequestStore.release(loginClaim.requestId);
      }
      rethrow;
    } finally {
      messageBytes.fillRange(0, messageBytes.length, 0);
    }
  }

  /// 定位账户 → 读种子 → 派生 → 核对派生的 AccountId → 签名；所有可控私钥缓冲在本方法内清零。 / Locate the account → read the seed → derive → check the derived AccountId → sign; all controllable private key buffers are cleared in this method.
  Future<Uint8List> _signWithAccount(
    String accountId,
    Uint8List payload, {
    int? expiresAt,
    Uint8List? transactionReview,
  }) async {
    // 在任何硬件解密/生物识别前先拒绝过期请求，避免无意义地调取根机密。 / Reject expired requests before any hardware decryption/biometric identification to avoid meaninglessly retrieving root secrets.
    void requireCurrent() {
      if (expiresAt != null && !isQrRequestExpiryValid(
          expiresAt, DateTime.now().millisecondsSinceEpoch ~/ 1000)) {
        throw const WalletAuthException('签名请求已过期，请重新扫描');
      }
    }
    requireCurrent();
    final isar = await WalletIsar.instance.db();
    final acct = await isar.accountEntitys
        .filter()
        .accountIdEqualTo(accountId)
        .findFirst();
    if (acct == null) {
      throw const WalletAuthException('未找到指定账户');
    }
    final seed = await _readMasterMiniSecretKey(acct.masterId);
    if (seed == null) {
      throw const WalletAuthException('密钥不可用，请重新导入钱包');
    }
    try {
      // 等待硬件认证期间也可能过期，须在派生和签名前复核。
      requireCurrent();
      final child = _childMiniSecret(seed, acct.accountIndex);
      final childBytes = Uint8List.fromList(child);
      try {
        final localAccountId = _accountIdFromBytes(
          NativeSr25519.publicKeyOf(childBytes),
        );
        final message = transactionReview == null
            ? payload
            : NativeMldsa.reviewMessage(
                _hexToBytes(accountId), transactionReview);
        requireCurrent();
        if (localAccountId == acct.accountId) {
          if (NativeMldsa.defaultAlgorithm == 2) {
            throw const WalletAuthException('运行期不支持sr账户签名');
          }
          return NativeSr25519.sign(childBytes, message);
        }
        final result = NativeMldsa.sign(childBytes, message);
        if (_accountIdFromBytes(NativeMldsa.accountId(result.publicKey)) !=
            acct.accountId) {
          throw const WalletAuthException('本地签名密钥与账户不一致，请重新导入钱包');
        }
        return NativeMldsa.encodeSignature(result.publicKey, result.signature);
      } finally {
        childBytes.fillRange(0, childBytes.length, 0);
        _zeroList(child);
      }
    } finally {
      _zeroList(seed);
    }
  }

  /// 识别登录 QR 的规范签名原文；普通非 QR 文本签名保持原有行为。 / Identify the original text of the standard signature of logging in to QR; ordinary non-QR text signatures maintain the original behavior.
  ///
  /// 格式由 `buildSignatureMessage` 唯一生成： / The format is uniquely generated by `buildSignatureMessage`:
  /// `QR_V1|2|<request_id>|<system>|<expires_at>|<account_id_without_0x>`。
  _LoginSignatureClaim? _parseLoginSignatureClaim({
    required String accountId,
    required String message,
  }) {
    if (!message.startsWith('${QrProtocols.qrV1}|')) {
      return null;
    }
    if (!_accountIdPattern.hasMatch(accountId)) {
      throw const WalletAuthException('登录签名账户格式无效');
    }
    final parts = message.split('|');
    final expiresAt = parts.length == 6 ? int.tryParse(parts[4]) : null;
    final valid = parts.length == 6 &&
        parts[0] == QrProtocols.qrV1 &&
        parts[1] == QrKind.signResponse.code.toString() &&
        QrSigner.isValidRequestId(parts[2]) &&
        protocol.loginSystemName(utf8.encode(parts[3])) != null &&
        expiresAt != null &&
        parts[5] == accountId.substring(2);
    if (!valid) {
      throw const WalletAuthException('登录签名请求格式无效');
    }
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (expiresAt <= now) {
      throw const WalletAuthException('登录请求已过期，请重新扫描');
    }
    final request = protocol.SignReviewRequest(
        action: QrActions.login, payloadBytes: Uint8List.fromList(utf8.encode(parts[3])),
        signerAccountId: accountId, expiresAt: expiresAt, requestId: parts[2]);
    if (!isQrRequestExpiryValid(expiresAt, now) ||
        !protocol.QrReviewService(context: walletReviewContext())
            .verifyPayload(request, accountId: accountId).canSign ||
        utf8.decode(protocol.qrSigningBytes(request, accountId: accountId)) != message) {
      throw const WalletAuthException('登录签名请求格式无效');
    }
    return _LoginSignatureClaim(requestId: parts[2], expiresAt: expiresAt);
  }

  /// 查看钱包助记词（钱包级根备份；触发生物识别）。找不到即抛(与私钥导出同口径, / Check the wallet mnemonic phrase (wallet-level root backup; trigger biometrics). If you can't find it, throw it away (the same caliber as the private key export,
  /// 不让 UI 把 null 当"无数据"正常渲染)。 / Don't let the UI render null as "no data" normally).
  Future<String> getMasterMnemonic(String masterId) async {
    final mnemonic = await _readMasterMnemonic(masterId);
    if (mnemonic == null || mnemonic.isEmpty) {
      throw const WalletAuthException('未找到该钱包的助记词备份，请重新导入钱包');
    }
    return mnemonic;
  }

  /// 导出该账户私钥（child mini-secret，`0x`+64hex；触发生物识别）。 / Export the account private key (child mini-secret, `0x`+64hex; trigger biometric identification).
  ///
  /// 从存储的 master 种子按 accountIndex 现场派生。child mini-secret 单向隔离: / Derived from the stored master seed according to accountIndex workspace. Child mini-secret one-way isolation:
  /// 导出单账户只暴露该账户,推不出根/兄弟(根级备份走助记词)。 / The export single account only exposes the account, and cannot push the root/brother (root-level backup goes to mnemonic phrase).
  Future<String> getAccountPrivateKey(String accountId) async {
    final isar = await WalletIsar.instance.db();
    final acct = await isar.accountEntitys
        .filter()
        .accountIdEqualTo(accountId)
        .findFirst();
    if (acct == null) {
      throw const WalletAuthException('未找到指定账户');
    }
    final seed = await _readMasterMiniSecretKey(acct.masterId);
    if (seed == null) {
      throw const WalletAuthException('密钥不可用，请重新导入钱包');
    }
    List<int>? childMiniSecretKey;
    try {
      childMiniSecretKey = _childMiniSecret(seed, acct.accountIndex);
      final childBytes = Uint8List.fromList(childMiniSecretKey);
      try {
        if (_accountIdFromBytes(NativeSr25519.publicKeyOf(childBytes)) !=
                accountId &&
            _accountIdFromBytes(
                    NativeMldsa.accountId(NativeMldsa.publicKey(childBytes))) !=
                accountId) {
          throw const WalletAuthException('本地私钥与账户不一致，请重新导入钱包');
        }
        // String 仅在用户明确导出私钥的 UI 边界生成；内部存取和签名始终保持字节。 / String is only generated at the UI boundary where the user explicitly exports the private key; internal access and signature always maintain bytes.
        return '0x${_toHex(childBytes)}';
      } finally {
        childBytes.fillRange(0, childBytes.length, 0);
      }
    } finally {
      if (childMiniSecretKey != null) _zeroList(childMiniSecretKey);
      _zeroList(seed);
    }
  }

  // ── 派生 ── / ── Derivation ──
  /// 从 master mini-secret 派生账户 [index]（全部 `//index` 硬派生，无 bare 根）, / Derived account from master mini-secret [index] (all `//index` hard derived, no bare root),
  /// 返回对应算法派生的固定 AccountId；CC58 由展示边界即时编码。 / Return the fixed AccountId derived from the corresponding algorithm; CC58 is instantly coded by the display boundary.
  String _deriveAccount(List<int> seed, int index, {bool pq = false}) {
    if (index < 0) {
      throw ArgumentError.value(index, 'index', '不能为负');
    }
    final childMiniSecretKey = _childMiniSecret(seed, index);
    final childBytes = Uint8List.fromList(childMiniSecretKey);
    try {
      final accountId = _accountIdFromBytes(
        pq
            ? NativeMldsa.accountId(NativeMldsa.publicKey(childBytes))
            : NativeSr25519.publicKeyOf(childBytes),
      );
      return accountId;
    } finally {
      childBytes.fillRange(0, childBytes.length, 0);
      _zeroList(childMiniSecretKey);
    }
  }

  /// 提取账户 `//index` 的 child mini-secret（32B）。 / Extract the child mini-secret (32B) of the account `//index`.
  ///
  /// 复用共享真源解析 Substrate 官方数字硬派生 [ChainCode]，再对 root SecretKey / Reuse shared true source parsing Substrate official digital hard derivation [ChainCode], and then to root SecretKey
  /// 执行 `hardDeriveMiniSecretKey`。金标钉死 `fromSeed(child) == //index`。 / Execute `hardDeriveMiniSecretKey`. Golden fixtures pin `fromSeed(child) == //index`.
  List<int> _childMiniSecret(List<int> seed, int index) {
    final chainCode = WalletMiniSecret.hardJunctionChainCode(index);
    try {
      return NativeSr25519.deriveHard(seed, chainCode);
    } finally {
      _zeroList(chainCode);
    }
  }

  // ── 硬件严档（按 master 存 MiniSecretKey + 助记词硬件信封密文）── / ── Hardware strict file (miniSecretKey + mnemonic phrase hardware envelope password according to master) ──
  Future<void> _writeMasterMiniSecretKey(
    String masterId,
    Uint8List miniSecretKey,
  ) async {
    try {
      await _secretStore.writeMasterMiniSecretKey(masterId, miniSecretKey);
    } on HardwareSecretvaultException catch (error) {
      throw _mapHardwareError(error);
    }
  }

  /// 解封 master [MiniSecretKey] 并逐字节验证账户0归属；调用方负责 finally 清零。 / Unblock master [MiniSecretKey] and verify the account 0 attribution by byte; the caller is responsible for finally clearing.
  Future<Uint8List?> _readMasterMiniSecretKey(String masterId) async {
    Uint8List? miniSecretKey;
    try {
      miniSecretKey = await _secretStore.readMasterMiniSecretKey(masterId);
    } on HardwareSecretvaultException catch (error) {
      throw _mapHardwareError(error);
    }
    if (miniSecretKey == null) return null;
    try {
      if (miniSecretKey.length != 32) {
        throw const WalletAuthException('钱包 MiniSecretKey 长度异常，请重新导入钱包');
      }
      if (_deriveAccount(miniSecretKey, 0, pq: false) != masterId &&
          _deriveAccount(miniSecretKey, 0, pq: true) != masterId) {
        throw const WalletAuthException('钱包 MiniSecretKey 归属异常，请重新导入钱包');
      }
      return miniSecretKey;
    } catch (_) {
      _zeroList(miniSecretKey);
      rethrow;
    }
  }

  Future<void> _writeMasterMnemonic(String masterId, String mnemonic) async {
    final mnemonicBytes = Uint8List.fromList(utf8.encode(mnemonic));
    try {
      await _secretStore.writeMnemonic(masterId, mnemonicBytes);
    } on HardwareSecretvaultException catch (error) {
      throw _mapHardwareError(error);
    } finally {
      _zeroList(mnemonicBytes);
    }
  }

  Future<String?> _readMasterMnemonic(String masterId) async {
    Uint8List? mnemonicBytes;
    try {
      mnemonicBytes = await _secretStore.readMnemonic(masterId);
      if (mnemonicBytes == null) return null;
      final mnemonic = utf8.decode(mnemonicBytes, allowMalformed: false);
      if (!_isValidMnemonic(mnemonic)) {
        throw const WalletAuthException('钱包助记词数据异常，请重新导入钱包');
      }
      // password 按安全边界不持久化，无法从备份展示入口复算 masterId；硬件信封的 / Password is not persistent according to the security boundary, and masterId cannot be reproduced from the backup display entrance; hardware envelope
      // AAD 已严格绑定 masterId 与 mnemonic 类型，此处继续执行 BIP-39 checksum。 / AAD has strictly bound the masterId and mnemonic types, and continues to execute BIP-39 checksum here.
      return mnemonic;
    } on HardwareSecretvaultException catch (error) {
      throw _mapHardwareError(error);
    } on FormatException {
      throw const WalletAuthException('钱包密钥数据异常，请重新导入钱包');
    } finally {
      if (mnemonicBytes != null) _zeroList(mnemonicBytes);
    }
  }

  Future<void> _ensureHardwareAvailable() async {
    try {
      await _secretStore.ensureAvailable();
    } on HardwareSecretvaultException catch (error) {
      throw _mapHardwareError(error);
    }
  }

  /// 以真实硬件解封验证钱包访问权限，明文 [MiniSecretKey] 在返回前立即清零。 / Unblock the real hardware to verify the access rights of the wallet, and clear text [MiniSecretKey] will be reset immediately before returning.
  Future<void> _verifyMasterAccess(String masterId) async {
    Uint8List? miniSecretKey;
    try {
      miniSecretKey = await _readMasterMiniSecretKey(masterId);
      if (miniSecretKey == null) {
        throw const WalletAuthException('密钥不可用，请重新导入钱包');
      }
    } finally {
      if (miniSecretKey != null) _zeroList(miniSecretKey);
    }
  }

  /// 创建/导入完成前回读三项事实：两类硬件信封密文与钱包专属硬件 KEK。 / Read three facts before the creation/import is completed: two types of hardware envelope ciphertext and wallet-exclusive hardware KEK.
  /// 任一缺失都按整笔失败进入统一回滚，禁止返回只有数据库外壳的半成品钱包。 / If any missing one fails to enter the unified rollback, it is forbidden to return to the semi-finished wallet with only the database shell.
  Future<void> _verifyWalletSecretsPersisted(String masterId) async {
    if (!await _secretStore.containsMasterMiniSecretKey(masterId)) {
      throw StateError('master MiniSecretKey 密文持久化校验失败');
    }
    if (!await _secretStore.containsMnemonic(masterId)) {
      throw StateError('助记词密文持久化校验失败');
    }
    if (!await _secretStore.containsHardwareKey(masterId)) {
      throw StateError('钱包硬件 KEK 持久化校验失败');
    }
  }

  static WalletAuthException _mapHardwareError(
    HardwareSecretvaultException error,
  ) {
    switch (error.code) {
      case 'userCancelled':
      case 'lockout':
      case 'authError':
        return const WalletAuthException('未通过生物识别验证');
      case 'keyPermanentlyInvalidated':
        return const WalletAuthException('钱包硬件密钥已失效，请用助记词重新导入钱包');
      case 'noStrongBiometric':
      case 'notEnrolled':
        return const WalletAuthException('必须先在系统设置中录入强生物识别（指纹或面容）');
      case 'hardwareUnavailable':
      case 'unavailable':
        return const WalletAuthException('设备不支持钱包所需的硬件安全金库');
      default:
        return const WalletAuthException('钱包硬件金库访问失败，请重试');
    }
  }

  static Future<void> _attemptCleanup(
    List<Object> failures,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (error) {
      failures.add(error);
    }
  }

  // ── 内部工具 ── / ── Internal tools ──
  /// 原子建钱包：同一事务分配钱包序号并保存两种账户0（`//0`）。 / Create a wallet atomically: allocate its sequence number and save both types of account 0, using //0, within the same transaction.
  Future<(Wallet, Account)> _appendWalletAtomic({
    required String masterId,
    required String? classical,
    required String quantum,
  }) async {
    final isar = await WalletIsar.instance.db();
    late int walletIndex;
    late int sortOrder;
    await isar.writeTxn(() async {
      final duplicate = await isar.walletEntitys
          .filter()
          .masterIdEqualTo(masterId)
          .findFirst();
      if (duplicate != null) {
        throw Exception('该钱包已存在（${duplicate.walletName}），无需重复导入');
      }
      final wallets =
          await isar.walletEntitys.where().sortByWalletIndex().findAll();
      final used = wallets.map((e) => e.walletIndex).toSet();
      walletIndex = 1;
      while (used.contains(walletIndex)) {
        walletIndex++;
      }
      final maxSort = wallets.isEmpty
          ? -1
          : wallets.map((e) => e.sortOrder).reduce((a, b) => a > b ? a : b);
      sortOrder = maxSort + 1;

      final wallet = WalletEntity()
        ..walletIndex = walletIndex
        ..walletName = '钱包$walletIndex'
        ..masterId = masterId
        ..sortOrder = sortOrder;
      await isar.walletEntitys.put(wallet);

      for (final entry in [
        if (classical != null) (classical, '经典账户0'),
        (quantum, '量子账户0'),
      ]) {
        final account = AccountEntity()
          ..masterId = masterId
          ..accountIndex = 0
          ..accountId = entry.$1
          ..accountName = entry.$2;
        await isar.accountEntitys.put(account);
      }
    });

    return (
      Wallet(
        walletIndex: walletIndex,
        walletName: '钱包$walletIndex',
        masterId: masterId,
        sortOrder: sortOrder,
      ),
      Account(
        masterId: masterId,
        accountIndex: 0,
        accountId: masterId,
        accountName: classical == null ? '量子账户0' : '经典账户0',
      ),
    );
  }

  static void _zeroList(List<int> bytes) {
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = 0;
    }
  }

  static bool _isValidMnemonic(String mnemonic) {
    try {
      bip39m.Mnemonic.fromSentence(mnemonic, bip39m.Language.english);
      return true;
    } catch (_) {
      return false;
    }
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

  String _accountIdFromBytes(List<int> bytes) {
    if (bytes.length != 32) {
      throw ArgumentError.value(
        bytes.length,
        'bytes.length',
        '账户 ID 必须是 32 字节',
      );
    }
    final text = '0x${_toHex(bytes)}';
    if (!_accountIdPattern.hasMatch(text)) {
      throw StateError('派生出的 accountId 非规范形式');
    }
    return text;
  }

  static List<int> _hexToBytes(String input) {
    final text = input.startsWith('0x') ? input.substring(2) : input;
    if (text.isEmpty || text.length.isOdd) return const <int>[];
    final out = <int>[];
    for (var i = 0; i < text.length; i += 2) {
      out.add(int.parse(text.substring(i, i + 2), radix: 16));
    }
    return out;
  }

  Wallet _toWallet(WalletEntity row) => Wallet(
        walletIndex: row.walletIndex,
        walletName: row.walletName,
        masterId: row.masterId,
        sortOrder: row.sortOrder,
      );

  Account _toAccount(AccountEntity row) => Account(
        masterId: row.masterId,
        accountIndex: row.accountIndex,
        accountId: row.accountId,
        accountName: row.accountName,
      );
}
