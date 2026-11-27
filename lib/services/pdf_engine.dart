import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Color, Offset, Rect, Size;

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/models.dart';
import 'pdf_rasterizer.dart';

/// Standard portrait page sizes in PDF points (72 dpi).
const Map<String, Size> pageSizes = {
  'A4': Size(595.28, 841.89),
  'A5': Size(419.53, 595.28),
  'Letter': Size(612.0, 792.0),
  'Legal': Size(612.0, 1008.0),
};

final _a4 = pageSizes['A4']!;

PdfDocument loadPdf(Uint8List bytes, {String? password}) {
  try {
    return PdfDocument(inputBytes: bytes, password: password);
  } catch (e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('password') || msg.contains('encrypt') || msg.contains('invalid')) {
      if (password == null || password.isEmpty) {
        fail('This PDF is password-protected. Unlock it first.');
      }
      fail('Incorrect password for this PDF.');
    }
    fail('Could not read this PDF. The file may be damaged.');
  }
}

Uint8List savePdfBytes(PdfDocument doc) {
  return Uint8List.fromList(doc.saveSync());
}

int _angleOf(PdfPageRotateAngle rot) => switch (rot) {
      PdfPageRotateAngle.rotateAngle90 => 90,
      PdfPageRotateAngle.rotateAngle180 => 180,
      PdfPageRotateAngle.rotateAngle270 => 270,
      PdfPageRotateAngle.rotateAngle0 => 0,
    };

PdfPageRotateAngle _toRotateAngle(int deg) {
  final norm = ((deg % 360) + 360) % 360;
  return switch (norm) {
    90 => PdfPageRotateAngle.rotateAngle90,
    180 => PdfPageRotateAngle.rotateAngle180,
    270 => PdfPageRotateAngle.rotateAngle270,
    _ => PdfPageRotateAngle.rotateAngle0,
  };
}

PdfPage _addPageSized(
  PdfDocument out,
  double w,
  double h, {
  PdfPageRotateAngle rotate = PdfPageRotateAngle.rotateAngle0,
}) {
  final sec = out.sections!.add();
  sec.pageSettings.margins.all = 0;
  sec.pageSettings.orientation =
      w > h ? PdfPageOrientation.landscape : PdfPageOrientation.portrait;
  sec.pageSettings.size = Size(w, h);
  sec.pageSettings.rotate = rotate;
  return sec.pages.add();
}

void _copyPage(PdfDocument out, PdfPage srcPage, {int extraRotate = 0}) {
  final sz = srcPage.size;
  final totalRot = _toRotateAngle(_angleOf(srcPage.rotation) + extraRotate);
  final dst = _addPageSized(out, sz.width, sz.height, rotate: totalRot);
  final tpl = srcPage.createTemplate();
  dst.graphics.drawPdfTemplate(tpl, Offset.zero);
}

Uint8List _pickPages(PdfDocument src, List<int> indices) {
  final out = PdfDocument();
  try {
    for (final i in indices) {
      if (i >= 0 && i < src.pages.count) {
        _copyPage(out, src.pages[i]);
      }
    }
    return savePdfBytes(out);
  } finally {
    out.dispose();
  }
}

/// Parses `"1-3, 5, 8-"` into 0-based page index groups.
List<List<int>> parseRanges(String str, int pageCount) {
  final parts = str
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (parts.isEmpty) fail('Enter page ranges, e.g. 1-3, 5');
  return parts.map((part) {
    final ab = part.split('-').map((s) => s.trim()).toList();
    final start = math.max(1, int.tryParse(ab[0]) ?? 1);
    final end = math.min(
      pageCount,
      ab.length < 2 ? start : (int.tryParse(ab[1]) ?? pageCount),
    );
    if (start > end) fail('"$part" is outside pages 1–$pageCount');
    return List<int>.generate(end - start + 1, (k) => start - 1 + k);
  }).toList();
}

Uint8List mergePdfs(List<NamedBytes> files) {
  final sources = files.map((f) => loadPdf(f.bytes)).toList();
  final out = PdfDocument();
  try {
    for (final src in sources) {
      for (var i = 0; i < src.pages.count; i++) {
        _copyPage(out, src.pages[i]);
      }
    }
    return savePdfBytes(out);
  } finally {
    out.dispose();
    for (final s in sources) {
      s.dispose();
    }
  }
}

Uint8List alternatePdfs(List<NamedBytes> files, {bool reverse = false}) {
  final sources = files.map((f) => loadPdf(f.bytes)).toList();
  final out = PdfDocument();
  try {
    final stacks = <List<PdfPage>>[];
    for (var i = 0; i < sources.length; i++) {
      final src = sources[i];
      var list = List<PdfPage>.generate(src.pages.count, (k) => src.pages[k]);
      if (reverse && i > 0) {
        list = list.reversed.toList();
      }
      stacks.add(list);
    }
    final maxLen = stacks.fold<int>(0, (m, s) => math.max(m, s.length));
    for (var i = 0; i < maxLen; i++) {
      for (final stack in stacks) {
        if (i < stack.length) {
          _copyPage(out, stack[i]);
        }
      }
    }
    return savePdfBytes(out);
  } finally {
    out.dispose();
    for (final s in sources) {
      s.dispose();
    }
  }
}

