// 导出统一二维码设备适配接口，向业务层提供识别原文。 / Export the unified QR code device adaptation interface to provide the business layer with the original identification text.

library;

import 'dart:convert';
import 'dart:ffi' as ffi;

import 'package:ffi/ffi.dart';
import 'package:citizenwallet/wallet/sr25519.dart';
import 'package:citizenwallet/scanner/view.dart' show MobileScannerBackend;
import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
export 'package:citizenwallet/scanner/view.dart' show ScannerView;

/// 原生端调用官方ZXing-C++平台依赖，图像只在本机解码。 / The native end calls the official ZXing-C++ platform dependency, and the image is only decoded on the local machine.
final class QrImageReader {
  static const _channel = MethodChannel('citizenwallet/qr/image');

  static Future<List<String>> decode(
      Uint8List pixels, int width, int height) async {
    if (width < 1 ||
        height < 1 ||
        width > 4096 ||
        height > 4096 ||
        pixels.length != width * height) {
      throw ArgumentError('图像跨度无效');
    }
    final values = await _channel.invokeListMethod<String>('decode', {
      'pixels': pixels,
      'width': width,
      'height': height,
    });
    if (values == null) throw StateError('二维码图像结果缺失');
    return values;
  }
}

/// 仅绑定公共UR传输核心；本类不接收账户秘密，也不构造或执行签名。 / Only bind the public UR transmission core; this class does not receive account secrets, nor does it construct or execute signatures.
final class NativeQrTransport {
  NativeQrTransport._(this._handle);
  static final _library = NativeSr25519.library;
  static final _open = _library.lookupFunction<
      ffi.Uint32 Function(ffi.Uint32, ffi.Pointer<ffi.Uint8>, ffi.Size),
      int Function(int, ffi.Pointer<ffi.Uint8>, int)>('wallet_qr_open');
  static final _step = _library.lookupFunction<
      ffi.IntPtr Function(
        ffi.Uint32,
        ffi.Pointer<ffi.Uint8>,
        ffi.Size,
        ffi.Pointer<ffi.Uint8>,
        ffi.Size,
      ),
      int Function(
        int,
        ffi.Pointer<ffi.Uint8>,
        int,
        ffi.Pointer<ffi.Uint8>,
        int,
      )>('wallet_qr_step');
  static final _close = _library
      .lookupFunction<ffi.Void Function(ffi.Uint32), void Function(int)>(
    'wallet_qr_close',
  );
  int _handle;

  static NativeQrTransport encoder(String text) => _create(1, text);
  static NativeQrTransport decoder() => _create(2, '');
  static NativeQrTransport _create(int mode, String text) {
    final bytes = utf8.encode(text),
        input = calloc<ffi.Uint8>(utf8.encode(text).length + 1);
    try {
      input.asTypedList(bytes.length).setAll(0, bytes);
      final handle = _open(mode, input, bytes.length);
      if (handle == 0) throw const FormatException('二维码会话创建失败');
      return NativeQrTransport._(handle);
    } finally {
      calloc.free(input);
    }
  }

  static final Map<String, dynamic> profile = jsonDecode(
    utf8.decode(_packet(0, '').sublist(2)),
  ) as Map<String, dynamic>;
  static int get intervalMs => profile['interval_ms'] as int;
  static Color get foreground => Color(
        int.parse((profile['foreground'] as String).substring(1), radix: 16) |
            0xff000000,
      );
  static int get maxVersion => profile['max_version'] as int;
  static int get quietZone => profile['quiet_zone'] as int;
  static Color get background => Color(
        int.parse((profile['background'] as String).substring(1), radix: 16) |
            0xff000000,
      );

  static Uint8List _packet(int handle, String raw) {
    final bytes = utf8.encode(raw), input = calloc<ffi.Uint8>(bytes.length + 1);
    var capacity = 2048, output = calloc<ffi.Uint8>(2048);
    try {
      input.asTypedList(bytes.length).setAll(0, bytes);
      var count = _step(handle, input, bytes.length, output, capacity);
      if (count < -1) {
        capacity = -count;
        if (capacity > 2 * 1024 * 1024 + 2048) {
          throw const FormatException('二维码消息超限');
        }
        calloc.free(output);
        output = calloc<ffi.Uint8>(capacity);
        count = _step(handle, input, bytes.length, output, capacity);
      }
      if (count < 2 || count > capacity) throw const FormatException('二维码传输失败');
      final value = Uint8List.fromList(output.asTypedList(count));
      if (value[0] == 255) throw FormatException(utf8.decode(value.sublist(2)));
      return value;
    } finally {
      calloc.free(input);
      calloc.free(output);
    }
  }

  ({String text, int progress, bool animated, bool complete}) next([
    String raw = '',
  ]) {
    if (_handle == 0) throw StateError('二维码会话已关闭');
    final value = _packet(_handle, raw);
    return (
      text: utf8.decode(value.sublist(2)),
      progress: value[1],
      animated: value[0] == 1 && value[1] != 0,
      complete: value[0] == 2,
    );
  }

  void close() {
    final value = _handle;
    _handle = 0;
    if (value != 0) _close(value);
  }
}

// 定义扫码设备的识别回调、生命周期和预览接口。 / Define the identification callback, lifecycle and preview interface of the scanning device.

