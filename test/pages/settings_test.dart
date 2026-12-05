// 验证手册、安装版本及生物识别文案。 / Verification manual, installation version and biometric copy.

import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:language/language.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:citizenwallet/storage/store.dart';
import 'package:citizenwallet/wallet/network.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:citizenwallet/signing/registry.dart';
import 'package:citizenwallet/protocol/cc58.dart';
import 'package:citizenwallet/pages/biometric.dart';
import 'package:citizenwallet/pages/manual.dart';
import 'package:citizenwallet/pages/settings.dart';
import 'package:citizenwallet/pages/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(
        {CitizenWalletApp.languageKey: 'zh'});
    await CitizenWalletApp.loadLanguage();
  });
  group('network', _registerNetwork);
  group('biometric', _registerBiometric);
  group('manual', _registerManual);
  group('language', _registerLanguage);
}

// 验证原生认证跟随语言资源，且不提供设备密码回退。

void _registerBiometric() {
  tearDown(() => BiometricAuthText.debugLocale = null);

  void setLocale(String languageCode, {String? countryCode}) {
    BiometricAuthText.debugLocale = () => Locale(languageCode, countryCode);
  }

  test('中文手机 → 中文', () {
    setLocale('zh', countryCode: 'CN');
    expect(BiometricAuthText.text('authenticationTitle'), '身份验证');
  });

  test('英文手机 → 英文(含各英语地区)', () {
    for (final country in <String?>[null, 'US', 'GB', 'AU']) {
      setLocale('en', countryCode: country);
      expect(BiometricAuthText.text('authenticationTitle'),
          'Authentication required');
    }
  });

  test('原生认证使用所选语言的共享译文', () {
    const expected = {
      'ja': '本人確認が必要です',
      'fr': 'Authentification requise',
      'de': 'Authentifizierung erforderlich',
      'ko': '본인 인증이 필요합니다',
      'es': 'Autenticación requerida',
    };
    for (final entry in expected.entries) {
      setLocale(entry.key);
      expect(BiometricAuthText.text('authenticationTitle'), entry.value);
    }
  });

  test('messages 同时覆盖 Android 与 iOS 两侧,且随语言切换', () {
    setLocale('zh');
    final zh = BiometricAuthText.messages();
    expect(zh.whereType<AndroidAuthMessages>().single.cancelButton, '取消');
    expect(zh.whereType<AndroidAuthMessages>().single.signInTitle, '身份验证');
    expect(zh.whereType<IOSAuthMessages>().single.cancelButton, '取消');

    setLocale('en');
    final en = BiometricAuthText.messages();
    expect(en.whereType<AndroidAuthMessages>().single.cancelButton, 'Cancel');
    expect(en.whereType<IOSAuthMessages>().single.cancelButton, 'Cancel');
  });

  test('冷钱包死规则:绝不提供 iOS 回退按钮(biometricOnly,禁密码/图案回退)', () {
    setLocale('zh');
    final ios =
        BiometricAuthText.messages().whereType<IOSAuthMessages>().single;
    // localizedFallbackTitle 一旦给值,iOS 会渲染出"使用密码"回退按钮, / localizedFallbackTitle Once the value is given, iOS will render the "Use Password" back button,
    // 与冷钱包 biometricOnly 契约直接冲突,必须恒为 null。 / It directly conflicts with the cold wallet biometricOnly contract and must always be null.
    expect(ios.localizedFallbackTitle, isNull);
  });
}

// 验证产品手册入口、密钥关系展示及真实安装包版本呈现。 / Verify the product manual entrance, key relationship display and real installation package version presentation.

