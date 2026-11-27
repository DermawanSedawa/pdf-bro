import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' as pdfrx;

class OcrWordBox {
  const OcrWordBox({
    required this.text,
    required this.normRect, // normalized 0..1 relative to page
  });

  final String text;
  final Rect normRect;
}

class OcrPageResult {
  const OcrPageResult({
    required this.width,
    required this.height,
    required this.words,
  });

  final int width;
  final int height;
  final List<OcrWordBox> words;
}

class RenderedPage {
  const RenderedPage({
    required this.width,
    required this.height,
    required this.jpegBytes,
  });

  final int width;
  final int height;
  final Uint8List jpegBytes;
}

/// Optional native PDFium + ML Kit rasterizer/OCR bridge.
/// Separated from pure-Dart `pdf_engine.dart` so unit tests run without native channels.
abstract final class PdfRasterizer {
  static Future<int> pageCount(Uint8List bytes, {String? password}) async {
    final doc = await pdfrx.PdfDocument.openData(
      bytes,
      passwordProvider: password != null ? () => password : null,
    );
    try {
      return doc.pages.length;
    } finally {
      await doc.dispose();
    }
  }

  static Future<List<Uint8List>> renderThumbnails(
    Uint8List bytes, {
    int maxDim = 220,
    String? password,
  }) async {
    final doc = await pdfrx.PdfDocument.openData(
      bytes,
      passwordProvider: password != null ? () => password : null,
    );
    final thumbs = <Uint8List>[];
    try {
      for (final page in doc.pages) {
        final scale = maxDim / (page.width > page.height ? page.width : page.height);
        final w = (page.width * scale).round().clamp(1, maxDim);
        final h = (page.height * scale).round().clamp(1, maxDim);
        final rendered = await page.render(
          width: w,
          height: h,
          backgroundColor: 0xFFFFFFFF,
        );
        if (rendered == null) {
          thumbs.add(Uint8List(0));
          continue;
        }
        try {
          final image = img.Image.fromBytes(
            width: rendered.width,
            height: rendered.height,
            bytes: rendered.pixels.buffer,
            numChannels: 4,
            order: img.ChannelOrder.bgra,
          );
          thumbs.add(Uint8List.fromList(img.encodePng(image)));
        } finally {
          rendered.dispose();
        }
      }
      return thumbs;
    } finally {
      await doc.dispose();
    }
  }

  static Future<List<RenderedPage>> renderPagesAsJpeg(
    Uint8List bytes, {
    int quality = 85,
    int maxSide = 1600,
    String? password,
  }) async {
    final doc = await pdfrx.PdfDocument.openData(
      bytes,
      passwordProvider: password != null ? () => password : null,
    );
    final out = <RenderedPage>[];
    try {
      for (final page in doc.pages) {
        final longest = page.width > page.height ? page.width : page.height;
        final scale = maxSide > 0 ? (maxSide / longest).clamp(0.2, 2.5) : 1.5;
        final w = (page.width * scale).round().clamp(1, 3200);
        final h = (page.height * scale).round().clamp(1, 3200);
        final rendered = await page.render(
          width: w,
          height: h,
          backgroundColor: 0xFFFFFFFF,
        );
        if (rendered == null) continue;
        try {
          final image = img.Image.fromBytes(
            width: rendered.width,
            height: rendered.height,
            bytes: rendered.pixels.buffer,
            numChannels: 4,
            order: img.ChannelOrder.bgra,
          );
          final jpg = Uint8List.fromList(img.encodeJpg(image, quality: quality));
          out.add(RenderedPage(width: w, height: h, jpegBytes: jpg));
        } finally {
          rendered.dispose();
        }
      }
      return out;
    } finally {
      await doc.dispose();
    }
  }

  static Future<List<OcrPageResult>> recognizePdfPages(Uint8List bytes) async {
    final pages = await renderPagesAsJpeg(bytes, quality: 90, maxSide: 1800);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final tempDir = await Directory.systemTemp.createTemp('ocr_pages_');
    final results = <OcrPageResult>[];
    try {
      for (var i = 0; i < pages.length; i++) {
        final rp = pages[i];
        final tmpFile = File(p.join(tempDir.path, 'page_$i.jpg'));
        await tmpFile.writeAsBytes(rp.jpegBytes, flush: true);
        final input = InputImage.fromFilePath(tmpFile.path);
        final recognized = await recognizer.processImage(input);
        final words = <OcrWordBox>[];
        for (final block in recognized.blocks) {
          for (final line in block.lines) {
            final bb = line.boundingBox;
            final norm = Rect.fromLTWH(
              (bb.left / rp.width).clamp(0.0, 1.0),
              (bb.top / rp.height).clamp(0.0, 1.0),
              (bb.width / rp.width).clamp(0.0, 1.0),
              (bb.height / rp.height).clamp(0.0, 1.0),
            );
            if (line.text.trim().isNotEmpty) {
              words.add(OcrWordBox(text: line.text, normRect: norm));
            }
          }
        }
        results.add(
          OcrPageResult(width: rp.width, height: rp.height, words: words),
        );
      }
      return results;
    } finally {
      await recognizer.close();
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    }
  }

  static Future<List<OcrWordBox>> recognizeImageFile(
    String path,
    int imgWidth,
    int imgHeight,
  ) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognized = await recognizer.processImage(InputImage.fromFilePath(path));
      final words = <OcrWordBox>[];
      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          final bb = line.boundingBox;
          final norm = Rect.fromLTWH(
            (bb.left / imgWidth).clamp(0.0, 1.0),
            (bb.top / imgHeight).clamp(0.0, 1.0),
            (bb.width / imgWidth).clamp(0.0, 1.0),
            (bb.height / imgHeight).clamp(0.0, 1.0),
          );
          if (line.text.trim().isNotEmpty) {
            words.add(OcrWordBox(text: line.text, normRect: norm));
          }
        }
      }
      return words;
    } finally {
      await recognizer.close();
    }
  }
}
