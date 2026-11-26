import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// Brand colors: Red (#B8141B), Charcoal (#1C1C1C), and Paper (#F5F5F5).
abstract final class Brand {
  static const red = Color(0xFFB8141B);
  static const charcoal = Color(0xFF1C1C1C);
  static const paper = Color(0xFFF5F5F5);
}

@immutable
class AppPalette {
  const AppPalette({
    required this.bg,
    required this.surface,
    required this.sunken,
    required this.page,
    required this.ink,
    required this.sub,
    required this.faint,
    required this.line,
    required this.lineStrong,
    required this.accent,
    required this.accentSoft,
    required this.accentInk,
    required this.onInk,
    required this.onAccent,
    required this.hero,
    required this.panel,
    required this.onPanel,
    required this.onPanelSub,
    required this.dark,
  });

  final Color bg;
  final Color surface;
  final Color sunken;
  final Color page;
  final Color ink;
  final Color sub;
  final Color faint;
  final Color line;
  final Color lineStrong;
  final Color accent;
  final Color accentSoft;
  final Color accentInk;
  final Color onInk;
  final Color onAccent;
  final List<Color> hero;
  final Color panel;
  final Color onPanel;
  final Color onPanelSub;
  final bool dark;

  static AppPalette of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<PaletteScope>();
    if (scope != null) return scope.palette;
    final brightness = Theme.of(context).brightness;
    return brightness == Brightness.dark ? darkPalette : lightPalette;
  }
}

const lightPalette = AppPalette(
  bg: Brand.paper,
  surface: Color(0xFFFFFFFF),
  sunken: Color(0xFFEAEAEA),
  page: Color(0xFFFFFFFF),
  ink: Brand.charcoal,
  sub: Color(0xFF5E5E5E),
  faint: Color(0xFF9E9E9E),
  line: Color(0xFFE5E5E5),
  lineStrong: Color(0xFFD4D4D4),
  accent: Brand.red,
  accentSoft: Color(0xFFFBE4E5),
  accentInk: Color(0xFF8F0F15),
  onInk: Brand.paper,
  onAccent: Brand.paper,
  hero: [Brand.charcoal, Color(0xFF6E1115), Brand.red],
  panel: Brand.charcoal,
  onPanel: Brand.paper,
  onPanelSub: Color(0xFFBDBDBD),
  dark: false,
);

const darkPalette = AppPalette(
  bg: Color(0xFF121212),
  surface: Brand.charcoal,
  sunken: Color(0xFF262626),
  page: Color(0xFF242424),
  ink: Brand.paper,
  sub: Color(0xFFA3A3A3),
  faint: Color(0xFF6E6E6E),
  line: Color(0xFF2C2C2C),
  lineStrong: Color(0xFF3A3A3A),
  accent: Brand.red,
  accentSoft: Color(0xFF2E1718),
  accentInk: Color(0xFFF5B5B8),
  onInk: Brand.charcoal,
  onAccent: Brand.paper,
  hero: [Brand.charcoal, Color(0xFF5A1014), Brand.red],
  panel: Brand.charcoal,
  onPanel: Brand.paper,
  onPanelSub: Color(0xFFA3A3A3),
  dark: true,
);

/// Dark camera-style palette used by the scanner and review screens in both themes.
abstract final class ScanUi {
  static const bg = Color(0xFF121212);
  static const panel = Brand.charcoal;
  static const raised = Color(0xFF2A2A2A);
  static const text = Brand.paper;
  static const dim = Color(0xFFA3A3A3);
  static const line = Color(0xFF2C2C2C);
  static const accent = Brand.red;
  static const accentSoft = Color(0x38B8141B);
  static const onAccent = Brand.paper;
  static const scrim = Color(0x99000000);
}

class PaletteScope extends InheritedWidget {
  const PaletteScope({
    super.key,
    required this.palette,
    required super.child,
  });

  final AppPalette palette;

  @override
  bool updateShouldNotify(PaletteScope oldWidget) => palette != oldWidget.palette;
}

abstract final class AppType {
  static TextStyle _s(
    double size,
    FontWeight weight, {
    double? lineHeight,
    double spacing = 0,
  }) =>
      TextStyle(
        fontFamily: 'Poppins',
        fontWeight: weight,
        fontSize: size,
        height: (lineHeight ?? (size * 1.32)) / size,
        letterSpacing: spacing,
      );

  static final largeTitle =
      _s(32, FontWeight.w600, lineHeight: 42, spacing: -0.5);
  static final title = _s(25, FontWeight.w600, lineHeight: 33, spacing: -0.3);
  static final hero = _s(25, FontWeight.w600, lineHeight: 33, spacing: -0.4);
  static final body = _s(15, FontWeight.w400, lineHeight: 22);
  static final small = _s(13, FontWeight.w400, lineHeight: 19);
  static final item = _s(15, FontWeight.w500);
  static final label = _s(13, FontWeight.w600);
  static final button = _s(15, FontWeight.w600);
  static final num = _s(12.5, FontWeight.w500);
  static final med = _s(13.5, FontWeight.w500);
  static final bold = _s(14, FontWeight.w600);
  static final big = _s(26, FontWeight.w600, lineHeight: 32, spacing: -0.6);
  static final caption =
      _s(11.5, FontWeight.w500, lineHeight: 16, spacing: 1.4);
}

abstract final class AppRadius {
  static const double tile = 10;
  static const double control = 12;
  static const double group = 16;
  static const double card = 22;
  static const double hero = 30;
}

enum ThemePref { system, light, dark }

class ThemeController extends ChangeNotifier {
  ThemePref _pref = ThemePref.system;
  ThemePref get pref => _pref;

  Directory? _docsDir;

  Future<void> init([Directory? docsDir]) async {
    _docsDir = docsDir ?? await getApplicationDocumentsDirectory();
    try {
      final file = File('${_docsDir!.path}/theme.txt');
      if (await file.exists()) {
        final raw = (await file.readAsString()).trim().toLowerCase();
        _pref = switch (raw) {
          'light' => ThemePref.light,
          'dark' => ThemePref.dark,
          _ => ThemePref.system,
        };
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setPref(ThemePref value) async {
    if (_pref == value) return;
    _pref = value;
    notifyListeners();
    try {
      final dir = _docsDir ?? await getApplicationDocumentsDirectory();
      await File('${dir.path}/theme.txt').writeAsString(value.name);
    } catch (_) {}
  }

  bool isDark(Brightness platformBrightness) {
    return switch (_pref) {
      ThemePref.system => platformBrightness == Brightness.dark,
      ThemePref.light => false,
      ThemePref.dark => true,
    };
  }
}