void _registerManual() {
  testWidgets('设置页产品手册入口可以进入手册', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: '公民钱包',
      packageName: 'com.crcfrcn.citizenwallet',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const SettingsPage(),
      ),
    );
    await tester.pumpAndSettle();

    final entry = find.widgetWithText(ListTile, '产品手册');
    expect(entry, findsOneWidget);
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('一个钱包，五层关系'), findsOneWidget);
  });

  testWidgets('关于页展示当前安装包版本，不使用固定的旧版本', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: '公民钱包',
      packageName: 'com.crcfrcn.citizenwallet',
      version: '1.0.1',
      buildNumber: '42',
      buildSignature: '',
    );
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.darkTheme, home: const SettingsPage()),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('v1.0.1'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('v1.0.1'), findsOneWidget);
    expect(find.text('v1.0.0'), findsNothing);
  });

  testWidgets('安装包版本无效时不冒充正式版', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: '公民钱包',
      packageName: 'com.crcfrcn.citizenwallet',
      version: 'invalid',
      buildNumber: '42',
      buildSignature: '',
    );
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.darkTheme, home: const SettingsPage()),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('版本未知'), 200,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('版本未知'), findsOneWidget);
    expect(find.text('v1.0.0'), findsNothing);
  });

  testWidgets('产品手册展示完整密钥关系与公开边界', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: const ProductManualPage(),
      ),
    );

    expect(find.text('产品手册'), findsOneWidget);
    expect(find.text('一个钱包，五层关系'), findsOneWidget);
    expect(find.text('助记词'), findsOneWidget);
    expect(find.text('种子'), findsOneWidget);
    expect(find.text('私钥'), findsOneWidget);
    expect(find.text('公钥 / AccountId'), findsOneWidget);

    await tester.drag(
      find.byKey(const Key('product-manual-scroll')),
      const Offset(0, -700),
    );
    await tester.pumpAndSettle();

    expect(find.text('账户地址'), findsOneWidget);
    expect(find.textContaining('备份地址不能恢复钱包'), findsOneWidget);
    expect(find.text('必须\n保密'), findsNWidgets(3));
    expect(find.text('可以\n公开'), findsNWidgets(2));
  });
}

