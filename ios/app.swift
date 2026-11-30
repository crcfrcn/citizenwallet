// 启动钱包iOS应用，注册插件并转发屏幕安全和生命周期事件。 / Launch the Wallet iOS app, register the plug-in and forward the screen security and lifecycle events.

import Flutter
import ZXingCpp
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let qrImages = QrImageChannel()
  private var blurView: UIVisualEffectView?
  private var screenshotProtectionEnabled = false
  // fileprivate 而非 private：同文件内的 SecurityEventStreamHandler 需要读写它 / Fileprivate instead of private: the SecurityEventStreamHandler in the same file needs to read and write it
  // （onListen/onCancel 里挂载与清理）。private 在新版 Swift 编译器下会直接报 / (onListen/onCancel is mounted and cleaned up). Private will report directly under the new version of Swift compiler.
  // "inaccessible due to 'private' protection level"，旧版仅是放行。仍不对外暴露。 / "Inaccessible due to 'private' protection level", the old version is only released. It is still not exposed to the outside world.
  fileprivate var eventSink: FlutterEventSink?
  private var emergencyWipeBackgroundTask: UIBackgroundTaskIdentifier = .invalid
  private var securityChannel: FlutterMethodChannel?
  private var securityEventChannel: FlutterEventChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let result = super.application(application, didFinishLaunchingWithOptions: launchOptions)

    if let controller = window?.rootViewController as? FlutterViewController {
      registerApplicationChannels(binaryMessenger: controller.binaryMessenger)
    }

    // 后台模糊 / The background is blurred.
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(appWillResignActive),
      name: UIApplication.willResignActiveNotification,
      object: nil
    )
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(appDidBecomeActive),
      name: UIApplication.didBecomeActiveNotification,
      object: nil
    )

    // 截屏监听 / Screenshot monitoring
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(userDidTakeScreenshot),
      name: UIApplication.userDidTakeScreenshotNotification,
      object: nil
    )

    // 录屏监听 / Screen recording and monitoring
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(screenCaptureDidChange),
      name: UIScreen.capturedDidChangeNotification,
      object: nil
    )

    return result
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let vaultRegistrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "HardwareSecretvaultPlugin"
    ) else {
      preconditionFailure("硬件金库注册失败")
    }
    HardwareSecretvaultPlugin.register(with: vaultRegistrar)
    // UIScene 模式启动时 AppDelegate.window 可能还未建立，必须从隐式引擎注册。 / When UIScene mode is started, AppDelegate.window may not have been established and must be registered from the implicit engine.
    registerApplicationChannels(
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
  }

  private func registerApplicationChannels(binaryMessenger: FlutterBinaryMessenger) {
    qrImages.register(binaryMessenger)
    // 内部通道使用产品级稳定名称，不与平台应用标识绑定。 / The internal channel uses a product-level stable name and is not bound to the platform application logo.
    let securityChannel = FlutterMethodChannel(
      name: "citizenwallet/security",
      binaryMessenger: binaryMessenger
    )
    securityChannel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "enableScreenshotProtection":
        self?.screenshotProtectionEnabled = true
        // 已在录屏时不会再次收到“开始录屏”事件；立即回传状态供 Flutter 隐藏秘密。 / The "Start Screen Recording" event will not be received again when recording the screen; immediately return the status for Flutter to hide the secret.
        result(UIScreen.main.isCaptured)
      case "disableScreenshotProtection":
        self?.screenshotProtectionEnabled = false
        self?.removeBlur()
        result(nil)
      case "beginEmergencyWipe":
        self?.beginEmergencyWipeBackgroundTask()
        result(nil)
      case "finishEmergencyWipe":
        self?.endEmergencyWipeBackgroundTask()
        result(nil)
      case "isDeviceRooted":
        result(AppDelegate.checkJailbreak())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.securityChannel = securityChannel

    let eventChannel = FlutterEventChannel(
      name: "citizenwallet/security_events",
      binaryMessenger: binaryMessenger
    )
    eventChannel.setStreamHandler(SecurityEventStreamHandler(delegate: self))
    securityEventChannel = eventChannel
  }

  // MARK: - 后台模糊 / MARK: - Background blur

  /// iOS 只能提供有限后台执行时间；pending 门闩负责时间耗尽或进程终止后的恢复。 / iOS can only provide limited background execution time; the pending lat is responsible for recovery after time exhaustion or process termination.
  private func beginEmergencyWipeBackgroundTask() {
    guard emergencyWipeBackgroundTask == .invalid else { return }
    emergencyWipeBackgroundTask = UIApplication.shared.beginBackgroundTask(
      withName: "EmergencyDataWipe"
    ) { [weak self] in
      self?.endEmergencyWipeBackgroundTask()
    }
  }

  private func endEmergencyWipeBackgroundTask() {
    guard emergencyWipeBackgroundTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(emergencyWipeBackgroundTask)
    emergencyWipeBackgroundTask = .invalid
  }

  @objc private func appWillResignActive() {
    guard screenshotProtectionEnabled else { return }
    addBlur()
  }

  @objc private func appDidBecomeActive() {
    removeBlur()
  }

  private func addBlur() {
    guard blurView == nil, let keyWindow = window else { return }
    let blur = UIVisualEffectView(effect: UIBlurEffect(style: .light))
    blur.frame = keyWindow.bounds
    blur.tag = 999
    keyWindow.addSubview(blur)
    blurView = blur
  }

  private func removeBlur() {
    blurView?.removeFromSuperview()
    blurView = nil
  }

  // MARK: - 截屏/录屏事件 / MARK: - Screenshot/Screen recording event

  @objc private func userDidTakeScreenshot() {
    guard screenshotProtectionEnabled else { return }
    eventSink?("screenshot_taken")
  }

  @objc private func screenCaptureDidChange() {
    guard screenshotProtectionEnabled else { return }
    if UIScreen.main.isCaptured {
      eventSink?("screen_recording_started")
    } else {
      eventSink?("screen_recording_stopped")
    }
  }

  // MARK: - 越狱检测 / MARK: - Jailbreak detection

  private static func checkJailbreak() -> Bool {
    #if targetEnvironment(simulator)
    return false
    #else
    let paths = [
      "/Applications/Cydia.app",
      "/Library/MobileSubstrate/MobileSubstrate.dylib",
      "/bin/bash", "/usr/sbin/sshd", "/etc/apt",
      "/private/var/lib/apt/",
      "/usr/bin/ssh",
      "/var/lib/cydia",
      "/var/cache/apt",
      "/var/jb",
    ]
    for path in paths {
      if FileManager.default.fileExists(atPath: path) { return true }
    }
    // 尝试写入受保护路径 / Try to write to the protected path
    let testPath = "/private/jailbreak_test_\(UUID().uuidString)"
    do {
      try "test".write(toFile: testPath, atomically: true, encoding: .utf8)
      try FileManager.default.removeItem(atPath: testPath)
      return true
    } catch {
      return false
    }
    #endif
  }
}

