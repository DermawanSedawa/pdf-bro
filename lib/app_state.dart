import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'l10n/app_strings.dart';
import 'services/backup_service.dart';
import 'services/storage_service.dart';
import 'theme/theme.dart';
import 'tools/tool_catalog.dart';

enum AppTab { tools, files, settings }

class AppState extends ChangeNotifier {
  AppState()
      : theme = ThemeController(),
        locale = LocaleController(),
        storage = StorageService(),
        pins = PinsStore(),
        drafts = DraftsStore(),
        onboarding = OnboardingStore(),
        scanPrefs = ScanPrefsStore() {
    backup = BackupService(storage);
    storage.onLocalChange = () => backup.syncSoon();
  }

  final ThemeController theme;
  final LocaleController locale;
  final StorageService storage;
  late final BackupService backup;
  final PinsStore pins;
  final DraftsStore drafts;
  final OnboardingStore onboarding;
  final ScanPrefsStore scanPrefs;

  AppTab _tab = AppTab.tools;
  AppTab get tab => _tab;

  bool _initialized = false;
  bool get initialized => _initialized;

  void setTab(AppTab t) {
    if (_tab == t) return;
    _tab = t;
    notifyListeners();
  }

  Future<void> init([Directory? customDocsDir, Directory? customCacheDir]) async {
    if (_initialized) return;
    final docs = customDocsDir ?? await getApplicationDocumentsDirectory();
    final cache = customCacheDir ?? await getTemporaryDirectory();
    await Future.wait([
      theme.init(docs),
      locale.init(docs),
      storage.init(docs, cache),
      pins.init(docs, (id) => toolById(id) != null),
      drafts.init(docs),
      onboarding.init(docs),
      scanPrefs.init(docs),
    ]);
    await backup.init();
    _initialized = true;
    notifyListeners();
  }

  @override
  void dispose() {
    theme.dispose();
    locale.dispose();
    storage.dispose();
    backup.dispose();
    pins.dispose();
    drafts.dispose();
    onboarding.dispose();
    scanPrefs.dispose();
    super.dispose();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({
    super.key,
    required AppState state,
    required super.child,
  }) : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope found in widget tree');
    return scope!.notifier!;
  }
}
