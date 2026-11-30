// 按系统语言提供生物识别弹窗文案，并禁用密码回退入口。 / Provide biometric pop-up copy according to the system language, and disable the password return entrance.

import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart' show visibleForTesting;
// AuthMessages 基类由 local_auth_android 一并导出,无需再单独引 platform_interface。 / The AuthMessages base class is exported by local_auth_android together, and there is no need to lead platform_interface separately.
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

/// 生物识别系统对话框的文案单源(冷钱包)。 / Copywriting single source (cold wallet) of the biometric system dialog box.
///
/// **口径(全端统一)**:默认中文;只有手机系统语言是英文时才显示英文,其余语言 / **Caliber (all-end unified)**: Default Chinese; English is only displayed when the mobile phone system language is English, and the rest of the languages
/// (日、法、德…)一律回落中文。与 iOS `zh-Hans.lproj`/`en.lproj`、Android / (Japanese, French, German...) All fall back to Chinese. With iOS `zh-Hans.lproj`/`en.lproj`, Android
/// `values/`(中文默认)+ `values-en/` 的回落规则完全一致;与 CitizenApp 热端同口径。 / The drop rule of `values/` (Chinese default) + `values-en/` is exactly the same as the CitizenApp hot end.
///
/// **为什么需要它**:`localizedReason` 只是对话框中间那句解释,而标题、提示、 / **Why do you need it**: `localizedReason` is just the explanation in the middle of the dialog box, and the title, prompt,
/// 取消按钮等**框架文字由 local_auth 插件提供,默认是英文硬编码串** —— 不传 / Cancel button and other **frame text is provided by the local_auth plug-in, and the default is English hard-coded string** - not transmitted
/// [messages] 就会出现"中文解释 + 英文标题/按钮"的混排。 / [Messages] There will be a mixed arrangement of "Chinese explanation + English title/button".
///
/// **不提供任何回退文案**:冷钱包死规则是 `biometricOnly: true`,禁止密码/图案 / **No return copy is provided**: The cold wallet dead rule is `biometricOnly: true`, and passwords/patterns are prohibited.
/// 回退。iOS 的 `localizedFallbackTitle` 一旦给值就会渲染出回退按钮,因此这里 / Back. The `localizedFallbackTitle` of iOS will render the back button once the value is given, so here
/// **刻意不设**,只本地化取消按钮与标题。 / **Deliberately not set**, only localize the cancel button and title.
///
/// 语言判定用 [PlatformDispatcher.instance.locale](设备当前语言),不依赖 / Language judgment [PlatformDispatcher.instance.locale] (the current language of the device), does not depend on
/// `BuildContext`:`WalletManager` 等非 Widget 层也要弹这个框。 / `BuildContext`: `WalletManager` and other non-Widget layers also need to pop this box.
class BiometricAuthText {
  const BiometricAuthText._();

  /// 语言判定的唯一规则:**只有英文为真**,其余语言(日、法、德…)一律按中文处理。 / The only rule of language judgment: **Only English is true**, and the rest of the languages (Japanese, French, German...) are all processed in Chinese.
  /// 抽成纯函数,便于逐语言钉死回落行为。 / Extracted into pure functions, it is convenient to nail back the behavior language by language.
  static bool isEnglishLocale(Locale locale) => locale.languageCode == 'en';

  /// 设备语言来源。生产恒为 [PlatformDispatcher.instance] 的当前语言; / Device language source. The current language that is always [PlatformDispatcher.instance] is produced;
  /// 测试注入用(与仓库 `debugXxx` 惯例一致),`tearDown` 里置 null 复位。 / For test injection (in line with the repository `debugXxx` convention), `tearDown` is reset to null.
  ///
  /// 之所以需要这个接缝:生产直读 `PlatformDispatcher.instance` 时, / The reason why this seam is needed: when the production directly reads `PlatformDispatcher.instance`,
  /// `TestPlatformDispatcher.localeTestValue` 覆写的是测试包装器而非真单例, / `TestPlatformDispatcher.localeTestValue` is a test wrapper, not a true single instance,
  /// 覆盖不到本类 —— 不留接缝这段逻辑就完全不可测。 / It can't cover this category - the logic of leaving no seams is completely unfathomable.
  @visibleForTesting
  static Locale Function()? debugLocale;

  static Locale get _locale =>
      debugLocale?.call() ?? PlatformDispatcher.instance.locale;

  /// 仅英文手机为真;其余语言一律按中文处理(默认语言)。 / Only English mobile phones are true; the rest of the languages are treated in Chinese (default language).
  static bool get isEnglish => isEnglishLocale(_locale);

  /// 按当前语言二选一。调用方用它给 `localizedReason` 取值。 / Choose one according to the current language. The caller uses it to give the value of `localizedReason`.
  static String pick({required String zh, required String en}) =>
      isEnglish ? en : zh;

  /// 传给 `LocalAuthentication.authenticate(authMessages: ...)`。 / Pass to `LocalAuthentication.authenticate(authMessages: ...) `.
  ///
  /// local_auth 3.x 的消息字段已精简:Android 只剩 signInTitle / signInHint / / The message field of local_auth 3.x has been streamlined: Android only has signInTitle / signInHint /
  /// cancelButton,iOS 只剩 cancelButton / localizedFallbackTitle。 / cancelButton, iOS only has cancelButton / localizedFallbackTitle.
  static List<AuthMessages> messages() => <AuthMessages>[
        AndroidAuthMessages(
          signInTitle: pick(zh: '身份验证', en: 'Authentication required'),
          signInHint: pick(zh: '验证您的身份', en: 'Verify your identity'),
          cancelButton: pick(zh: '取消', en: 'Cancel'),
        ),
        IOSAuthMessages(
          cancelButton: pick(zh: '取消', en: 'Cancel'),
        ),
      ];
}