// MARK: - EventChannel StreamHandler

private class SecurityEventStreamHandler: NSObject, FlutterStreamHandler {
  weak var delegate: AppDelegate?

  init(delegate: AppDelegate) {
    self.delegate = delegate
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    delegate?.eventSink = events
    // 如果当前正在录屏，立即推送 / If the screen is currently being recorded, push it immediately.
    if UIScreen.main.isCaptured {
      events("screen_recording_started")
    }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    delegate?.eventSink = nil
    return nil
  }
}

// Scene 配置仍在 Info.plist 中按类名注册；空生命周期代理与应用入口共用源码。 / The Scene configuration is still registered by class name in Info.plist; the empty lifecycle agent shares the source code with the application entrance.
class SceneDelegate: FlutterSceneDelegate {}


// 官方Apple接口承接亮度图，保持QR限定与原始UTF-8结果。 / Pass luminance images to the official Apple API while retaining QR-only recognition and the original UTF-8 result.
private final class QrImageChannel {
  private var channel: FlutterMethodChannel?
  private let queue = DispatchQueue(label: "citizenwallet/qr/image")
  private let reader: ZXIBarcodeReader = {
    let options = ZXIReaderOptions()
    options.formats = [NSNumber(value: ZXIFormat.QR_CODE.rawValue)]
    options.tryHarder = true; options.tryRotate = true; options.tryInvert = true
    options.returnErrors = false; options.maxNumberOfSymbols = 64; options.textMode = .plain
    return ZXIBarcodeReader(options: options)
  }()
  func register(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "citizenwallet/qr/image", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "decode" else { result(FlutterMethodNotImplemented); return }
      guard let self, let args = call.arguments as? [String: Any],
            let pixels = args["pixels"] as? FlutterStandardTypedData,
            let width = args["width"] as? Int, let height = args["height"] as? Int,
            (1...4096).contains(width), (1...4096).contains(height), pixels.data.count == width * height else {
        result(FlutterError(code: "invalidImage", message: "图像跨度无效", details: nil)); return
      }
      self.queue.async {
        guard let provider = CGDataProvider(data: pixels.data as CFData),
              let image = CGImage(width: width, height: height, bitsPerComponent: 8,
                bitsPerPixel: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGBitmapInfo(rawValue: 0), provider: provider, decode: nil,
                shouldInterpolate: false, intent: .defaultIntent) else {
          DispatchQueue.main.async { result(FlutterError(code: "invalidImage", message: "图像不可用", details: nil)) }; return
        }
        do {
          let values = try self.reader.read(image).map { item -> String in
            guard (1...2331).contains(item.bytes.count),
                  let text = String(data: item.bytes, encoding: .utf8) else {
              throw NSError(domain: "qr.image", code: 1)
            }
            return text
          }
          DispatchQueue.main.async { result(values) }
        } catch {
          DispatchQueue.main.async { result(FlutterError(code: "imageDecode", message: "二维码图像解码失败", details: nil)) }
        }
      }
    }
    self.channel = channel
  }
}