List<NamedBytes> splitPdf(Uint8List bytes, String mode, String ranges) {
  final src = loadPdf(bytes);
  try {
    final groups = mode == 'ranges'
        ? parseRanges(ranges, src.pages.count)
        : List<List<int>>.generate(src.pages.count, (i) => [i]);
    return groups.map((g) {
      final name = g.length > 1
          ? 'pages-${g.first + 1}-${g.last + 1}'
          : 'page-${g.first + 1}';
      return NamedBytes(name, _pickPages(src, g));
    }).toList();
  } finally {
    src.dispose();
  }
}

String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');

List<NamedBytes> splitByText(Uint8List bytes, String phrase) {
  final needle = _norm(phrase);
  if (needle.isEmpty) fail('Enter the phrase to split at.');
  final src = loadPdf(bytes);
  try {
    final extractor = PdfTextExtractor(src);
    final groups = <List<int>>[];
    var hits = 0;
    for (var i = 0; i < src.pages.count; i++) {
      var text = '';
      try {
        text = extractor.extractText(startPageIndex: i, endPageIndex: i);
      } catch (_) {}
      final hit = _norm(text).contains(needle);
      if (hit) hits++;
      if (groups.isEmpty || (hit && groups.last.isNotEmpty)) {
        groups.add(<int>[]);
      }
      groups.last.add(i);
    }
    if (hits == 0) {
      fail(
        '"$phrase" wasn\'t found on any page. If this is a scan, run OCR Scanned PDF on it first.',
      );
    }
    return List<NamedBytes>.generate(
      groups.length,
      (k) => NamedBytes('part-${k + 1}', _pickPages(src, groups[k])),
    );
  } finally {
    src.dispose();
  }
}

List<NamedBytes> splitByBookmarks(Uint8List bytes) {
  final src = loadPdf(bytes);
  try {
    final n = src.pages.count;
    final marks = <(String, int)>[];
    final bookmarks = src.bookmarks;
    for (var i = 0; i < bookmarks.count; i++) {
      final bm = bookmarks[i];
      final destPage = bm.destination?.page;
      final pageIndex = destPage != null ? src.pages.indexOf(destPage) : -1;
      if (pageIndex >= 0) {
        final title = bm.title.trim().isNotEmpty
            ? bm.title.trim()
            : 'Section ${marks.length + 1}';
        marks.add((title, pageIndex));
      }
    }
    if (marks.isEmpty) fail('This PDF has no bookmarks to split by.');
    marks.sort((a, b) => a.$2.compareTo(b.$2));
    if (marks.first.$2 > 0) {
      marks.insert(0, ('Front matter', 0));
    }
    final uniq = <(String, int)>[];
    for (final m in marks) {
      if (uniq.isEmpty || uniq.last.$2 != m.$2) uniq.add(m);
    }
    final out = <NamedBytes>[];
    for (var i = 0; i < uniq.length; i++) {
      final start = uniq[i].$2;
      final end = i + 1 < uniq.length ? uniq[i + 1].$2 : n;
      final indices = List<int>.generate(end - start, (k) => start + k);
      out.add(NamedBytes(uniq[i].$1, _pickPages(src, indices)));
    }
    return out;
  } finally {
    src.dispose();
  }
}

List<NamedBytes> splitHalf(Uint8List bytes, String mode) {
  final src = loadPdf(bytes);
  try {
    final n = src.pages.count;
    if (mode == 'file') {
      if (n < 2) fail('Need at least 2 pages to split in half.');
      final h = (n + 1) ~/ 2;
      return [
        NamedBytes('first-half', _pickPages(src, List.generate(h, (i) => i))),
        NamedBytes(
          'second-half',
          _pickPages(src, List.generate(n - h, (i) => h + i)),
        ),
      ];
    }
    final out = PdfDocument();
    try {
      for (var i = 0; i < n; i++) {
        final p = src.pages[i];
        final sz = p.size;
        final tpl = p.createTemplate();
        if (mode == 'vertical') {
          final hw = sz.width / 2;
          final left = _addPageSized(out, hw, sz.height);
          left.graphics.drawPdfTemplate(tpl, Offset.zero);
          final right = _addPageSized(out, hw, sz.height);
          right.graphics.drawPdfTemplate(tpl, Offset(-hw, 0));
        } else {
          final hh = sz.height / 2;
          final top = _addPageSized(out, sz.width, hh);
          top.graphics.drawPdfTemplate(tpl, Offset.zero);
          final bottom = _addPageSized(out, sz.width, hh);
          bottom.graphics.drawPdfTemplate(tpl, Offset(0, -hh));
        }
      }
      return [NamedBytes('sliced', savePdfBytes(out))];
    } finally {
      out.dispose();
    }
  } finally {
    src.dispose();
  }
}

