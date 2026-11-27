import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/theme.dart';

enum DocKind { pdf, zip, doc, jpg }

DocKind kindOf(String name) {
  final ext = name.split('.').last.toLowerCase();
  return switch (ext) {
    'zip' => DocKind.zip,
    'docx' => DocKind.doc,
    'jpg' || 'jpeg' => DocKind.jpg,
    _ => DocKind.pdf,
  };
}

class _ArtColors {
  const _ArtColors({
    required this.fill,
    required this.stroke,
    required this.line,
    required this.accent,
    required this.soft,
  });

  final Color fill;
  final Color stroke;
  final Color line;
  final Color accent;
  final Color soft;

  factory _ArtColors.from(AppPalette p) => _ArtColors(
        fill: p.page,
        stroke: p.ink,
        line: p.faint,
        accent: p.accent,
        soft: p.accentSoft,
      );
}

class _ArtDrawer {
  _ArtDrawer(this.canvas, this.k);

  final Canvas canvas;
  final _ArtColors k;

  static const double _sw = 1.5;

  void page(
    double x,
    double y,
    double w,
    double h, {
    int lines = 3,
    double? from,
    bool stripe = false,
    bool accent = false,
  }) {
    final f = (w * 0.3).roundToDouble();
    final strokeColor = accent ? k.accent : k.stroke;
    final body = Path()
      ..moveTo(x, y)
      ..lineTo(x + w - f, y)
      ..lineTo(x + w, y + f)
      ..lineTo(x + w, y + h)
      ..lineTo(x, y + h)
      ..close();

    canvas.drawPath(body, Paint()..color = accent ? k.soft : k.fill);
    canvas.drawPath(
      body,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = _sw
        ..strokeJoin = StrokeJoin.round,
    );

    final ear = Path()
      ..moveTo(x + w - f, y)
      ..lineTo(x + w - f, y + f)
      ..lineTo(x + w, y + f);
    canvas.drawPath(
      ear,
      Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = _sw
        ..strokeJoin = StrokeJoin.round,
    );

    final top = from ?? (y + f + 3);
    for (var i = 0; i < lines; i++) {
      final ly = top + i * 3.6;
      final end = (i == lines - 1 && lines > 1) ? x + w * 0.55 : x + w - 3.5;
      line(
        x + 3.5,
        ly,
        end,
        ly,
        color: (stripe && i % 2 == 1) ? k.accent : k.line,
      );
    }
  }

  void line(
    double x1,
    double y1,
    double x2,
    double y2, {
    Color? color,
    double w = 1.4,
  }) {
    canvas.drawLine(
      Offset(x1, y1),
      Offset(x2, y2),
      Paint()
        ..color = color ?? k.line
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round,
    );
  }

