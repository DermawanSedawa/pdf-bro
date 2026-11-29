import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_state.dart';
import 'l10n/app_strings.dart';
import 'screens/main_shell.dart';
import 'screens/onboarding_screen.dart';
import 'screens/scanner_screen.dart';
import 'screens/tool_screen.dart';
import 'screens/viewer_screen.dart';
import 'theme/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState();
  await state.init();
  runApp(PdfToolsApp(state: state));
}

class PdfToolsApp extends StatefulWidget {
  const PdfToolsApp({super.key, this.state});

  final AppState? state;

  @override
  State<PdfToolsApp> createState() => _PdfToolsAppState();
}

class _PdfToolsAppState extends State<PdfToolsApp> {
  late final AppState _state;
  late final bool _ownsState;
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _ownsState = widget.state == null;
    _state = widget.state ?? AppState();
    if (!_state.initialized) {
      _state.init();
    }
  }

  @override
  void dispose() {
    if (_ownsState) _state.dispose();
    super.dispose();
  }

  void _openViewer(String path, String name) {
    _navKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => ViewerScreen(path: path, name: name),
      ),
    );
  }

  void _openTool(String id, {bool resume = false}) {
    if (id == 'scan') {
      _openScanner();
      return;
    }
    _navKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => ToolScreen(
          toolId: id,
          resume: resume,
          onOpenViewer: _openViewer,
        ),
      ),
    );
  }

  void _openScanner() {
    _navKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (_) => ScannerScreen(onOpenViewer: _openViewer),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final platformBrightness =
        MediaQuery.maybePlatformBrightnessOf(context) ?? Brightness.light;
    final platformLocale =
        WidgetsBinding.instance.platformDispatcher.locale;

    return AppScope(
      state: _state,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _state,
          _state.theme,
          _state.locale,
          _state.onboarding,
        ]),
        builder: (context, _) {
          final isDark = _state.theme.isDark(platformBrightness);
          final palette = isDark ? darkPalette : lightPalette;
          final isId = _state.locale.isIndonesian(platformLocale);
          final strings = AppStrings(isId);

          SystemChrome.setSystemUIOverlayStyle(
            SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
              systemNavigationBarColor: palette.bg,
              systemNavigationBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
            ),
          );

          return StringsScope(
            strings: strings,
            child: PaletteScope(
              palette: palette,
              child: MaterialApp(
                title: 'PDF Bro',
                debugShowCheckedModeBanner: false,
                navigatorKey: _navKey,
                locale: _state.locale.resolvedLocale(),
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                supportedLocales: const [Locale('en'), Locale('id')],
                theme: ThemeData(
                  useMaterial3: true,
                  fontFamily: 'Poppins',
                  scaffoldBackgroundColor: palette.bg,
                  colorScheme: isDark
                      ? ColorScheme.dark(
                          primary: palette.accent,
                          surface: palette.surface,
                          onSurface: palette.ink,
                        )
                      : ColorScheme.light(
                          primary: palette.accent,
                          surface: palette.surface,
                          onSurface: palette.ink,
                        ),
                ),
                home: _state.onboarding.seen
                    ? MainShell(
                        onOpenTool: _openTool,
                        onOpenScan: _openScanner,
                        onOpenViewer: _openViewer,
                      )
                    : OnboardingScreen(
                        onDone: () => _state.onboarding.complete(),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}
