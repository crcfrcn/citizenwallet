// 展示摄像头预览，并向调用方交付一次二维码原始字符串。 / Display the camera preview and deliver the original string of the QR code to the caller.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:citizenwallet/scanner/scanner.dart';
import 'package:flutter/widgets.dart';
import 'package:camera/camera.dart';

/// 统一摄像头预览组件，只向调用方交付一次二维码原始字符串。 / The unified camera preview component only delivers the original string of the QR code to the caller once.
class ScannerView extends StatefulWidget {
  const ScannerView({
    super.key,
    required this.controller,
    required this.onRawValue,
    this.onFailure,
  });

  final ScannerController controller;
  final ValueChanged<String> onRawValue;
  final ValueChanged<ScannerFailure>? onFailure;

  @override
  State<ScannerView> createState() => _ScannerViewState();
}

class _ScannerViewState extends State<ScannerView> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_start());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_start());
      case AppLifecycleState.inactive:
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        unawaited(_stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.controller.buildPreview(
      onCandidates: (values) {
        try {
          final raw = widget.controller.claimFirst(values);
          if (raw != null) widget.onRawValue(raw);
        } on ScannerFailure catch (failure) {
          widget.onFailure?.call(failure);
        }
      },
    );
  }

  Future<void> _start() async {
    try {
      await widget.controller.start();
    } on ScannerFailure catch (failure) {
      widget.onFailure?.call(failure);
    }
  }

  Future<void> _stop() async {
    try {
      await widget.controller.stop();
    } on ScannerFailure catch (failure) {
      widget.onFailure?.call(failure);
    }
  }
}

// 相机包只负责采集和预览；相机帧与相册都交给同一ZXing-C++图像接口。 / The camera bag is only responsible for collection and preview; the camera frame and album are handed over to the same ZXing-C++ image interface.
final class MobileScannerBackend implements ScannerDeviceBackend {
  final _preview = ValueNotifier<CameraController?>(null);
  ScannerCandidatesCallback? _onCandidates;
  Future<void> _pending = Future.value();
  bool _disposed = false, _decoding = false;
  final _clock = Stopwatch()..start();
  int _lastFrame = -250;

  @override
  Widget buildPreview({required ScannerCandidatesCallback onCandidates}) {
    _onCandidates = onCandidates;
    return ValueListenableBuilder<CameraController?>(
      valueListenable: _preview,
      builder: (context, camera, child) {
        if (camera == null || !camera.value.isInitialized) {
          return const ColoredBox(color: Color(0xff000000));
        }
        return LayoutBuilder(
          builder: (context, constraints) => ClipRect(
            child: SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: (MediaQuery.maybeOrientationOf(context) ==
                          Orientation.landscape
                      ? camera.value.previewSize!.width
                      : camera.value.previewSize!.height),
                  height: (MediaQuery.maybeOrientationOf(context) ==
                          Orientation.landscape
                      ? camera.value.previewSize!.height
                      : camera.value.previewSize!.width),
                  child: CameraPreview(camera),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Future<void> start() =>
      _pending = _pending.catchError((Object _) {}).then((_) => _start());

  Future<void> _start() async {
    if (_disposed) throw StateError('扫码设备已经释放');
    if (_preview.value != null) return;
    final cameras = await availableCameras();
    if (cameras.isEmpty) throw StateError('camera unavailable');
    final description = cameras.firstWhere(
      (camera) => camera.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );
    final camera = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: false,
      imageFormatGroup:
          Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
    );
    try {
      await camera.initialize();
      if (_disposed) {
        await camera.dispose();
        return;
      }
      _preview.value = camera;
      _lastFrame = -250;
      await camera
          .startImageStream((frame) => unawaited(_frame(frame, camera)));
    } on Object {
      if (_preview.value == camera) _preview.value = null;
      await camera.dispose();
      rethrow;
    }
  }

  Future<void> _frame(CameraImage frame, CameraController owner) async {
    if (_decoding || _disposed || _preview.value != owner) return;
    final now = _clock.elapsedMilliseconds;
    if (now - _lastFrame < 250) return;
    _lastFrame = now;
    _decoding = true;
    try {
      final width = frame.width,
          height = frame.height,
          plane = frame.planes.first;
      final luminance = Uint8List(width * height);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          if (frame.format.group == ImageFormatGroup.bgra8888) {
            final at = y * plane.bytesPerRow + x * 4;
            luminance[y * width + x] = (306 * plane.bytes[at + 2] +
                    601 * plane.bytes[at + 1] +
                    117 * plane.bytes[at] +
                    512) >>
                10;
          } else {
            luminance[y * width + x] = plane
                .bytes[y * plane.bytesPerRow + x * (plane.bytesPerPixel ?? 1)];
          }
        }
      }
      final values = await QrImageReader.decode(luminance, width, height);
      if (!_disposed && _preview.value == owner) _onCandidates?.call(values);
    } on Object {
      // 单帧读取失败继续采集，不切换其它识别引擎。 / If the single-frame reading fails, continue to collect without switching to other recognition engines.
    } finally {
      _decoding = false;
    }
  }

  @override
  Future<Iterable<String?>> analyzeImage(String imagePath) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(
        await File(imagePath).readAsBytes());
    final codec = await ui.instantiateImageCodecWithSize(buffer,
        getTargetSize: (width, height) {
      final largest = width > height ? width : height;
      final scale = largest > 4096 ? 4096 / largest : 1.0;
      return ui.TargetImageSize(
          width: (width * scale).round(), height: (height * scale).round());
    });
    try {
      final frame = await codec.getNextFrame(), image = frame.image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data == null) throw StateError('图片像素不可用');
        final width = image.width, height = image.height;
        final pixels = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final luminance = Uint8List(width * height);
        for (var i = 0; i < luminance.length; i++) {
          final at = i * 4;
          luminance[i] = (306 * pixels[at] +
                  601 * pixels[at + 1] +
                  117 * pixels[at + 2] +
                  512) >>
              10;
        }
        return await QrImageReader.decode(luminance, width, height);
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  @override
  Future<void> stop() =>
      _pending = _pending.catchError((Object _) {}).then((_) => _stop());

  Future<void> _stop() async {
    final camera = _preview.value;
    _preview.value = null;
    if (camera != null) {
      try {
        if (camera.value.isStreamingImages) await camera.stopImageStream();
      } finally {
        await camera.dispose();
      }
    }
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    await stop();
    _preview.dispose();
  }

  @override
  Future<void> toggleTorch() async {
    final camera = _preview.value;
    if (camera == null) throw StateError('camera unavailable');
    await camera.setFlashMode(
      camera.value.flashMode == FlashMode.torch
          ? FlashMode.off
          : FlashMode.torch,
    );
  }
}
