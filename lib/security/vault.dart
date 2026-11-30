// 封装硬件金库字节通道，以产品、钱包、账户和机密类型绑定加解密上下文。 / Encapsulate the hardware vault byte channel, and bind the decryption context with products, wallets, accounts and confidential types.

import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';

/// 硬件严档中的机密类型；名称直接对应 Substrate 密钥材料或 BIP-39 助记词。 / The confidential type in the hardware strict file; the name directly corresponds to the Substrate key material or BIP-39 mnemonic phrase.
enum HardwareSecretType {
  accountMiniSecret('account_mini_secret'),
  masterMiniSecret('master_mini_secret'),
  mnemonic('mnemonic');

  const HardwareSecretType(this.storageName);
  final String storageName;
}

/// 一条机密的不可歧义身份。AAD 必须包含这些字段，密文调换后解密必然失败。 / A confidential and unambiguous identity. AAD must contain these fields, and the decryption will inevitably fail after the ciphertext is swap.
final class HardwareSecretContext {
  HardwareSecretContext({
    required this.product,
    required this.scope,
    required this.secretType,
    this.accountId,
  }) {
    if (!_productPattern.hasMatch(product)) {
      throw ArgumentError.value(product, 'product', '产品标识格式无效');
    }
    if (!_scopePattern.hasMatch(scope)) {
      throw ArgumentError.value(scope, 'scope', '钱包作用域格式无效');
    }
    final value = accountId;
    if (value != null && !_accountIdPattern.hasMatch(value)) {
      throw ArgumentError.value(value, 'accountId', 'AccountId 格式无效');
    }
    if (secretType == HardwareSecretType.accountMiniSecret && value == null) {
      throw ArgumentError('账户 MiniSecretKey 必须绑定 AccountId');
    }
  }

  static final RegExp _productPattern = RegExp(r'^[a-z][a-z0-9]{2,31}$');
  static final RegExp _scopePattern = RegExp(r'^[a-z0-9._:-]{1,80}$');
  static final RegExp _accountIdPattern = RegExp(r'^0x[0-9a-f]{64}$');

  final String product;
  final String scope;
  final String? accountId;
  final HardwareSecretType secretType;

  /// 硬件密钥按产品和钱包作用域独立；同钱包多条密文可以共用一把硬件 KEK。 / The hardware key is independent according to the scope of the product and the wallet; multiple cryptic messages with the wallet can share a hardware KEK.
  String get keyScope => '$product:$scope';

  /// AAD 采用固定字段顺序与换行分隔；所有字段均经正则禁止换行，因而不可歧义。 / AAD uses a fixed field order and is separated by line waves; all fields are regularly prohibited from line waves, so they are unambiguous.
  Uint8List associatedData() => Uint8List.fromList(
        utf8.encode(
          'GMB\n$product\n$scope\n${accountId ?? ''}\n${secretType.storageName}',
        ),
      );
}

enum HardwareSecretvaultAvailability {
  available,
  noStrongBiometric,
  unsupported,
}

