import 'package:flutter/material.dart';

import '../app_state.dart';
import '../l10n/app_strings.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../ui/kit.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.bottomRoom});

  final double bottomRoom;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busyDrive = false;
  bool _wiping = false;
  String _driveError = '';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);

    return AnimatedBuilder(
      animation: Listenable.merge([
        app.storage,
        app.theme,
        app.locale,
        app.scanPrefs,
        app.backup,
      ]),
      builder: (context, _) {
        final files = app.storage.listAllFiles();
        final totalBytes = files.fold<int>(0, (sum, f) => sum + f.size);
        final bState = app.backup.state;
        final syncing = app.backup.syncing;

        final driveStatus = !bState.enabled
            ? s.off
            : syncing
                ? s.syncingEllipsis
                : bState.error != null
                    ? s.needsAttention
                    : bState.lastSync != null
                        ? '${s.synced} · ${fmtDate(bState.lastSync!)}'
                        : s.notSyncedYet;

        final problem = _driveError.isNotEmpty
            ? _driveError
            : (bState.enabled && !syncing ? (bState.error ?? '') : '');

        return AppScreen(
          bottomRoom: widget.bottomRoom,
          children: [
            LargeTitle(s.settings),
            GroupLabel(s.appearance, first: true),
            _ThemePicker(
              current: app.theme.pref,
              onSelect: app.theme.setPref,
            ),
            GroupLabel(s.language),
            AppGroup(
              children: [
                AppListRow(
                  title: s.langSystem,
                  first: true,
                  lead: _Lead(MdiIcons.cellphone),
                  trailing: app.locale.pref == LangPref.system
                      ? MdiIcon(MdiIcons.check, size: 19, color: p.accent)
                      : null,
                  onTap: () => app.locale.setPref(LangPref.system),
                ),
                AppListRow(
                  title: s.langEnglish,
                  lead: _Lead(MdiIcons.formatText),
                  trailing: app.locale.pref == LangPref.en
                      ? MdiIcon(MdiIcons.check, size: 19, color: p.accent)
                      : null,
                  onTap: () => app.locale.setPref(LangPref.en),
                ),
                AppListRow(
                  title: s.langIndonesian,
                  lead: _Lead(MdiIcons.formatText),
                  trailing: app.locale.pref == LangPref.id
                      ? MdiIcon(MdiIcons.check, size: 19, color: p.accent)
                      : null,
                  onTap: () => app.locale.setPref(LangPref.id),
                ),
              ],
            ),
            GroupLabel(s.storage),
            AppGroup(
              children: [
                AppListRow(
                  title: s.savedFiles,
                  first: true,
                  lead: _Lead(MdiIcons.folderOutline),
                  value: '${files.length}',
                ),
                AppListRow(
                  title: s.spaceUsed,
                  lead: _Lead(MdiIcons.harddisk),
                  value: fmtSize(totalBytes),
                ),
                AppListRow(
                  title: s.deleteAllFiles,
                  lead: _Lead(MdiIcons.trashCanOutline, danger: true),
                  danger: true,
                  value: _wiping ? s.deleting : null,
                  onTap: files.isEmpty || _wiping
                      ? null
                      : () => _handleDeleteAll(app, s, files),
                ),
              ],
            ),
            GroupLabel(s.scanning),
            AppGroup(
              children: [
                AppListRow(
                  title: s.makeScansSearchable,
                  first: true,
                  lead: _Lead(MdiIcons.textRecognition),
                  subtitle: s.makeScansSearchableSub,
                  onTap: () =>
                      app.scanPrefs.setSearchable(!app.scanPrefs.searchable),
                  trailing: AppToggle(
                    value: app.scanPrefs.searchable,
                    onChanged: app.scanPrefs.setSearchable,
                  ),
                ),
              ],
            ),
            GroupLabel(s.googleDrive),
            AppGroup(
              children: [
                AppListRow(
                  title: s.syncWithDrive,
                  first: true,
                  lead: _Lead(MdiIcons.googleDrive),
                  subtitle: bState.enabled
                      ? (bState.email ?? s.signedIn)
                      : s.syncWithDriveSub,
                  trailing: _busyDrive
                      ? SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: p.accent,
                          ),
                        )
                      : AppToggle(
                          value: bState.enabled,
                          onChanged: (on) async {
                            if (on) {
                              await _connectDrive(app);
                            } else {
                              final ok = await showConfirmDialog(
                                context: context,
                                title: s.turnOffDriveTitle,
                                message: s.turnOffDriveMsg,
                                confirmLabel: s.turnOff,
                              );
                              if (ok) {
                                setState(() => _busyDrive = true);
                                await app.backup.disable();
                                if (mounted) setState(() => _busyDrive = false);
                              }
                            }
                          },
                        ),
                ),
                if (bState.enabled) ...[
                  AppListRow(
                    title: s.statusLabel,
                    lead: _Lead(MdiIcons.cloudSyncOutline),
                    value: driveStatus,
                  ),
                  AppListRow(
                    title: s.syncNow,
                    lead: _Lead(MdiIcons.sync),
                    onTap: syncing ? null : () => app.backup.syncNow(),
                  ),
                  AppListRow(
                    title: s.changeAccount,
                    lead: _Lead(MdiIcons.accountSwitchOutline),
                    subtitle: s.changeAccountSub,
                    onTap: _busyDrive ? null : () => _connectDrive(app),
                  ),
                ],
              ],
            ),
            if (problem.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  problem,
                  style: AppType.small.copyWith(color: p.accent),
                ),
              ),
            if (bState.enabled)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  s.isId
                      ? 'Menyinkronkan dua arah setiap kali Anda menyimpan, mengubah nama, memindah, atau menghapus berkas. Berkas yang dihapus masuk ke Sampah Drive selama 30 hari.'
                      : 'Syncs both ways whenever you save, rename, move or delete a file, and when you open Files. Deleted files go to Drive\'s Trash for 30 days. Only files made by PDF Bro are visible to the app in your Drive.',
                  style: AppType.small.copyWith(color: p.sub),
                ),
              ),
            GroupLabel(s.privacy),
            AppGroup(
              children: [
                AppListRow(
                  title: bState.enabled ? s.processedOnPhone : s.filesStayOnPhone,
                  first: true,
                  lead: _Lead(MdiIcons.cellphoneLock),
                  subtitle: bState.enabled
                      ? s.privacyDriveOnSub
                      : s.privacyDriveOffSub,
                ),
                AppListRow(
                  title: s.noAccountTracking,
                  lead: _Lead(MdiIcons.accountOffOutline),
                  subtitle: s.noAccountTrackingSub,
                ),
                AppListRow(
                  title: s.worksOffline,
                  lead: _Lead(MdiIcons.airplane),
                  subtitle: s.worksOfflineSub,
                ),
              ],
            ),
            GroupLabel(s.about),
            AppGroup(
              children: [
                AppListRow(
                  title: s.versionLabel,
                  first: true,
                  lead: _Lead(MdiIcons.informationOutline),
                  value: '1.0.0',
                ),
                AppListRow(
                  title: s.pdfEngine,
                  lead: _Lead(MdiIcons.codeTags),
                  value: 'Syncfusion + PDFium',
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _connectDrive(AppState app) async {
    setState(() {
      _busyDrive = true;
      _driveError = '';
    });
    try {
      await app.backup.connect();
    } catch (e) {
      if (mounted) {
        setState(() => _driveError = app.backup.describe(e));
      }
    } finally {
      if (mounted) setState(() => _busyDrive = false);
    }
  }

  Future<void> _handleDeleteAll(
    AppState app,
    AppStrings s,
    List files,
  ) async {
    final paths = files.map((e) => e.path as String).toList();
    if (app.backup.hasDriveCopies(paths)) {
      final choice = await showAppDialog<String>(
        context: context,
        title: s.deleteAllConfirmTitle,
        subtitle: s.isId
            ? '${s.pluralFile(files.length)} dibuat di PDF Bro dan juga ada di Google Drive.'
            : '${s.pluralFile(files.length)} made in PDF Bro. They\'re also in your Google Drive.',
        builder: (ctx) {
          final p = AppPalette.of(ctx);
          return Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    s.isId
                        ? 'Hapus dari ponsel ini saja'
                        : 'Delete from this phone only',
                    icon: MdiIcons.cellphoneRemove,
                    kind: BtnKind.secondary,
                    onTap: () => Navigator.of(ctx).pop('phone'),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    s.isId
                        ? 'Hapus dari ponsel dan Drive'
                        : 'Delete from phone and Drive',
                    icon: MdiIcons.deleteOutline,
                    kind: BtnKind.danger,
                    onTap: () => Navigator.of(ctx).pop('both'),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  s.isId
                      ? 'Hanya ponsel akan menyimpan berkas di Drive. Ponsel dan Drive memindahkan salinan Drive ke Sampah selama 30 hari.'
                      : 'Phone only keeps everything in Drive; download files again from Files → Google Drive. Phone and Drive moves the Drive copies to Drive\'s Trash for 30 days.',
                  textAlign: TextAlign.center,
                  style: AppType.small.copyWith(color: p.sub),
                ),
              ],
            ),
          );
        },
      );
      if (choice == 'phone') {
        app.backup.keepInDriveOnly(paths);
        app.storage.clearFiles();
      } else if (choice == 'both' && mounted) {
        final ok = await showConfirmDialog(
          context: context,
          title: s.isId
              ? 'Hapus dari ponsel dan Drive?'
              : 'Delete from phone and Drive?',
          message: s.isId
              ? '${s.pluralFile(files.length)} akan dihapus dari ponsel ini dan dipindahkan ke Sampah Drive selama 30 hari.'
              : '${s.pluralFile(files.length)} will be removed from this phone. Everything in the PDF Bro folder in your Drive goes to Drive\'s Trash for 30 days.',
          confirmLabel: s.deleteAllBtn,
          danger: true,
          requireTyping: 'confirm',
        );
        if (ok) {
          setState(() => _wiping = true);
          try {
            await app.backup.deleteEverything();
          } catch (_) {}
          if (mounted) setState(() => _wiping = false);
        }
      }
      return;
    }

    final ok = await showConfirmDialog(
      context: context,
      title: s.deleteAllConfirmTitle,
      message: s.isId
          ? '${s.pluralFile(files.length)} yang dibuat di PDF Bro akan dihapus. PDF asli yang Anda pilih tidak tersentuh.'
          : '${s.pluralFile(files.length)} made in PDF Bro will be removed. The PDFs you picked as input are not touched.',
      confirmLabel: s.deleteAllBtn,
      danger: true,
      requireTyping: 'confirm',
    );
    if (ok) {
      app.storage.clearFiles();
    }
  }
}