List<NamedBytes> splitBySize(Uint8List bytes, String maxMB) {
  final limit = ((double.tryParse(maxMB) ?? 0) * 1024 * 1024).round();
  if (limit <= 0) fail('Enter a size limit in MB.');
  final src = loadPdf(bytes);
  try {
    final parts = <Uint8List>[];
    var cur = <int>[];
    Uint8List? last;
    for (var i = 0; i < src.pages.count; i++) {
      final candidate = [...cur, i];
      final b = _pickPages(src, candidate);
      if (b.length > limit && cur.isNotEmpty && last != null) {
        parts.add(last);
        cur = [i];
        last = _pickPages(src, cur);
      } else {
        cur = candidate;
        last = b;
      }
    }
    if (last != null) parts.add(last);
    return List<NamedBytes>.generate(
      parts.length,
      (k) => NamedBytes('part-${k + 1}', parts[k]),
    );
  } finally {
    src.dispose();
  }
}

Uint8List organizePdf(Uint8List bytes, List<PageOrder> all) {
  if (all.isEmpty) fail('Keep at least one page.');
  final src = loadPdf(bytes);
  final out = PdfDocument();
  try {
    for (final o in all) {
      if (o.index >= 0 && o.index < src.pages.count) {
        _copyPage(out, src.pages[o.index], extraRotate: o.rotate);
      }
    }
    if (out.pages.count == 0) fail('Keep at least one page.');
    return savePdfBytes(out);
  } finally {
    out.dispose();
    src.dispose();
  }
}

Uint8List rotatePdf(Uint8List bytes, int angle, String pages) {
  final doc = loadPdf(bytes);
  try {
    final sel = pages.trim().isNotEmpty
        ? parseRanges(pages, doc.pages.count).expand((e) => e).toSet()
        : Set<int>.from(List.generate(doc.pages.count, (i) => i));
    for (final i in sel) {
      final p = doc.pages[i];
      p.rotation = _toRotateAngle(_angleOf(p.rotation) + angle);
    }
    return savePdfBytes(doc);
  } finally {
    doc.dispose();
  }
}

Uint8List flipPdf(Uint8List bytes, String axis) {
  final src = loadPdf(bytes);
  final out = PdfDocument();
  try {
    final fx = axis != 'v';
    final fy = axis != 'h';
    for (var i = 0; i < src.pages.count; i++) {
      final p = src.pages[i];
      final sz = p.size;
      final dst = _addPageSized(out, sz.width, sz.height);
      final tpl = p.createTemplate();
      if (fx && fy) {
        dst.graphics.save();
        dst.graphics.translateTransform(sz.width, sz.height);
        dst.graphics.rotateTransform(180);
        dst.graphics.drawPdfTemplate(tpl, Offset.zero);
        dst.graphics.restore();
      } else {
        dst.graphics.drawPdfTemplate(
          tpl,
          Offset(fx ? sz.width : 0, fy ? sz.height : 0),
          Size(fx ? -sz.width : sz.width, fy ? -sz.height : sz.height),
        );
      }
    }
    return savePdfBytes(out);
  } finally {
    out.dispose();
    src.dispose();
  }
}

const Map<String, (int, int)> _nUpGrid = {
  '2': (2, 1),
  '4': (2, 2),
  '6': (2, 3),
  '9': (3, 3),
  '16': (4, 4),
};