/// 共享硬件严档金库。原生通道只接受字节数组，禁止以不可擦除 String 传递机密。 / Share hardware strict file vault. The native channel only accepts byte arrays, and it is forbidden to pass secrets with non-ersable String.
final class HardwareSecretvault {
  HardwareSecretvault({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(_channelName);

  static const String _channelName = 'gmb/hardware_secretvault';
  final MethodChannel _channel;

  Future<HardwareSecretvaultAvailability> availability() async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'securityStatus',
      );
      if (result?['strongBiometricEnrolled'] != true) {
        return HardwareSecretvaultAvailability.noStrongBiometric;
      }
      return result?['supported'] == true
          ? HardwareSecretvaultAvailability.available
          : HardwareSecretvaultAvailability.unsupported;
    } on PlatformException {
      return HardwareSecretvaultAvailability.unsupported;
    } on MissingPluginException {
      return HardwareSecretvaultAvailability.unsupported;
    }
  }

  Future<Uint8List> encrypt(
    HardwareSecretContext context,
    Uint8List plaintext,
  ) async {
    if (plaintext.isEmpty) {
      throw ArgumentError.value(plaintext, 'plaintext', '机密不能为空');
    }
    final aad = context.associatedData();
    try {
      final result = await _channel.invokeMethod<Uint8List>('encrypt', {
        'scope': context.keyScope,
        'associatedData': aad,
        'plaintext': plaintext,
      });
      if (result == null || result.isEmpty) {
        throw const HardwareSecretvaultException(
          'encryptFailed',
          '硬件金库返回空密文',
        );
      }
      return Uint8List.fromList(result);
    } on PlatformException catch (error) {
      throw HardwareSecretvaultException(
        error.code,
        error.message ?? error.code,
      );
    } finally {
      clearBytes(aad);
    }
  }

  Future<Uint8List> decrypt(
    HardwareSecretContext context,
    Uint8List ciphertext,
  ) async {
    if (ciphertext.isEmpty) {
      throw ArgumentError.value(ciphertext, 'ciphertext', '密文不能为空');
    }
    final aad = context.associatedData();
    try {
      final borrowed = await _channel.invokeMethod<Uint8List>('decrypt', {
        'scope': context.keyScope,
        'associatedData': aad,
        'ciphertext': ciphertext,
      });
      if (borrowed == null || borrowed.isEmpty) {
        throw const HardwareSecretvaultException(
          'decryptFailed',
          '硬件金库返回空明文',
        );
      }
      // Flutter 平台通道返回的 TypedData 由引擎所有，真机上可能是只读视图；这里只读 / The TypedData returned by the Flutter platform channel is owned by the engine, and it may be a read-only view on the real machine; here it is read-only
      // 取值并立即复制到本包拥有的可修改缓冲区。调用方可在 finally 中可靠清零返回值。 / Read the value and immediately copy it into a mutable buffer owned by this package. The caller can reliably zeroize the returned value in finally.
      // 禁止尝试清零 borrowed：对借用缓冲区写入会抛 UnsupportedError，并覆盖成功结果。 / It is forbidden to try to clear borrowed: UnsupportedError is written to the borrowing buffer and the successful result is overwritten.
      return Uint8List.fromList(borrowed);
    } on PlatformException catch (error) {
      throw HardwareSecretvaultException(
        error.code,
        error.message ?? error.code,
      );
    } finally {
      clearBytes(aad);
    }
  }

  Future<void> deleteKey(
      {required String product, required String scope}) async {
    final context = HardwareSecretContext(
      product: product,
      scope: scope,
      secretType: HardwareSecretType.masterMiniSecret,
    );
    try {
      await _channel
          .invokeMethod<void>('deleteKey', {'scope': context.keyScope});
    } on PlatformException catch (error) {
      throw HardwareSecretvaultException(
        error.code,
        error.message ?? error.code,
      );
    }
  }

  Future<bool> containsKey(
      {required String product, required String scope}) async {
    final context = HardwareSecretContext(
      product: product,
      scope: scope,
      secretType: HardwareSecretType.masterMiniSecret,
    );
    try {
      return await _channel.invokeMethod<bool>(
            'containsKey',
            {'scope': context.keyScope},
          ) ??
          false;
    } on PlatformException catch (error) {
      throw HardwareSecretvaultException(
        error.code,
        error.message ?? error.code,
      );
    }
  }

  /// 清零调用方拥有的可修改字节缓冲区。 / Clear the modifiable byte buffer owned by the caller.
  ///
  /// 该方法故意不吞 [UnsupportedError]：把平台借用只读视图误当作自有机密属于所有权 / This method deliberately propagates UnsupportedError: treating a borrowed read-only platform view as an owned secret is an ownership
  /// 错误，必须由测试暴露；生产调用点只允许传入本包返回的副本或调用方自己分配的数组。 / Errors must be exposed by the test; the production call point only allows the copy returned by this package or the array assigned by the caller himself.
  static void clearBytes(List<int> bytes) {
    for (var index = 0; index < bytes.length; index++) {
      bytes[index] = 0;
    }
  }
}

final class HardwareSecretvaultException implements Exception {
  const HardwareSecretvaultException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}

// 配置统一安全存储实例，保存硬件信封密文、PIN派生材料和锁设置。 / Configure a unified secure storage instance to save hardware envelope ciphet, PIN derivative materials and lock settings.

/// 全 App 单源的加固 SecureStorage 实例。 / Reinforced SecureStorage instance of the whole App single source.
///
/// 这里只保存硬件金库信封密文、PIN 派生材料和锁设置；master / Only hardware vault envelope ciphertext, PIN derived materials and lock settings are saved here; master
/// [MiniSecretKey]、助记词与硬件 KEK 均不会以明文进入本存储。硬化选项集中一处， / [MiniSecretKey], mnemonic phrase and hardware KEK will not enter this storage in plaintext. Hardening options are concentrated in one place,
/// 避免各文件各自 `FlutterSecureStorage()` 时选项漂移。 / Avoid the option drift when each file `FlutterSecureStorage()`.
///
/// - Android:使用插件 10.x 默认 RSA-OAEP + AES-GCM，并允许安全迁移旧算法。 / - Android: Use the plug-in 10.x default RSA-OAEP + AES-GCM, and allow the safe migration of old algorithms.
///   需 minSdk ≥ 24(同时满足 local_auth 3.x)。 / Need minSdk ≥ 24 (at the same time satisfy local_auth 3.x).
/// - iOS:钥匙串可访问性设为 first_unlock_this_device —— 不随 iCloud 备份/ / - iOS: Keychain accessibility is set to first_unlock_this_device - not with iCloud backup/
///   迁移外泄,仅本机首次解锁后可读,契合冷钱包只在前台解锁态使用的场景。 / Migration leakage can only be read after the first unlocking of this machine, which is suitable for the scenario that the cold wallet is only used in the front-end unlock state.
const FlutterSecureStorage appSecureStorage = FlutterSecureStorage(
  aOptions: AndroidOptions(
    migrateOnAlgorithmChange: true,
    migrateWithBackup: true,
  ),
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  ),
);