  void rect(
    double x,
    double y,
    double w,
    double h, {
    double rx = 0,
    Color? fill,
    Color? stroke,
    double sw = 1.3,
    bool dash = false,
  }) {
    final rr = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, y, w, h),
      Radius.circular(rx),
    );
    if (fill != null) {
      canvas.drawRRect(rr, Paint()..color = fill);
    }
    if (stroke != null) {
      if (dash) {
        drawDashedPath(Path()..addRRect(rr), stroke, sw, 2.5, 2.0);
      } else {
        canvas.drawRRect(
          rr,
          Paint()
            ..color = stroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = sw,
        );
      }
    }
  }

  void circle(double cx, double cy, double r, Color fill, {Color? stroke}) {
    canvas.drawCircle(Offset(cx, cy), r, Paint()..color = fill);
    if (stroke != null) {
      canvas.drawCircle(
        Offset(cx, cy),
        r,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void text(String t, double x, double y, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(
          fontFamily: 'Poppins',
          fontWeight: FontWeight.w600,
          fontSize: size,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height * 0.8));
  }

  void turned(double deg, double px, double py, void Function(_ArtDrawer) fn) {
    canvas.save();
    canvas.translate(px, py);
    canvas.rotate(deg * math.pi / 180);
    canvas.translate(-px, -py);
    fn(this);
    canvas.restore();
  }

  void drawDashedPath(
    Path path,
    Color color,
    double sw,
    double dashLen,
    double gapLen,
  ) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        final end = math.min(d + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += dashLen + gapLen;
      }
    }
  }

  void strokePath(Path p, {Color? color, double w = _sw, bool dash = false}) {
    final c = color ?? k.accent;
    if (dash) {
      drawDashedPath(p, c, w, 3.0, 3.0);
    } else {
      canvas.drawPath(
        p,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  void fillAndStroke(Path p, {Color? fill, Color? stroke, double w = _sw}) {
    if (fill != null) canvas.drawPath(p, Paint()..color = fill);
    if (stroke != null) {
      canvas.drawPath(
        p,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }
}

void _drawToolArt(String id, _ArtDrawer a) {
  final k = a.k;
  switch (id) {
    case 'scan':
      a.page(15, 12, 18, 24);
      final p = Path()
        ..moveTo(9, 17)..lineTo(9, 10)..lineTo(16, 10)
        ..moveTo(32, 10)..lineTo(39, 10)..lineTo(39, 17)
        ..moveTo(9, 31)..lineTo(9, 38)..lineTo(16, 38)
        ..moveTo(39, 31)..lineTo(39, 38)..lineTo(32, 38);
      a.strokePath(p, w: 2.0);
      break;
    case 'workflow':
      a.page(4, 12, 17, 23);
      final arrow = Path()
        ..moveTo(24, 23.5)..lineTo(29.5, 23.5)
        ..moveTo(27.5, 21.5)..lineTo(29.5, 23.5)..lineTo(27.5, 25.5);
      a.strokePath(arrow, w: 1.8);
      a.line(36, 12, 36, 36, color: k.accent, w: 1.5);
      final ys = [12.0, 24.0, 36.0];
      for (var i = 0; i < ys.length; i++) {
        a.circle(36, ys[i], 3.4, i == 2 ? k.accent : k.soft, stroke: k.accent);
      }
      break;
    case 'merge':
      a.page(4, 6, 13, 17, lines: 2);
      a.page(4, 25, 13, 17, lines: 2);
      final p = Path()
        ..moveTo(19.5, 14.5)
        ..cubicTo(24, 14.5, 23, 24, 27.5, 24)
        ..moveTo(19.5, 33.5)
        ..cubicTo(24, 33.5, 23, 24, 27.5, 24)
        ..moveTo(25, 21.5)..lineTo(27.5, 24)..lineTo(25, 26.5);
      a.strokePath(p, w: 1.8);
      a.page(30, 12, 15, 24, accent: true);
      break;
    case 'alternate':
      a.page(4, 5, 15, 19, lines: 2);
      a.page(29, 5, 15, 19, lines: 2, accent: true);
      a.page(14, 19, 20, 25, lines: 5, stripe: true);
      break;
    case 'compress':
      a.page(15, 13, 18, 22);
      final p = Path()
        ..moveTo(24, 3)..lineTo(24, 10)
        ..moveTo(20.5, 6.5)..lineTo(24, 10)..lineTo(27.5, 6.5)
        ..moveTo(24, 45)..lineTo(24, 38)
        ..moveTo(20.5, 41.5)..lineTo(24, 38)..lineTo(27.5, 41.5);
      a.strokePath(p, w: 1.8);
      break;
    case 'split':
      a.page(3, 12, 17, 24);
      a.page(28, 12, 17, 24, accent: true);
      a.strokePath(Path()..moveTo(24, 5)..lineTo(24, 43), w: 1.6, dash: true);
      break;
    case 'splitText':
      a.page(11, 5, 26, 33, lines: 0);
      a.line(14.5, 17, 30, 17);
      a.line(14.5, 21, 33.5, 21);
      a.rect(13, 23.5, 22, 5.5, rx: 1.5, fill: k.soft);
      a.line(15.5, 26.25, 31, 26.25, color: k.accent, w: 1.6);
      a.line(14.5, 32, 27, 32);
      a.strokePath(Path()..moveTo(9, 43)..lineTo(43, 43), w: 1.6, dash: true);
      final tri = Path()..moveTo(3, 40)..lineTo(7.5, 43)..lineTo(3, 46)..close();
      a.fillAndStroke(tri, fill: k.accent);
      break;
    case 'splitBookmarks':
      a.page(11, 8, 26, 33, lines: 4, from: 26);
      final bm = Path()
        ..moveTo(16, 5)..lineTo(16, 22)..lineTo(19.5, 18.5)..lineTo(23, 22)..lineTo(23, 5)..close();
      a.fillAndStroke(bm, fill: k.accent, stroke: k.accent, w: 1.2);
      break;
    case 'splitHalf':
      final left = Path()
        ..moveTo(5, 13)..quadraticBezierTo(14, 10, 23, 13)
        ..lineTo(23, 38)..quadraticBezierTo(14, 35, 5, 38)..close();
      final right = Path()
        ..moveTo(25, 13)..quadraticBezierTo(34, 10, 43, 13)
        ..lineTo(43, 38)..quadraticBezierTo(34, 35, 25, 38)..close();
      a.fillAndStroke(left, fill: k.fill, stroke: k.stroke);
      a.fillAndStroke(right, fill: k.soft, stroke: k.accent);
      for (final y in [19.0, 23.0, 27.0]) {
        a.line(9, y, 19, y);
        a.line(29, y, 39, y);
      }
      a.strokePath(Path()..moveTo(24, 5)..lineTo(24, 44), w: 1.6, dash: true);
      break;
    case 'splitSize':
      a.page(6, 6, 24, 34, lines: 5);
      a.strokePath(Path()..moveTo(3, 24)..lineTo(33, 24), w: 1.6, dash: true);
      final m = Path()
        ..moveTo(39, 6)..lineTo(39, 40)
        ..moveTo(36.5, 6)..lineTo(41.5, 6)
        ..moveTo(36.5, 40)..lineTo(41.5, 40)
        ..moveTo(37, 24)..lineTo(41, 24);
      a.strokePath(m, w: 1.6);
      break;
    case 'organize':
      a.page(5, 4, 14, 18, lines: 2);
      a.page(27, 4, 14, 18, lines: 2);
      a.page(5, 26, 14, 18, lines: 2);
      a.rect(27, 26, 14, 18, rx: 1.5, stroke: k.line, sw: 1.4, dash: true);
      a.turned(8, 31, 31, (d) => d.page(23, 21, 14, 18, lines: 2, accent: true));
      break;
    case 'rotate':
      a.turned(-12, 24, 24, (d) => d.page(16, 13.5, 16, 21));
      final p = Path()
        ..moveTo(40.5, 14.5)
        ..arcToPoint(const Offset(30.5, 41.9), radius: const Radius.circular(19))
        ..moveTo(34.3, 43.3)..lineTo(30.5, 41.9)..lineTo(32.5, 38.4);
      a.strokePath(p, w: 1.8);
      break;
    case 'flip':
      a.page(4, 9, 17, 24);
      a.canvas.save();
      a.canvas.translate(48, 0);
      a.canvas.scale(-1, 1);
      a.page(4, 9, 17, 24, accent: true);
      a.canvas.restore();
      a.strokePath(Path()..moveTo(24, 4)..lineTo(24, 36), w: 1.6, dash: true);
      final arrows = Path()
        ..moveTo(16, 41)..lineTo(32, 41)
        ..moveTo(18.5, 38.5)..lineTo(16, 41)..lineTo(18.5, 43.5)
        ..moveTo(29.5, 38.5)..lineTo(32, 41)..lineTo(29.5, 43.5);
      a.strokePath(arrows, w: 1.6);
      break;
    case 'nup':
      a.page(9, 5, 30, 38, lines: 0);
      for (final pos in const [
        Offset(13, 15),
        Offset(25, 15),
        Offset(13, 29),
        Offset(25, 29),
      ]) {
        a.rect(pos.dx, pos.dy, 10, 11, rx: 1.2, fill: k.soft, stroke: k.accent);
      }
      break;
    case 'crop':
      a.page(12, 11, 24, 29);
      final c = Path()
        ..moveTo(7, 16)..lineTo(32, 16)..lineTo(32, 41)
        ..moveTo(16, 7)..lineTo(16, 32)..lineTo(41, 32);
      a.strokePath(c, w: 2.0);
      break;
    case 'zip':
      a.page(15, 5, 24, 29, lines: 0);
      a.page(9, 12, 24, 31, lines: 0);
      for (var i = 0; i <= 4; i++) {
        a.rect(i.isOdd ? 19.5 : 17, 21 + i * 3.2, 2.5, 2.5, fill: k.accent);
      }
      a.rect(16.5, 37, 5.5, 5, rx: 1.2, fill: k.soft, stroke: k.accent);
      break;
    case 'watermark':
      a.page(9, 5, 30, 38, lines: 6);
      a.turned(-38, 24, 25, (d) => d.text('DRAFT', 24, 28, 8.5, k.accent));
      break;
    case 'redact':
      a.page(9, 5, 30, 38, lines: 0);
      a.line(13.5, 17, 30, 17);
      a.rect(12.5, 20.5, 18, 4.5, rx: 1, fill: k.stroke);
      a.line(13.5, 29.5, 34.5, 29.5);
      a.rect(20, 33, 15, 4.5, rx: 1, fill: k.accent);
      break;
    case 'fillSign':
      a.page(9, 5, 30, 38, lines: 0);
      a.line(13.5, 13, 34.5, 13);
      a.line(13.5, 18, 28, 18);
      final sig = Path()
        ..moveTo(14, 34)
        ..cubicTo(18, 28, 21, 33, 24, 30)
        ..cubicTo(27, 27, 29, 32, 34, 26);
      a.strokePath(sig, w: 2.2);
      a.line(13.5, 38, 34.5, 38, color: k.stroke, w: 1.2);
      break;
    case 'ocr':
      a.page(9, 5, 30, 38, lines: 0);
      a.line(13.5, 13, 34.5, 13);
      a.rect(12.5, 18, 22, 8, rx: 1.5, stroke: k.accent, sw: 1.5);
      a.text('abc', 23.5, 24, 5.5, k.accent);
      a.line(13.5, 31, 34.5, 31);
      a.line(13.5, 35.5, 27, 35.5);
      break;
    case 'password':
      a.page(7, 5, 26, 34, lines: 4);
      final shackle = Path()
        ..moveTo(27.5, 29)..lineTo(27.5, 25)
        ..arcToPoint(const Offset(37.5, 25), radius: const Radius.circular(5))
        ..lineTo(37.5, 29);
      a.strokePath(shackle, w: 2.2);
      a.rect(24, 28, 17, 14, rx: 2.5, fill: k.accent);
      a.circle(32.5, 34.5, 1.9, k.fill);
      break;
    case 'unlock':
      a.page(7, 5, 26, 34, lines: 4);
      final shackle = Path()
        ..moveTo(27.5, 29)..lineTo(27.5, 21)
        ..arcToPoint(const Offset(37.5, 21), radius: const Radius.circular(5))
        ..lineTo(37.5, 23);
      a.strokePath(shackle, w: 2.2);
      a.rect(24, 28, 17, 14, rx: 2.5, fill: k.accent);
      a.circle(32.5, 34.5, 1.9, k.fill);
      break;
    case 'metadata':
      a.page(7, 5, 26, 34, lines: 4);
      a.rect(21, 27, 21, 13, rx: 3, fill: k.accent);
      a.text('Aa', 31.5, 36.6, 6.5, k.fill);
      break;
    case 'pageNumbers':
      a.page(9, 5, 30, 38, lines: 4);
      a.rect(18, 34, 12, 6.5, rx: 3.25, fill: k.accent);
      a.text('12', 24, 39, 5.5, k.fill);
      break;
    case 'files':
      a.turned(-10, 24, 30, (d) => d.page(10, 9, 22, 29, lines: 0));
      a.turned(7, 24, 30, (d) => d.page(16, 9, 22, 29, lines: 0));
      a.page(13, 12, 22, 29, lines: 4, accent: true);
      break;
    default:
      a.page(11, 7, 26, 34, accent: true);
      break;
  }
}

class _ToolArtPainter extends CustomPainter {
  _ToolArtPainter(this.id, this.colors);

  final String id;
  final _ArtColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48.0, size.height / 48.0);
    _drawToolArt(id, _ArtDrawer(canvas, colors));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ToolArtPainter old) =>
      old.id != id ||
      old.colors.fill != colors.fill ||
      old.colors.stroke != colors.stroke ||
      old.colors.accent != colors.accent;
}

class ToolArt extends StatelessWidget {
  const ToolArt(this.id, {super.key, this.size = 40});

  final String id;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ToolArtPainter(id, _ArtColors.from(p)),
      ),
    );
  }
}