Uint8List nUpPdf(Uint8List bytes, String perSheet, {bool lines = false}) {
  final grid = _nUpGrid[perSheet];
  if (grid == null) fail('Choose 2, 4, 6, 9 or 16 pages per sheet.');
  final c0 = grid.$1;
  final r0 = grid.$2;

  final src = loadPdf(bytes);
  final out = PdfDocument();
  try {
    if (src.pages.count == 0) return bytes;
    const m = 18.0;
    final portrait = _a4;
    final landscape = Size(_a4.height, _a4.width);
    final firstSz = src.pages[0].size;
    final w0 = firstSz.width;
    final h0 = firstSz.height;

    final aCols = c0;
    final aRows = r0;
    final aSize = c0 > r0 ? landscape : portrait;
    final bCols = r0;
    final bRows = c0;
    final bSize = c0 > r0 ? portrait : landscape;

    double fit(int cols, int rows, Size s) => math.min(
          (s.width - m * 2) / cols / w0,
          (s.height - m * 2) / rows / h0,
        );

    final useB = fit(bCols, bRows, bSize) > fit(aCols, aRows, aSize);
    final cols = useB ? bCols : aCols;
    final rows = useB ? bRows : aRows;
    final sheetSize = useB ? bSize : aSize;
    final cw = (sheetSize.width - m * 2) / cols;
    final ch = (sheetSize.height - m * 2) / rows;

    PdfPage? curPage;
    for (var i = 0; i < src.pages.count; i++) {
      final k = i % (cols * rows);
      if (k == 0) {
        curPage = _addPageSized(out, sheetSize.width, sheetSize.height);
        if (lines) {
          final pen = PdfPen(PdfColor(153, 153, 153), width: 0.5);
          for (var col = 1; col < cols; col++) {
            final x = m + col * cw;
            curPage.graphics.drawLine(
              pen,
              Offset(x, m),
              Offset(x, sheetSize.height - m),
            );
          }
          for (var row = 1; row < rows; row++) {
            final y = m + row * ch;
            curPage.graphics.drawLine(
              pen,
              Offset(m, y),
              Offset(sheetSize.width - m, y),
            );
          }
        }
      }
      final p = src.pages[i];
      final tpl = p.createTemplate();
      final psz = p.size;
      final scale = math.min((cw - 8) / psz.width, (ch - 8) / psz.height);
      final dw = psz.width * scale;
      final dh = psz.height * scale;
      final col = k % cols;
      final row = k ~/ cols;
      final dx = m + col * cw + (cw - dw) / 2;
      final dy = m + row * ch + (ch - dh) / 2;
      curPage!.graphics.drawPdfTemplate(tpl, Offset(dx, dy), Size(dw, dh));
    }
    return savePdfBytes(out);
  } finally {
    out.dispose();
    src.dispose();
  }
}

Uint8List cropResizePdf(
  Uint8List bytes,
  String mode,
  String sizeName,
  Map<String, List<double>> boxes,
) {
  final src = loadPdf(bytes);
  final out = PdfDocument();
  try {
    if (mode == 'crop') {
      if (boxes.isEmpty) {
        fail('Pull a page\'s corners in, or tap Auto crop, to choose what to keep.');
      }
      for (var i = 0; i < src.pages.count; i++) {
        final p = src.pages[i];
        final sz = p.size;
        final box = boxes['$i'];
        if (box == null || box.length < 4) {
          _copyPage(out, p);
          continue;
        }
        final cx = box[0].clamp(0.0, 0.99);
        final cy = box[1].clamp(0.0, 0.99);
        final cw = box[2].clamp(0.01, 1.0 - cx);
        final ch = box[3].clamp(0.01, 1.0 - cy);
        final pw = cw * sz.width;
        final ph = ch * sz.height;
        if (pw < 1 || ph < 1) fail('The crop on page ${i + 1} is too small.');
        final dst = _addPageSized(out, pw, ph);
        final tpl = p.createTemplate();
        dst.graphics.drawPdfTemplate(
          tpl,
          Offset(-cx * sz.width, -cy * sz.height),
        );
      }
      return savePdfBytes(out);
    }

    final target = pageSizes[sizeName] ?? _a4;
    for (var i = 0; i < src.pages.count; i++) {
      final p = src.pages[i];
      final psz = p.size;
      final W = psz.width > psz.height ? target.height : target.width;
      final H = psz.width > psz.height ? target.width : target.height;
      final s = math.min(W / psz.width, H / psz.height);
      final dw = psz.width * s;
      final dh = psz.height * s;
      final dst = _addPageSized(out, W, H);
      final tpl = p.createTemplate();
      dst.graphics.drawPdfTemplate(
        tpl,
        Offset((W - dw) / 2, (H - dh) / 2),
        Size(dw, dh),
      );
    }
    return savePdfBytes(out);
  } finally {
    out.dispose();
    src.dispose();
  }
}

String winAnsi(String s) {
  return s
      .replaceAll(RegExp('[‘’]'), "'")
      .replaceAll(RegExp('[“”]'), '"')
      .replaceAll(RegExp('[–—]'), '-')
      .replaceAll(RegExp(r'₹\s?'), 'Rs. ')
      .split('')
      .where((ch) {
        final c = ch.codeUnitAt(0);
        return (c >= 0x20 && c <= 0x7E) || (c >= 0xA0 && c <= 0xFF);
      })
      .join();
}

