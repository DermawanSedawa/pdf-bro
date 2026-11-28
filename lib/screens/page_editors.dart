import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageByteFormat, PictureRecorder;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../services/pdf_engine.dart';
import '../services/pdf_rasterizer.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../tools/tool_catalog.dart';
import '../ui/art.dart';
import '../ui/kit.dart';

/// Shared dynamic options renderer used by ToolScreen and WorkflowEditor.
class OptionsPanel extends StatelessWidget {
  const OptionsPanel({
    super.key,
    required this.defs,
    required this.value,
    required this.onChanged,
  });

  final List<OptDef> defs;
  final Map<String, dynamic> value;
  final ValueChanged<Map<String, dynamic>> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final visible = defs
        .where((d) => d.visible == null || d.visible!(value))
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final def in visible) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: switch (def) {
              SegOpt s => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8, left: 2),
                      child: Text(
                        s.label,
                        style: AppType.label.copyWith(color: p.sub),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (k, label) in s.choices)
                          AppChip(
                            label,
                            selected: optStr(value, s.key, s.def) == k,
                            onTap: () => onChanged({...value, s.key: k}),
                          ),
                      ],
                    ),
                  ],
                ),
              TextOpt t => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6, left: 2),
                      child: Text(
                        t.label,
                        style: AppType.label.copyWith(color: p.sub),
                      ),
                    ),
                    TextFormField(
                      key: ValueKey('${t.key}-${value['for'] ?? ''}'),
                      initialValue: optStr(value, t.key, t.def),
                      keyboardType: t.keyboard,
                      obscureText: t.obscure,
                      inputFormatters: t.strip != null
                          ? [FilteringTextInputFormatter.deny(t.strip!)]
                          : null,
                      style: AppType.body.copyWith(color: p.ink),
                      decoration: InputDecoration(
                        hintText: t.placeholder,
                        hintStyle: AppType.body.copyWith(color: p.faint),
                        filled: true,
                        fillColor: p.surface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 13,
                        ),
                        border: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.control),
                          borderSide: BorderSide(color: p.lineStrong),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.control),
                          borderSide: BorderSide(color: p.lineStrong),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius:
                              BorderRadius.circular(AppRadius.control),
                          borderSide: BorderSide(color: p.accent, width: 1.5),
                        ),
                      ),
                      onChanged: (v) => onChanged({...value, t.key: v}),
                    ),
                  ],
                ),
              ToggleOpt b => AppGroup(
                  children: [
                    AppListRow(
                      title: b.label,
                      first: true,
                      onTap: () => onChanged({
                        ...value,
                        b.key: !optBool(value, b.key, b.def),
                      }),
                      trailing: AppToggle(
                        value: optBool(value, b.key, b.def),
                        onChanged: (v) => onChanged({...value, b.key: v}),
                      ),
                    ),
                  ],
                ),
            },
          ),
        ],
      ],
    );
  }
}

class EditorProps {
  const EditorProps({
    required this.file,
    required this.value,
    required this.onUpdate,
    required this.onError,
  });

  final PickedFile? file;
  final Map<String, dynamic> value;
  final void Function(Map<String, dynamic> Function(Map<String, dynamic>))
      onUpdate;
  final ValueChanged<String> onError;
}

class ToolEditor extends StatelessWidget {
  const ToolEditor({super.key, required this.toolId, required this.props});

  final String toolId;
  final EditorProps props;

  @override
  Widget build(BuildContext context) {
    return switch (toolId) {
      'organize' => _OrganizeEditor(props: props),
      'workflow' => _WorkflowEditor(props: props),
      'watermark' => _WatermarkEditor(props: props),
      'redact' => _RedactEditor(props: props),
      'crop' => _CropEditor(props: props),
      'fillSign' => _FillSignEditor(props: props),
      'metadata' => _DetailsEditor(props: props),
      _ => const SizedBox.shrink(),
    };
  }
}

