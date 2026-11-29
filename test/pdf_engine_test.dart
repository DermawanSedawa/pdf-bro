import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_bro/models/models.dart';
import 'package:pdf_bro/services/pdf_engine.dart';
import 'package:pdf_bro/tools/tool_catalog.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

Uint8List _makePdf(int pages, {bool withBookmarks = false}) {
  final doc = PdfDocument();
  final font = PdfStandardFont(PdfFontFamily.helvetica, 14);
  for (var i = 0; i < pages; i++) {
    final page = doc.pages.add();
    page.graphics.drawString(
      'Sample Page ${i + 1} ${i == 1 ? "Invoice No. 42" : ""}',
      font,
      bounds: const Rect.fromLTWH(40, 40, 400, 40),
    );
    if (withBookmarks) {
      final bm = doc.bookmarks.add('Chapter ${i + 1}');
      bm.destination = PdfDestination(page, const Offset(0, 0));
    }
  }
  final bytes = Uint8List.fromList(doc.saveSync());
  doc.dispose();
  return bytes;
}

void main() {
  test('parseRanges handles single pages, ranges, and open-ended ranges', () {
    expect(
      parseRanges('1-2, 4, 5-', 6),
      [
        [0, 1],
        [3],
        [4, 5],
      ],
    );
    expect(() => parseRanges('', 5), throwsA(isA<UserError>()));
    expect(() => parseRanges('8-9', 5), throwsA(isA<UserError>()));
  });

  test('mergePdfs and alternatePdfs combine pages correctly', () {
    final a = _makePdf(2);
    final b = _makePdf(3);

    final merged = mergePdfs([
      NamedBytes('a.pdf', a),
      NamedBytes('b.pdf', b),
    ]);
    final mDoc = loadPdf(merged);
    expect(mDoc.pages.count, 5);
    mDoc.dispose();

    final mixed = alternatePdfs(
      [NamedBytes('a.pdf', a), NamedBytes('b.pdf', b)],
      reverse: true,
    );
    final xDoc = loadPdf(mixed);
    expect(xDoc.pages.count, 5);
    xDoc.dispose();
  });

  test('splitPdf, splitByText, splitByBookmarks, splitHalf, splitBySize', () {
    final pdf = _makePdf(4, withBookmarks: true);

    final every = splitPdf(pdf, 'every', '');
    expect(every.length, 4);

    final ranges = splitPdf(pdf, 'ranges', '1-2, 3-4');
    expect(ranges.length, 2);

    final byText = splitByText(pdf, 'Invoice No. 42');
    expect(byText.length, 2);

    final byBookmarks = splitByBookmarks(pdf);
    expect(byBookmarks.length, 4);

    final halfFile = splitHalf(pdf, 'file');
    expect(halfFile.length, 2);

    final halfVert = splitHalf(pdf, 'vertical');
    expect(halfVert.length, 1);
    final hvDoc = loadPdf(halfVert.first.bytes);
    expect(hvDoc.pages.count, 8);
    hvDoc.dispose();

    final bySize = splitBySize(pdf, '1');
    expect(bySize, isNotEmpty);
  });

  test('organizePdf, rotatePdf, flipPdf, nUpPdf, cropResizePdf', () {
    final pdf = _makePdf(3);

    final organized = organizePdf(
      pdf,
      const [
        PageOrder(index: 2, rotate: 90),
        PageOrder(index: 0, rotate: 0),
      ],
    );
    final oDoc = loadPdf(organized);
    expect(oDoc.pages.count, 2);
    expect(oDoc.pages[0].rotation, PdfPageRotateAngle.rotateAngle90);
    oDoc.dispose();

    final rotated = rotatePdf(pdf, 180, '1, 3');
    final rDoc = loadPdf(rotated);
    expect(rDoc.pages[0].rotation, PdfPageRotateAngle.rotateAngle180);
    expect(rDoc.pages[1].rotation, PdfPageRotateAngle.rotateAngle0);
    expect(rDoc.pages[2].rotation, PdfPageRotateAngle.rotateAngle180);
    rDoc.dispose();

    final flippedH = flipPdf(pdf, 'h');
    final flippedBoth = flipPdf(pdf, 'both');
    expect(loadPdf(flippedH)..dispose(), isNotNull);
    expect(loadPdf(flippedBoth)..dispose(), isNotNull);

    final nup = nUpPdf(pdf, '4', lines: true);
    final nDoc = loadPdf(nup);
    expect(nDoc.pages.count, 1);
    nDoc.dispose();

    final cropped = cropResizePdf(
      pdf,
      'crop',
      'A4',
      const {
        '0': [0.1, 0.1, 0.8, 0.8],
      },
    );
    expect(loadPdf(cropped).pages.count, 3);

    final resized = cropResizePdf(pdf, 'resize', 'Letter', const {});
    final szDoc = loadPdf(resized);
    expect(szDoc.pages[0].size.width, closeTo(612, 1));
    szDoc.dispose();
  });

  test('watermarkPdf, pageNumbersPdf, fillSignPdf, redactPdf (non-raster)', () async {
    final pdf = _makePdf(2);

    final wm = watermarkPdf(pdf, 'CONFIDENTIAL', 0.2, 1.0);
    expect(loadPdf(wm).pages.count, 2);

    final numbered = pageNumbersPdf(pdf, 'center', 'of');
    expect(loadPdf(numbered).pages.count, 2);

    final signed = fillSignPdf(
      pdf,
      const [
        SignItem(
          id: '1',
          kind: 'text',
          page: 0,
          x: 0.2,
          y: 0.3,
          w: 0.3,
          h: 0.05,
          text: 'Approved',
          fontSize: 14,
        ),
      ],
      const {},
    );
    expect(loadPdf(signed).pages.count, 2);

    final redacted = await redactPdf(
      pdf,
      const {
        '0': [
          [0.1, 0.1, 0.4, 0.1],
        ],
      },
      rasterize: false,
    );
    expect(loadPdf(redacted).pages.count, 2);
  });

  test('details, password protection, compression, zip, docx, and workflow', () async {
    final pdf = _makePdf(2);

    final withDetails = writeDetails(
      pdf,
      title: 'Annual Report',
      author: 'Sammy',
      subject: 'Finance',
      keywords: '2026, report',
    );
    final details = readDetails(withDetails);
    expect(details['title'], 'Annual Report');
    expect(details['author'], 'Sammy');

    final locked = setPdfPassword(pdf, 'secret123');
    expect(locked, isNotNull);
    expect(() => loadPdf(locked!), throwsA(isA<UserError>()));

    final unlocked = removePassword(locked!, password: 'secret123');
    final uDoc = loadPdf(unlocked);
    expect(uDoc.pages.count, 2);
    uDoc.dispose();

    final compressed = await compressPdf(pdf, 60, allowRasterize: false);
    expect(compressed.length, lessThanOrEqualTo(pdf.length));

    final sized = await compressToSize(pdf, '1', allowRasterize: false);
    expect(sized, isNotEmpty);

    final zipped = zipFiles([
      NamedBytes('one.pdf', pdf),
      NamedBytes('one.pdf', pdf),
    ]);
    final archive = ZipDecoder().decodeBytes(zipped);
    expect(archive.files.length, 2);

    final docx = pdfToDocx(pdf);
    final docxArchive = ZipDecoder().decodeBytes(docx);
    expect(
      docxArchive.files.any((f) => f.name == 'word/document.xml'),
      isTrue,
    );

    final wf = await runWorkflow(
      [NamedBytes('sample.pdf', pdf)],
      const [
        WorkflowStep(id: '1', op: 'watermark', opts: {'text': 'DRAFT'}),
        WorkflowStep(id: '2', op: 'pageNumbers', opts: {'position': 'right'}),
      ],
    );
    expect(wf.length, 1);
    expect(loadPdf(wf.first.bytes).pages.count, 2);
  });

  test('tool catalog exposes all 24 tools', () {
    expect(allTools.length, 24);
    expect(toolById('merge')?.title, 'Merge PDFs');
    expect(stepTools().any((t) => t.id == 'scan'), isFalse);
  });
}
