// 启动钱包应用，处理主题、应用锁和未完成的数据擦除恢复。 / Start the wallet application to handle the theme, application lock and unfinished data erasure recovery.

import 'package:language/language.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citizenwallet/signing/registry.dart';
import 'package:citizenwallet/wallet/network.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import 'package:citizenwallet/security/lock.dart';

import 'package:citizenwallet/pages/pin.dart';
import 'package:citizenwallet/security/vault.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/pages/biometric.dart';
import 'package:citizenwallet/pages/home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final wipeStartupResult =
      await AppLockService.recoverPersistentWipeAtStartup();
  if (wipeStartupResult != AppDataWipeStartupResult.ready) {
    runApp(_DataWipeRecoveryApp(initialResult: wipeStartupResult));
    return;
  }
  await CitizenWalletApp.loadLanguage();
  await ChainRegistry.load();
  await AddressDisplayNetwork.load();
  // 深色状态栏 / Dark status bar
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.scaffoldBg,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const CitizenWalletApp());
}

class _DataWipeRecoveryApp extends StatelessWidget {
  const _DataWipeRecoveryApp({required this.initialResult});

  final AppDataWipeStartupResult initialResult;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: CitizenWalletApp.text('citizenWallet'),
      supportedLocales: Language.supportedLocales,
      localizationsDelegates: Language.delegates,
      localeListResolutionCallback: (locales, _) =>
          Language.resolveDeviceLocales(locales ?? []),
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: _DataWipeRecoveryPage(initialResult: initialResult),
    );
  }
}

class _DataWipeRecoveryPage extends StatefulWidget {
  const _DataWipeRecoveryPage({required this.initialResult});

  final AppDataWipeStartupResult initialResult;

  @override
  State<_DataWipeRecoveryPage> createState() => _DataWipeRecoveryPageState();
}

class _DataWipeRecoveryPageState extends State<_DataWipeRecoveryPage> {
  late AppDataWipeStartupResult _result;
  bool _retrying = false;