Uint8List watermarkPdf(
  Uint8List bytes,
  String typed,
  double opacity,
  double scale,
) {
  if (typed.trim().isEmpty) fail('Enter watermark text.');
  final text = winAnsi(typed).trim();
  if (text.isEmpty) {
    fail('Watermarks can only use Latin letters, numbers and common symbols.');
  }
  final doc = loadPdf(bytes);
  try {
    final k = scale > 0 ? scale : 1.0;
    final op = opacity.clamp(0.05, 1.0);
    for (var i = 0; i < doc.pages.count; i++) {
      final p = doc.pages[i];
      final sz = p.getClientSize();
      final diag = math.sqrt(sz.width * sz.width + sz.height * sz.height);
      final baseFont = PdfStandardFont(PdfFontFamily.helvetica, 100, style: PdfFontStyle.bold);
      final measured = baseFont.measureString(text).width / 100.0;
      final fontSize = math.min(110.0 * k, diag * 0.65 * k / math.max(measured, 0.5));
      final font = PdfStandardFont(
        PdfFontFamily.helvetica,
        fontSize,
        style: PdfFontStyle.bold,
      );
      final textSize = font.measureString(text);
      final angleDeg = -math.atan2(sz.height, sz.width) * 180 / math.pi;

      final g = p.graphics;
      g.save();
      g.setTransparency(op);
      g.translateTransform(sz.width / 2, sz.height / 2);
      g.rotateTransform(angleDeg);
      g.drawString(
        text,
        font,
        brush: PdfSolidBrush(PdfColor(209, 69, 43)),
        bounds: Rect.fromLTWH(
          -textSize.width / 2,
          -textSize.height / 2,
          textSize.width + 8,
          textSize.height + 8,
        ),
      );
      g.restore();
    }
    return savePdfBytes(doc);
  } finally {
    doc.dispose();
  }
}

Uint8List pageNumbersPdf(Uint8List bytes, String position, String format) {
  final doc = loadPdf(bytes);
  try {
    final font = PdfStandardFont(PdfFontFamily.helvetica, 10);
    final n = doc.pages.count;
    for (var i = 0; i < n; i++) {
      final p = doc.pages[i];
      final sz = p.getClientSize();
      final label = format == 'of' ? 'Page ${i + 1} of $n' : '${i + 1}';
      final tw = font.measureString(label).width;
      final lx = switch (position) {
        'left' => 28.0,
        'right' => math.max(12.0, sz.width - 28.0 - tw),
        _ => (sz.width - tw) / 2,
      };
      p.graphics.drawString(
        label,
        font,
        brush: PdfSolidBrush(PdfColor(51, 51, 51)),
        bounds: Rect.fromLTWH(lx, sz.height - 28.0, tw + 12, 18),
      );
    }
    return savePdfBytes(doc);
  } finally {
    doc.dispose();
  }
}

Uint8List fillSignPdf(
  Uint8List bytes,
  List<SignItem> items,
  Map<String, Uint8List> images,
) {
  if (items.isEmpty) fail('Add some text or a signature to a page first.');
  final doc = loadPdf(bytes);
  try {
    for (final it in items) {
      if (it.page < 0 || it.page >= doc.pages.count) continue;
      final p = doc.pages[it.page];
      final sz = p.getClientSize();
      if (it.kind == 'image') {
        final raw = images[it.uri];
        if (raw == null) continue;
        final bmp = PdfBitmap(raw);
        p.graphics.drawImage(
          bmp,
          Rect.fromLTWH(
            it.x * sz.width,
            it.y * sz.height,
            it.w * sz.width,
            it.h * sz.height,
          ),
        );
      } else {
        final text = winAnsi(it.text);
        if (text.isEmpty) continue;
        final f = PdfStandardFont(PdfFontFamily.helvetica, it.fontSize.clamp(8, 72));
        final measured = f.measureString(text);
        p.graphics.drawString(
          text,
          f,
          brush: PdfSolidBrush(PdfColor(15, 23, 42)),
          bounds: Rect.fromLTWH(
            it.x * sz.width,
            it.y * sz.height,
            math.max(measured.width + 12, it.w * sz.width),
            measured.height + 8,
          ),
        );
      }
    }
    return savePdfBytes(doc);
  } finally {
    doc.dispose();
  }
}

/// Permanently redacts marked regions. Uses rasterization when `rasterize = true`
/// so underlying text in those areas cannot be copied or searched.
Future<Uint8List> redactPdf(
  Uint8List bytes,
  Map<String, List<List<double>>> boxes, {
  bool rasterize = true,
}) async {
  if (boxes.isEmpty) fail('Drag across at least one area to black it out.');
  // First draw solid black boxes on a working PDF
  final doc = loadPdf(bytes);
  late Uint8List boxedBytes;
  try {
    for (final entry in boxes.entries) {
      final pageIdx = int.tryParse(entry.key);
      if (pageIdx == null || pageIdx < 0 || pageIdx >= doc.pages.count) continue;
      final p = doc.pages[pageIdx];
      final sz = p.getClientSize();
      for (final rect in entry.value) {
        if (rect.length < 4) continue;
        p.graphics.drawRectangle(
          brush: PdfSolidBrush(PdfColor(0, 0, 0)),
          bounds: Rect.fromLTWH(
            rect[0] * sz.width,
            rect[1] * sz.height,
            rect[2] * sz.width,
            rect[3] * sz.height,
          ),
        );
      }
    }
    boxedBytes = savePdfBytes(doc);
  } finally {
    doc.dispose();
  }

  if (!rasterize) return boxedBytes;

  // Rasterize redacted pages so underlying text in redacted boxes is stripped for good.
  try {
    final rendered = await PdfRasterizer.renderPagesAsJpeg(
      boxedBytes,
      quality: 90,
      maxSide: 1800,
    );
    if (rendered.isEmpty) return boxedBytes;
    final orig = loadPdf(bytes);
    final out = PdfDocument();
    try {
      for (var i = 0; i < orig.pages.count; i++) {
        if (boxes.containsKey('$i') && i < rendered.length) {
          final psz = orig.pages[i].size;
          final page = _addPageSized(out, psz.width, psz.height);
          page.graphics.drawImage(
            PdfBitmap(rendered[i].jpegBytes),
            Rect.fromLTWH(0, 0, psz.width, psz.height),
          );
        } else {
          _copyPage(out, orig.pages[i]);
        }
      }
      return savePdfBytes(out);
    } finally {
      out.dispose();
      orig.dispose();
    }
  } catch (_) {
    return boxedBytes;
  }
}

