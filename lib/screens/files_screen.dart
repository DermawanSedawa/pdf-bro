import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/pdf_engine.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../ui/art.dart';
import '../ui/kit.dart';

enum _FileFilter { all, pdf, zip, recent }

enum _Place { saved, drive }

class FilesScreen extends StatefulWidget {
  const FilesScreen({
    super.key,
    required this.bottomRoom,
    required this.onOpenViewer,
  });

  final double bottomRoom;
  final void Function(String path, String name) onOpenViewer;

  @override
  State<FilesScreen> createState() => _FilesScreenState();
}

class _FilesScreenState extends State<FilesScreen> {
  String? _folderPath;
  String? _driveFolder;
  _Place _place = _Place.saved;
  _FileFilter _filter = _FileFilter.all;
  String _query = '';
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = AppScope.of(context);
      if (app.backup.state.enabled) {
        app.backup.syncNow();
      }
    });
  }

  String _filterLabel(AppStrings s, _FileFilter f) => switch (f) {
        _FileFilter.all => s.all,
        _FileFilter.pdf => 'PDF',
        _FileFilter.zip => 'ZIP',
        _FileFilter.recent => s.recent,
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pTheme = AppPalette.of(context);
    final s = AppStrings.of(context);

    return AnimatedBuilder(
      animation: Listenable.merge([app.storage, app.backup]),
      builder: (context, _) {
        final folders = app.storage
            .listFolders()
            .map((f) => (f, app.storage.listFiles(f.path).length))
            .toList();
        final currentFolder = _folderPath == null
            ? null
            : folders
                .where((e) => e.$1.path == _folderPath)
                .map((e) => e.$1)
                .firstOrNull;
        final files = app.storage.listFiles(_folderPath);
        final all = app.storage.listAllFiles();

        final needle = _query.trim().toLowerCase();
        final filtered = files.where((f) {
          final lower = f.name.toLowerCase();
          final matchesFilter = switch (_filter) {
            _FileFilter.pdf => lower.endsWith('.pdf'),
            _FileFilter.zip => lower.endsWith('.zip'),
            _FileFilter.recent =>
                DateTime.now().millisecondsSinceEpoch - f.modified <
                    7 * 86400000,
            _FileFilter.all => true,
          };
          final matchesQuery = needle.isEmpty || lower.contains(needle);
          return matchesFilter && matchesQuery;
        }).toList();

        final filteredBytes = filtered.fold<int>(0, (sum, f) => sum + f.size);
        final allBytes = all.fold<int>(0, (sum, f) => sum + f.size);
        final subtitle = switch (true) {
          _ when _place == _Place.drive =>
            app.backup.state.enabled
                ? (app.backup.state.email ?? s.googleDrive)
                : s.turnOnInSettings,
          _ when needle.isNotEmpty || _filter != _FileFilter.all =>
            filtered.isNotEmpty
                ? '${s.pluralFile(filtered.length)} · ${fmtSize(filteredBytes)}'
                : s.noMatchingFiles,
          _ when currentFolder != null =>
            files.isNotEmpty
                ? '${s.pluralFile(files.length)} · ${fmtSize(filteredBytes)}'
                : s.emptyFolder,
          _ when all.isNotEmpty && folders.isNotEmpty => s.isId
              ? '${s.pluralFile(all.length)} di ${s.pluralFolder(folders.length)} · ${fmtSize(allBytes)}'
              : '${s.pluralFile(all.length)} across ${s.pluralFolder(folders.length)} · ${fmtSize(allBytes)} on this phone',
          _ when all.isNotEmpty =>
            '${s.pluralFile(all.length)} · ${fmtSize(allBytes)}',
          _ when folders.isNotEmpty => s.pluralFolder(folders.length),
          _ => null,
        };

        final inSubfolder =
            _place == _Place.drive ? _driveFolder != null : currentFolder != null;

        return AppScreen(
          bottomRoom: widget.bottomRoom,
          children: [
            if (inSubfolder)
              BackBar(
                _place == _Place.drive ? s.googleDrive : s.files,
                onBack: () => setState(() {
                  _folderPath = null;
                  _driveFolder = null;
                  _query = '';
                  _filter = _FileFilter.all;
                }),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: LargeTitle(
                    _place == _Place.drive
                        ? (_driveFolder ?? s.googleDrive)
                        : (currentFolder?.name ?? s.files),
                    subtitle: subtitle,
                  ),
                ),
                if (_place == _Place.saved && !inSubfolder)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: IconBtn(
                      MdiIcons.folderPlusOutline,
                      size: 24,
                      color: pTheme.ink,
                      label: s.newFolder,
                      onTap: () => _createFolder(app, s),
                    ),
                  ),
              ],
            ),
            if (!inSubfolder)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Row(
                  children: [
                    AppChip(
                      s.onPhone,
                      selected: _place == _Place.saved,
                      onTap: () => setState(() {
                        _place = _Place.saved;
                        _driveFolder = null;
                      }),
                    ),
                    const SizedBox(width: 8),
                    AppChip(
                      s.googleDrive,
                      selected: _place == _Place.drive,
                      onTap: () {
                        setState(() {
                          _place = _Place.drive;
                          _folderPath = null;
                        });
                        if (app.backup.state.enabled) {
                          app.backup.syncNow();
                        }
                      },
                    ),
                  ],
                ),
              ),
            SearchField(
              value: _query,
              onChanged: (v) => setState(() => _query = v),
              placeholder: s.searchFilesHint,
            ),
            if (_place == _Place.saved) ...[
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in _FileFilter.values) ...[
                        AppChip(
                          _filterLabel(s, f),
                          selected: _filter == f,
                          onTap: () => setState(() => _filter = f),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
              ),
              if (currentFolder == null && folders.isNotEmpty && needle.isEmpty) ...[
                GroupLabel(s.foldersLabel),
                AppGroup(
                  children: [
                    for (var i = 0; i < folders.length; i++)
                      Builder(
                        builder: (_) {
                          final (folder, count) = folders[i];
                          return AppListRow(
                            title: folder.name,
                            first: i == 0,
                            lead: const FolderGlyph(),
                            value: s.pluralFile(count),
                            chevron: true,
                            onTap: () =>
                                setState(() => _folderPath = folder.path),
                            trailing: IconBtn(
                              MdiIcons.dotsVertical,
                              size: 19,
                              color: pTheme.sub,
                              label: s.foldersLabel,
                              onTap: () =>
                                  _showFolderMenu(app, s, folder, count),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Column(
                    children: [
                      const ArtTile('files', size: 68),
                      const SizedBox(height: 16),
                      Text(
                        needle.isNotEmpty || _filter != _FileFilter.all
                            ? s.noFilesMatchFilter
                            : s.noSavedFilesYet,
                        style: AppType.bold.copyWith(color: pTheme.ink),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.noSavedFilesDesc,
                        textAlign: TextAlign.center,
                        style: AppType.small.copyWith(color: pTheme.sub),
                      ),
                    ],
                  ),
                )
              else
                ...groupByDay(filtered, (f) => f.modified).map((group) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GroupLabel(group.key),
                      AppGroup(
                        children: [
                          for (var i = 0; i < group.value.length; i++)
                            Builder(
                              builder: (_) {
                                final f = group.value[i];
                                return AppListRow(
                                  title: stem(f.name),
                                  first: i == 0,
                                  lead: DocGlyph(kind: kindOf(f.name)),
                                  subtitle:
                                      '${fmtSize(f.size)} · ${fmtDate(f.modified)}',
                                  onTap: () => _openFile(app, f),
                                  onLongPress: () =>
                                      _showFileMenu(app, s, f, folders),
                                  trailing: IconBtn(
                                    MdiIcons.dotsVertical,
                                    size: 19,
                                    color: pTheme.sub,
                                    label: s.options,
                                    onTap: () =>
                                        _showFileMenu(app, s, f, folders),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ],
                  );
                }),
            ] else
              _buildDriveBody(app, pTheme, s, needle),
          ],
        );
      },
    );
  }

  Widget _buildDriveBody(
    AppState app,
    AppPalette pTheme,
    AppStrings s,
    String needle,
  ) {
    final bState = app.backup.state;
    if (!bState.enabled) {
      return Padding(
        padding: const EdgeInsets.only(top: 44),
        child: Column(
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: pTheme.sunken,
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              alignment: Alignment.center,
              child: MdiIcon(MdiIcons.googleDrive, size: 32, color: pTheme.accent),
            ),
            const SizedBox(height: 16),
            Text(
              s.driveSyncOff,
              style: AppType.bold.copyWith(color: pTheme.ink),
            ),
            const SizedBox(height: 6),
            Text(
              s.driveSyncOffDesc,
              textAlign: TextAlign.center,
              style: AppType.small.copyWith(color: pTheme.sub),
            ),
            const SizedBox(height: 18),
            AppButton(
              s.openSettings,
              onTap: () => app.setTab(AppTab.settings),
            ),
          ],
        ),
      );
    }

    final listing = app.backup.listing;
    if (listing == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 44),
        child: Center(
          child: Column(
            children: [
              if (app.backup.syncing)
                CircularProgressIndicator(color: pTheme.accent)
              else
                AppButton(
                  s.refreshDrive,
                  icon: MdiIcons.sync,
                  onTap: () => app.backup.syncNow(),
                ),
              if (bState.error != null) ...[
                const SizedBox(height: 12),
                Text(
                  bState.error!,
                  textAlign: TextAlign.center,
                  style: AppType.small.copyWith(color: pTheme.accent),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final visibleFiles = listing.files
        .where((f) =>
            (_driveFolder == null ? f.folder.isEmpty : f.folder == _driveFolder) &&
            (needle.isEmpty || f.name.toLowerCase().contains(needle)))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_driveFolder == null && listing.folders.isNotEmpty && needle.isEmpty) ...[
          GroupLabel(s.driveFolders),
          AppGroup(
            children: [
              for (var i = 0; i < listing.folders.length; i++)
                AppListRow(
                  title: listing.folders[i],
                  first: i == 0,
                  lead: const FolderGlyph(),
                  chevron: true,
                  onTap: () =>
                      setState(() => _driveFolder = listing.folders[i]),
                ),
            ],
          ),
        ],
        GroupLabel(s.filesInDrive),
        if (visibleFiles.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              s.noSavedFilesYet,
              textAlign: TextAlign.center,
              style: AppType.small.copyWith(color: pTheme.sub),
            ),
          )
        else
          AppGroup(
            children: [
              for (var i = 0; i < visibleFiles.length; i++)
                Builder(
                  builder: (_) {
                    final df = visibleFiles[i];
                    return AppListRow(
                      title: stem(df.name),
                      first: i == 0,
                      lead: DocGlyph(kind: kindOf(df.name)),
                      subtitle: '${fmtSize(df.size)} · ${fmtDate(df.modified)}',
                      onTap: () async {
                        final saved = await app.backup.downloadDriveFile(df);
                        if (mounted) widget.onOpenViewer(saved.path, saved.name);
                      },
                      trailing: IconBtn(
                        MdiIcons.downloadOutline,
                        size: 19,
                        color: pTheme.accent,
                        label: df.name,
                        onTap: () async {
                          await app.backup.downloadDriveFile(df);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('${df.name} ${s.synced}')),
                            );
                          }
                        },
                      ),
                    );
                  },
                ),
            ],
          ),
      ],
    );
  }

  void _openFile(AppState app, SavedFile f) {
    if (f.name.toLowerCase().endsWith('.pdf')) {
      widget.onOpenViewer(f.path, f.name);
    } else {
      app.storage.shareFile(f.path, f.name);
    }
  }

  Future<void> _createFolder(AppState app, AppStrings s) async {
    final name = await showPromptDialog(
      context: context,
      title: s.newFolder,
      subtitle: s.newFolderSub,
      hint: s.folderName,
      confirmLabel: s.create,
    );
    if (name != null && name.trim().isNotEmpty) {
      app.storage.createFolder(name);
    }
  }

  Future<void> _showFolderMenu(
    AppState app,
    AppStrings s,
    AppFolder folder,
    int count,
  ) async {
    final pTheme = AppPalette.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: pTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StringsScope(
        strings: s,
        child: PaletteScope(
          palette: pTheme,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    folder.name,
                    style: AppType.bold.copyWith(fontSize: 17, color: pTheme.ink),
                  ),
                  const SizedBox(height: 12),
                  AppGroup(
                    children: [
                      AppListRow(
                        title: s.renameFolder,
                        first: true,
                        lead: MdiIcon(MdiIcons.pencilOutline, color: pTheme.sub),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          final next = await showPromptDialog(
                            context: context,
                            title: s.renameFolder,
                            hint: s.folderName,
                            initialValue: folder.name,
                            confirmLabel: s.rename,
                          );
                          if (next != null && next.trim().isNotEmpty) {
                            app.storage.renameFolder(folder.path, next);
                          }
                        },
                      ),
                      AppListRow(
                        title: s.delete,
                        danger: true,
                        lead: MdiIcon(
                          MdiIcons.trashCanOutline,
                          color: pTheme.accent,
                        ),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          final ok = await showConfirmDialog(
                            context: context,
                            title: '${s.delete} "${folder.name}"?',
                            message: count > 0
                                ? '${s.pluralFile(count)} inside will also be deleted.'
                                : s.emptyFolder,
                            confirmLabel: s.delete,
                            danger: true,
                          );
                          if (ok) {
                            app.storage.removeFolder(folder.path);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showFileMenu(
    AppState app,
    AppStrings s,
    SavedFile file,
    List<(AppFolder, int)> folders,
  ) async {
    final pTheme = AppPalette.of(context);
    final isPdf = file.name.toLowerCase().endsWith('.pdf');
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: pTheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StringsScope(
        strings: s,
        child: PaletteScope(
          palette: pTheme,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    file.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bold.copyWith(fontSize: 16, color: pTheme.ink),
                  ),
                  Text(
                    '${fmtSize(file.size)} · ${fmtDate(file.modified)}',
                    style: AppType.small.copyWith(color: pTheme.sub),
                  ),
                  const SizedBox(height: 14),
                  AppGroup(
                    children: [
                      AppListRow(
                        title: isPdf ? s.openInViewer : s.share,
                        first: true,
                        lead: MdiIcon(
                          isPdf
                              ? MdiIcons.eyeOutline
                              : MdiIcons.shareVariantOutline,
                          color: pTheme.sub,
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _openFile(app, file);
                        },
                      ),
                      AppListRow(
                        title: s.share,
                        lead: MdiIcon(
                          MdiIcons.shareVariantOutline,
                          color: pTheme.sub,
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          app.storage.shareFile(file.path, file.name);
                        },
                      ),
                      AppListRow(
                        title: s.rename,
                        lead: MdiIcon(MdiIcons.pencilOutline, color: pTheme.sub),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          final next = await showPromptDialog(
                            context: context,
                            title: s.renameFile,
                            hint: s.fileNameHint,
                            initialValue: stem(file.name),
                            confirmLabel: s.rename,
                          );
                          if (next != null && next.trim().isNotEmpty) {
                            app.storage.renameFile(file, next);
                          }
                        },
                      ),
                      if (folders.isNotEmpty || _folderPath != null)
                        AppListRow(
                          title: s.moveToFolder,
                          lead: MdiIcon(
                            MdiIcons.folderMoveOutline,
                            color: pTheme.sub,
                          ),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            _showMoveSheet(app, s, file, folders);
                          },
                        ),
                      if (isPdf) ...[
                        AppListRow(
                          title: _exporting ? s.exporting : s.saveAsWord,
                          lead: MdiIcon(
                            MdiIcons.fileWordOutline,
                            color: pTheme.sub,
                          ),
                          onTap: () async {
                            Navigator.of(ctx).pop();
                            await _exportFile(app, file, toWord: true);
                          },
                        ),
                        AppListRow(
                          title: s.saveAsJpeg,
                          lead: MdiIcon(
                            MdiIcons.fileImageOutline,
                            color: pTheme.sub,
                          ),
                          onTap: () async {
                            Navigator.of(ctx).pop();
                            await _exportFile(app, file, toWord: false);
                          },
                        ),
                      ],
                      AppListRow(
                        title: s.delete,
                        danger: true,
                        lead: MdiIcon(
                          MdiIcons.trashCanOutline,
                          color: pTheme.accent,
                        ),
                        onTap: () async {
                          Navigator.of(ctx).pop();
                          final ok = await showConfirmDialog(
                            context: context,
                            title: s.deleteFileTitle,
                            message: s.deleteFileMsg(file.name),
                            confirmLabel: s.delete,
                            danger: true,
                          );
                          if (ok) app.storage.removeFile(file.path);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showMoveSheet(
    AppState app,
    AppStrings s,
    SavedFile file,
    List<(AppFolder, int)> folders,
  ) async {
    final pTheme = AppPalette.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: pTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StringsScope(
        strings: s,
        child: PaletteScope(
          palette: pTheme,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${s.moveToFolder}: ${file.name}',
                    style: AppType.bold.copyWith(color: pTheme.ink),
                  ),
                  const SizedBox(height: 12),
                  AppGroup(
                    children: [
                      if (_folderPath != null)
                        AppListRow(
                          title: s.mainFilesFolder,
                          first: true,
                          lead: const FolderGlyph(),
                          onTap: () {
                            Navigator.of(ctx).pop();
                            app.storage.moveFileToRoot(file.path);
                          },
                        ),
                      for (var i = 0; i < folders.length; i++)
                        if (folders[i].$1.path != _folderPath)
                          AppListRow(
                            title: folders[i].$1.name,
                            first: i == 0 && _folderPath == null,
                            lead: const FolderGlyph(),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              app.storage.moveFile(
                                file.path,
                                folders[i].$1.path,
                              );
                            },
                          ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _exportFile(
    AppState app,
    SavedFile file, {
    required bool toWord,
  }) async {
    setState(() => _exporting = true);
    try {
      final bytes = await File(file.path).readAsBytes();
      final outBytes = toWord ? pdfToDocx(bytes) : await pdfToJpeg(bytes);
      final dir = File(file.path).parent.path;
      final saved = app.storage.saveBytes(
        stem(file.name),
        toWord ? 'docx' : 'jpg',
        outBytes,
        folder: dir,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(saved.name)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e is UserError ? e.message : e.toString()),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