  @override
  void initState() {
    super.initState();
    _result = widget.initialResult;
    // 擦除待重试时自动进入受保护执行；完成态立即退出，冷钱包页面不得在任一终态重新开放。 / When erasing and waiting to retry, it will automatically enter the protected execution; the completed state will exit immediately, and the cold wallet page shall not be reopened in any final state.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_result == AppDataWipeStartupResult.retryRequired) {
        unawaited(_retryUntilComplete());
      } else if (_result == AppDataWipeStartupResult.dataWiped) {
        unawaited(SystemNavigator.pop());
      }
    });
  }

  Future<void> _retryUntilComplete() async {
    if (_retrying || _result != AppDataWipeStartupResult.retryRequired) return;
    setState(() => _retrying = true);
    await EmergencyWipePlatform.beginProtectedExecution();
    while (mounted) {
      try {
        await AppLockService.wipeAllData();
        if (!mounted) return;
        setState(() => _result = AppDataWipeStartupResult.dataWiped);
        await EmergencyWipePlatform.finishProtectedExecution();
        await SystemNavigator.pop();
        return;
      } catch (_) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final preflightBlocked =
        _result == AppDataWipeStartupResult.preflightBlocked;
    if (!preflightBlocked) {
      return const PopScope(
        canPop: false,
        child: ColoredBox(color: Colors.black),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.warning_amber,
                  size: 56,
                  color: AppTheme.danger,
                ),
                const SizedBox(height: 20),
                Text(
                  CitizenWalletApp.text("securityStateUnknown"),
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  CitizenWalletApp.text("walletRecoveryBlocked"),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 24),
                TextButton(
                  onPressed: () => SystemNavigator.pop(),
                  child: Text(CitizenWalletApp.text("exitApp")),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CitizenWalletApp extends StatelessWidget {
  const CitizenWalletApp({super.key});

  // 仅保存本产品偏好；地区解析、资源及格式化使用language公开接口。
  static const languageKey = 'language_code';
  static final _languageCode = ValueNotifier<String?>(null);
  static ValueListenable<String?> get languageCode => _languageCode;
  static Locale get locale => _languageCode.value == null
      ? Language.resolveDeviceLocales(
          WidgetsBinding.instance.platformDispatcher.locales)
      : Language.parseTag(_languageCode.value!);
  static String text(String key, [Map<String, Object?> values = const {}]) =>
      Language.message(locale, key, values);

  static void _checkLanguage(String? code) {
    if (code != null &&
        !Language.supportedLocales.any((v) => v.toLanguageTag() == code)) {
      throw FormatException('Unsupported language', code);
    }
  }

  static Future<void> loadLanguage() async {
    final preferences = await SharedPreferences.getInstance();
    final code = preferences.getString(languageKey);
    _checkLanguage(code);
    _languageCode.value = code;
  }

  static Future<void> selectLanguage(String? code) async {
    _checkLanguage(code);
    final preferences = await SharedPreferences.getInstance();
    try {
      final saved = code == null
          ? await preferences.remove(languageKey)
          : await preferences.setString(languageKey, code);
      if (!saved) throw StateError('Language preference was not saved');
    } catch (_) {
      // 官方SharedPreferences会先改内存缓存；失败时从真实存储读回。
      await preferences.reload();
      rethrow;
    }
    _languageCode.value = code;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String?>(
      valueListenable: languageCode,
      builder: (context, code, child) => MaterialApp(
        title: text('citizenWallet'),
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        locale: code == null ? null : Language.parseTag(code),
        supportedLocales: Language.supportedLocales,
        localizationsDelegates: Language.delegates,
        localeListResolutionCallback: (locales, _) =>
            Language.resolveDeviceLocales(locales ?? []),
        home: const _AppLockGate(),
      ),
    );
  }
}

/// 应用锁入口：先检查 PIN 锁 → 再检查设备锁 → 进入主界面。 / Application lock entrance: check the PIN lock first → then check the device lock → enter the main interface.
class _AppLockGate extends StatefulWidget {
  const _AppLockGate();

  @override
  State<_AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<_AppLockGate>
    with WidgetsBindingObserver {
  final LocalAuthentication _localAuth = LocalAuthentication();
  bool _authenticated = false;
  bool _checking = true;
  bool _showDeviceLock = false;

  /// 后台超过此时长后回到前台需重新验证。 / After this time in the background, it needs to be re-verified when returning to the front desk.
  static const Duration _sessionTimeout = Duration(minutes: 5);
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkLock();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed && _authenticated) {
      final paused = _pausedAt;
      if (paused != null &&
          DateTime.now().difference(paused) > _sessionTimeout) {
        // 重锁前先清空导航栈到根路由:_AppLockGate 是根路由,只重建它无法遮住 / Empty the navigation stack to the root route before relocking: _AppLockGate is the root route, and only rebuild it can't be covered.
        // 已 push 的深层敏感页(私钥/助记词);设备锁模式又不像 PIN 那样 push 遮罩, / Pushed deep sensitive page (private key / mnemonic phrase); the device lock mode is not like a push mask like PIN,
        // 不清栈则取消生物识别即可绕过重验证看到底层页。popUntil 确保深层页被移除。 / If the stack is not clear, cancel the biometric identification to bypass the re-verification to see the bottom page. popUntil makes sure that the deep page is removed.
        Navigator.of(context).popUntil((route) => route.isFirst);
        setState(() {
          _authenticated = false;
          _checking = true;
          _showDeviceLock = false;
        });
        _checkLock();
      }
      _pausedAt = null;
    }
  }

  Future<void> _checkLock() async {
    // 1. 检查 PIN 锁 / 1. Check the PIN lock
    final pinSet = await AppLockService.isPinSet();
    if (pinSet) {
      if (!mounted) return;
      setState(() => _checking = false);
      _showPinVerify();
      return;
    }

    // 2. 检查设备锁（存储在 SecureStorage，防 root 篡改） / 2. Check the device lock (stored in SecureStorage to prevent root tampering)
    final deviceLockStr = await appSecureStorage.read(
      key: 'device_lock_enabled',
    );
    final deviceLockEnabled = deviceLockStr == 'true';
    if (deviceLockEnabled) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _showDeviceLock = true;
      });
      _authenticateDevice();
      return;
    }

    // 3. 无锁，直接进入 / 3. No lock, enter directly
    if (!mounted) return;
    setState(() {
      _authenticated = true;
      _checking = false;
    });
  }

  Future<void> _showPinVerify() async {
    if (!mounted) return;
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const PinInputPage(mode: PinInputMode.verify),
      ),
    );
    if (!mounted) return;
    if (result == true) {
      setState(() => _authenticated = true);
    }
  }

  Future<void> _authenticateDevice() async {
    try {
      final success = await _localAuth.authenticate(
        localizedReason: BiometricAuthText.text('walletOpenReason'),
        authMessages: BiometricAuthText.messages(),
        biometricOnly: true,
        persistAcrossBackgrounding: true,
        sensitiveTransaction: true,
      );
      if (!mounted) return;
      if (success) {
        setState(() => _authenticated = true);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    if (_checking) {
      // 启动锁检查(读 PIN/设备锁)期间只显示中性加载,不再闪现品牌盾牌图标, / During the startup lock check (read PIN/device lock), only neutral loading is displayed, and the brand shield icon is no longer flashed.
      // 无锁时快速进入钱包列表,避免"蓝盾牌一闪"的突兀过渡。 / Quickly enter the wallet list when there is no lock to avoid the sudden transition of "blue shield flash".
      return const Scaffold(
        body: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: AppTheme.primary,
            ),
          ),
        ),
      );
    }

    if (_authenticated) {
      return const HomePage();
    }

    if (_showDeviceLock) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primary.withAlpha(60),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.lock_outline,
                  color: Colors.white,
                  size: 36,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                CitizenWalletApp.text("appLocked"),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                CitizenWalletApp.text("authenticateToContinue"),
                style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: 200,
                child: FilledButton.icon(
                  onPressed: _authenticateDevice,
                  icon: const Icon(Icons.fingerprint, size: 22),
                  label: Text(CitizenWalletApp.text("verifyIdentity")),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: Center(
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            gradient: AppTheme.primaryGradient,
            borderRadius: BorderRadius.circular(16),
          ),
          child: const Icon(
            Icons.shield_outlined,
            color: Colors.white,
            size: 32,
          ),
        ),
      ),
    );
  }
}
