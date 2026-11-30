// 验证屏幕保护、截屏及录屏事件处理。 / Verify the processing of screen protection, screenshots and screen recording events.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:citizenwallet/helpers/sensitive.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('citizenwallet/security');
  const events = MethodChannel('citizenwallet/security_events');
  final calls = <String>[];

  setUp(() {
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return null;
    });
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      events,
      (call) async => null,
    );
  });

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(events, null);
  });

  test('两页 enable/disable:平台保护仅在计数 0↔1 切换,子页退出不误关', () async {
    void cbA(String e) {}
    void cbB(String e) {}

    await ScreenshotGuard.enable(cbA); // 父页(如钱包详情揭示助记词) / Parent page (such as wallet details reveal mnemonic phrase)
    await ScreenshotGuard.enable(cbB); // 子页(如账户详情揭示私钥) / Subpage (such as account details reveal private key)
    expect(
      calls.where((m) => m == 'enableScreenshotProtection').length,
      1,
      reason: '平台保护只应在首次开启一次',
    );
    expect(calls.contains('disableScreenshotProtection'), isFalse);

    await ScreenshotGuard.disable(cbB); // 子页退出:计数 2→1,不应关闭 / Sub-page exit: count 2→1, should not be closed
    expect(
      calls.contains('disableScreenshotProtection'),
      isFalse,
      reason: '父页仍在用,子页 disable 不得关闭全局保护',
    );

    await ScreenshotGuard.disable(cbA); // 父页退出:计数 1→0,真正关闭 / Parent page exit: count 1→0, really close
    expect(calls.where((m) => m == 'disableScreenshotProtection').length, 1);
  });

  test('原生启用失败不交付保护租约，重试成功后才允许关闭', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      if (call.method == 'enableScreenshotProtection' &&
          calls.where((method) => method == call.method).length == 1) {
        throw PlatformException(code: 'protectionUnavailable');
      }
      return null;
    });

    await expectLater(
      ScreenshotGuard.enable(),
      throwsA(isA<PlatformException>()),
    );
    expect(calls, ['enableScreenshotProtection']);
    await ScreenshotGuard.enable();
    await ScreenshotGuard.disable();
    expect(calls.last, 'disableScreenshotProtection');
  });

  test('异步启用和关闭严格按调用顺序到达原生', () async {
    final enabled = Completer<void>();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      if (call.method == 'enableScreenshotProtection') await enabled.future;
      return null;
    });

    final enabling = ScreenshotGuard.enable();
    final disabling = ScreenshotGuard.disable();
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['enableScreenshotProtection']);
    enabled.complete();
    await Future.wait([enabling, disabling]);
    expect(calls, [
      'enableScreenshotProtection',
      'disableScreenshotProtection',
    ]);
  });

  test('连续敏感页只建立一次进程级安全事件订阅', () async {
    final eventCalls = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(events, (
      call,
    ) async {
      eventCalls.add(call.method);
      return null;
    });
    await ScreenshotGuard.enable();
    await ScreenshotGuard.disable();
    await ScreenshotGuard.enable();
    await ScreenshotGuard.disable();
    await Future<void>.delayed(Duration.zero);
    expect(
      calls.where((method) => method == 'enableScreenshotProtection').length,
      2,
    );
    expect(
      eventCalls.where((method) => method == 'listen').length,
      lessThanOrEqualTo(1),
    );
    expect(eventCalls.contains('cancel'), isFalse);
  });

  test('iOS 已录屏时拒绝启用且不遗留引用计数', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      if (call.method == 'enableScreenshotProtection') return true;
      return null;
    });
    await expectLater(ScreenshotGuard.enable(), throwsA(isA<StateError>()));
    expect(calls.last, 'disableScreenshotProtection');
  });
}