Map<String, String> readDetails(Uint8List bytes) {
  final doc = loadPdf(bytes);
  try {
    final info = doc.documentInformation;
    return {
      'title': info.title,
      'author': info.author,
      'subject': info.subject,
      'keywords': info.keywords,
    };
  } finally {
    doc.dispose();
  }
}

Uint8List writeDetails(
  Uint8List bytes, {
  String title = '',
  String author = '',
  String subject = '',
  String keywords = '',
}) {
  final doc = loadPdf(bytes);
  try {
    final info = doc.documentInformation;
    info.title = title.trim();
    info.author = author.trim();
    info.subject = subject.trim();
    info.keywords = keywords.trim();
    return savePdfBytes(doc);
  } finally {
    doc.dispose();
  }
}

Uint8List? setPdfPassword(Uint8List bytes, String password) {
  if (password.isEmpty) fail('Enter a password.');
  PdfDocument doc;
  try {
    doc = PdfDocument(inputBytes: bytes);
  } catch (_) {
    return null; // already encrypted or unreadable
  }
  try {
    doc.security.algorithm = PdfEncryptionAlgorithm.aesx128Bit;
    doc.security.userPassword = password;
    doc.security.ownerPassword = password;
    return savePdfBytes(doc);
  } finally {
    doc.dispose();
  }
}

Uint8List removePassword(Uint8List bytes, {String? password}) {
  final doc = loadPdf(bytes, password: password);
  try {
    doc.security.userPassword = '';
    doc.security.ownerPassword = '';
    return savePdfBytes(doc);
  } finally {
    doc.dispose();
  }
}

const Map<int, int> _maxSideForQuality = {80: 0, 60: 2400, 35: 1600};
const List<(int, int)> _sizeSteps = [
  (80, 0),
  (60, 2400),
  (45, 2000),
  (35, 1600),
  (25, 1200),
  (20, 900),
];

Future<Uint8List> compressPdf(
  Uint8List bytes,
  int quality, {
  int? maxSide,
  bool allowRasterize = true,
}) async {
  final doc = loadPdf(bytes);
  late Uint8List best;
  try {
    doc.compressionLevel = PdfCompressionLevel.best;
    final recompressed = savePdfBytes(doc);
    best = recompressed.length < bytes.length ? recompressed : bytes;
  } finally {
    doc.dispose();
  }

  if (!allowRasterize) return best;
  final side = maxSide ?? (_maxSideForQuality[quality] ?? 1800);
  if (side <= 0 && quality >= 80) return best;

  try {
    final rendered = await PdfRasterizer.renderPagesAsJpeg(
      bytes,
      quality: quality.clamp(15, 90),
      maxSide: side > 0 ? side : 2400,
    );
    if (rendered.isEmpty) return best;
    final src = loadPdf(bytes);
    final out = PdfDocument()..compressionLevel = PdfCompressionLevel.best;
    try {
      for (var i = 0; i < rendered.length && i < src.pages.count; i++) {
        final psz = src.pages[i].size;
        final page = _addPageSized(out, psz.width, psz.height);
        page.graphics.drawImage(
          PdfBitmap(rendered[i].jpegBytes),
          Rect.fromLTWH(0, 0, psz.width, psz.height),
        );
      }
      final candidate = savePdfBytes(out);
      return candidate.length < best.length ? candidate : best;
    } finally {
      out.dispose();
      src.dispose();
    }
  } catch (_) {
    return best;
  }
}

Future<Uint8List> compressToSize(
  Uint8List bytes,
  String targetMB, {
  bool allowRasterize = true,
}) async {
  final target = ((double.tryParse(targetMB) ?? 0) * 1024 * 1024).round();
  if (target <= 0) fail('Enter the size to fit under, in MB.');
  if (bytes.length <= target) {
    return compressPdf(bytes, 80, allowRasterize: allowRasterize);
  }
  var best = bytes;
  for (final (q, side) in _sizeSteps) {
    final out = await compressPdf(
      bytes,
      q,
      maxSide: side,
      allowRasterize: allowRasterize,
    );
    if (out.length < best.length) best = out;
    if (out.length <= target) return out;
  }
  return best;
}

