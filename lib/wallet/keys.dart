// 由BIP39助记词和规范化密码派生Substrate主MiniSecretKey。 / Based on BIP39 mnemonic phrase and standardized password, Substrate master MiniSecretKey.

import 'dart:convert';
import 'dart:typed_data';
import 'package:citizenwallet/security/vault.dart';
import 'package:citizenwallet/wallet/password.dart';
import 'package:substrate_bip39/substrate_bip39.dart';

/// Substrate BIP-39 助记词派生 master [MiniSecretKey] 的物理唯一真源。 / Substrate BIP-39 mnemonic phrase The only physical source of derived master [MiniSecretKey].
///
/// 两款移动产品只允许通过本类执行 `mnemonic + password → MiniSecretKey`。助记词按 / The two mobile products are only allowed to execute `mnemonic + password → MiniSecretKey` through this class. Mnemonic phrase press
/// BIP-39 English 解析为 entropy，password 先经过 [WalletPassword.parse] 的统一校验 / BIP-39 English is parsed as entropy, and password first undergoes the unified verification of [WalletPassword.parse]
/// 与 NFKD，再交给固定版本的 `substrate_bip39`。返回值是可擦除的 32 字节缓冲，调用方 / And NFKD, and then give it to the fixed version of `substrate_bip39`. The return value is an erasable 32-byte buffer, and the caller
/// 必须在 `finally` 中调用 [clear]。 / [Clear] must be called in `finally`.
final class WalletMiniSecret {
  const WalletMiniSecret._();

  /// 从标准 English BIP-39 助记词派生 master mini-secret。 / Derived from the standard English BIP-39 mnemonic phrase master mini-secret.
  static Future<Uint8List> fromMnemonic(
    String mnemonic, {
    String password = '',
  }) async {
    final normalizedPassword = WalletPassword.parse(password);
    final entropy = Uint8List.fromList(
      Mnemonic.fromSentence(
        mnemonic,
        Language.english,
      ).entropy,
    );
    List<int>? derived;
    try {
      derived = await CryptoScheme.miniSecretFromEntropy(
        entropy,
        password: normalizedPassword.value,
      );
      if (derived.length != 32) {
        throw StateError('Substrate MiniSecretKey 必须为 32 字节');
      }
      return Uint8List.fromList(derived);
    } finally {
      if (derived != null) clear(derived);
      clear(entropy);
    }
  }

  /// Substrate 官方数字硬派生 junction 的 32 字节 [ChainCode]。 / Substrate official digital hard derived 32 bytes of junction [ChainCode].
  ///
  /// 必须复用 `substrate_bip39` 的 [DeriveJunction]，禁止两款 App 各自重写 SCALE / The [DeriveJunction] of `substrate_bip39` must be reused, and the two apps are prohibited from rewriting SCALE respectively.
  /// 编码。`//index` 在 SURI 中对应传给 [DeriveJunction.fromStr] 的 `/index`。 / Code. `//index` corresponds to `/index` passed to [DeriveJunction.fromStr] in SURI.
  static Uint8List hardJunctionChainCode(int index) {
    if (index < 0) {
      throw RangeError.value(index, 'index', '派生序号不能为负');
    }
    final junction = DeriveJunction.fromStr('/$index');
    if (!junction.isHard || junction.junctionId.length != 32) {
      throw StateError('Substrate 硬派生 ChainCode 必须为 32 字节');
    }
    return Uint8List.fromList(junction.junctionId);
  }

  /// 覆写可变字节缓冲；所有派生调用方统一使用，避免各端重复清理实现。 / Overwrite variable byte buffer; all derived callers use it uniformly to avoid repeated cleaning implementation at each end.
  static void clear(List<int> bytes) {
    for (var index = 0; index < bytes.length; index++) {
      bytes[index] = 0;
    }
  }
}

// 构造钱包硬件机密的存储键和AAD，隔离各钱包的主种子及助记词。 / Construct the confidential storage keys and AAD of the wallet hardware, and isolate the main seed and mnemonic phrase of each wallet.

/// 公民钱包硬件严档的存储键与 AAD 单源。 / CitizenWallet hardware storage key and AAD single source.
///
/// SecureStorage 只保存不可逆推出明文的硬件信封密文；master [MiniSecretKey] 与助记词 / SecureStorage only saves irreversible hardware envelope ciphertext; master [MiniSecretKey] and mnemonic phrase
/// 明文只以可覆写字节数组进出共享硬件金库。每个钱包以 [masterId] 独占一把硬件 KEK， / The script text only uses overwriteable byte arrays to enter and exit the shared hardware vault. Each wallet monopolizes a hardware KEK with [masterId],
/// 两类密文再由 AAD 绑定产品、master、AccountId 与机密类型，禁止跨钱包或跨类型调换。 / The two types of coptext are then bound by AAD to the product, master, AccountId and confidential type, and cross-wallet or cross-type exchange is prohibited.
final class WalletSecureKeys {
  WalletSecureKeys({HardwareSecretvault? hardwareVault})
      : _hardwareVault = hardwareVault ?? HardwareSecretvault();

  static const String _product = 'citizenwallet';
  static final RegExp _masterIdPattern = RegExp(r'^0x[0-9a-f]{64}$');