class ArtTile extends StatelessWidget {
  const ArtTile(
    this.id, {
    super.key,
    this.size = 44,
    this.bg,
    this.heroTag,
  });

  final String id;
  final double size;
  final Color? bg;
  final String? heroTag;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final child = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg ?? p.sunken,
        borderRadius: BorderRadius.circular(
          size > 50 ? AppRadius.card : AppRadius.tile,
        ),
      ),
      alignment: Alignment.center,
      child: ToolArt(id, size: size * 0.8),
    );
    if (heroTag != null) {
      return Hero(tag: heroTag!, child: child);
    }
    return child;
  }
}

class _DocGlyphPainter extends CustomPainter {
  _DocGlyphPainter(this.kind, this.colors);

  final DocKind kind;
  final _ArtColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 36.0, size.height / 36.0);
    final a = _ArtDrawer(canvas, colors);
    a.page(8, 3, 22, 30, lines: 0);
    a.rect(
      3,
      17,
      20,
      9,
      rx: 2,
      fill: kind == DocKind.zip ? colors.stroke : colors.accent,
    );
    a.text(kind.name.toUpperCase(), 13, 24.5, 6.5, colors.fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DocGlyphPainter old) =>
      old.kind != kind || old.colors.accent != colors.accent;
}

class DocGlyph extends StatelessWidget {
  const DocGlyph({super.key, this.kind = DocKind.pdf, this.size = 36});

  final DocKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _DocGlyphPainter(kind, _ArtColors.from(p)),
      ),
    );
  }
}

class _FolderGlyphPainter extends CustomPainter {
  _FolderGlyphPainter(this.colors);

  final _ArtColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 36.0, size.height / 36.0);
    final a = _ArtDrawer(canvas, colors);
    final path = Path()
      ..moveTo(4, 10)
      ..quadraticBezierTo(4, 8, 6, 8)
      ..lineTo(14, 8)
      ..lineTo(17, 12)
      ..lineTo(30, 12)
      ..quadraticBezierTo(32, 12, 32, 14)
      ..lineTo(32, 28)
      ..quadraticBezierTo(32, 30, 30, 30)
      ..lineTo(6, 30)
      ..quadraticBezierTo(4, 30, 4, 28)
      ..close();
    a.fillAndStroke(path, fill: colors.soft, stroke: colors.accent);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FolderGlyphPainter old) =>
      old.colors.accent != colors.accent;
}

class FolderGlyph extends StatelessWidget {
  const FolderGlyph({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _FolderGlyphPainter(_ArtColors.from(p)),
      ),
    );
  }
}