/// 设备识别结果回调。一次捕获可能包含多个二维码或空值。 / The device identification result is callback. A capture may contain multiple QR codes or empty values.
typedef ScannerCandidatesCallback = void Function(Iterable<String?> values);

/// Flutter 扫码设备后端接口。 / Flutter scans the back-end interface of the device.
///
/// 正式环境由原始相机采集及统一ZXing-C++图像接口实现；接口公开仅用于包测试和特殊宿主注入，业务页面不得 / The formal environment is realized by the original camera collection and the unified ZXing-C++ image interface; the interface is only open for package testing and special host injection, and the business page shall not
/// 借此实现第二套 QR_V1 解析器。 / This realizes the second set of QR_V1 parser.
abstract interface class ScannerDeviceBackend {
  Widget buildPreview({required ScannerCandidatesCallback onCandidates});

  Future<void> start();

  Future<void> stop();

  Future<void> toggleTorch();

  Future<Iterable<String?>> analyzeImage(String imagePath);

  Future<void> dispose();
}

// 管理扫码设备生命周期、图片识别和单次结果领取。 / Manage the lifecycle of scanning devices, picture recognition and single result collection.

/// 统一扫码设备生命周期与单次识别门控。 / Unified scanning device lifecycle and single identification gate control.
final class ScannerController {
  ScannerController({ScannerDeviceBackend? backend})
      : _backend = backend ?? MobileScannerBackend();

  final ScannerDeviceBackend _backend;
  bool _claimed = false;
  bool _running = false;
  bool _disposed = false;

  bool get hasClaimedValue => _claimed;

  Widget buildPreview({required ScannerCandidatesCallback onCandidates}) {
    _ensureActive();
    return _backend.buildPreview(onCandidates: onCandidates);
  }

  /// 从一次捕获中领取第一个非空原文；领取后忽略后续重复帧，直至 [resetDetection]。 / Receive the first non-empty original text from a capture; after receiving, ignore the subsequent repeated frames until [resetDetection].
  String? claimFirst(Iterable<String?> values) {
    _ensureActive();
    if (_claimed) return null;
    for (final value in values) {
      if (value != null && value.isNotEmpty) {
        _claimed = true;
        return value;
      }
    }
    return null;
  }

  void resetDetection() {
    _ensureActive();
    _claimed = false;
  }

  Future<void> start() async {
    _ensureActive();
    if (_running) return;
    await _run('启动摄像头', _backend.start);
    _running = true;
  }

  Future<void> stop() async {
    _ensureActive();
    if (!_running) return;
    await _run('停止摄像头', _backend.stop);
    _running = false;
  }

  Future<void> toggleTorch() => _run('切换手电筒', _backend.toggleTorch);

  /// 识别业务页面已经选择的本地图片，只返回二维码原文。 / Identify the local pictures that have been selected on the business page, and only return the original QR code.
  Future<String> scanImage(String imagePath) async {
    _ensureActive();
    try {
      final values = await _backend.analyzeImage(imagePath);
      final raw = claimFirst(values);
      if (raw == null) {
        throw const ScannerFailure(
          kind: ScannerFailureKind.noQrCode,
          message: '图片中未识别到二维码',
        );
      }
      return raw;
    } on ScannerFailure {
      rethrow;
    } catch (error) {
      throw ScannerFailure.fromDeviceError(error, operation: '识别图片');
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      if (_running) await _backend.stop();
      await _backend.dispose();
      _running = false;
    } catch (error) {
      throw ScannerFailure.fromDeviceError(error, operation: '释放扫码设备');
    }
  }

  Future<void> _run(String operation, Future<void> Function() action) async {
    _ensureActive();
    try {
      await action();
    } catch (error) {
      throw ScannerFailure.fromDeviceError(error, operation: operation);
    }
  }

  void _ensureActive() {
    if (_disposed) {
      throw const ScannerFailure(
        kind: ScannerFailureKind.disposed,
        message: '扫码设备已经释放',
      );
    }
  }
}

// 定义扫码设备及生命周期错误的分类和统一异常。 / Define the classification and unified anomalies of scanning devices and lifecycle errors.

enum ScannerFailureKind {
  permissionDenied,
  cameraUnavailable,
  noQrCode,
  disposed,
  operationFailed,
}

/// 统一扫码设备错误。 / Unified scanning device error.
class ScannerFailure implements Exception {
  const ScannerFailure({required this.kind, required this.message, this.cause});

  final ScannerFailureKind kind;
  final String message;
  final Object? cause;

  factory ScannerFailure.fromDeviceError(
    Object error, {
    required String operation,
  }) {
    final normalized = error.toString().toLowerCase();
    final ScannerFailureKind kind;
    if (normalized.contains('permission') || normalized.contains('denied')) {
      kind = ScannerFailureKind.permissionDenied;
    } else if (normalized.contains('unavailable') ||
        normalized.contains('not available') ||
        normalized.contains('no camera')) {
      kind = ScannerFailureKind.cameraUnavailable;
    } else {
      kind = ScannerFailureKind.operationFailed;
    }
    return ScannerFailure(kind: kind, message: '$operation失败', cause: error);
  }

  @override
  String toString() => 'ScannerFailure($kind): $message';
}
