// 验证扫码门控、图片识别及生命周期。 / Verify scanning gate control, picture recognition and lifecycle.


import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:citizenwallet/scanner/scanner.dart';

void main() {
  imageChannelTests();
  test('同一次扫描只领取第一个非空原文，重置后才能再次领取', () {
    final controller = ScannerController(backend: FakeScannerBackend());
    expect(controller.claimFirst([null, '', 'first', 'second']), 'first');
    expect(controller.claimFirst(['repeated']), isNull);
    controller.resetDetection();
    expect(controller.claimFirst(['next']), 'next');
  });

  test('图片识别复用单次门控并把无二维码映射为统一错误', () async {
    final backend = FakeScannerBackend()..imageValues = ['image-qr'];
    final controller = ScannerController(backend: backend);
    // 后端夹具不执行文件IO，路径只表达输入身份。 / Back-end fixtures does not execute file IO, and the path only expresses the input identity.
    expect(await controller.scanImage('/fixture/qr.png'), 'image-qr');

    controller.resetDetection();
    backend.imageValues = const [];
    await expectLater(
      controller.scanImage('/fixture/empty.png'),
      throwsA(
        isA<ScannerFailure>().having(
          (failure) => failure.kind,
          'kind',
          ScannerFailureKind.noQrCode,
        ),
      ),
    );
  });

  test('生命周期与设备错误统一经控制器转发', () async {
    final backend = FakeScannerBackend();
    final controller = ScannerController(backend: backend);
    await controller.start();
    await controller.start();
    await controller.stop();
    await controller.stop();
    await controller.toggleTorch();
    expect(
      (backend.startCount, backend.stopCount, backend.torchCount),
      (1, 1, 1),
    );

    backend.startError = StateError('camera permission denied');
    await expectLater(
      controller.start(),
      throwsA(
        isA<ScannerFailure>().having(
          (failure) => failure.kind,
          'kind',
          ScannerFailureKind.permissionDenied,
        ),
      ),
    );
  });

  test('释放幂等，释放后拒绝继续操作', () async {
    final backend = FakeScannerBackend();
    final controller = ScannerController(backend: backend);
    await controller.dispose();
    await controller.dispose();
    expect(backend.disposeCount, 1);
    expect(
      controller.resetDetection,
      throwsA(
        isA<ScannerFailure>().having(
          (failure) => failure.kind,
          'kind',
          ScannerFailureKind.disposed,
        ),
      ),
    );
  });
}

final class FakeScannerBackend implements ScannerDeviceBackend {
  Iterable<String?> imageValues = const [];
  Object? startError;
  int startCount = 0;
  int stopCount = 0;
  int torchCount = 0;
  int disposeCount = 0;

  @override
  Future<Iterable<String?>> analyzeImage(String imagePath) async => imageValues;

  @override
  Widget buildPreview({required ScannerCandidatesCallback onCandidates}) =>
      const SizedBox.shrink();

  @override
  Future<void> dispose() async => disposeCount += 1;

  @override
  Future<void> start() async {
    startCount += 1;
    if (startError case final Object error) throw error;
  }

  @override
  Future<void> stop() async => stopCount += 1;

  @override
  Future<void> toggleTorch() async => torchCount += 1;
}

void imageChannelTests() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('citizenwallet/qr/image');
  final calls = <MethodCall>[];
  Object? reply = <String>[];
  setUp(() {
    calls.clear();
    reply = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (reply case final Exception error) throw error;
      return reply;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test('像素只交付官方原生识别通道，原文大小写和多码结果保持', () async {
    final pixels = Uint8List.fromList([0, 127, 255, 31]);
    reply = ['TUYU://AbC/原文', 'UR:CITIZEN/ABC'];
    expect(await QrImageReader.decode(pixels, 2, 2), reply);
    expect(calls.single.method, 'decode');
    final args = calls.single.arguments as Map;
    expect(args['pixels'], pixels);
    expect(args['width'], 2);
    expect(args['height'], 2);
    expect(pixels, [0, 127, 255, 31]);
  });
  test('无识别结果保持空列表，缺失结果和原生异常不冒充成功', () async {
    expect(await QrImageReader.decode(Uint8List(1), 1, 1), isEmpty);
    reply = null;
    await expectLater(
        QrImageReader.decode(Uint8List(1), 1, 1), throwsStateError);
    reply = PlatformException(code: 'imageDecode');
    await expectLater(QrImageReader.decode(Uint8List(1), 1, 1),
        throwsA(isA<PlatformException>()));
    reply = ['recovered'];
    expect(await QrImageReader.decode(Uint8List(1), 1, 1), ['recovered']);
  });
  test('非法跨度和越界尺寸在调用原生前拒绝，最大允许尺寸可交付', () async {
    for (final size in [
      (0, 1),
      (1, 0),
      (-1, 1),
      (4097, 1),
      (1, 4097),
      (2, 2)
    ]) {
      await expectLater(QrImageReader.decode(Uint8List(1), size.$1, size.$2),
          throwsArgumentError);
    }
    expect(calls, isEmpty);
    expect(await QrImageReader.decode(Uint8List(4096 * 4096), 4096, 4096),
        isEmpty);
    expect(calls, hasLength(1));
  });
}