Future<Uint8List> ocrPdf(Uint8List bytes) async {
  final ocrPages = await PdfRasterizer.recognizePdfPages(bytes);
  final doc = loadPdf(bytes);
  try {
    for (var i = 0; i < doc.pages.count && i < ocrPages.length; i++) {
      final p = doc.pages[i];
      final sz = p.getClientSize();
      final res = ocrPages[i];
      final g = p.graphics;
      g.save();
      g.setTransparency(0.01);
      for (final word in res.words) {
        final text = winAnsi(word.text);
        if (text.isEmpty) continue;
        final h = math.max(6.0, word.normRect.height * sz.height);
        final font = PdfStandardFont(PdfFontFamily.helvetica, h);
        g.drawString(
          text,
          font,
          brush: PdfSolidBrush(PdfColor(0, 0, 0)),
          bounds: Rect.fromLTWH(
            word.normRect.left * sz.width,
            word.normRect.top * sz.height,
            math.max(20.0, word.normRect.width * sz.width + 10),
            h + 6,
          ),
        );
      }
      g.restore();
    }
    return savePdfBytes(doc);
  } finally {
    doc.dispose();
  }
}

Future<Uint8List> imagesToPdf(
  List<Uint8List> imageBytes, {
  bool searchable = false,
  List<String>? sourcePaths,
}) async {
  if (imageBytes.isEmpty) fail('Add at least one page.');
  final out = PdfDocument();
  try {
    for (var i = 0; i < imageBytes.length; i++) {
      final bytes = imageBytes[i];
      final decoded = img.decodeImage(bytes);
      final iw = decoded?.width.toDouble() ?? _a4.width;
      final ih = decoded?.height.toDouble() ?? _a4.height;
      final fitW = _a4.width;
      final fitH = fitW * ih / math.max(1.0, iw);
      final page = _addPageSized(out, fitW, fitH);
      page.graphics.drawImage(
        PdfBitmap(bytes),
        Rect.fromLTWH(0, 0, fitW, fitH),
      );
      if (searchable && sourcePaths != null && i < sourcePaths.length && decoded != null) {
        try {
          final words = await PdfRasterizer.recognizeImageFile(
            sourcePaths[i],
            decoded.width,
            decoded.height,
          );
          final g = page.graphics;
          g.save();
          g.setTransparency(0.01);
          for (final w in words) {
            final text = winAnsi(w.text);
            if (text.isEmpty) continue;
            final fh = math.max(6.0, w.normRect.height * fitH);
            g.drawString(
              text,
              PdfStandardFont(PdfFontFamily.helvetica, fh),
              brush: PdfSolidBrush(PdfColor(0, 0, 0)),
              bounds: Rect.fromLTWH(
                w.normRect.left * fitW,
                w.normRect.top * fitH,
                math.max(20.0, w.normRect.width * fitW + 10),
                fh + 6,
              ),
            );
          }
          g.restore();
        } catch (_) {}
      }
    }
    return savePdfBytes(out);
  } finally {
    out.dispose();
  }
}