// ── Details Editor ────────────────────────────────────────────────────────────

const _detailFields = [
  TextOpt('title', 'Title', '', placeholder: 'Untitled'),
  TextOpt('author', 'Author', '', placeholder: 'Your name'),
  TextOpt('subject', 'Subject', '', placeholder: 'What it\'s about'),
  TextOpt('keywords', 'Keywords', '', placeholder: 'invoice, 2026, tax'),
];

class _DetailsEditor extends StatefulWidget {
  const _DetailsEditor({required this.props});
  final EditorProps props;

  @override
  State<_DetailsEditor> createState() => _DetailsEditorState();
}

class _DetailsEditorState extends State<_DetailsEditor> {
  String? _loadedFor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _DetailsEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.props.file?.path != widget.props.file?.path) {
      _load();
    }
  }

  Future<void> _load() async {
    final f = widget.props.file;
    if (f == null || widget.props.value['for'] == f.path || _loadedFor == f.path) {
      return;
    }
    _loadedFor = f.path;
    try {
      final bytes = await File(f.path).readAsBytes();
      final info = readDetails(bytes);
      widget.props.onUpdate((v) => {...v, ...info, 'for': f.path});
    } catch (e) {
      widget.props.onError(
        e is UserError ? e.message : 'Could not read this PDF.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    if (widget.props.file == null) {
      return Text(
        'Choose a PDF to see and change its details.',
        style: AppType.small.copyWith(color: p.sub),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OptionsPanel(
          defs: _detailFields,
          value: widget.props.value,
          onChanged: (next) => widget.props.onUpdate((_) => next),
        ),
        Text(
          'Leave a field empty to remove it.',
          style: AppType.small.copyWith(color: p.sub),
        ),
      ],
    );
  }
}

// ── Watermark Editor ──────────────────────────────────────────────────────────

