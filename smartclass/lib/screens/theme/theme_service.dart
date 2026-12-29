import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

enum AppStyle {
  defaultStyle,
  liquidGlass,
}

class ThemeService {
  static const _boxName = 'themeBox';
  static const _key = 'themeMode';
  static const _appStyleKey = 'appStyle';

  /// Shared notifier for app-wide UI style selection.
  /// The default keeps existing users on the original SmartClass interface.
  static final ValueNotifier<AppStyle> appStyleNotifier =
      ValueNotifier(AppStyle.defaultStyle);

  static Future<void> init() async {
    await Hive.openBox(_boxName);
  }

  static ThemeMode loadTheme() {
    final box = Hive.box(_boxName);
    final value = box.get(_key, defaultValue: 'system');

    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  static Future<void> saveTheme(ThemeMode mode) async {
    final box = Hive.box(_boxName);
    await box.put(_key, mode.name);
  }

  static AppStyle loadAppStyle() {
    final box = Hive.box(_boxName);
    final value = box.get(_appStyleKey, defaultValue: 'defaultStyle');

    switch (value) {
      case 'liquidGlass':
        return AppStyle.liquidGlass;
      case 'defaultStyle':
      default:
        return AppStyle.defaultStyle;
    }
  }

  static Future<void> saveAppStyle(AppStyle style) async {
    final box = Hive.box(_boxName);
    await box.put(_appStyleKey, style.name);
  }
}
