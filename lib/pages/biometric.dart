// 原生认证提示跟随本产品的语言选择，文案只读取共用language资源。
import 'dart:ui' show Locale;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:citizenwallet/main.dart' show CitizenWalletApp;
import 'package:language/language.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';

class BiometricAuthText {
  const BiometricAuthText._();

  @visibleForTesting
  static Locale Function()? debugLocale;

  static Locale get _locale => debugLocale == null
      ? CitizenWalletApp.locale
      : Language.resolveDeviceLocales([debugLocale!()]);

  static String text(String key) => Language.message(_locale, key);

  // 不提供设备密码回退文案，调用方继续使用biometricOnly。
  static List<AuthMessages> messages() => <AuthMessages>[
        AndroidAuthMessages(
          signInTitle: text('authenticationTitle'),
          signInHint: text('authenticationHint'),
          cancelButton: text('取消'),
        ),
        IOSAuthMessages(cancelButton: text('取消')),
      ];
}
