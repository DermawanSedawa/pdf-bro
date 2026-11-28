import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/pdf_engine.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../tools/tool_catalog.dart';
import '../ui/art.dart';
import '../ui/kit.dart';
import 'page_editors.dart';

const _customEditors = {
  'organize',
  'workflow',
  'watermark',
  'redact',
  'crop',
  'fillSign',
  'metadata',
};

const _editorTitles = {
  'organize': 'Arrange pages',
  'workflow': 'Add steps',
  'redact': 'Mark what to black out',
  'crop': 'Crop or resize',
  'fillSign': 'Fill in and sign',
  'watermark': 'Options',
  'metadata': 'Details',
};

class ToolScreen extends StatefulWidget {
  const ToolScreen({
    super.key,
    required this.toolId,
    this.resume = false,
    required this.onOpenViewer,
  });

  final String toolId;
  final bool resume;
  final void Function(String path, String name) onOpenViewer;

  @override
  State<ToolScreen> createState() => _ToolScreenState();
}

class _ToolScreenState extends State<ToolScreen> {
  late PdfTool _tool;
  List<PickedFile> _files = [];
  Map<String, dynamic> _opts = {};
  bool _busy = false;
  bool _previewing = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _tool = toolById(widget.toolId) ?? allTools.first;
    _opts = defaultOpts(_tool.opts);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeRestoreDraft());
  }

  void _maybeRestoreDraft() {
    if (!widget.resume) return;
    final app = AppScope.of(context);
    final draft = app.drafts.current;
    if (draft != null && draft.tool == _tool.id) {
      setState(() {
        _files = draft.files;
        _opts = {..._opts, ...draft.opts};
      });
    }
  }

  void _persistDraft() {
    final app = AppScope.of(context);
    if (_files.isEmpty) {
      app.drafts.set(null);
    } else {
      app.drafts.set(
        ToolDraft(tool: _tool.id, files: _files, opts: _opts),
      );
    }
  }

  String _stripPdf(String name) =>
      name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), '');

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);
    final multi = _tool.input == ToolInput.pdfs;
    final minFiles = _tool.min ?? (multi ? 2 : 1);
    final hasCustomEditor = _customEditors.contains(_tool.id);

    return AnimatedBuilder(
      animation: app.pins,
      builder: (context, _) {
        final pinned = app.pins.ids.contains(_tool.id);
        return Scaffold(
          backgroundColor: p.bg,
          body: AppScreen(
            bottomRoom: 28,
            children: [
              BackBar(
                s.tools,
                onBack: () => Navigator.of(context).pop(),
                trailing: IconBtn(
                  pinned ? MdiIcons.pin : MdiIcons.pinOutline,
                  size: 21,
                  color: pinned ? p.accent : p.sub,
                  label: s.pinned,
                  onTap: () => app.pins.toggle(_tool.id),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ArtTile(_tool.id, size: 64),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.toolTitle(_tool.id, _tool.title),
                          style: AppType.title.copyWith(color: p.ink),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s.toolDesc(_tool.id, _tool.desc),
                          style: AppType.small.copyWith(color: p.sub),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              StepHead(
                1,
                multi ? s.pickPdfs : s.pickPdf,
              ),
              if (_files.isNotEmpty) ...[
                AppGroup(
                  children: [
                    for (var i = 0; i < _files.length; i++)
                      AppListRow(
                        title: stem(_files[i].name),
                        first: i == 0,
                        lead: const DocGlyph(),
                        subtitle: fmtSize(_files[i].size),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (multi && i > 0)
                              IconBtn(
                                MdiIcons.chevronUp,
                                size: 18,
                                color: p.sub,
                                onTap: () {
                                  setState(() {
                                    final item = _files.removeAt(i);
                                    _files.insert(i - 1, item);
                                  });
                                  _persistDraft();
                                },
                              ),
                            IconBtn(
                              MdiIcons.close,
                              size: 18,
                              color: p.accent,
                              onTap: () {
                                setState(() => _files.removeAt(i));
                                _persistDraft();
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      _files.isEmpty
                          ? (multi ? s.choosePdfs : s.choosePdf)
                          : (multi ? s.addMorePdfs : s.changePdf),
                      icon: MdiIcons.paperclip,
                      kind: BtnKind.secondary,
                      height: 46,
                      onTap: () => _pickFromDevice(app, multi),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton(
                      s.fromFiles,
                      icon: MdiIcons.folderOutline,
                      kind: BtnKind.secondary,
                      height: 46,
                      onTap: () => _pickFromSaved(app, multi),
                    ),
                  ),
                ],
              ),
              if (hasCustomEditor || _tool.opts.isNotEmpty) ...[
                StepHead(
                  2,
                  _editorTitles[_tool.id] ?? s.options,
                ),
                if (hasCustomEditor)
                  ToolEditor(
                    toolId: _tool.id,
                    props: EditorProps(
                      file: _files.firstOrNull,
                      value: _opts,
                      onUpdate: (fn) {
                        setState(() => _opts = fn(_opts));
                        _persistDraft();
                      },
                      onError: (msg) => setState(() => _error = msg),
                    ),
                  )
                else
                  OptionsPanel(
                    defs: _tool.opts,
                    value: _opts,
                    onChanged: (next) {
                      setState(() => _opts = next);
                      _persistDraft();
                    },
                  ),
              ],
              StepHead(
                (hasCustomEditor || _tool.opts.isNotEmpty) ? 3 : 2,
                s.finish,
              ),
              if (_error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(AppRadius.control),
                    ),
                    child: Text(
                      _error,
                      style: AppType.small.copyWith(color: p.accentInk),
                    ),
                  ),
                ),
              if (!_tool.noPreview) ...[
                AppButton(
                  _previewing ? s.buildingPreview : s.previewResult,
                  icon: MdiIcons.eyeOutline,
                  kind: BtnKind.secondary,
                  busy: _previewing,
                  enabled: _files.length >= minFiles && !_busy,
                  onTap: () => _run(app, preview: true),
                ),
                const SizedBox(height: 10),
              ],
              AppButton(
                _busy ? _tool.doing : s.toolCta(_tool.id, _tool.cta),
                kind: BtnKind.primary,
                busy: _busy,
                enabled: _files.length >= minFiles && !_previewing,
                onTap: () => _run(app, preview: false),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickFromDevice(AppState app, bool multi) async {
    final picked = await app.storage.pickPdfs(multi: multi);
    if (picked.isEmpty) return;
    if (_tool.id == 'unlock' && picked.length == 1) {
      final ok = await _ensureUnlockPasswordIfNeeded(picked.first);
      if (!ok) return;
    }
    setState(() {
      _error = '';
      _files = multi ? [..._files, ...picked] : [picked.first];
    });
    _persistDraft();
  }

  Future<void> _pickFromSaved(AppState app, bool multi) async {
    final p = AppPalette.of(context);
    final saved = app.storage
        .listAllFiles()
        .where((f) => f.name.toLowerCase().endsWith('.pdf'))
        .toList();
    if (saved.isEmpty) {
      setState(() => _error = 'No saved PDFs in Files yet.');
      return;
    }
    final chosen = await showModalBottomSheet<List<SavedFile>>(
      context: context,
      backgroundColor: p.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final selected = <String>{};
        return PaletteScope(
          palette: p,
          child: StatefulBuilder(
            builder: (ctx, setLocal) => DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.65,
              builder: (_, scroll) => Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            multi ? 'Select saved PDFs' : 'Select a saved PDF',
                            style: AppType.bold.copyWith(
                              fontSize: 17,
                              color: p.ink,
                            ),
                          ),
                        ),
                        if (multi && selected.isNotEmpty)
                          TapScale(
                            onTap: () => Navigator.of(ctx).pop(
                              saved
                                  .where((f) => selected.contains(f.path))
                                  .toList(),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Text(
                                'Add (${selected.length})',
                                style: AppType.bold.copyWith(color: p.accent),
                              ),
                            ),
                          ),
                        IconBtn(
                          MdiIcons.close,
                          onTap: () => Navigator.of(ctx).pop(),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      controller: scroll,
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                      itemCount: saved.length,
                      itemBuilder: (_, i) {
                        final f = saved[i];
                        final isOn = selected.contains(f.path);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: AppGroup(
                            children: [
                              AppListRow(
                                title: stem(f.name),
                                first: true,
                                lead: const DocGlyph(),
                                subtitle: fmtSize(f.size),
                                trailing: multi
                                    ? MdiIcon(
                                        isOn
                                            ? MdiIcons.checkboxMarked
                                            : MdiIcons.checkboxBlankOutline,
                                        color: isOn ? p.accent : p.faint,
                                      )
                                    : null,
                                onTap: () {
                                  if (!multi) {
                                    Navigator.of(ctx).pop([f]);
                                  } else {
                                    setLocal(() {
                                      if (isOn) {
                                        selected.remove(f.path);
                                      } else {
                                        selected.add(f.path);
                                      }
                                    });
                                  }
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (chosen == null || chosen.isEmpty) return;
    final picked = chosen
        .map((f) => PickedFile(name: f.name, path: f.path, size: f.size))
        .toList();
    if (_tool.id == 'unlock' && picked.length == 1) {
      final ok = await _ensureUnlockPasswordIfNeeded(picked.first);
      if (!ok) return;
    }
    setState(() {
      _error = '';
      _files = multi ? [..._files, ...picked] : [picked.first];
    });
    _persistDraft();
  }

  Future<bool> _ensureUnlockPasswordIfNeeded(PickedFile f) async {
    try {
      final bytes = await File(f.path).readAsBytes();
      loadPdf(bytes).dispose();
      return true;
    } catch (_) {
      if (!mounted) return false;
      final pw = await showPromptDialog(
        context: context,
        title: 'Enter PDF password',
        subtitle: 'Type the password currently locking ${f.name}',
        hint: 'Password',
        confirmLabel: 'Unlock',
        obscureText: true,
      );
      if (pw == null || pw.isEmpty) return false;
      setState(() => _opts = {..._opts, 'unlockPassword': pw});
      return true;
    }
  }

  Future<void> _run(AppState app, {required bool preview}) async {
    setState(() {
      _error = '';
      if (preview) {
        _previewing = true;
      } else {
        _busy = true;
      }
    });

    try {
      final inputs = <NamedBytes>[];
      for (final pf in _files) {
        final f = File(pf.path);
        if (!await f.exists()) {
          fail('Could not find "${pf.name}". Please pick it again.');
        }
        inputs.add(NamedBytes(pf.name, await f.readAsBytes()));
      }
      final outputs = await _tool.run(inputs, _opts);
      if (!mounted) return;

      if (preview) {
        final first = outputs.first;
        final tmp = app.storage.saveTemp('${first.name}.${first.ext}', first.bytes);
        widget.onOpenViewer(tmp.path, '${first.name}.${first.ext}');
      } else {
        final baseStem = _stripPdf(_files.first.name);
        final saved = <SavedFile>[];
        for (final out in outputs) {
          final fileBase = out.full ? out.name : '$baseStem-${out.name}';
          saved.add(app.storage.saveBytes(fileBase, out.ext, out.bytes));
        }
        app.drafts.set(null);
        await _showResultsSheet(app, saved);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is UserError ? e.message : e.toString();
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _previewing = false;
        });
      }
    }
  }

  Future<void> _showResultsSheet(AppState app, List<SavedFile> saved) async {
    final p = AppPalette.of(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => PaletteScope(
        palette: p,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: MdiIcon(
                        MdiIcons.check,
                        size: 20,
                        color: p.accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        saved.length == 1
                            ? 'Saved to Files'
                            : 'Saved ${saved.length} files',
                        style: AppType.bold.copyWith(
                          fontSize: 17,
                          color: p.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                AppGroup(
                  children: [
                    for (var i = 0; i < saved.take(5).length; i++)
                      Builder(
                        builder: (_) {
                          final f = saved[i];
                          final isPdf = f.name.toLowerCase().endsWith('.pdf');
                          return AppListRow(
                            title: stem(f.name),
                            first: i == 0,
                            lead: DocGlyph(kind: kindOf(f.name)),
                            subtitle: fmtSize(f.size),
                            onTap: isPdf
                                ? () {
                                    Navigator.of(ctx).pop();
                                    widget.onOpenViewer(f.path, f.name);
                                  }
                                : null,
                            trailing: IconBtn(
                              MdiIcons.shareVariantOutline,
                              size: 18,
                              color: p.sub,
                              onTap: () => app.storage.shareFile(f.path, f.name),
                            ),
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        'Done',
                        kind: BtnKind.secondary,
                        height: 46,
                        onTap: () => Navigator.of(ctx).pop(),
                      ),
                    ),
                    if (saved.length == 1 &&
                        saved.first.name.toLowerCase().endsWith('.pdf')) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          'Open PDF',
                          height: 46,
                          onTap: () {
                            Navigator.of(ctx).pop();
                            widget.onOpenViewer(
                              saved.first.path,
                              saved.first.name,
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
