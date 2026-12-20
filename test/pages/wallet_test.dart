import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:citizenwallet/signing/registry.dart';
// 验证钱包详情、备份保护及扫码请求的钱包归属边界。 / Verify the wallet details, backup protection and the wallet attribution boundary of the QR code request.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:citizenwallet/pages/account.dart';
import 'package:citizenwallet/storage/store.dart';
import 'package:citizenwallet/pages/setup.dart';
import 'package:citizenwallet/pages/wallet.dart';
import 'package:citizenwallet/helpers/sensitive.dart';
import 'package:citizenwallet/wallet/manager.dart';
import 'package:citizenwallet/pages/scan.dart';
import 'package:citizenwallet/pages/qr.dart'
    show ScanCornerPainter, WalletQrImage;
import 'package:citizenwallet/pages/theme.dart';
import 'package:citizenwallet/scanner/scanner.dart';
import '../scanner/view_test.dart' show ViewScannerBackend;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(
        {CitizenWalletApp.languageKey: 'zh'});
    await CitizenWalletApp.loadLanguage();
  });
  setUpAll(ChainRegistry.load);
  group('wallet', _registerWallet);
  group('scan', _registerScan);
}

// 验证钱包详情、创建和备份交互。 / Verify wallet details, create and backup interactions.
const String kDevPhrase =
    'bottom drive obey lake curtain smoke basket hold race lonely fit walk';

