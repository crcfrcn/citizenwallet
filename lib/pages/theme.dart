// 定义冷钱包统一的深色主题、色板和控件样式。 / Define the unified dark theme, color plate and control style of the cold wallet.

import 'package:flutter/material.dart';

/// 冷钱包统一深色主题。 / Cold wallets have a unified dark theme.
///
/// 设计语言：深色底 + 冰蓝渐变高亮，体现冷钱包安全、专业气质。 / Design language: dark background + ice blue gradient highlight, reflecting the safety and professional temperament of cold wallet.
class AppTheme {
  AppTheme._();
  // 色板 / Color plate
  /// 背景色系 / Background color system
  static const Color scaffoldBg = Color(0xFF0D1117);
  static const Color surfaceDark = Color(0xFF161B22);
  static const Color surfaceCard = Color(0xFF1C2333);
  static const Color surfaceElevated = Color(0xFF242D3D);

  /// 主色渐变（冰蓝 → 靛蓝） / Main color gradient (ice blue → indigo)
  static const Color primaryLight = Color(0xFF58A6FF);
  static const Color primary = Color(0xFF388BFD);
  static const Color primaryDark = Color(0xFF1F6FEB);

  /// 辅助色 / Auxiliary color
  static const Color accent = Color(0xFF56D4DD);
  static const Color gold = Color(0xFFF0B429);

  /// 文字色 / Text color
  static const Color textPrimary = Color(0xFFE6EDF3);
  static const Color textSecondary = Color(0xFF8B949E);
  static const Color textTertiary = Color(0xFF484F58);

  /// 边框/分割线 / Border/dividing line
  static const Color border = Color(0xFF30363D);
  static const Color divider = Color(0xFF21262D);

  /// 语义色 / Semetic color
  static const Color success = Color(0xFF3FB950);
  static const Color warning = Color(0xFFD29922);
  static const Color danger = Color(0xFFF85149);
  static const Color info = Color(0xFF58A6FF);
  // 渐变 / Change gradually
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primaryLight, primaryDark],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cardGradient = LinearGradient(
    colors: [Color(0xFF1C2333), Color(0xFF161B22)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient accentGradient = LinearGradient(
    colors: [accent, primaryLight],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
  // 圆角 & 间距 / Rounded corners & spacing
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 24;
  // 卡片装饰 / Card decoration
  static BoxDecoration cardDecoration({
    bool selected = false,
    double radius = radiusMd,
  }) {
    return BoxDecoration(
      gradient: cardGradient,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: selected ? primary : border,
        width: selected ? 1.5 : 0.5,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withAlpha(40),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  static BoxDecoration glassMorphism({double radius = radiusMd}) {
    return BoxDecoration(
      color: surfaceCard.withAlpha(180),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border.withAlpha(100)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withAlpha(30),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  // 状态提示装饰（用于 banner / 提示条） / Status prompt decoration (used for banner / prompt bar)
  static BoxDecoration bannerDecoration(Color color) {
    return BoxDecoration(
      color: color.withAlpha(20),
      borderRadius: BorderRadius.circular(radiusMd),
      border: Border.all(color: color.withAlpha(60)),
    );
  }

  // 主题数据 / ThemeData
  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: scaffoldBg,
      colorScheme: const ColorScheme.dark(
        primary: primary,
        onPrimary: Colors.white,
        secondary: accent,
        onSecondary: Colors.black,
        surface: surfaceDark,
        onSurface: textPrimary,
        error: danger,
        onError: Colors.white,
      ),
      // 顶部应用栏 / AppBar
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        ),
        iconTheme: IconThemeData(color: textPrimary),
      ),
      // 全局返回键：统一为左向 chevron（对齐 citizenapp），一处覆盖所有 AppBar / Global return key: unified to the left chevron (align citizenapp), covering all AppBar in one place
      // 自动生成的返回键；禁用带横杆的默认 arrow_back。 / Automatically generated return key; disable the default arrow_back with crossbar.
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (context) => const Icon(Icons.chevron_left),
      ),
      // 卡片 / Card
      cardTheme: CardThemeData(
        color: surfaceCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          side: const BorderSide(color: border, width: 0.5),
        ),
        margin: EdgeInsets.zero,
      ),
      // 分隔线 / Divider
      dividerTheme: const DividerThemeData(
        color: divider,
        thickness: 0.5,
        space: 1,
      ),
      // 填充按钮 / Filled button
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
      // 描边按钮 / Outlined button
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryLight,
          minimumSize: const Size(double.infinity, 52),
          side: const BorderSide(color: primary, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
          textStyle: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ),
      // 立体按钮 / Elevated button
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: surfaceElevated,
          foregroundColor: textPrimary,
          minimumSize: const Size(double.infinity, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusMd),
          ),
        ),
      ),
      // 文本按钮 / Text button
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryLight,
        ),
      ),
      // 输入框装饰 / Input decoration
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceDark,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        hintStyle: const TextStyle(color: textTertiary),
        counterStyle: const TextStyle(color: textSecondary),
      ),
      // 对话框 / Dialog
      dialogTheme: DialogThemeData(
        backgroundColor: surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLg),
        ),
        titleTextStyle: const TextStyle(
          color: textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
        contentTextStyle: const TextStyle(
          color: textSecondary,
          fontSize: 14,
        ),
      ),
      // 标签块 / Chip
      chipTheme: ChipThemeData(
        backgroundColor: surfaceDark,
        selectedColor: primary.withAlpha(40),
        side: const BorderSide(color: border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSm),
        ),
        labelStyle: const TextStyle(color: textPrimary, fontSize: 13),
        secondaryLabelStyle: const TextStyle(color: primaryLight, fontSize: 13),
      ),
      // 底部提示条 / SnackBar
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surfaceElevated,
        contentTextStyle: const TextStyle(color: textPrimary),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusSm),
        ),
        behavior: SnackBarBehavior.floating,
      ),
      // 开关 / Switch
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return textTertiary;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primary;
          return surfaceElevated;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return Colors.transparent;
          }
          return border;
        }),
      ),
      // 列表项 / ListTile
      listTileTheme: const ListTileThemeData(
        iconColor: textSecondary,
        textColor: textPrimary,
      ),
      // 底部弹层 / Bottom Sheet
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surfaceCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(radiusLg)),
        ),
      ),
      // 弹出菜单 / Popup Menu
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceElevated,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
        ),
      ),
      // 分段按钮 / Segmented button
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: surfaceDark,
          foregroundColor: textSecondary,
          selectedBackgroundColor: primary.withAlpha(40),
          selectedForegroundColor: primaryLight,
          side: const BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusSm),
          ),
        ),
      ),
    );
  }
}
