import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/models.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../ui/kit.dart';
import 'review_screen.dart';

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({
    super.key,
    required this.onOpenViewer,
  });

  final void Function(String path, String name) onOpenViewer;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _cameraIdx = 0;
  FlashMode _flash = FlashMode.auto;
  ScanMode _mode = ScanMode.document;
  bool _capturing = false;
  String? _cameraError;
  final List<ScannedPage> _pages = [];

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) {
          setState(() => _cameraError = 'No camera available on this device.');
        }
        return;
      }
      await _startController(_cameras[_cameraIdx]);
    } catch (e) {
      if (mounted) {
        setState(() => _cameraError = 'Camera unavailable. You can still import photos below.');
      }
    }
  }

  Future<void> _startController(CameraDescription desc) async {
    final prev = _controller;
    final next = CameraController(
      desc,
      ResolutionPreset.high,
      enableAudio: false,
    );
    _controller = next;
    await prev?.dispose();
    try {
      await next.initialize();
      await next.setFlashMode(_flash);
      if (mounted) setState(() => _cameraError = null);
    } catch (e) {
      if (mounted) {
        setState(() => _cameraError = 'Could not start camera preview.');
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _toggleFlash() async {
    final next = switch (_flash) {
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      _ => FlashMode.auto,
    };
    setState(() => _flash = next);
    try {
      await _controller?.setFlashMode(next);
    } catch (_) {}
  }

  Future<void> _flipCamera() async {
    if (_cameras.length < 2) return;
    _cameraIdx = (_cameraIdx + 1) % _cameras.length;
    await _startController(_cameras[_cameraIdx]);
  }

  Future<void> _capture() async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized || _capturing) return;
    setState(() => _capturing = true);
    try {
      final file = await ctrl.takePicture();
      if (!mounted) return;
      final page = ScannedPage(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        sourcePath: file.path,
        filter: _mode == ScanMode.whiteboard
            ? ScanFilter.whiteboard
            : ScanFilter.auto,
      );
      setState(() => _pages.add(page));
    } catch (_) {
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _importFromGallery() async {
    final app = AppScope.of(context);
    final picked = await app.storage.pickImages(multi: true);
    if (picked.isEmpty || !mounted) return;
    setState(() {
      for (final pf in picked) {
        _pages.add(
          ScannedPage(
            id: '${DateTime.now().microsecondsSinceEpoch}_${_pages.length}',
            sourcePath: pf.path,
            filter: _mode == ScanMode.whiteboard
                ? ScanFilter.whiteboard
                : ScanFilter.auto,
          ),
        );
      }
    });
  }

  Future<void> _openReview() async {
    if (_pages.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReviewScreen(
          pages: _pages,
          mode: _mode,
          onSaved: (path, name) {
            Navigator.of(context).pop();
            widget.onOpenViewer(path, name);
          },
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final ctrl = _controller;
    final flashIcon = switch (_flash) {
      FlashMode.always => MdiIcons.flash,
      FlashMode.off => MdiIcons.flashOff,
      _ => MdiIcons.flashAuto,
    };

    return Scaffold(
      backgroundColor: ScanUi.bg,
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(12, top + 8, 12, 8),
            child: Row(
              children: [
                IconBtn(
                  MdiIcons.close,
                  size: 24,
                  color: ScanUi.text,
                  label: 'Close scanner',
                  onTap: () => Navigator.of(context).pop(),
                ),
                const Spacer(),
                IconBtn(
                  flashIcon,
                  size: 22,
                  color: _flash == FlashMode.always ? ScanUi.accent : ScanUi.text,
                  label: 'Flash',
                  onTap: _toggleFlash,
                ),
                if (_cameras.length > 1)
                  IconBtn(
                    MdiIcons.cameraFlipOutline,
                    size: 22,
                    color: ScanUi.text,
                    label: 'Flip camera',
                    onTap: _flipCamera,
                  ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: ScanUi.panel,
                borderRadius: BorderRadius.circular(24),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (ctrl != null && ctrl.value.isInitialized)
                    CameraPreview(ctrl)
                  else
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MdiIcon(
                              MdiIcons.cameraOutline,
                              size: 46,
                              color: ScanUi.dim,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              _cameraError ?? 'Starting camera…',
                              textAlign: TextAlign.center,
                              style: AppType.small.copyWith(color: ScanUi.dim),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Framing guide corners
                  IgnorePointer(
                    child: CustomPaint(painter: _GuideFramePainter()),
                  ),
                  if (_mode == ScanMode.book)
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 2,
                          height: double.infinity,
                          color: ScanUi.accent.withValues(alpha: 0.7),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              itemCount: ScanMode.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final m = ScanMode.values[i];
                final on = _mode == m;
                return TapScale(
                  onTap: () => setState(() => _mode = m),
                  scaleTo: 0.94,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: on ? ScanUi.accent : ScanUi.panel,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      m.label,
                      style: AppType.label.copyWith(
                        color: on ? ScanUi.onAccent : ScanUi.text,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(22, 18, 22, bottom + 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TapScale(
                  onTap: _importFromGallery,
                  scaleTo: 0.9,
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: ScanUi.raised,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: MdiIcon(
                      MdiIcons.imageMultipleOutline,
                      size: 24,
                      color: ScanUi.text,
                    ),
                  ),
                ),
                TapScale(
                  onTap: _capture,
                  scaleTo: 0.92,
                  semanticLabel: 'Capture page',
                  child: Container(
                    width: 74,
                    height: 74,
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3.5),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: _capturing ? ScanUi.accent : Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
                TapScale(
                  onTap: _pages.isNotEmpty ? _openReview : null,
                  enabled: _pages.isNotEmpty,
                  scaleTo: 0.92,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: _pages.isNotEmpty ? 1.0 : 0.35,
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: ScanUi.accent,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          if (_pages.isNotEmpty)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: Image.file(
                                File(_pages.last.sourcePath),
                                width: 28,
                                height: 34,
                                fit: BoxFit.cover,
                              ),
                            ),
                          const SizedBox(width: 8),
                          Text(
                            '${_pages.length}',
                            style: AppType.bold.copyWith(
                              color: ScanUi.onAccent,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(width: 2),
                          MdiIcon(
                            MdiIcons.chevronRight,
                            size: 20,
                            color: ScanUi.onAccent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = ScanUi.accent.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    const m = 24.0;
    const arm = 26.0;
    final r = Rect.fromLTWH(m, m, size.width - m * 2, size.height - m * 2);

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(r.left, r.top + arm)
        ..lineTo(r.left, r.top)
        ..lineTo(r.left + arm, r.top),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(r.right - arm, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right, r.top + arm),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(r.left, r.bottom - arm)
        ..lineTo(r.left, r.bottom)
        ..lineTo(r.left + arm, r.bottom),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(r.right - arm, r.bottom)
        ..lineTo(r.right, r.bottom)
        ..lineTo(r.right, r.bottom - arm),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