class _WatermarkEditor extends StatelessWidget {
  const _WatermarkEditor({required this.props});
  final EditorProps props;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final tool = toolById('watermark')!;
    final text = optStr(props.value, 'text', 'CONFIDENTIAL');
    final scale = double.tryParse(optStr(props.value, 'scale', '1')) ?? 1.0;
    final opacity =
        double.tryParse(optStr(props.value, 'opacity', '0.2')) ?? 0.2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OptionsPanel(
          defs: tool.opts,
          value: props.value,
          onChanged: (next) => props.onUpdate((_) => next),
        ),
        Container(
          height: 170,
          decoration: BoxDecoration(
            color: p.page,
            borderRadius: BorderRadius.circular(AppRadius.group),
            border: Border.all(color: p.lineStrong),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(
                    6,
                    (i) => Container(
                      height: 6,
                      width: i.isOdd ? 180 : 220,
                      decoration: BoxDecoration(
                        color: p.line,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ),
              ),
              Transform.rotate(
                angle: -0.58,
                child: Text(
                  winAnsi(text).isEmpty ? 'WATERMARK' : winAnsi(text),
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 22 * scale,
                    color: const Color(0xFFD1452B).withValues(alpha: opacity),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Workflow Editor ───────────────────────────────────────────────────────────

class _WorkflowEditor extends StatelessWidget {
  const _WorkflowEditor({required this.props});
  final EditorProps props;

  List<WorkflowStep> _steps() {
    final raw = (props.value['steps'] as List?) ?? const [];
    return raw
        .map((e) => e is WorkflowStep
            ? e
            : WorkflowStep.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  void _setSteps(List<WorkflowStep> steps) {
    props.onUpdate(
      (v) => {...v, 'steps': steps.map((s) => s.toJson()).toList()},
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final steps = _steps();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (steps.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Chain tools together — e.g. Merge → Add Watermark → Compress.',
              style: AppType.small.copyWith(color: p.sub),
            ),
          )
        else
          for (var i = 0; i < steps.length; i++)
            _WorkflowStepCard(
              index: i,
              total: steps.length,
              step: steps[i],
              onUpdate: (updated) {
                final next = [...steps];
                next[i] = updated;
                _setSteps(next);
              },
              onMoveUp: i > 0
                  ? () {
                      final next = [...steps];
                      final item = next.removeAt(i);
                      next.insert(i - 1, item);
                      _setSteps(next);
                    }
                  : null,
              onRemove: () {
                final next = [...steps]..removeAt(i);
                _setSteps(next);
              },
            ),
        AppButton(
          'Add step',
          icon: MdiIcons.plus,
          kind: BtnKind.secondary,
          onTap: () => _pickStep(context, steps),
        ),
      ],
    );
  }

  Future<void> _pickStep(BuildContext context, List<WorkflowStep> cur) async {
    final p = AppPalette.of(context);
    final candidates = stepTools();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => PaletteScope(
        palette: p,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scroll) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Add workflow step',
                        style: AppType.bold.copyWith(
                          fontSize: 17,
                          color: p.ink,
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
                  itemCount: candidates.length,
                  itemBuilder: (_, idx) {
                    final t = candidates[idx];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: AppGroup(
                        children: [
                          AppListRow(
                            title: t.stepTitle,
                            first: true,
                            lead: ArtTile(t.id, size: 38),
                            subtitle: t.desc,
                            onTap: () {
                              Navigator.of(ctx).pop();
                              final step = WorkflowStep(
                                id: '${DateTime.now().microsecondsSinceEpoch}',
                                op: t.id,
                                opts: defaultOpts(t.stepOpts),
                              );
                              _setSteps([...cur, step]);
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
  }
}

class _WorkflowStepCard extends StatelessWidget {
  const _WorkflowStepCard({
    required this.index,
    required this.total,
    required this.step,
    required this.onUpdate,
    this.onMoveUp,
    required this.onRemove,
  });

  final int index;
  final int total;
  final WorkflowStep step;
  final ValueChanged<WorkflowStep> onUpdate;
  final VoidCallback? onMoveUp;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final tool = toolById(step.op);
    if (tool == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppRadius.group),
        border: Border.all(color: p.lineStrong),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ArtTile(tool.id, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${index + 1}. ${tool.stepTitle}',
                  style: AppType.bold.copyWith(color: p.ink),
                ),
              ),
              if (onMoveUp != null)
                IconBtn(
                  MdiIcons.chevronUp,
                  size: 18,
                  color: p.sub,
                  onTap: onMoveUp!,
                ),
              IconBtn(
                MdiIcons.close,
                size: 18,
                color: p.accent,
                onTap: onRemove,
              ),
            ],
          ),
          if (tool.stepOpts.isNotEmpty) ...[
            const SizedBox(height: 12),
            OptionsPanel(
              defs: tool.stepOpts,
              value: step.opts,
              onChanged: (next) => onUpdate(step.copyWith(opts: next)),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Organize Pages Editor ─────────────────────────────────────────────────────

class _OrganizeEditor extends StatefulWidget {
  const _OrganizeEditor({required this.props});
  final EditorProps props;

  @override
  State<_OrganizeEditor> createState() => _OrganizeEditorState();
}

class _OrganizeEditorState extends State<_OrganizeEditor> {
  List<Uint8List> _thumbs = [];
  bool _loading = false;
  String? _loadedFor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _OrganizeEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.props.file?.path != widget.props.file?.path) {
      _load();
    }
  }

  Future<void> _load() async {
    final f = widget.props.file;
    if (f == null || _loadedFor == f.path) return;
    _loadedFor = f.path;
    setState(() => _loading = true);
    try {
      final bytes = await File(f.path).readAsBytes();
      final thumbs = await PdfRasterizer.renderThumbnails(bytes, maxDim: 240);
      if (!mounted) return;
      final order = List.generate(thumbs.length, (i) => PageOrder(index: i));
      widget.props.onUpdate(
        (v) => {...v, 'order': order.map((o) => o.toJson()).toList()},
      );
      setState(() {
        _thumbs = thumbs;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        widget.props.onError('Could not load page previews.');
      }
    }
  }

  List<PageOrder> _order() {
    final raw = (widget.props.value['order'] as List?) ?? const [];
    return raw
        .map((e) => e is PageOrder
            ? e
            : PageOrder.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  void _setOrder(List<PageOrder> list) {
    widget.props.onUpdate(
      (v) => {...v, 'order': list.map((o) => o.toJson()).toList()},
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    if (widget.props.file == null) {
      return Text(
        'Pick a PDF to reorder, rotate or delete its pages.',
        style: AppType.small.copyWith(color: p.sub),
      );
    }
    if (_loading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: CircularProgressIndicator(color: p.accent),
        ),
      );
    }
    final order = _order();
    if (order.isEmpty) {
      return Text(
        'No pages to display.',
        style: AppType.small.copyWith(color: p.sub),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.72,
      ),
      itemCount: order.length,
      itemBuilder: (_, idx) {
        final item = order[idx];
        final thumb = item.index < _thumbs.length ? _thumbs[item.index] : null;
        return Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(AppRadius.group),
            border: Border.all(color: p.lineStrong),
          ),
          child: Column(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: thumb != null && thumb.isNotEmpty
                      ? Transform.rotate(
                          angle: item.rotate * math.pi / 180,
                          child: Image.memory(thumb, fit: BoxFit.contain),
                        )
                      : Container(
                          color: p.sunken,
                          alignment: Alignment.center,
                          child: Text('Page ${item.index + 1}'),
                        ),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'P.${item.index + 1}',
                    style: AppType.num.copyWith(color: p.sub),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (idx > 0)
                        IconBtn(
                          MdiIcons.chevronLeft,
                          size: 16,
                          color: p.ink,
                          onTap: () {
                            final next = [...order];
                            final moved = next.removeAt(idx);
                            next.insert(idx - 1, moved);
                            _setOrder(next);
                          },
                        ),
                      IconBtn(
                        MdiIcons.rotateRight,
                        size: 16,
                        color: p.ink,
                        onTap: () {
                          final next = [...order];
                          next[idx] = item.copyWith(
                            rotate: (item.rotate + 90) % 360,
                          );
                          _setOrder(next);
                        },
                      ),
                      if (order.length > 1)
                        IconBtn(
                          MdiIcons.deleteOutline,
                          size: 16,
                          color: p.accent,
                          onTap: () {
                            final next = [...order]..removeAt(idx);
                            _setOrder(next);
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ── Shared Single-Page Preview Loader ─────────────────────────────────────────

class _PdfPageCanvas extends StatefulWidget {
  const _PdfPageCanvas({
    required this.file,
    required this.builder,
  });

  final PickedFile file;
  final Widget Function(
    BuildContext context,
    int page,
    int pageCount,
    Uint8List? imageBytes,
    ValueChanged<int> onChangePage,
  ) builder;

  @override
  State<_PdfPageCanvas> createState() => _PdfPageCanvasState();
}

class _PdfPageCanvasState extends State<_PdfPageCanvas> {
  List<Uint8List> _pages = [];
  int _page = 0;
  bool _loading = false;
  String? _loadedFor;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _PdfPageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.file.path != widget.file.path) {
      _load();
    }
  }

  Future<void> _load() async {
    if (_loadedFor == widget.file.path) return;
    _loadedFor = widget.file.path;
    setState(() => _loading = true);
    try {
      final bytes = await File(widget.file.path).readAsBytes();
      final imgs = await PdfRasterizer.renderPagesAsJpeg(
        bytes,
        quality: 80,
        maxSide: 900,
      );
      if (!mounted) return;
      setState(() {
        _pages = imgs.map((e) => e.jpegBytes).toList();
        _page = 0;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    if (_loading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: CircularProgressIndicator(color: p.accent),
        ),
      );
    }
    return widget.builder(
      context,
      _page,
      _pages.length,
      _pages.isNotEmpty && _page < _pages.length ? _pages[_page] : null,
      (next) => setState(() => _page = next.clamp(0, math.max(0, _pages.length - 1))),
    );
  }
}

class _PagePager extends StatelessWidget {
  const _PagePager({
    required this.page,
    required this.count,
    required this.onChange,
  });

  final int page;
  final int count;
  final ValueChanged<int> onChange;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    if (count <= 1) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconBtn(
            MdiIcons.chevronLeft,
            enabled: page > 0,
            onTap: () => onChange(page - 1),
          ),
          Text(
            'Page ${page + 1} of $count',
            style: AppType.label.copyWith(color: p.ink),
          ),
          IconBtn(
            MdiIcons.chevronRight,
            enabled: page + 1 < count,
            onTap: () => onChange(page + 1),
          ),
        ],
      ),
    );
  }
}

// ── Redact Editor ─────────────────────────────────────────────────────────────

class _RedactEditor extends StatefulWidget {
  const _RedactEditor({required this.props});
  final EditorProps props;

  @override
  State<_RedactEditor> createState() => _RedactEditorState();
}

class _RedactEditorState extends State<_RedactEditor> {
  Offset? _dragStart;
  Offset? _dragCur;

  Map<String, List<List<double>>> _boxes() {
    final raw = (widget.props.value['boxes'] as Map?) ?? const {};
    final out = <String, List<List<double>>>{};
    for (final entry in raw.entries) {
      out[entry.key.toString()] = (entry.value as List)
          .map((r) => (r as List).map((n) => (n as num).toDouble()).toList())
          .toList();
    }
    return out;
  }

  void _setBoxes(Map<String, List<List<double>>> boxes) {
    widget.props.onUpdate((v) => {...v, 'boxes': boxes});
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final f = widget.props.file;
    if (f == null) {
      return Text(
        'Pick a PDF, then drag across areas to black out.',
        style: AppType.small.copyWith(color: p.sub),
      );
    }
    return _PdfPageCanvas(
      file: f,
      builder: (context, page, count, bytes, onPage) {
        final boxes = _boxes();
        final pageBoxes = boxes['$page'] ?? const <List<double>>[];
        return Column(
          children: [
            _PagePager(page: page, count: count, onChange: onPage),
            if (bytes != null)
              LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    onPanStart: (d) => setState(() {
                      _dragStart = d.localPosition;
                      _dragCur = d.localPosition;
                    }),
                    onPanUpdate: (d) => setState(() => _dragCur = d.localPosition),
                    onPanEnd: (_) {
                      if (_dragStart != null && _dragCur != null) {
                        final box = context.findRenderObject() as RenderBox?;
                        final sz = box?.size;
                        if (sz != null && sz.width > 0 && sz.height > 0) {
                          final left = math.min(_dragStart!.dx, _dragCur!.dx) / sz.width;
                          final top = math.min(_dragStart!.dy, _dragCur!.dy) / sz.height;
                          final right = math.max(_dragStart!.dx, _dragCur!.dx) / sz.width;
                          final bottom = math.max(_dragStart!.dy, _dragCur!.dy) / sz.height;
                          final w = (right - left).clamp(0.0, 1.0);
                          final h = (bottom - top).clamp(0.0, 1.0);
                          if (w > 0.02 && h > 0.015) {
                            final next = Map<String, List<List<double>>>.from(boxes);
                            next['$page'] = [
                              ...pageBoxes,
                              [left.clamp(0.0, 1.0), top.clamp(0.0, 1.0), w, h],
                            ];
                            _setBoxes(next);
                          }
                        }
                      }
                      setState(() {
                        _dragStart = null;
                        _dragCur = null;
                      });
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: Stack(
                        children: [
                          Image.memory(bytes, fit: BoxFit.contain),
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _BoxesPainter(
                                pageBoxes,
                                _dragStart,
                                _dragCur,
                                p.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${pageBoxes.length} marked on page ${page + 1}',
                  style: AppType.small.copyWith(color: p.sub),
                ),
                if (pageBoxes.isNotEmpty)
                  TapScale(
                    onTap: () {
                      final next = Map<String, List<List<double>>>.from(boxes);
                      final list = [...pageBoxes]..removeLast();
                      if (list.isEmpty) {
                        next.remove('$page');
                      } else {
                        next['$page'] = list;
                      }
                      _setBoxes(next);
                    },
                    child: Text(
                      'Undo last',
                      style: AppType.label.copyWith(color: p.accent),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _BoxesPainter extends CustomPainter {
  _BoxesPainter(this.boxes, this.start, this.cur, this.accent);
  final List<List<double>> boxes;
  final Offset? start;
  final Offset? cur;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = Colors.black.withValues(alpha: 0.85);
    for (final b in boxes) {
      canvas.drawRect(
        Rect.fromLTWH(
          b[0] * size.width,
          b[1] * size.height,
          b[2] * size.width,
          b[3] * size.height,
        ),
        fill,
      );
    }
    if (start != null && cur != null) {
      final rect = Rect.fromPoints(start!, cur!);
      canvas.drawRect(rect, Paint()..color = accent.withValues(alpha: 0.4));
      canvas.drawRect(
        rect,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_BoxesPainter old) => true;
}

// ── Crop & Resize Editor ──────────────────────────────────────────────────────

class _CropEditor extends StatefulWidget {
  const _CropEditor({required this.props});
  final EditorProps props;

  @override
  State<_CropEditor> createState() => _CropEditorState();
}

class _CropEditorState extends State<_CropEditor> {
  double _margin = 0.08;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final mode = optStr(widget.props.value, 'mode', 'crop');
    final f = widget.props.file;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OptionsPanel(
          defs: cropOpts,
          value: widget.props.value,
          onChanged: (next) => widget.props.onUpdate((_) => next),
        ),
        if (mode == 'crop' && f != null)
          _PdfPageCanvas(
            file: f,
            builder: (context, page, count, bytes, onPage) {
              final boxes = Map<String, List<double>>.from(
                ((widget.props.value['boxes'] as Map?) ?? const {}).map(
                  (k, v) => MapEntry(
                    k.toString(),
                    (v as List).map((e) => (e as num).toDouble()).toList(),
                  ),
                ),
              );
              final curBox = boxes['$page'] ?? [0.08, 0.08, 0.84, 0.84];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PagePager(page: page, count: count, onChange: onPage),
                  if (bytes != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      child: Stack(
                        children: [
                          Image.memory(bytes, fit: BoxFit.contain),
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _CropOverlayPainter(curBox, p.accent),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    'Trim margin (${(_margin * 100).round()}%)',
                    style: AppType.label.copyWith(color: p.sub),
                  ),
                  Slider(
                    value: _margin,
                    min: 0.0,
                    max: 0.25,
                    activeColor: p.accent,
                    onChanged: (val) {
                      setState(() => _margin = val);
                      final next = Map<String, List<double>>.from(boxes);
                      next['$page'] = [val, val, 1.0 - val * 2, 1.0 - val * 2];
                      widget.props.onUpdate((v) => {...v, 'boxes': next});
                    },
                  ),
                  AppButton(
                    'Apply trim to all pages',
                    kind: BtnKind.secondary,
                    height: 44,
                    onTap: () {
                      final all = <String, List<double>>{};
                      for (var i = 0; i < math.max(1, count); i++) {
                        all['$i'] = [
                          _margin,
                          _margin,
                          1.0 - _margin * 2,
                          1.0 - _margin * 2,
                        ];
                      }
                      widget.props.onUpdate((v) => {...v, 'boxes': all});
                    },
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  _CropOverlayPainter(this.box, this.accent);
  final List<double> box;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      box[0] * size.width,
      box[1] * size.height,
      box[2] * size.width,
      box[3] * size.height,
    );
    final outside = Path()
      ..addRect(Offset.zero & size)
      ..addRect(rect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.45));
    canvas.drawRect(
      rect,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
  }

  @override
  bool shouldRepaint(_CropOverlayPainter old) => true;
}

// ── Fill & Sign Editor ────────────────────────────────────────────────────────

class _FillSignEditor extends StatefulWidget {
  const _FillSignEditor({required this.props});
  final EditorProps props;

  @override
  State<_FillSignEditor> createState() => _FillSignEditorState();
}

class _FillSignEditorState extends State<_FillSignEditor> {
  List<SignItem> _items() {
    final raw = (widget.props.value['items'] as List?) ?? const [];
    return raw
        .map((e) => e is SignItem
            ? e
            : SignItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  void _setItems(List<SignItem> items) {
    widget.props.onUpdate(
      (v) => {...v, 'items': items.map((e) => e.toJson()).toList()},
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final f = widget.props.file;
    if (f == null) {
      return Text(
        'Pick a PDF to add text or a signature.',
        style: AppType.small.copyWith(color: p.sub),
      );
    }

    return _PdfPageCanvas(
      file: f,
      builder: (context, page, count, bytes, onPage) {
        final items = _items();
        final pageItems = items.where((e) => e.page == page).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PagePager(page: page, count: count, onChange: onPage),
            if (bytes != null)
              LayoutBuilder(
                builder: (context, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.control),
                  child: Stack(
                    children: [
                      Image.memory(bytes, fit: BoxFit.contain),
                      for (final item in pageItems)
                        Positioned.fill(
                          child: LayoutBuilder(
                            builder: (_, box) {
                              return Stack(
                                children: [
                                  Positioned(
                                    left: item.x * box.maxWidth,
                                    top: item.y * box.maxHeight,
                                    child: GestureDetector(
                                      onPanUpdate: (d) {
                                        final nx = (item.x + d.delta.dx / box.maxWidth)
                                            .clamp(0.0, 0.85);
                                        final ny = (item.y + d.delta.dy / box.maxHeight)
                                            .clamp(0.0, 0.9);
                                        final next = items
                                            .map((e) => e.id == item.id
                                                ? e.copyWith(x: nx, y: ny)
                                                : e)
                                            .toList();
                                        _setItems(next);
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.78),
                                          border: Border.all(
                                            color: p.accent,
                                            width: 1.2,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: item.kind == 'image'
                                            ? _buildSignaturePreview(item, box)
                                            : Text(
                                                item.text,
                                                style: TextStyle(
                                                  fontFamily: 'Poppins',
                                                  fontSize: item.fontSize,
                                                  color: const Color(0xFF0F172A),
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    'Add text',
                    icon: MdiIcons.formatText,
                    kind: BtnKind.secondary,
                    height: 44,
                    onTap: () => _addText(context, page, items),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    'Draw signature',
                    icon: MdiIcons.drawPen,
                    kind: BtnKind.secondary,
                    height: 44,
                    onTap: () => _drawSignature(context, page, items),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AppButton(
              'Pick signature image',
              icon: MdiIcons.imageOutline,
              kind: BtnKind.secondary,
              height: 44,
              onTap: () => _pickImage(context, page, items),
            ),
            if (pageItems.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Drag items on the page to position them.',
                style: AppType.small.copyWith(color: p.sub),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildSignaturePreview(SignItem item, BoxConstraints box) {
    final images = (widget.props.value['images'] as Map?) ?? const {};
    final bytes = images[item.uri] as Uint8List?;
    if (bytes == null) return const Text('Signature');
    return Image.memory(
      bytes,
      width: item.w * box.maxWidth,
      height: item.h * box.maxHeight,
      fit: BoxFit.contain,
    );
  }

  Future<void> _addText(
    BuildContext context,
    int page,
    List<SignItem> items,
  ) async {
    final text = await showPromptDialog(
      context: context,
      title: 'Add text',
      hint: 'Type text to place on page ${page + 1}',
      confirmLabel: 'Add',
    );
    if (text == null || text.trim().isEmpty) return;
    _setItems([
      ...items,
      SignItem(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        kind: 'text',
        page: page,
        x: 0.15,
        y: 0.25,
        w: 0.4,
        h: 0.06,
        text: text.trim(),
        fontSize: 15,
      ),
    ]);
  }

  Future<void> _pickImage(
    BuildContext context,
    int page,
    List<SignItem> items,
  ) async {
    final app = AppScope.of(context);
    final imgs = await app.storage.pickImages(multi: false);
    if (imgs.isEmpty) return;
    final bytes = await File(imgs.first.path).readAsBytes();
    final key = 'img_${DateTime.now().microsecondsSinceEpoch}';
    widget.props.onUpdate((v) {
      final curImgs = Map<String, dynamic>.from(
        (v['images'] as Map?) ?? const {},
      );
      curImgs[key] = bytes;
      final nextItems = [
        ...items,
        SignItem(
          id: key,
          kind: 'image',
          page: page,
          x: 0.25,
          y: 0.65,
          w: 0.35,
          h: 0.12,
          uri: key,
        ),
      ];
      return {
        ...v,
        'images': curImgs,
        'items': nextItems.map((e) => e.toJson()).toList(),
      };
    });
  }

  Future<void> _drawSignature(
    BuildContext context,
    int page,
    List<SignItem> items,
  ) async {
    final p = AppPalette.of(context);
    final strokes = <List<Offset>>[];
    final bytes = await showDialog<Uint8List>(
      context: context,
      builder: (ctx) => PaletteScope(
        palette: p,
        child: StatefulBuilder(
          builder: (ctx, setLocal) => Dialog(
            backgroundColor: p.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.card),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Draw signature',
                    style: AppType.bold.copyWith(fontSize: 17, color: p.ink),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 180,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.lineStrong),
                    ),
                    child: GestureDetector(
                      onPanStart: (d) =>
                          setLocal(() => strokes.add([d.localPosition])),
                      onPanUpdate: (d) => setLocal(() {
                        if (strokes.isNotEmpty) {
                          strokes.last.add(d.localPosition);
                        }
                      }),
                      child: CustomPaint(
                        painter: _SignaturePadPainter(strokes),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          'Clear',
                          kind: BtnKind.secondary,
                          height: 44,
                          onTap: () => setLocal(() => strokes.clear()),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          'Use',
                          height: 44,
                          enabled: strokes.isNotEmpty,
                          onTap: () async {
                            final png = await _renderSignaturePng(strokes);
                            if (ctx.mounted) Navigator.of(ctx).pop(png);
                          },
                        ),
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
    if (bytes == null) return;
    final key = 'sig_${DateTime.now().microsecondsSinceEpoch}';
    widget.props.onUpdate((v) {
      final curImgs = Map<String, dynamic>.from(
        (v['images'] as Map?) ?? const {},
      );
      curImgs[key] = bytes;
      final nextItems = [
        ...items,
        SignItem(
          id: key,
          kind: 'image',
          page: page,
          x: 0.25,
          y: 0.7,
          w: 0.35,
          h: 0.12,
          uri: key,
        ),
      ];
      return {
        ...v,
        'images': curImgs,
        'items': nextItems.map((e) => e.toJson()).toList(),
      };
    });
  }

  Future<Uint8List> _renderSignaturePng(List<List<Offset>> strokes) async {
    const w = 420.0;
    const h = 180.0;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));
    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length < 2) continue;
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx, s[i].dy);
      }
      canvas.drawPath(path, paint);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(w.toInt(), h.toInt());
    final data = await image.toByteData(format: ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }
}

class _SignaturePadPainter extends CustomPainter {
  _SignaturePadPainter(this.strokes);
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length < 2) continue;
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length; i++) {
        path.lineTo(s[i].dx, s[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SignaturePadPainter old) => true;
}