  final HardwareSecretvault _hardwareVault;

  /// master [MiniSecretKey] 的硬件信封密文键。 / The hardware envelope ciphertext key of master [MiniSecretKey].
  static String masterMiniSecretKey(String masterId) {
    _requireMasterId(masterId);
    return 'wallet.secret.$masterId.master_mini_secret_key';
  }

  /// BIP-39 助记词 UTF-8 字节的硬件信封密文键。 / BIP-39 mnemonic phrase UTF-8 bytes of hardware envelope ciphardtext key.
  static String mnemonic(String masterId) {
    _requireMasterId(masterId);
    return 'wallet.secret.$masterId.mnemonic';
  }

  Future<void> ensureAvailable() async {
    switch (await _hardwareVault.availability()) {
      case HardwareSecretvaultAvailability.available:
        return;
      case HardwareSecretvaultAvailability.noStrongBiometric:
        throw const HardwareSecretvaultException(
          'noStrongBiometric',
          '必须先在系统设置中录入强生物识别（指纹或面容）',
        );
      case HardwareSecretvaultAvailability.unsupported:
        throw const HardwareSecretvaultException(
          'hardwareUnavailable',
          '设备不支持钱包所需的硬件安全金库',
        );
    }
  }

  Future<void> writeMasterMiniSecretKey(
    String masterId,
    Uint8List miniSecretKey,
  ) async {
    if (miniSecretKey.length != 32) {
      throw ArgumentError.value(
        miniSecretKey.length,
        'miniSecretKey.length',
        'master MiniSecretKey 必须是 32 字节',
      );
    }
    await _write(
      storageKey: masterMiniSecretKey(masterId),
      context: _context(masterId, HardwareSecretType.masterMiniSecret),
      plaintext: miniSecretKey,
    );
  }

  Future<Uint8List?> readMasterMiniSecretKey(String masterId) => _read(
        storageKey: masterMiniSecretKey(masterId),
        context: _context(masterId, HardwareSecretType.masterMiniSecret),
      );

  Future<void> writeMnemonic(String masterId, Uint8List mnemonicBytes) =>
      _write(
        storageKey: mnemonic(masterId),
        context: _context(masterId, HardwareSecretType.mnemonic),
        plaintext: mnemonicBytes,
      );

  Future<Uint8List?> readMnemonic(String masterId) => _read(
        storageKey: mnemonic(masterId),
        context: _context(masterId, HardwareSecretType.mnemonic),
      );

  Future<void> deleteMasterMiniSecretKey(String masterId) =>
      appSecureStorage.delete(key: masterMiniSecretKey(masterId));

  Future<void> deleteMnemonic(String masterId) =>
      appSecureStorage.delete(key: mnemonic(masterId));

  Future<bool> containsMasterMiniSecretKey(String masterId) async =>
      await appSecureStorage.read(key: masterMiniSecretKey(masterId)) != null;

  Future<bool> containsMnemonic(String masterId) async =>
      await appSecureStorage.read(key: mnemonic(masterId)) != null;

  Future<void> deleteHardwareKey(String masterId) =>
      _hardwareVault.deleteKey(product: _product, scope: _scope(masterId));

  Future<bool> containsHardwareKey(String masterId) =>
      _hardwareVault.containsKey(product: _product, scope: _scope(masterId));

  Future<void> _write({
    required String storageKey,
    required HardwareSecretContext context,
    required Uint8List plaintext,
  }) async {
    Uint8List? ciphertext;
    try {
      ciphertext = await _hardwareVault.encrypt(context, plaintext);
      final encoded = base64Encode(ciphertext);
      await appSecureStorage.write(key: storageKey, value: encoded);
      if (await appSecureStorage.read(key: storageKey) != encoded) {
        throw const HardwareSecretvaultException(
          'storageWriteFailed',
          '钱包硬件信封密文持久化校验失败',
        );
      }
    } finally {
      if (ciphertext != null) HardwareSecretvault.clearBytes(ciphertext);
    }
  }

  Future<Uint8List?> _read({
    required String storageKey,
    required HardwareSecretContext context,
  }) async {
    final encoded = await appSecureStorage.read(key: storageKey);
    if (encoded == null) return null;
    Uint8List? ciphertext;
    try {
      try {
        ciphertext = base64Decode(encoded);
      } on FormatException {
        throw const HardwareSecretvaultException(
          'ciphertextInvalid',
          '钱包硬件信封密文格式异常',
        );
      }
      return await _hardwareVault.decrypt(context, ciphertext);
    } finally {
      if (ciphertext != null) HardwareSecretvault.clearBytes(ciphertext);
    }
  }

  static HardwareSecretContext _context(
    String masterId,
    HardwareSecretType secretType,
  ) =>
      HardwareSecretContext(
        product: _product,
        scope: _scope(masterId),
        accountId: masterId,
        secretType: secretType,
      );

  static String _scope(String masterId) {
    _requireMasterId(masterId);
    return masterId;
  }

  static void _requireMasterId(String masterId) {
    if (!_masterIdPattern.hasMatch(masterId)) {
      throw ArgumentError.value(
        masterId,
        'masterId',
        '必须是小写 0x 加 64 位十六进制 AccountId',
      );
    }
  }
}
