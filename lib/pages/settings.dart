// 管理钱包应用锁、安全设置、产品手册及当前安装包信息。 / Manage wallet application lock, security settings, product manual and current installation package information.

import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:citizenwallet/security/lock.dart';
import 'package:citizenwallet/pages/biometric.dart';
import 'package:citizenwallet/pages/pin.dart';
import 'package:citizenwallet/security/vault.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/pages/manual.dart';
import 'package:citizenwallet/signing/registry.dart';
import 'package:citizenwallet/wallet/network.dart';

/// 冷钱包设置页。 / Cold wallet setting page.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const String _deviceLockKey = 'device_lock_enabled';
  // 单源加固实例(选项集中在 security/vault.dart)。 / Use the shared hardened storage instance, with options centralized in security/vault.dart.
  static const _secure = appSecureStorage;
  final LocalAuthentication _localAuth = LocalAuthentication();
  late final Future<String> _installedVersion;
  bool _deviceLockEnabled = false;
  bool _pinLockEnabled = false;
  bool _duressModeEnabled = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _installedVersion = _readInstalledVersion();
    _loadSettings();
  }

  // 关于页只展示当前安装包的原生版本；无效回执不得伪装成某次正式发布。 / The page only shows the native version of the current installation package; invalid receipts must not be disguised as an official release.
  Future<String> _readInstalledVersion() async {
    try {
      final version = (await PackageInfo.fromPlatform()).version;
      return RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(version)
          ? 'v$version'
          : '版本未知';
    } catch (_) {
      return '版本未知';
    }
  }

  Future<void> _loadSettings() async {
    final deviceLockStr = await _secure.read(key: _deviceLockKey);
    final pinSet = await AppLockService.isPinSet();
    final duressModeEnabled = await AppLockService.isDuressModeEnabled();
    if (!mounted) return;
    setState(() {
      _deviceLockEnabled = deviceLockStr == 'true';
      _pinLockEnabled = pinSet;
      _duressModeEnabled = duressModeEnabled;
      _loading = false;
    });
  }

  Future<void> _toggleDeviceLock(bool value) async {
    if (value) {
      // 强制生物识别:未录入指纹/面容一律不给开设备锁(禁密码/图案回退)。 / Forced biometric identification: If the fingerprint/face is not entered, the device will not be locked (password/pattern back is prohibited).
      final available = await _localAuth.getAvailableBiometrics();
      if (available.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('您的设备未录入生物识别（指纹/面容），无法开启设备锁')),
        );
        return;
      }

      try {
        final authenticated = await _localAuth.authenticate(
          localizedReason: BiometricAuthText.pick(
            zh: '用生物识别验证身份以开启设备锁',
            en: 'Verify with biometrics to enable the device lock',
          ),
          authMessages: BiometricAuthText.messages(),
          biometricOnly: true,
          persistAcrossBackgrounding: true,
          sensitiveTransaction: true,
        );
        if (!authenticated) return;
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('身份验证失败：$e')),
        );
        return;
      }
    }

    await _secure.write(key: _deviceLockKey, value: value.toString());
    if (!mounted) return;
    setState(() => _deviceLockEnabled = value);
  }

  Future<void> _togglePinLock(bool value) async {
    if (value) {
      final result = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => const PinInputPage(mode: PinInputMode.setup),
        ),
      );
      if (result == true && mounted) {
        setState(() {
          _pinLockEnabled = true;
          _duressModeEnabled = false;
        });
      }
    } else {
      final result = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => const PinInputPage(mode: PinInputMode.remove),
        ),
      );
      if (result == true && mounted) {
        setState(() {
          _pinLockEnabled = false;
          _duressModeEnabled = false;
        });
      }
    }
  }

  Future<void> _handlePinLockAreaTap() async {
    if (_deviceLockEnabled || _duressModeEnabled) return;
    if (!_pinLockEnabled) {
      await _togglePinLock(true);
      return;
    }
    final saved = await showDuressModeSetupDialog(context);
    if (saved && mounted) setState(() => _duressModeEnabled = true);
  }

  Future<void> _chooseNetwork() async {
    var query = '';
    final chosen = await showModalBottomSheet<CitizenNetwork>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) =>
          StatefulBuilder(builder: (context, updateSearch) {
        final networks = ChainRegistry.networks
            .where((network) =>
                query.isEmpty ||
                network.title.toLowerCase().contains(query) ||
                network.countryName.values
                    .any((name) => name.toLowerCase().contains(query)) ||
                network.name.toLowerCase().contains(query) ||
                network.countryCode.toLowerCase().contains(query) ||
                (network.cc58Format?.toString().contains(query) ?? false))
            .toList()
          ..sort((a, b) {
            if (a.cc58Format == 2027) return b.cc58Format == 2027 ? 0 : -1;
            if (b.cc58Format == 2027) return 1;
            return (a.cc58Format ?? 65535).compareTo(b.cc58Format ?? 65535);
          });
        return SafeArea(
          child: SizedBox(
            height: (MediaQuery.sizeOf(sheetContext).height * 0.7 + 72)
                .clamp(0.0, MediaQuery.sizeOf(sheetContext).height * 0.95),
            child: Column(children: [
              const SizedBox(height: 10),
              Center(
                  child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                          color: AppTheme.textTertiary,
                          borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: TextField(
                    decoration: const InputDecoration(
                        hintText: '请输入国家或编号搜索',
                        prefixIcon: Icon(Icons.search_rounded),
                        border: OutlineInputBorder()),
                    onChanged: (value) => updateSearch(() {
                      query = value.trim().toLowerCase();
                    }),
                  )),
              if (networks.isEmpty)
                const Expanded(child: Center(child: Text('未找到匹配网络')))
              else
                Expanded(
                    child: ListView.builder(
                  itemCount: networks.length,
                  itemBuilder: (_, index) {
                    final network = networks[index];
                    final selected =
                        network.id == AddressDisplayNetwork.selected.value.id;
                    return ListTile(
                      title: Text(network.title),
                      subtitle: Text(network.hasAddressFormat
                          ? '${network.countryCode} · CC58 ${network.cc58Format}'
                          : '${network.countryCode} · 待完善：链规缺少 CC58 编号'),
                      selected: selected,
                      trailing:
                          selected ? const Icon(Icons.check_rounded) : null,
                      enabled: network.hasAddressFormat,
                      onTap: network.hasAddressFormat
                          ? () => Navigator.of(sheetContext).pop(network)
                          : null,
                    );
                  },
                )),
            ]),
          ),
        );
      }),
    );
    if (chosen == null) return;
    try {
      await AddressDisplayNetwork.select(chosen);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('网络选择保存失败，请重试')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        centerTitle: true,
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: AppTheme.primary,
                strokeWidth: 2.5,
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // 安全区标题 / Title of the safe zone
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Icon(Icons.security_rounded,
                          size: 16, color: AppTheme.primaryLight),
                      SizedBox(width: 8),
                      Text(
                        '安全',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryLight,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration:
                      AppTheme.cardDecoration(radius: AppTheme.radiusLg),
                  child: Column(
                    children: [
                      _buildSettingTile(
                        icon: Icons.fingerprint_rounded,
                        title: '设备锁',
                        subtitle:
                            _pinLockEnabled ? '请先关闭应用锁' : '启动应用时需要指纹或面容验证',
                        value: _deviceLockEnabled,
                        onChanged: _pinLockEnabled ? null : _toggleDeviceLock,
                      ),
                      const Divider(height: 1, indent: 56, endIndent: 16),
                      _buildSettingTile(
                        icon: Icons.pin_outlined,
                        title: _pinLockEnabled && _duressModeEnabled
                            ? '应用锁（防共匪模式）'
                            : '应用锁（防共匪锁）',
                        subtitle: _deviceLockEnabled
                            ? '请先关闭设备锁'
                            : !_pinLockEnabled
                                ? '启动应用时需要输入 6 位数字密码'
                                : _duressModeEnabled
                                    ? '防共匪模式已开启'
                                    : '点击设置防共匪密码',
                        value: _pinLockEnabled,
                        onChanged: _deviceLockEnabled ? null : _togglePinLock,
                        onTap:
                            _deviceLockEnabled ? null : _handlePinLockAreaTap,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                // 应用选项放在安全分组后；语言入口在下一阶段接入共用模块。
                const Padding(
                  key: ValueKey('application-settings-title'),
                  padding: EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Icon(Icons.apps_rounded,
                          size: 16, color: AppTheme.primaryLight),
                      SizedBox(width: 8),
                      Text('应用',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryLight,
                              letterSpacing: 0.5)),
                    ],
                  ),
                ),
                Container(
                  decoration:
                      AppTheme.cardDecoration(radius: AppTheme.radiusLg),
                  child: ValueListenableBuilder<CitizenNetwork>(
                    valueListenable: AddressDisplayNetwork.selected,
                    builder: (context, network, child) => ListTile(
                      key: const ValueKey('network-setting-tile'),
                      // 与当前主题下产品手册行的实际60px高度保持一致。
                      minTileHeight: 60,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 16),
                      leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                              color: AppTheme.primary.withAlpha(20),
                              borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.language_rounded,
                              size: 20, color: AppTheme.primaryLight)),
                      title: const Text('选择网络',
                          style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textPrimary)),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 120),
                            child: Text(network.title,
                                style: const TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w500),
                                overflow: TextOverflow.ellipsis)),
                        const Icon(Icons.chevron_right_rounded),
                      ]),
                      onTap: _chooseNetwork,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Icon(
                        Icons.menu_book_outlined,
                        size: 16,
                        color: AppTheme.primaryLight,
                      ),
                      SizedBox(width: 8),
                      Text(
                        '产品手册',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryLight,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  decoration:
                      AppTheme.cardDecoration(radius: AppTheme.radiusLg),
                  child: ListTile(
                    key: const ValueKey('manual-setting-tile'),
                    minTileHeight: 64,
                    leading: const Icon(Icons.auto_stories_outlined),
                    title: const Text('产品手册'),
                    subtitle: const Text('助记词、账户与扫码签名指南'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => const ProductManualPage(),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                // 关于区 / About the district
                const Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded,
                          size: 16, color: AppTheme.primaryLight),
                      SizedBox(width: 8),
                      Text(
                        '关于',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryLight,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration:
                      AppTheme.cardDecoration(radius: AppTheme.radiusLg),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.shield_outlined,
                              size: 18, color: AppTheme.textSecondary),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text('公民钱包',
                                style: TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontWeight: FontWeight.w500)),
                          ),
                          const SizedBox(width: 12),
                          Flexible(
                              child: FutureBuilder<String>(
                            future: _installedVersion,
                            builder: (context, snapshot) => Text(
                              snapshot.data ??
                                  (snapshot.connectionState ==
                                          ConnectionState.done
                                      ? '版本未知'
                                      : '读取中…'),
                              style: const TextStyle(
                                  color: AppTheme.textTertiary, fontSize: 13),
                            ),
                          )),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Row(
                        children: [
                          SizedBox(width: 30),
                          Expanded(
                              child: Text(
                            '离线签名，安全可靠',
                            style: TextStyle(
                              color: AppTheme.textTertiary,
                              fontSize: 12,
                            ),
                          )),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildSettingTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    VoidCallback? onTap,
  }) {
    final disabled = onChanged == null && onTap == null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: disabled
                          ? AppTheme.surfaceElevated
                          : AppTheme.primary.withAlpha(20),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(icon,
                        size: 20,
                        color: disabled
                            ? AppTheme.textTertiary
                            : AppTheme.primaryLight),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: disabled
                                ? AppTheme.textTertiary
                                : AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
