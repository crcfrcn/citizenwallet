// 管理钱包应用锁、安全设置、产品手册及当前安装包信息。 / Manage wallet application lock, security settings, product manual and current installation package information.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:language/language.dart';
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
  late final Future<String?> _installedVersion;
  bool _deviceLockEnabled = false;
  bool _pinLockEnabled = false;
  bool _duressModeEnabled = false;
  bool _loading = true;
  bool _languageSaving = false;
  static const _subtitleStyle =
      TextStyle(fontSize: 12, color: AppTheme.textTertiary);

  Future<void> _selectLanguage(String? code) async {
    if (_languageSaving) return;
    setState(() => _languageSaving = true);
    try {
      await CitizenWalletApp.selectLanguage(code);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(CitizenWalletApp.text('walletSaveRetry'))));
      }
    } finally {
      if (mounted) setState(() => _languageSaving = false);
    }
  }

  Widget _flagLabel(String? country, String label,
      {BoxFit fit = BoxFit.cover}) {
    return Row(children: [
      ExcludeSemantics(
          child: SizedBox(
              width: 20,
              height: 14,
              child: country == null
                  ? const Icon(Icons.devices, size: 14)
                  : country == 'CN'
                      ? ClipRect(
                          child: Transform.scale(
                              scale: 1.6,
                              child: Image.asset(
                                  'packages/language/flags/cn.png',
                                  fit: BoxFit.cover)))
                      : SvgPicture.asset(
                          'packages/language/flags/${country.toLowerCase()}.svg',
                          fit: fit))),
      const SizedBox(width: 8),
      Expanded(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
    ]);
  }

  Widget _languageTile() => ValueListenableBuilder<String?>(
        valueListenable: CitizenWalletApp.languageCode,
        builder: (context, code, child) {
          final locales = Language.menuLocales;
          final labels = [
            CitizenWalletApp.text('followSystem'),
            ...locales.map((locale) => Language.forLocale(locale).languageName)
          ];
          return ListTile(
            key: const ValueKey('language-setting-tile'),
            minTileHeight: 60,
            visualDensity: VisualDensity.standard,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                    color: AppTheme.primary.withAlpha(20),
                    borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.translate_rounded,
                    size: 20, color: AppTheme.primaryLight)),
            title: Text(CitizenWalletApp.text('setLanguage'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textPrimary)),
            trailing: SizedBox(
                width: 128,
                child: DropdownButton<String>(
                  key: const ValueKey('language-setting-dropdown'),
                  value: code ?? '',
                  isExpanded: true,
                  menuMaxHeight: 700,
                  borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                  underline: const SizedBox.shrink(),
                  icon: const Icon(Icons.chevron_right_rounded),
                  alignment: AlignmentDirectional.centerEnd,
                  style: _subtitleStyle,
                  items: [
                    DropdownMenuItem(
                        value: '', child: _flagLabel(null, labels.first)),
                    for (var i = 0; i < locales.length; i++)
                      DropdownMenuItem(
                          value: locales[i].toLanguageTag(),
                          child: _flagLabel(
                              Language.countryOf(locales[i]), labels[i + 1])),
                  ],
                  selectedItemBuilder: (context) => labels
                      .map((label) => Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Text(label,
                              maxLines: 1, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: _languageSaving
                      ? null
                      : (value) async {
                          if (value != null) {
                            await _selectLanguage(value.isEmpty ? null : value);
                          }
                        },
                )),
          );
        },
      );

  @override
  void initState() {
    super.initState();
    _installedVersion = _readInstalledVersion();
    _loadSettings();
  }

  // 关于页只展示当前安装包的原生版本；无效回执不得伪装成某次正式发布。 / The page only shows the native version of the current installation package; invalid receipts must not be disguised as an official release.
  Future<String?> _readInstalledVersion() async {
    try {
      final version = (await PackageInfo.fromPlatform()).version;
      return RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(version)
          ? 'v$version'
          : null;
    } catch (_) {
      return null;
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
          SnackBar(
              content: Text(CitizenWalletApp.text("walletBiometricsMissing"))),
        );
        return;
      }

      try {
        final authenticated = await _localAuth.authenticate(
          localizedReason: BiometricAuthText.text('walletEnableBiometrics'),
          authMessages: BiometricAuthText.messages(),
          biometricOnly: true,
          persistAcrossBackgrounding: true,
          sensitiveTransaction: true,
        );
        if (!authenticated) return;
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  CitizenWalletApp.text("authenticationFailed", {'arg0': e}))),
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

  String _networkTitle(CitizenNetwork network) {
    if (network.countryCode == 'CN') {
      return CitizenWalletApp.text('chinaCitizenChain');
    }
    final code = CitizenWalletApp.locale.languageCode;
    final field = code == 'zh'
        ? 'short_name_zh'
        : code == 'en'
            ? 'short_name_en'
            : 'short_name';
    return CitizenWalletApp.text(
        'citizenChain', {'country': network.countryName[field]!});
  }

  String _networkOptionTitle(CitizenNetwork network) {
    final title = _networkTitle(network), number = network.cc58Format;
    return number == null ? title : '$title（#$number）';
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
                _networkOptionTitle(network).toLowerCase().contains(query) ||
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
            key: const ValueKey('network-picker'),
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
                    key: const ValueKey('network-search-field'),
                    decoration: InputDecoration(
                        hintText: CitizenWalletApp.text("networkSearchHint"),
                        prefixIcon: Icon(Icons.search_rounded),
                        border: OutlineInputBorder()),
                    onChanged: (value) => updateSearch(() {
                      query = value.trim().toLowerCase();
                    }),
                  )),
              if (networks.isEmpty)
                Expanded(
                    child: Center(
                        child: Text(CitizenWalletApp.text("networkNoMatch"))))
              else
                Expanded(
                    child: ListView.builder(
                  key: const ValueKey('network-options'),
                  itemCount: networks.length,
                  itemBuilder: (_, index) {
                    final network = networks[index];
                    final selected =
                        network.id == AddressDisplayNetwork.selected.value.id;
                    return ListTile(
                      key: ValueKey('network-option-${network.countryCode}'),
                      minTileHeight: kMinInteractiveDimension,
                      contentPadding:
                          const EdgeInsetsDirectional.only(start: 16, end: 24),
                      horizontalTitleGap: 16,
                      titleTextStyle: const TextStyle(
                          fontSize: 13, color: AppTheme.textSecondary),
                      title: _flagLabel(
                          network.countryCode, _networkOptionTitle(network),
                          fit: BoxFit.contain),
                      selected: selected,
                      trailing: selected
                          ? const Icon(Icons.check_rounded, size: 24)
                          : null,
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(CitizenWalletApp.text("networkSaveFailed"))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(CitizenWalletApp.text("settings")),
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
                Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Icon(Icons.security_rounded,
                          size: 16, color: AppTheme.primaryLight),
                      SizedBox(width: 8),
                      Text(
                        CitizenWalletApp.text("security"),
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
                        title: CitizenWalletApp.text("deviceLock"),
                        subtitle: _pinLockEnabled
                            ? CitizenWalletApp.text("disableAppLock")
                            : CitizenWalletApp.text("deviceLockDescription"),
                        value: _deviceLockEnabled,
                        onChanged: _pinLockEnabled ? null : _toggleDeviceLock,
                      ),
                      const Divider(height: 1, indent: 56, endIndent: 16),
                      _buildSettingTile(
                        icon: Icons.pin_outlined,
                        title: _pinLockEnabled && _duressModeEnabled
                            ? CitizenWalletApp.text("duressModeLock")
                            : CitizenWalletApp.text("duressGuardLock"),
                        subtitle: _deviceLockEnabled
                            ? CitizenWalletApp.text("disableDeviceLock")
                            : !_pinLockEnabled
                                ? CitizenWalletApp.text("appLockDescription")
                                : _duressModeEnabled
                                    ? CitizenWalletApp.text("duressModeEnabled")
                                    : CitizenWalletApp.text(
                                        "duressSetupPrompt"),
                        value: _pinLockEnabled,
                        onChanged: _deviceLockEnabled ? null : _togglePinLock,
                        onTap:
                            _deviceLockEnabled ? null : _handlePinLockAreaTap,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                // 应用分组沿用原布局，文案由共用language资源提供。
                Padding(
                  key: ValueKey('application-settings-title'),
                  padding: EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Icon(Icons.apps_rounded,
                          size: 16, color: AppTheme.primaryLight),
                      SizedBox(width: 8),
                      Text(CitizenWalletApp.text("applicationSettings"),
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
                  child: Column(children: [
                    _languageTile(),
                    const Divider(height: 1, indent: 56, endIndent: 16),
                    ValueListenableBuilder<CitizenNetwork>(
                      valueListenable: AddressDisplayNetwork.selected,
                      builder: (context, network, child) => ListTile(
                        key: const ValueKey('network-setting-tile'),
                        // 与当前主题下产品手册行的实际60px高度保持一致。
                        minTileHeight: 60,
                        visualDensity: VisualDensity.standard,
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
                        title: Text(CitizenWalletApp.text("networkSettings"),
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textPrimary)),
                        trailing:
                            Row(mainAxisSize: MainAxisSize.min, children: [
                          ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 120),
                              child: Text(_networkTitle(network),
                                  style: _subtitleStyle,
                                  overflow: TextOverflow.ellipsis)),
                          const Icon(Icons.chevron_right_rounded),
                        ]),
                        onTap: _chooseNetwork,
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 24),
                Padding(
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
                        CitizenWalletApp.text("productManual"),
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
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 60),
                    child: ListTile(
                      key: const ValueKey('manual-setting-tile'),
                      minTileHeight: 60,
                      visualDensity: VisualDensity.standard,
                      leading: const Icon(Icons.auto_stories_outlined),
                      title: Text(CitizenWalletApp.text("productManual")),
                      subtitle: Text(
                          CitizenWalletApp.text("walletManualDescription"),
                          style: _subtitleStyle),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => const ProductManualPage(),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                // 关于区 / About the district
                Padding(
                  padding: EdgeInsets.only(left: 4, bottom: 12),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded,
                          size: 16, color: AppTheme.primaryLight),
                      SizedBox(width: 8),
                      Text(
                        CitizenWalletApp.text("about"),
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
                          Expanded(
                            child: Text(CitizenWalletApp.text("citizenWallet"),
                                style: TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontWeight: FontWeight.w500)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                              child: FutureBuilder<String?>(
                            future: _installedVersion,
                            builder: (context, snapshot) => Text(
                              snapshot.data ??
                                  (snapshot.connectionState ==
                                          ConnectionState.done
                                      ? CitizenWalletApp.text("unknownVersion")
                                      : CitizenWalletApp.text("readingStatus")),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                  color: AppTheme.textTertiary, fontSize: 13),
                            ),
                          )),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          SizedBox(width: 30),
                          Expanded(
                              child: Text(
                            CitizenWalletApp.text("offlineWalletTagline"),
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
                          style: _subtitleStyle,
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