class _Lead extends StatelessWidget {
  const _Lead(this.glyph, {this.danger = false});
  final IconData glyph;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return SizedBox(
      width: 28,
      height: 28,
      child: Center(
        child: MdiIcon(glyph, size: 20, color: danger ? p.accent : p.sub),
      ),
    );
  }
}

class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.current, required this.onSelect});

  final ThemePref current;
  final ValueChanged<ThemePref> onSelect;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);
    final items = [
      (ThemePref.system, s.themeSystem),
      (ThemePref.light, s.themeLight),
      (ThemePref.dark, s.themeDark),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Builder(
              builder: (_) {
                final (pref, label) = items[i];
                final on = current == pref;
                return TapScale(
                  onTap: () => onSelect(pref),
                  scaleTo: 0.95,
                  semanticLabel: label,
                  child: Column(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        height: 88,
                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(AppRadius.control),
                          border: Border.all(
                            color: on ? p.accent : p.lineStrong,
                            width: on ? 2.5 : 1.0,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: pref == ThemePref.system
                            ? const Row(
                                children: [
                                  Expanded(child: _MiniPreview(lightPalette)),
                                  Expanded(child: _MiniPreview(darkPalette)),
                                ],
                              )
                            : _MiniPreview(
                                pref == ThemePref.light
                                    ? lightPalette
                                    : darkPalette,
                              ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        label,
                        style: (on ? AppType.bold : AppType.small).copyWith(
                          fontSize: AppType.small.fontSize,
                          color: on ? p.ink : p.sub,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _MiniPreview extends StatelessWidget {
  const _MiniPreview(this.palette);
  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: palette.bg,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FractionallySizedBox(
            widthFactor: 0.65,
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: palette.ink,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: palette.hero,
                ),
                borderRadius: BorderRadius.circular(5),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Center(
            child: FractionallySizedBox(
              widthFactor: 0.8,
              child: Container(
                height: 7,
                decoration: BoxDecoration(
                  color: palette.panel,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