void _registerWallet() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const securityChannel = MethodChannel('citizenwallet/security');
  const securityEvents = MethodChannel('citizenwallet/security_events');
  const hardwareVaultChannel = MethodChannel('gmb/hardware_secretvault');
  final hardwareRecords = <String, Uint8List>{};
  final hardwareScopes = <String>{};
  var nextCiphertext = 1;
  var decryptCalls = 0;

  Future<void> releasePage(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await ScreenshotGuard.waitForIdleForTest();
  }

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    hardwareRecords.clear();
    hardwareScopes.clear();
    nextCiphertext = 1;
    decryptCalls = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      hardwareVaultChannel,
      (call) async {
        final args = (call.arguments as Map<Object?, Object?>?) ?? const {};
        switch (call.method) {
          case 'securityStatus':
            return <String, Object?>{
              'supported': true,
              'strongBiometricEnrolled': true,
            };
          case 'encrypt':
            final scope = args['scope']! as String;
            final ciphertext = Uint8List(8);
            ByteData.sublistView(ciphertext).setUint64(0, nextCiphertext++);
            hardwareRecords[ciphertext.join(',')] = Uint8List.fromList(
              args['plaintext']! as Uint8List,
            );
            hardwareScopes.add(scope);
            return ciphertext;
          case 'decrypt':
            decryptCalls++;
            final scope = args['scope']! as String;
            if (!hardwareScopes.contains(scope)) {
              throw PlatformException(code: 'keyMissing');
            }
            final ciphertext = args['ciphertext']! as Uint8List;
            final plaintext = hardwareRecords[ciphertext.join(',')];
            if (plaintext == null) {
              throw PlatformException(code: 'authenticationFailed');
            }
            // 模拟真机平台通道的只读 TypedData，防止 widget 测试再次漏掉所有权错误。 / Simulate read-only TypedData returned through a real-device platform channel so widget tests do not miss ownership errors again.
            return Uint8List.fromList(plaintext).asUnmodifiableView();
          case 'deleteKey':
            hardwareScopes.remove(args['scope']! as String);
            return null;
          case 'containsKey':
            return hardwareScopes.contains(args['scope']! as String);
        }
        throw PlatformException(code: 'notImplemented');
      },
    );
    await WalletIsar.instance.resetForTest();
    // 揭示助记词会启用 ScreenshotGuard(平台通道):mock 成 no-op。 / Reveal that the mnemonic phrase will enable ScreenshotGuard (platform channel): mock into no-op.
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      securityChannel,
      (call) async => null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      securityEvents,
      (call) async => null,
    );
  });

  tearDown(() async {
    for (final plaintext in hardwareRecords.values) {
      plaintext.fillRange(0, plaintext.length, 0);
    }
    hardwareRecords.clear();
    hardwareScopes.clear();
    await WalletIsar.instance.resetForTest();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      securityChannel,
      null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      securityEvents,
      null,
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      hardwareVaultChannel,
      null,
    );
  });

  const walletFixture = Wallet(
    walletIndex: 1,
    walletName: '钱包1',
    masterId:
        '0x2afba9278e30ccf6a6ceb3a8b6e336b70068f045c666f2e7f4f9cc5f47db8972',
  );

  testWidgets('账户私钥码使用已显示的账户私钥，退后台清除两者', (tester) async {
    final created = (await tester.runAsync(
      () => WalletManager().importWallet(kDevPhrase),
    ))!;
    final account = created.primaryAccount;
    final privateKey = (await tester.runAsync(
      () => WalletManager().getAccountPrivateKey(account.accountId),
    ))!;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(
      MaterialApp(
        home: AccountDetailPage(account: account, walletName: '测试钱包'),
      ),
    );
    await tester.tap(find.text('点击查看私钥'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('查看'));
      for (var attempt = 0; attempt < 50; attempt++) {
        await tester.pump(const Duration(milliseconds: 10));
        if (find.byTooltip('私钥码').evaluate().isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pumpAndSettle();
    expect(
      find.text('请绝对保密私钥，私钥丢失或泄漏将失去账户控制权。'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('私钥码'));
    await tester.pumpAndSettle();
    expect(find.text('私钥码'), findsOneWidget);
    expect(
      tester.widget<WalletQrImage>(find.byType(WalletQrImage)).data,
      'citizen-private-key:v1:$privateKey',
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pumpAndSettle();
    expect(find.byType(WalletQrImage), findsNothing);
    expect(find.byTooltip('私钥码'), findsNothing);
    expect(find.text('点击查看私钥'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await releasePage(tester);
  });

  testWidgets('身份卡助记词区默认隐藏 + 查看确认取消', (tester) async {
    // _load 走真实 Isar I/O + 加载 spinner 会让 pumpAndSettle 在 fake-async 下卡死; / _Load go real Isar I/O + loading spinner will make pumpAndSettle stuck under fake-async;
    // 用 runAsync 让真实事件循环完成 getAccounts,再 pump 退出 loading。 / Use runAsync to complete the real event loop to getAccounts, and then pump exit loading.
    await tester.runAsync(() async {
      await tester.pumpWidget(
        const MaterialApp(home: WalletDetailPage(wallet: walletFixture)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    expect(find.text('点击查看助记词'), findsOneWidget);
    expect(find.textContaining('助记词（请绝对保密）'), findsOneWidget);
    expect(find.byTooltip('扫码签名'), findsOneWidget);

    await tester.tap(find.text('点击查看助记词'));
    await tester.pumpAndSettle();
    expect(find.text('查看助记词'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('查看助记词'), findsNothing);
    expect(find.text('点击查看助记词'), findsOneWidget);
    await releasePage(tester);
  });

  testWidgets('查看助记词→确认→验证通过→显示助记词明文', (tester) async {
    // 造一个真实钱包(种子+助记词已加密落库),供 getMasterMnemonic 解密取回。 / Create a real wallet with its seed and mnemonic encrypted and persisted, so getMasterMnemonic can decrypt and retrieve them.
    late Wallet wallet;
    await tester.runAsync(() async {
      final created = await WalletManager().importWallet(kDevPhrase);
      wallet = created.wallet;
    });

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(home: WalletDetailPage(wallet: wallet)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    await tester.tap(find.text('点击查看助记词'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看'));
    // 查看 → getMasterMnemonic(真实 Isar+SecureStorage+解密)+ 启用防截屏。 / View → getMasterMnemonic (real Isar+SecureStorage+decryption) + enable anti-screenshots.
    await tester.pump();
    await ScreenshotGuard.waitForIdleForTest();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();

    expect(
      find.text(kDevPhrase),
      findsOneWidget,
      reason: '保护错误=${find.textContaining('验证失败：').evaluate().isNotEmpty}，'
          '解密调用=$decryptCalls',
    );
    await releasePage(tester);
  });

  testWidgets('屏幕保护启用失败时不解封也不展示助记词', (tester) async {
    late Wallet wallet;
    await tester.runAsync(() async {
      wallet = (await WalletManager().importWallet(kDevPhrase)).wallet;
    });
    binding.defaultBinaryMessenger.setMockMethodCallHandler(securityChannel, (
      call,
    ) async {
      if (call.method == 'enableScreenshotProtection') {
        throw PlatformException(code: 'protectionUnavailable');
      }
      return null;
    });
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(home: WalletDetailPage(wallet: wallet)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.text('点击查看助记词'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看'));
    await tester.pump();
    await ScreenshotGuard.waitForIdleForTest();
    await tester.pumpAndSettle();
    expect(find.text(kDevPhrase), findsNothing);
    expect(decryptCalls, 0);
    await releasePage(tester);
  });

  testWidgets('原生启用未完成时不读取助记词，完成后才显示', (tester) async {
    late Wallet wallet;
    await tester.runAsync(() async {
      wallet = (await WalletManager().importWallet(kDevPhrase)).wallet;
    });
    final enabled = Completer<void>();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(securityChannel, (
      call,
    ) async {
      if (call.method == 'enableScreenshotProtection') await enabled.future;
      return null;
    });
    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(home: WalletDetailPage(wallet: wallet)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    await tester.tap(find.text('点击查看助记词'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('查看'));
    await tester.pump();
    expect(decryptCalls, 0);
    expect(find.text(kDevPhrase), findsNothing);
    enabled.complete();
    await tester.pump();
    await ScreenshotGuard.waitForIdleForTest();
    for (var attempt = 0; attempt < 20; attempt++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pump();
      if (find.text(kDevPhrase).evaluate().isNotEmpty) break;
    }
    expect(
      find.text(kDevPhrase),
      findsOneWidget,
      reason: '保护错误=${find.textContaining('验证失败：').evaluate().isNotEmpty}，'
          '解密调用=$decryptCalls',
    );
    await releasePage(tester);
  });

  testWidgets('创建前可返回，助记词展示后仅底部完成按钮可退出', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CreateWalletPage()),
              ),
              child: const Text('打开创建'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开创建'));
    await tester.pumpAndSettle();
    // 选择阶段根本不注册返回拦截，保持原有导航手势。 / The selection stage does not register to return to the interception at all, and the original navigation gestures are maintained.
    expect(find.byType(PopScope<bool>), findsNothing);
    expect(find.byType(BackButton), findsOneWidget);
    // 创建前保留 iOS 左缘返回手势。 / Keep the iOS left edge return gesture before creating.
    await tester.dragFrom(const Offset(1, 300), const Offset(700, 300));
    await tester.pumpAndSettle();
    expect(find.text('打开创建'), findsOneWidget);
    await ScreenshotGuard.waitForIdleForTest();

    await tester.tap(find.text('打开创建'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('打开创建'), findsOneWidget);
    await ScreenshotGuard.waitForIdleForTest();

    await tester.tap(find.text('打开创建'));
    await tester.pumpAndSettle();
    // 创建会进行真实 Isar 与硬件金库异步 I/O，点击回调须从真实异步区启动。 / Creation will carry out asynchronous I/O between the real Isar and the hardware vault, and click the callback to start from the real asynchronous area.
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(FilledButton, '创建钱包'));
    });
    for (var attempt = 0; attempt < 40; attempt++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      });
      await tester.pump();
      if (find.text('已备份，完成').evaluate().isNotEmpty ||
          find.textContaining('创建失败：').evaluate().isNotEmpty) {
        break;
      }
    }
    expect(find.textContaining('创建失败：'), findsNothing);
    expect(
      find.text('已备份，完成'),
      findsOneWidget,
      reason: '仍在选择=${find.text('选择助记词数量').evaluate().isNotEmpty}，'
          '创建中=${find.byType(CircularProgressIndicator).evaluate().isNotEmpty}，'
          '保护失败=${find.textContaining('屏幕保护不可用').evaluate().isNotEmpty}',
    );
    expect(
      tester.widget<PopScope<bool>>(find.byType(PopScope<bool>)).canPop,
      isFalse,
    );
    expect(find.byType(BackButton), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('已备份，完成'), findsOneWidget);
    // 助记词展示阶段的同一左缘手势也不能退出。 / The same left edge gesture in the display stage of mnemonic phrase cannot be exited.
    await tester.dragFrom(const Offset(1, 300), const Offset(700, 300));
    await tester.pumpAndSettle();
    expect(find.text('已备份，完成'), findsOneWidget);
    await tester.tap(find.text('已备份，完成'));
    await tester.pumpAndSettle();
    expect(find.text('打开创建'), findsOneWidget);
    await releasePage(tester);
  });

  testWidgets('账户列表每行有账户码入口，点它出账户码且不进账户详情', (tester) async {
    // 真实导入一个钱包，账户0 落库后账户列表才有行可点。 / Import a real wallet; its account list becomes tappable only after account 0 has been persisted.
    late Wallet wallet;
    await tester.runAsync(() async {
      final created = await WalletManager().importWallet(kDevPhrase);
      wallet = created.wallet;
    });

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(home: WalletDetailPage(wallet: wallet)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    // 列表标题为「账户列表」;二维码入口在每个账户行上，与右箭头并存。 / The title of the list is "Account List"; the QR code entrance is on each account line and coexists with the right arrow.
    expect(find.text('账户列表'), findsOneWidget);
    final addAccountButton = find.widgetWithText(TextButton, '添加账户');
    expect(addAccountButton, findsOneWidget);
    expect(
      find.descendant(of: addAccountButton, matching: find.byType(Icon)),
      findsNothing,
    );
    final qrEntry = find.byTooltip(CitizenWalletApp.text("walletAccountQr"));
    expect(qrEntry, findsWidgets);
    expect(find.byIcon(Icons.chevron_right), findsWidgets);

    await tester.tap(qrEntry.first);
    await tester.pumpAndSettle();

    // 弹出的是账户码（与账户详情共用同一份弹窗），且没有跳进账户详情。 / What pops up is the account code (sharing the same pop-up window with the account details), and does not jump into the account details.
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('复制'), findsOneWidget);
    expect(find.text('账户详情'), findsNothing);
    expect(find.textContaining('扫码登录'), findsNothing);
    expect(find.textContaining('分钟内有效'), findsNothing);

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsNothing);
    await releasePage(tester);
  });

  testWidgets('账户序号三位数起 # 挪到左上角、数字另起一行', (tester) async {
    // 真实导入钱包(账户0)+ 指定序号添加 //100,列表同时出现两种徽章形态。 / Real import wallet (account 0) + specified serial number to add //100, and two badge forms appear in the list at the same time.
    late Wallet wallet;
    await tester.runAsync(() async {
      final created = await WalletManager().importWallet(kDevPhrase);
      wallet = created.wallet;
      await WalletManager().addAccount(wallet.masterId, index: 100);
    });

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(home: WalletDetailPage(wallet: wallet)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    // 账户0:两位数以内保持 `#xx` 单行整串。 / Account 0: Keep `#xx` single-line whole string within two digits.
    expect(find.text('#0'), findsNWidgets(2));
    // 账户100:整串 `#100` 不复存在,# 与数字拆分各自成行。 / Account 100: The whole string `#100` no longer exists, and # and the number are split into rows.
    expect(find.text('#100'), findsNothing);
    expect(find.text('#'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    await releasePage(tester);
  });
  testWidgets('经典账户到顶仍保留四种添加入口，八位徽章正常展示', (tester) async {
    tester.view.physicalSize = const Size(800, 300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Wallet wallet;
    await tester.runAsync(() async {
      final created = await WalletManager().importWallet(kDevPhrase);
      wallet = created.wallet;
      await WalletManager().addAccount(wallet.masterId, index: 19890604);
      await tester.pumpWidget(
        MaterialApp(home: WalletDetailPage(wallet: wallet)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    expect(find.text('19890604'), findsOneWidget);
    final addAccount = find.widgetWithText(TextButton, '添加账户');
    await tester.ensureVisible(addAccount);
    await tester.tap(addAccount);
    await tester.pumpAndSettle();
    const icons = {
      '添加经典账户': Icons.person_add_alt_1_outlined,
      '指定经典账户': Icons.tag_rounded,
      '添加量子账户': Icons.memory_outlined,
      '指定量子账户': Icons.radar_rounded,
    };
    for (final entry in icons.entries) {
      final label = find.text(entry.key);
      expect(label, findsOneWidget);
      final card = find.ancestor(of: label, matching: find.byType(InkWell));
      final icon =
          find.descendant(of: card, matching: find.byIcon(entry.value));
      expect(icon, findsOneWidget);
      expect(tester.getCenter(icon).dx, lessThan(tester.getTopLeft(label).dx));
    }
    expect(tester.takeException(), isNull);
    final lastOption = find.text('指定量子账户');
    await tester.ensureVisible(lastOption);
    await tester.pumpAndSettle();
    await tester.tap(lastOption);
    await tester.pumpAndSettle();
    expect(find.text('指定账户序号'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('选择账户签名方式'), findsNothing);
    await releasePage(tester);
  });
}

// 验证扫码请求的钱包归属边界。 / Verify the wallet attribution boundary of the scanning request.
void _registerScan() {
  const walletA =
      '0x2afba9278e30ccf6a6ceb3a8b6e336b70068f045c666f2e7f4f9cc5f47db8972';
  const walletB =
      '0xb606fc73f57f03cdb4c932d475ab426043e429cecc2ffff0d2672b0df8398c48';

  group('accountBelongsToWallet', () {
    test('同钱包账户放行', () {
      expect(accountBelongsToWallet(walletA, walletA), isTrue);
    });

    test('跨钱包账户拒绝', () {
      expect(accountBelongsToWallet(walletB, walletA), isFalse);
      expect(accountBelongsToWallet(walletA, walletB), isFalse);
    });
  });

  testWidgets('扫码分片进度在工具卡片上方，完成后隐藏且布局不动', (tester) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final backend = ViewScannerBackend();
    final controller = ScannerController(backend: backend);
    addTearDown(controller.dispose);
    final encoder = NativeQrTransport.encoder('fixture ' * 240);
    addTearDown(encoder.close);
    final probe = NativeQrTransport.decoder();
    addTearDown(probe.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: ScanPage(
          wallet: const Wallet(
            walletIndex: 0,
            masterId: walletA,
            walletName: '测试钱包',
          ),
          scannerController: controller,
        ),
      ),
    );
    await tester.pump();
    final card = find.ancestor(
      of: find.text('相册'),
      matching: find.byType(Container),
    );
    final progress = find.textContaining('正在接收二维码');
    final scanFrame = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is ScanCornerPainter,
    );
    final scanner = find.byType(ScannerView);
    final scannerState = tester.state(scanner);
    final originalCard = tester.getRect(card);
    final originalFrame = tester.getRect(scanFrame);
    final originalPreview = tester.getRect(find.byType(ScannerView));
    expect(originalCard.size, const Size(279, 83));
    expect(originalCard.bottom, 667 - 32 - 48);
    expect(originalFrame.size, const Size(260, 260));
    expect(originalFrame.center.dy, 56 + (667 - 56 - 32) / 2 - 64);
    expect(progress, findsNothing);

    final frame = encoder.next().text;
    final received = probe.next(frame);
    expect(received.progress, inExclusiveRange(0, 100));
    backend.emit([frame]);
    await tester.pump();
    final caption = tester.getRect(progress);
    expect(find.text('正在接收二维码 ${received.progress}%'), findsOneWidget);
    expect(tester.getRect(card), originalCard);
    expect(tester.getRect(find.byType(ScannerView)), originalPreview);
    expect(originalCard.top - caption.bottom, 8);
    expect(caption.center.dx, originalCard.center.dx);
    expect(tester.widget<Text>(progress).style?.fontSize, 13);
    expect(tester.widget<Text>(progress).style?.color, Colors.white);

    for (final (size, safe, cardWidth) in [
      (const Size(667, 375), const FakeViewPadding(), 266.8),
      (
        const Size(568, 320),
        const FakeViewPadding(left: 20, right: 12, bottom: 18),
        214.4,
      ),
    ]) {
      tester.view.physicalSize = size;
      tester.view.padding = safe;
      await tester.pump();
      final frame = tester.getRect(scanFrame);
      final tools = tester.getRect(card);
      final caption = tester.getRect(progress);
      expect(tester.state(scanner), same(scannerState));
      expect(tools.width, closeTo(cardWidth, 0.01));
      expect(tools.height, 83);
      expect(tools.right, closeTo(size.width - safe.right, 0.01));
      expect(tools.bottom, closeTo(size.height - safe.bottom - 12, 0.01));
      expect(tools.left - tester.getRect(scanner).right, closeTo(16, 0.01));
      expect(frame.left, greaterThanOrEqualTo(safe.left + 8));
      expect(frame.width, greaterThan(0));
      expect(frame.width, closeTo(frame.height, 0.01));
      expect(frame.right, lessThan(caption.left));
      expect(frame.overlaps(tools), isFalse);
      expect(tools.top - caption.bottom, 8);
      expect(caption.center.dx, closeTo(tools.center.dx, 0.01));
    }

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pump();
    final largeCaption = tester.getRect(progress);
    expect(tester.getRect(scanFrame).right, lessThan(largeCaption.left));
    expect(tester.getRect(card).top - largeCaption.bottom, 8);
    expect(tester.takeException(), isNull);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pump();

    final landscapeCard = tester.getRect(card);
    final landscapeFrame = tester.getRect(scanFrame);
    var complete = false;
    for (var i = 0; i < 100 && !complete; i++) {
      final frame = encoder.next().text;
      complete = probe.next(frame).complete;
      backend.emit([frame]);
      await tester.pump();
    }
    expect(complete, isTrue);
    await tester.pumpAndSettle();
    expect(progress, findsNothing);
    expect(tester.getRect(card), landscapeCard);
    expect(tester.getRect(scanFrame), landscapeFrame);

    tester.view.physicalSize = const Size(375, 667);
    tester.view.resetPadding();
    await tester.pump();
    expect(tester.getRect(card), originalCard);
    expect(tester.getRect(scanFrame), originalFrame);
    expect(tester.getRect(scanner), originalPreview);
    expect(backend.startCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