/// Applies scan filter, rotation, brightness, contrast, crop, and strokes to an image.
Uint8List processScannedImage(
  Uint8List rawBytes, {
  int rotation = 0,
  ScanFilter filter = ScanFilter.auto,
  double brightness = 0.0,
  double contrast = 1.0,
  List<double> crop = const [0.0, 0.0, 1.0, 1.0],
  List<BrushStroke> strokes = const [],
}) {
  var image = img.decodeImage(rawBytes);
  if (image == null) return rawBytes;

  if (rotation % 360 != 0) {
    image = img.copyRotate(image, angle: rotation);
  }

  // Crop
  if (crop.length == 4 &&
      (crop[0] > 0.005 || crop[1] > 0.005 || crop[2] < 0.995 || crop[3] < 0.995)) {
    final x = (crop[0].clamp(0.0, 0.95) * image.width).round();
    final y = (crop[1].clamp(0.0, 0.95) * image.height).round();
    final w = ((crop[2] - crop[0]).clamp(0.05, 1.0) * image.width).round();
    final h = ((crop[3] - crop[1]).clamp(0.05, 1.0) * image.height).round();
    image = img.copyCrop(image, x: x, y: y, width: w, height: h);
  }

  // Filter
  switch (filter) {
    case ScanFilter.original:
      break;
    case ScanFilter.auto:
      image = img.adjustColor(image, contrast: 1.18, brightness: 1.04);
      break;
    case ScanFilter.lightText:
      image = img.adjustColor(image, contrast: 1.35, brightness: 1.10);
      break;
    case ScanFilter.grayscale:
      image = img.grayscale(image);
      image = img.adjustColor(image, contrast: 1.2);
      break;
    case ScanFilter.whiteboard:
      image = img.adjustColor(image, contrast: 1.45, brightness: 1.12, saturation: 1.15);
      break;
  }

  // Manual brightness / contrast adjustments
  if (brightness.abs() > 0.01 || (contrast - 1.0).abs() > 0.01) {
    image = img.adjustColor(
      image,
      brightness: (1.0 + brightness).clamp(0.5, 1.6),
      contrast: contrast.clamp(0.5, 2.0),
    );
  }

  // Markup brush strokes
  for (final stroke in strokes) {
    if (stroke.points.length < 2) continue;
    final c = stroke.color;
    final imgColor = img.ColorRgba8(
      (c.r * 255).round(),
      (c.g * 255).round(),
      (c.b * 255).round(),
      255,
    );
    final radius = math.max(2, (stroke.width * image.width * 0.008).round());
    for (var i = 1; i < stroke.points.length; i++) {
      final p0 = stroke.points[i - 1];
      final p1 = stroke.points[i];
      img.drawLine(
        image,
        x1: (p0.$1 * image.width).round(),
        y1: (p0.$2 * image.height).round(),
        x2: (p1.$1 * image.width).round(),
        y2: (p1.$2 * image.height).round(),
        color: imgColor,
        thickness: radius,
      );
    }
  }

  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

Uint8List zipFiles(List<NamedBytes> files) {
  final archive = Archive();
  final seen = <String>{};
  for (var i = 0; i < files.length; i++) {
    final f = files[i];
    final name = seen.contains(f.name) ? '${i + 1}-${f.name}' : f.name;
    seen.add(name);
    archive.addFile(ArchiveFile(name, f.bytes.length, f.bytes));
  }
  final encoded = ZipEncoder().encode(archive);
  return Uint8List.fromList(encoded);
}

String _xmlEscape(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

/// Extracts text per page and writes a minimal valid OOXML `.docx` archive.
Uint8List pdfToDocx(Uint8List bytes) {
  final src = loadPdf(bytes);
  final paragraphs = <String>[];
  try {
    final extractor = PdfTextExtractor(src);
    for (var i = 0; i < src.pages.count; i++) {
      var text = '';
      try {
        text = extractor.extractText(startPageIndex: i, endPageIndex: i);
      } catch (_) {}
      final lines = text.split(RegExp(r'\r?\n'));
      for (final line in lines) {
        final trimmed = line.trimRight();
        if (trimmed.isNotEmpty) {
          paragraphs.add(
            '<w:p><w:r><w:t xml:space="preserve">${_xmlEscape(trimmed)}</w:t></w:r></w:p>',
          );
        }
      }
      if (i < src.pages.count - 1) {
        paragraphs.add('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      }
    }
  } finally {
    src.dispose();
  }

  if (paragraphs.isEmpty) {
    paragraphs.add('<w:p><w:r><w:t>(No extractable text found in PDF)</w:t></w:r></w:p>');
  }

  const contentTypes = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>
</Types>''';

  const rels = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>
</Relationships>''';

  final docXml = '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
  <w:body>
    ${paragraphs.join('\n    ')}
  </w:body>
</w:document>''';

  final archive = Archive();
  void addText(String path, String text) {
    final data = utf8.encode(text);
    archive.addFile(ArchiveFile(path, data.length, data));
  }

  addText('[Content_Types].xml', contentTypes);
  addText('_rels/.rels', rels);
  addText('word/document.xml', docXml);
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Future<Uint8List> pdfToJpeg(Uint8List bytes) async {
  final pages = await PdfRasterizer.renderPagesAsJpeg(bytes, quality: 90, maxSide: 1800);
  if (pages.isEmpty) fail('Could not render this PDF to an image.');
  if (pages.length == 1) return pages.first.jpegBytes;
  final decoded = pages.map((p) => img.decodeJpg(p.jpegBytes)).whereType<img.Image>().toList();
  if (decoded.isEmpty) return pages.first.jpegBytes;
  final maxW = decoded.fold<int>(0, (m, im) => math.max(m, im.width));
  final totalH = decoded.fold<int>(0, (s, im) => s + im.height);
  final stitched = img.Image(width: maxW, height: totalH);
  img.fill(stitched, color: img.ColorRgb8(255, 255, 255));
  var y = 0;
  for (final im in decoded) {
    img.compositeImage(stitched, im, dstX: (maxW - im.width) ~/ 2, dstY: y);
    y += im.height;
  }
  return Uint8List.fromList(img.encodeJpg(stitched, quality: 88));
}

Color hexColor(String? hex, {Color fallback = const Color(0xFF0F172A)}) {
  if (hex == null || hex.isEmpty) return fallback;
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(hex.trim());
  if (m == null) return fallback;
  return Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}