void _registerNetwork() {
  test('国家名称完整消费六字段，缺项拒绝且不改变当前目录', () async {
    await ChainRegistry.load();
    final source =
        await rootBundle.loadString('assets/chains/citizenchain-cn.json');
    const fields = [
      'full_name',
      'short_name',
      'full_name_zh',
      'short_name_zh',
      'full_name_en',
      'short_name_en'
    ];
    final china = ChainRegistry.byId('citizenchain-cn')!;
    expect(china.countryName.keys.toSet(), fields.toSet());
    expect(china.title, '中华联邦公民链');
    for (final field in fields) {
      final changed = jsonDecode(source) as Map<String, dynamic>;
      (changed['properties']['countryName'] as Map)[field] = '\u200fhidden';
      expect(() => ChainRegistry.loadSpecs([changed]), throwsFormatException);
      expect(ChainRegistry.networks.length, 195);
    }
    for (final field in fields) {
      final changed = jsonDecode(source) as Map<String, dynamic>;
      (changed['properties']['countryName'] as Map).remove(field);
      expect(() => ChainRegistry.loadSpecs([changed]), throwsFormatException);
      expect(ChainRegistry.networks.length, 195);
    }
  });
  testWidgets('共享SDK链规提供全部地址编号，轻节点未启用不限制地址展示', (tester) async {
    await tester.runAsync(ChainRegistry.load);
    AddressDisplayNetwork.selected.value = ChainRegistry.defaultNetwork;
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
        appName: '公民钱包',
        packageName: 'com.crcfrcn.citizenwallet',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '');
    await tester.pumpWidget(
        MaterialApp(theme: AppTheme.darkTheme, home: const SettingsPage()));
    await tester.pumpAndSettle();
    expect(find.text('仅影响账户地址显示，不影响签名'), findsNothing);
    final networkTile = find.byKey(const ValueKey('network-setting-tile'));
    final manualTile = find.byKey(const ValueKey('manual-setting-tile'));
    expect(
        tester.getSize(networkTile).height, tester.getSize(manualTile).height);
    expect(tester.getTopLeft(networkTile).dy,
        greaterThan(tester.getTopLeft(find.text('安全')).dy));
    final application =
        find.byKey(const ValueKey('application-settings-title'));
    expect(tester.getTopLeft(application).dy,
        greaterThan(tester.getTopLeft(find.text('安全')).dy));
    expect(tester.getTopLeft(networkTile).dy,
        greaterThan(tester.getTopLeft(application).dy));
    expect(tester.getTopLeft(networkTile).dy,
        lessThan(tester.getTopLeft(manualTile).dy));
    final selected = tester.widget<Text>(
        find.descendant(of: networkTile, matching: find.text('中国公民链')));
    expect(selected.style!.fontSize, 12);
    expect(selected.style!.color, AppTheme.textTertiary);
    final deviceSubtitle = tester.widget<Text>(find.text('启动应用时需要指纹或面容验证'));
    expect(selected.style, deviceSubtitle.style);
    final manualSubtitle = tester.widget<Text>(find.text('助记词、账户与扫码签名指南'));
    expect(manualSubtitle.style, deviceSubtitle.style);
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('network-setting-tile')), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('选择网络'));
    await tester.pumpAndSettle();
    expect(find.text('选择网络'), findsOneWidget); // 弹窗不再重复显示标题。
    final list = find.byType(ListView).last;
    final delegate = tester.widget<ListView>(list).childrenDelegate
        as SliverChildBuilderDelegate;
    final prefixes = <int>[];
    for (var i = 0; i < ChainRegistry.networks.length; i++) {
      final tile = delegate.builder(tester.element(list), i)! as ListTile;
      final code = (tile.key! as ValueKey<String>)
          .value
          .substring('network-option-'.length);
      prefixes.add(ChainRegistry.networks
          .singleWhere((network) => network.countryCode == code)
          .cc58Format!);
      expect(tile.subtitle, isNull);
      expect(tile.minTileHeight, kMinInteractiveDimension);
      expect(tile.contentPadding,
          const EdgeInsetsDirectional.only(start: 16, end: 24));
      expect(tile.horizontalTitleGap, 16);
      expect(tile.title, isA<Row>());
    }
    final cn = find.byKey(const ValueKey('network-option-CN'));
    expect(find.text('中国公民链（#2027）'), findsOneWidget);
    expect(
        tester.getSize(
            find.descendant(of: cn, matching: find.byType(ClipRect)).first),
        const Size(20, 14));
    expect(prefixes.take(4), [2027, 1, 2, 3]);
    expect(prefixes.skip(1), orderedEquals(prefixes.skip(1).toList()..sort()));
    final us = ChainRegistry.byId('citizenchain-us')!;
    expect(us.cc58Format, 1);
    expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, '${us.title}（#1）'))
            .enabled,
        isTrue);
    expect(ChainRegistry.networks.every((network) => network.hasAddressFormat),
        isTrue);
    expect(ChainRegistry.networks.length, 195);
    expect(AddressDisplayNetwork.selected.value.id, 'citizenchain-cn');
  });

  tearDown(() {
    AddressDisplayNetwork.selected.value = ChainRegistry.defaultNetwork;
  });
  for (final size in [
    const Size(375, 812),
    const Size(812, 375),
    const Size(390, 844)
  ]) {
    testWidgets('设置网络仅改变地址显示并保存偏好 ${size.width}', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.runAsync(ChainRegistry.load);

      SharedPreferences.setMockInitialValues({});
      await AddressDisplayNetwork.load();
      FlutterSecureStorage.setMockInitialValues({});
      PackageInfo.setMockInitialValues(
          appName: '公民钱包',
          packageName: 'com.crcfrcn.citizenwallet',
          version: '1.0.0',
          buildNumber: '1',
          buildSignature: '');
      var theme = AppTheme.darkTheme;
      const previewFont = String.fromEnvironment('WALLET_PREVIEW_FONT');
      if (previewFont.isNotEmpty) {
        await tester.runAsync(() async {
          final fontBytes =
              ByteData.sublistView(await File(previewFont).readAsBytes());
          await (FontLoader('WalletPreview')..addFont(Future.value(fontBytes)))
              .load();
          await (FontLoader('Roboto')..addFont(Future.value(fontBytes))).load();
          const icons = String.fromEnvironment('WALLET_PREVIEW_ICONS');
          if (icons.isNotEmpty) {
            await (FontLoader('MaterialIcons')
                  ..addFont(Future.value(
                      ByteData.sublistView(await File(icons).readAsBytes()))))
                .load();
          }
        });
        theme = theme.copyWith(
            textTheme: theme.textTheme.apply(fontFamily: 'WalletPreview'));
      }
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme,
              builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                      disableAnimations: true,
                      textScaler: TextScaler.linear(size.width == 390
                          ? 3
                          : size.width < 400
                              ? 1
                              : 2)),
                  child: child!),
              home: const SettingsPage())));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('network-setting-tile')), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      expect(find.text('中国公民链'), findsOneWidget);
      const account = Account(
          masterId: 'test',
          accountIndex: 0,
          accountId:
              '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
          accountName: '账户');
      final chineseAddress = account.cc58Address;
      Future<void> screenshot(String name) async {
        if (!const bool.fromEnvironment('WALLET_NETWORK_SCREENSHOTS') ||
            size.width != 375) {
          return;
        }
        await tester.runAsync(() async {
          final boundary = boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('build/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }

      await screenshot('network-settings');
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('network-setting-tile')), 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('选择网络'));
      await tester.pumpAndSettle();
      expect(find.text('请输入国家或编号搜索'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '不存在的国家');
      await tester.pumpAndSettle();
      expect(find.text('未找到匹配网络'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '#2027');
      await tester.pumpAndSettle();
      expect(find.text('中国公民链（#2027）'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1');
      await tester.pumpAndSettle();
      expect(find.text('美国公民链（#1）'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '美国');
      await tester.pumpAndSettle();
      expect(find.text('美国公民链（#1）'), findsOneWidget);
      expect(ChainRegistry.networks.length, 195);
      await screenshot('network-picker');
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('美国公民链（#1）'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('美国公民链（#1）'));
      await tester.pumpAndSettle();
      expect(AddressDisplayNetwork.selected.value.id, 'citizenchain-us');
      expect(find.text('美国公民链'), findsOneWidget);
      expect(account.cc58Address, encodeCc58Address(List.filled(32, 0xaa), 1));
      expect(account.cc58Address, isNot(chineseAddress));
      expect(account.accountId,
          '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');
      AddressDisplayNetwork.selected.value = ChainRegistry.defaultNetwork;
      await AddressDisplayNetwork.load();
      expect(AddressDisplayNetwork.selected.value.id, 'citizenchain-us');
      expect(tester.takeException(), isNull);
    });
  }
}

class _LanguageStore extends InMemorySharedPreferencesStore {
  _LanguageStore() : super.withData({'flutter.language_code': 'zh'});
  bool fail = false;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (fail) return false;
    return super.setValue(valueType, key, value);
  }
}

void _registerLanguage() {
  test('语言选择持久化，重读恢复，跟随系统删除显式值，非法值拒绝', () async {
    final dispatcher =
        TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    dispatcher.localesTestValue = [const Locale('zh')];
    addTearDown(dispatcher.clearLocalesTestValue);
    await CitizenWalletApp.selectLanguage('en');
    expect(CitizenWalletApp.locale.languageCode, 'en');
    expect(
        (await SharedPreferences.getInstance())
            .getString(CitizenWalletApp.languageKey),
        'en');
    SharedPreferences.resetStatic();
    await CitizenWalletApp.loadLanguage();
    expect(CitizenWalletApp.languageCode.value, 'en');
    await CitizenWalletApp.selectLanguage(null);
    expect(
        (await SharedPreferences.getInstance())
            .containsKey(CitizenWalletApp.languageKey),
        isFalse);
    expect(CitizenWalletApp.locale.languageCode, 'zh');
    await expectLater(CitizenWalletApp.selectLanguage('SYNTHETIC_INVALID'),
        throwsFormatException);
    expect(CitizenWalletApp.languageCode.value, isNull);
  });

  test('保存失败不切换语言，官方内存缓存同步读回真实旧值', () async {
    final store = _LanguageStore()..fail = true;
    SharedPreferencesStorePlatform.instance = store;
    await expectLater(CitizenWalletApp.selectLanguage('en'), throwsStateError);
    expect(CitizenWalletApp.languageCode.value, 'zh');
    expect(
        (await SharedPreferences.getInstance())
            .getString(CitizenWalletApp.languageKey),
        'zh');
  });

  testWidgets('设置语言实际切换全部页面，返回不丢状态，原生认证同步，RTL和系统跟随生效', (tester) async {
    const security = MethodChannel('citizenwallet/security');
    tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(security, (call) async => false);
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(security, null));
    await tester.runAsync(ChainRegistry.load);
    await tester.runAsync(() => WalletIsar.instance.resetForTest());
    addTearDown(
        () => tester.runAsync(() => WalletIsar.instance.resetForTest()));
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
        appName: '公民钱包',
        packageName: 'com.crcfrcn.citizenwallet',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '');
    await tester.pumpWidget(const CitizenWalletApp());
    for (var attempt = 0; attempt < 80; attempt++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
      if (find.text('创建或导入钱包后开始使用').evaluate().isNotEmpty) break;
    }
    expect(find.text('创建或导入钱包后开始使用'), findsOneWidget);
    await tester.tap(find.byTooltip('设置'));
    await tester.pumpAndSettle();
    final pageState = tester.state(find.byType(SettingsPage));
    final language = find.byKey(const ValueKey('language-setting-tile'));
    final network = find.byKey(const ValueKey('network-setting-tile'));
    expect(tester.getTopLeft(language).dy,
        lessThan(tester.getTopLeft(network).dy));
    final dropdown = find.byKey(const ValueKey('language-setting-dropdown'));
    final options = tester.widget<DropdownButton<String>>(dropdown).items!;
    expect(options.first.value, '');
    expect(options.skip(1).map((item) => item.value),
        Language.menuLocales.map((locale) => locale.toLanguageTag()));
    expect(options[1].value, 'zh');
    expect(
        tester.widget<DropdownButton<String>>(dropdown).items, hasLength(117));
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('English'), -300,
        scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(SettingsPage)), same(pageState));
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Device lock'), findsOneWidget);
    expect(tester.widget<DropdownButton<String>>(dropdown).value, 'en');
    expect(BiometricAuthText.text('authenticationTitle'),
        'Authentication required');
    final manual = find.byKey(const ValueKey('manual-setting-tile'));
    await tester.ensureVisible(manual);
    await tester.tap(manual);
    await tester.pumpAndSettle();
    expect(find.text('One wallet, five layers'), findsOneWidget);
    await CitizenWalletApp.selectLanguage('zh');
    await tester.pumpAndSettle();
    expect(find.text('一个钱包，五层关系'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(SettingsPage)), same(pageState));
    await CitizenWalletApp.selectLanguage('ar');
    await tester.pumpAndSettle();
    expect(Directionality.of(tester.element(find.byType(SettingsPage))),
        TextDirection.rtl);
    tester.binding.platformDispatcher.localesTestValue = [const Locale('zh')];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    await CitizenWalletApp.selectLanguage(null);
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);
    expect(tester.widget<DropdownButton<String>>(dropdown).value, '');
    expect(
        (await SharedPreferences.getInstance())
            .containsKey(CitizenWalletApp.languageKey),
        isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
