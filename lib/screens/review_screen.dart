import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_state.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../services/pdf_engine.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../ui/kit.dart';

enum _EditTool { none, filter, adjust, crop, draw }

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.pages,
    required this.mode,
    required this.onSaved,
  });

  final List<ScannedPage> pages;
  final ScanMode mode;
  final void Function(String path, String name) onSaved;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  int _index = 0;
  _EditTool _activeTool = _EditTool.none;
  bool _saving = false;
  bool _processing = false;

  Color _brushColor = Brand.red;
  final List<(double, double)> _currentStroke = [];
  double _cropMargin = 0.0;

  @override
  void initState() {
    super.initState();
    _renderCurrent();
  }

  ScannedPage get _page => widget.pages[_index];

  Future<void> _renderCurrent() async {
    if (_processing) return;
    setState(() => _processing = true);
    try {
      final raw = await File(_page.sourcePath).readAsBytes();
      final out = processScannedImage(
        raw,
        rotation: _page.rotation,
        filter: _page.filter,
        brightness: _page.brightness,
        contrast: _page.contrast,
        crop: _page.crop,
        strokes: _page.strokes,
      );
      if (mounted) {
        setState(() {
          _page.processedBytes = out;
          _processing = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _savePdf() async {
    if (_saving) return;
    final app = AppScope.of(context);
    setState(() => _saving = true);
    try {
      final imgBytes = <Uint8List>[];
      final paths = <String>[];
      for (final pg in widget.pages) {
        final raw = await File(pg.sourcePath).readAsBytes();
        final processed = pg.processedBytes ??
            processScannedImage(
              raw,
              rotation: pg.rotation,
              filter: pg.filter,
              brightness: pg.brightness,
              contrast: pg.contrast,
              crop: pg.crop,
              strokes: pg.strokes,
            );
        imgBytes.add(processed);
        paths.add(pg.sourcePath);
      }

      final pdfBytes = await imagesToPdf(
        imgBytes,
        searchable: app.scanPrefs.searchable,
        sourcePaths: paths,
      );
      final stamp = DateFormat('yyyy-MM-dd HH-mm').format(DateTime.now());
      final saved = app.storage.saveBytes('Scan $stamp', 'pdf', pdfBytes);
      if (mounted) {
        widget.onSaved(saved.path, saved.name);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: ScanUi.bg,
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12, top + 8, 12, 8),
            child: Row(
              children: [
                IconBtn(
                  MdiIcons.chevronLeft,
                  size: 26,
                  color: ScanUi.text,
                  label: 'Back',
                  onTap: () => Navigator.of(context).pop(),
                ),
                Expanded(
                  child: Text(
                    'Page ${_index + 1} of ${widget.pages.length}',
                    textAlign: TextAlign.center,
                    style: AppType.bold.copyWith(color: ScanUi.text),
                  ),
                ),
                TapScale(
                  onTap: _saving ? null : _savePdf,
                  enabled: !_saving,
                  scaleTo: 0.94,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: ScanUi.accent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: ScanUi.onAccent,
                            ),
                          )
                        : Text(
                            s.savePdf,
                            style: AppType.label.copyWith(
                              color: ScanUi.onAccent,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final bytes = _page.processedBytes;
                    return GestureDetector(
                      onPanStart: _activeTool == _EditTool.draw
                          ? (d) {
                              final box =
                                  context.findRenderObject() as RenderBox?;
                              if (box == null) return;
                              final pt = (
                                (d.localPosition.dx / box.size.width)
                                    .clamp(0.0, 1.0),
                                (d.localPosition.dy / box.size.height)
                                    .clamp(0.0, 1.0),
                              );
                              setState(() {
                                _currentStroke
                                  ..clear()
                                  ..add(pt);
                              });
                            }
                          : null,
                      onPanUpdate: _activeTool == _EditTool.draw
                          ? (d) {
                              final box =
                                  context.findRenderObject() as RenderBox?;
                              if (box == null) return;
                              final pt = (
                                (d.localPosition.dx / box.size.width)
                                    .clamp(0.0, 1.0),
                                (d.localPosition.dy / box.size.height)
                                    .clamp(0.0, 1.0),
                              );
                              setState(() => _currentStroke.add(pt));
                            }
                          : null,
                      onPanEnd: _activeTool == _EditTool.draw
                          ? (_) {
                              if (_currentStroke.length >= 2) {
                                _page.strokes = [
                                  ..._page.strokes,
                                  BrushStroke(
                                    points: List.of(_currentStroke),
                                    color: _brushColor,
                                    width: 1.0,
                                  ),
                                ];
                                _currentStroke.clear();
                                _renderCurrent();
                              }
                            }
                          : null,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: bytes != null
                                ? Image.memory(bytes, fit: BoxFit.contain)
                                : Image.file(
                                    File(_page.sourcePath),
                                    fit: BoxFit.contain,
                                  ),
                          ),
                          if (_currentStroke.length >= 2)
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _LiveStrokePainter(
                                  _currentStroke,
                                  _brushColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (widget.pages.length > 1)
            SizedBox(
              height: 58,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: widget.pages.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final on = i == _index;
                  final pg = widget.pages[i];
                  return TapScale(
                    onTap: () {
                      setState(() => _index = i);
                      if (pg.processedBytes == null) _renderCurrent();
                    },
                    child: Container(
                      width: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: on ? ScanUi.accent : ScanUi.line,
                          width: on ? 2 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: pg.processedBytes != null
                          ? Image.memory(pg.processedBytes!, fit: BoxFit.cover)
                          : Image.file(
                              File(pg.sourcePath),
                              fit: BoxFit.cover,
                            ),
                    ),
                  );
                },
              ),
            ),
          if (_activeTool != _EditTool.none) _buildToolTray(s),
          Container(
            padding: EdgeInsets.fromLTRB(10, 10, 10, bottom + 14),
            decoration: const BoxDecoration(
              color: ScanUi.panel,
              border: Border(top: BorderSide(color: ScanUi.line)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _ToolBarBtn(
                  icon: MdiIcons.rotateRight,
                  label: s.rotate,
                  active: false,
                  onTap: () {
                    _page.rotation = (_page.rotation + 90) % 360;
                    _renderCurrent();
                  },
                ),
                _ToolBarBtn(
                  icon: MdiIcons.autoFix,
                  label: s.filter,
                  active: _activeTool == _EditTool.filter,
                  onTap: () => setState(() {
                    _activeTool = _activeTool == _EditTool.filter
                        ? _EditTool.none
                        : _EditTool.filter;
                  }),
                ),
                _ToolBarBtn(
                  icon: MdiIcons.tuneVariant,
                  label: s.adjust,
                  active: _activeTool == _EditTool.adjust,
                  onTap: () => setState(() {
                    _activeTool = _activeTool == _EditTool.adjust
                        ? _EditTool.none
                        : _EditTool.adjust;
                  }),
                ),
                _ToolBarBtn(
                  icon: MdiIcons.crop,
                  label: s.crop,
                  active: _activeTool == _EditTool.crop,
                  onTap: () => setState(() {
                    _activeTool = _activeTool == _EditTool.crop
                        ? _EditTool.none
                        : _EditTool.crop;
                  }),
                ),
                _ToolBarBtn(
                  icon: MdiIcons.brush,
                  label: s.markup,
                  active: _activeTool == _EditTool.draw,
                  onTap: () => setState(() {
                    _activeTool = _activeTool == _EditTool.draw
                        ? _EditTool.none
                        : _EditTool.draw;
                  }),
                ),
                if (widget.pages.length > 1)
                  _ToolBarBtn(
                    icon: MdiIcons.deleteOutline,
                    label: s.delete,
                    active: false,
                    onTap: () {
                      setState(() {
                        widget.pages.removeAt(_index);
                        if (_index >= widget.pages.length) {
                          _index = widget.pages.length - 1;
                        }
                      });
                      _renderCurrent();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolTray(AppStrings s) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      color: ScanUi.panel,
      child: switch (_activeTool) {
        _EditTool.filter => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in ScanFilter.values) ...[
                  TapScale(
                    onTap: () {
                      setState(() => _page.filter = f);
                      _renderCurrent();
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _page.filter == f
                            ? ScanUi.accent
                            : ScanUi.raised,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        f.label,
                        style: AppType.label.copyWith(
                          color: _page.filter == f
                              ? ScanUi.onAccent
                              : ScanUi.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        _EditTool.adjust => Column(
            children: [
              Row(
                children: [
                  Text(
                    s.brightness,
                    style: AppType.small.copyWith(color: ScanUi.dim),
                  ),
                  Expanded(
                    child: Slider(
                      value: _page.brightness,
                      min: -0.4,
                      max: 0.4,
                      activeColor: ScanUi.accent,
                      onChanged: (v) => setState(() => _page.brightness = v),
                      onChangeEnd: (_) => _renderCurrent(),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Text(
                    s.contrast,
                    style: AppType.small.copyWith(color: ScanUi.dim),
                  ),
                  Expanded(
                    child: Slider(
                      value: _page.contrast,
                      min: 0.6,
                      max: 1.8,
                      activeColor: ScanUi.accent,
                      onChanged: (v) => setState(() => _page.contrast = v),
                      onChangeEnd: (_) => _renderCurrent(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        _EditTool.crop => Row(
            children: [
              Text(
                s.trimEdges,
                style: AppType.small.copyWith(color: ScanUi.dim),
              ),
              Expanded(
                child: Slider(
                  value: _cropMargin,
                  min: 0.0,
                  max: 0.2,
                  activeColor: ScanUi.accent,
                  onChanged: (v) => setState(() {
                    _cropMargin = v;
                    _page.crop = [v, v, 1.0 - v, 1.0 - v];
                  }),
                  onChangeEnd: (_) => _renderCurrent(),
                ),
              ),
            ],
          ),
        _EditTool.draw => Row(
            children: [
              for (final color in const [
                Brand.red,
                Brand.charcoal,
                Brand.paper,
                Color(0xFF2563EB),
                Color(0xFF16A34A),
              ])
                GestureDetector(
                  onTap: () => setState(() => _brushColor = color),
                  child: Container(
                    margin: const EdgeInsets.only(right: 10),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _brushColor == color
                            ? ScanUi.accent
                            : ScanUi.line,
                        width: _brushColor == color ? 2.5 : 1,
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              if (_page.strokes.isNotEmpty)
                TapScale(
                  onTap: () {
                    _page.strokes =
                        _page.strokes.sublist(0, _page.strokes.length - 1);
                    _renderCurrent();
                  },
                  child: Text(
                    'Undo',
                    style: AppType.label.copyWith(color: ScanUi.accent),
                  ),
                ),
            ],
          ),
        _EditTool.none => const SizedBox.shrink(),
      },
    );
  }
}

class _ToolBarBtn extends StatelessWidget {
  const _ToolBarBtn({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = active ? ScanUi.accent : ScanUi.text;
    return TapScale(
      onTap: onTap,
      scaleTo: 0.9,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MdiIcon(icon, size: 22, color: c),
            const SizedBox(height: 3),
            Text(
              label,
              style: AppType.num.copyWith(fontSize: 11, color: c),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiveStrokePainter extends CustomPainter {
  _LiveStrokePainter(this.points, this.color);
  final List<(double, double)> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(points.first.$1 * size.width, points.first.$2 * size.height);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].$1 * size.width, points[i].$2 * size.height);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_LiveStrokePainter old) => true;
}
