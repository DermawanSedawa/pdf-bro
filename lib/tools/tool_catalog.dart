import 'dart:async';
import 'package:flutter/services.dart';

import '../models/models.dart';
import '../services/pdf_engine.dart';

enum ToolInput { pdf, pdfs, images }

sealed class OptDef {
  const OptDef(this.key, this.label, {this.visible});
  final String key;
  final String label;
  final bool Function(Map<String, dynamic>)? visible;
}

class SegOpt extends OptDef {
  const SegOpt(
    super.key,
    super.label,
    this.choices,
    this.def, {
    super.visible,
  });

  final List<(String, String)> choices;
  final String def;
}

class TextOpt extends OptDef {
  const TextOpt(
    super.key,
    super.label,
    this.def, {
    this.placeholder = '',
    this.keyboard = TextInputType.text,
    this.strip,
    this.obscure = false,
    super.visible,
  });

  final String def;
  final String placeholder;
  final TextInputType keyboard;
  final RegExp? strip;
  final bool obscure;
}

class ToggleOpt extends OptDef {
  const ToggleOpt(
    super.key,
    super.label,
    this.def, {
    super.visible,
  });

  final bool def;
}

class StepConfig {
  const StepConfig(this.title, this.opts, this.fixed);
  final String title;
  final List<OptDef> opts;
  final Map<String, dynamic> fixed;
}

class PdfTool {
  const PdfTool({
    required this.id,
    required this.section,
    required this.title,
    required this.desc,
    required this.cta,
    required this.doing,
    required this.input,
    this.min,
    this.noPreview = false,
    this.opts = const [],
    this.step,
    required this.run,
  });

  final String id;
  final int section;
  final String title;
  final String desc;
  final String cta;
  final String doing;
  final ToolInput input;
  final int? min;
  final bool noPreview;
  final List<OptDef> opts;
  final StepConfig? step;
  final Future<List<ToolOutput>> Function(
    List<NamedBytes> files,
    Map<String, dynamic> opts,
  ) run;

  String get stepTitle => step?.title ?? title;
  List<OptDef> get stepOpts => step?.opts ?? opts;
}

const List<String> toolSections = [
  'Capture',
  'Combine & split',
  'Arrange pages',
  'Fill & mark up',
  'Protect & shrink',
  'Automate',
];

Map<String, dynamic> defaultOpts(List<OptDef> defs) {
  final m = <String, dynamic>{};
  for (final d in defs) {
    m[d.key] = switch (d) {
      SegOpt s => s.def,
      TextOpt t => t.def,
      ToggleOpt b => b.def,
    };
  }
  return m;
}

String optStr(Map<String, dynamic> o, String k, [String def = '']) {
  final v = o[k];
  return v == null ? def : v.toString();
}

bool optBool(Map<String, dynamic> o, String k, [bool def = false]) {
  final v = o[k];
  if (v is bool) return v;
  return def;
}

final _squeezeOpt = SegOpt(
  'mode',
  'Compress by',
  const [('level', 'Level'), ('size', 'Fit under a size')],
  'level',
);
final _qualityOpt = SegOpt(
  'quality',
  'Compression level',
  const [('80', 'Light'), ('60', 'Balanced'), ('35', 'Strong')],
  '60',
  visible: (o) => optStr(o, 'mode') != 'size',
);
final _targetOpt = TextOpt(
  'targetMB',
  'Fit under (MB)',
  '2',
  placeholder: '2',
  keyboard: const TextInputType.numberWithOptions(decimal: true),
  strip: RegExp(r'[^0-9.]'),
  visible: (o) => optStr(o, 'mode') == 'size',
);

final List<OptDef> cropOpts = [
  const SegOpt(
    'mode',
    'Mode',
    [('crop', 'Crop pages'), ('resize', 'Resize pages')],
    'crop',
  ),
  SegOpt(
    'size',
    'Page size',
    pageSizes.keys.map((k) => (k, k)).toList(),
    'A4',
    visible: (o) => optStr(o, 'mode') == 'resize',
  ),
];

Future<List<ToolOutput>> _one(
  String suffix,
  FutureOr<Uint8List> Function(Uint8List bytes, Map<String, dynamic> opts) fn,
  List<NamedBytes> files,
  Map<String, dynamic> opts,
) async {
  return [ToolOutput(suffix, await fn(files[0].bytes, opts))];
}

Future<List<ToolOutput>> _many(
  FutureOr<List<NamedBytes>> Function(Uint8List bytes, Map<String, dynamic> opts) fn,
  List<NamedBytes> files,
  Map<String, dynamic> opts,
) async {
  final res = await fn(files[0].bytes, opts);
  return res.map((e) => ToolOutput(e.name, e.bytes)).toList();
}

const Set<String> _notWorkflowSteps = {
  'scan',
  'workflow',
  'organize',
  'redact',
  'fillSign',
  'zip',
  'password',
  'unlock',
  'metadata',
};

List<PdfTool> stepTools() =>
    allTools.where((t) => !_notWorkflowSteps.contains(t.id)).toList();

PdfTool? toolById(String? id) {
  if (id == null) return null;
  for (final t in allTools) {
    if (t.id == id) return t;
  }
  return null;
}

Future<List<ToolOutput>> runWorkflow(
  List<NamedBytes> files,
  List<WorkflowStep> steps,
) async {
  if (steps.isEmpty) fail('Add at least one step.');
  var cur = files
      .map(
        (f) => NamedBytes(
          f.name.replaceAll(RegExp(r'\.pdf$', caseSensitive: false), ''),
          f.bytes,
        ),
      )
      .toList();

  for (final step in steps) {
    final t = toolById(step.op);
    if (t == null) {
      fail('A step in this workflow is no longer available. Remove it and try again.');
    }
    final opts = <String, dynamic>{
      ...step.opts,
      if (t.step != null) ...t.step!.fixed,
    };
    if (t.input == ToolInput.pdfs) {
      final base = cur[0].name;
      final outs = await t.run(cur, opts);
      cur = outs.map((o) => NamedBytes('$base-${o.name}', o.bytes)).toList();
      continue;
    }
    final next = <NamedBytes>[];
    for (final f in cur) {
      final outs = await t.run([f], opts);
      for (final o in outs) {
        next.add(
          NamedBytes(outs.length > 1 ? '${f.name}-${o.name}' : f.name, o.bytes),
        );
      }
    }
    cur = next;
  }
  if (cur.length == 1) {
    return [ToolOutput('processed', cur[0].bytes)];
  }
  return cur
      .map((f) => ToolOutput('${f.name}-processed', f.bytes, full: true))
      .toList();
}

final List<PdfTool> allTools = [
  PdfTool(
    id: 'scan',
    section: 0,
    title: 'Scan Document',
    desc:
        'Use your camera to scan any document and export it as a PDF, processed on your phone.',
    cta: 'Create PDF',
    doing: 'Building PDF',
    input: ToolInput.images,
    run: (_, _) async => fail('Open the scanner from the Scan button.'),
  ),
  PdfTool(
    id: 'workflow',
    section: 5,
    title: 'PDF Workflow Builder',
    desc:
        'Pick one or more PDFs, then chain any tools in order — merge, watermark, compress, split and more in one go.',
    cta: 'Run workflow',
    doing: 'Running your steps',
    input: ToolInput.pdfs,
    min: 1,
    run: (files, o) async {
      final raw = (o['steps'] as List?) ?? const [];
      final steps = raw
          .map((e) => e is WorkflowStep
              ? e
              : WorkflowStep.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      return runWorkflow(files, steps);
    },
  ),
  PdfTool(
    id: 'merge',
    section: 1,
    title: 'Merge PDFs',
    desc: 'Combine multiple PDFs into one document. Reorder files before merging.',
    cta: 'Merge PDFs',
    doing: 'Merging',
    input: ToolInput.pdfs,
    run: (files, _) async => [ToolOutput('merged', mergePdfs(files))],
  ),
  PdfTool(
    id: 'alternate',
    section: 1,
    title: 'Alternate & Mix PDF',
    desc:
        'Interleave the pages of two or more PDFs, one page from each in turn.',
    cta: 'Mix pages',
    doing: 'Interleaving pages',
    input: ToolInput.pdfs,
    opts: const [
      ToggleOpt('reverse', 'Reverse later files (back sides of a duplex scan)', false),
    ],
    run: (files, o) async => [
      ToolOutput(
        'mixed',
        alternatePdfs(files, reverse: optBool(o, 'reverse')),
      ),
    ],
  ),
  PdfTool(
    id: 'compress',
    section: 4,
    title: 'Compress PDF',
    desc:
        'Shrink the photos and scans inside a PDF so the file gets much smaller. Text stays sharp.',
    cta: 'Compress PDF',
    doing: 'Recompressing images',
    input: ToolInput.pdf,
    opts: [_squeezeOpt, _qualityOpt, _targetOpt],
    run: (files, o) => _one(
      'compressed',
      (b, o) async => optStr(o, 'mode') == 'size'
          ? compressToSize(b, optStr(o, 'targetMB', '2'))
          : compressPdf(b, int.tryParse(optStr(o, 'quality', '60')) ?? 60),
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'split',
    section: 1,
    title: 'Split PDF',
    desc: 'Separate PDF into individual pages or extract specific ranges.',
    cta: 'Split PDF',
    doing: 'Splitting',
    input: ToolInput.pdf,
    opts: [
      const SegOpt(
        'mode',
        'Split into',
        [('every', 'Every page'), ('ranges', 'Custom ranges')],
        'every',
      ),
      TextOpt(
        'ranges',
        'Page ranges — one file per range',
        '',
        placeholder: '1-3, 4-6, 7-',
        strip: RegExp(r'[^0-9,\-\s]'),
        visible: (o) => optStr(o, 'mode') == 'ranges',
      ),
    ],
    run: (files, o) => _many(
      (b, o) => splitPdf(b, optStr(o, 'mode', 'every'), optStr(o, 'ranges')),
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'splitText',
    section: 1,
    title: 'Split PDF by Text',
    desc: 'Start a new file at every page containing a phrase you choose.',
    cta: 'Split by text',
    doing: 'Reading every page',
    input: ToolInput.pdf,
    opts: const [
      TextOpt(
        'phrase',
        'Start a new file at pages containing',
        '',
        placeholder: 'e.g. Invoice No.',
      ),
    ],
    run: (files, o) =>
        _many((b, o) => splitByText(b, optStr(o, 'phrase')), files, o),
  ),
  PdfTool(
    id: 'splitBookmarks',
    section: 1,
    title: 'Split PDF by Bookmarks',
    desc: 'Turn each chapter or bookmarked section into its own PDF file.',
    cta: 'Split by bookmarks',
    doing: 'Reading bookmarks',
    input: ToolInput.pdf,
    run: (files, o) => _many((b, _) => splitByBookmarks(b), files, o),
  ),
  PdfTool(
    id: 'splitHalf',
    section: 1,
    title: 'Split PDF in Half',
    desc:
        'Cut a PDF into two files, or slice every page down the middle for book scans.',
    cta: 'Split in half',
    doing: 'Cutting pages',
    input: ToolInput.pdf,
    opts: const [
      SegOpt(
        'mode',
        'How to split',
        [
          ('file', 'Two files'),
          ('vertical', 'Left | Right'),
          ('horizontal', 'Top / Bottom'),
        ],
        'file',
      ),
    ],
    run: (files, o) =>
        _many((b, o) => splitHalf(b, optStr(o, 'mode', 'file')), files, o),
  ),
  PdfTool(
    id: 'splitSize',
    section: 1,
    title: 'Split PDF by Size',
    desc:
        'Break a large PDF into parts that each stay under a file size limit.',
    cta: 'Split by size',
    doing: 'Measuring parts',
    input: ToolInput.pdf,
    opts: [
      TextOpt(
        'maxMB',
        'Max size per part (MB)',
        '5',
        placeholder: '5',
        keyboard: const TextInputType.numberWithOptions(decimal: true),
        strip: RegExp(r'[^0-9.]'),
      ),
    ],
    run: (files, o) =>
        _many((b, o) => splitBySize(b, optStr(o, 'maxMB', '5')), files, o),
  ),
  PdfTool(
    id: 'organize',
    section: 2,
    title: 'Organize Pages',
    desc: 'Rotate, delete, reorder, or rearrange PDF pages easily.',
    cta: 'Save pages',
    doing: 'Saving your page order',
    input: ToolInput.pdf,
    noPreview: true,
    run: (files, o) => _one(
      'organized',
      (b, o) {
        final raw = (o['order'] as List?) ?? const [];
        final order = raw
            .map((e) => e is PageOrder
                ? e
                : PageOrder.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        return organizePdf(b, order);
      },
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'rotate',
    section: 2,
    title: 'Rotate PDF',
    desc: 'Rotate individual pages or the entire PDF — 90°, 180°, 270°.',
    cta: 'Rotate PDF',
    doing: 'Rotating',
    input: ToolInput.pdf,
    opts: [
      const SegOpt(
        'angle',
        'Rotate clockwise by',
        [('90', '90°'), ('180', '180°'), ('270', '270°')],
        '90',
      ),
      TextOpt(
        'pages',
        'Pages (leave blank for all)',
        '',
        placeholder: 'e.g. 1, 3-5',
        strip: RegExp(r'[^0-9,\-\s]'),
      ),
    ],
    run: (files, o) => _one(
      'rotated',
      (b, o) => rotatePdf(
        b,
        int.tryParse(optStr(o, 'angle', '90')) ?? 90,
        optStr(o, 'pages'),
      ),
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'flip',
    section: 2,
    title: 'Flip PDF',
    desc: 'Mirror every page of a PDF horizontally, vertically or both.',
    cta: 'Flip PDF',
    doing: 'Mirroring pages',
    input: ToolInput.pdf,
    opts: const [
      SegOpt(
        'axis',
        'Mirror',
        [('h', 'Horizontal'), ('v', 'Vertical'), ('both', 'Both')],
        'h',
      ),
    ],
    run: (files, o) =>
        _one('flipped', (b, o) => flipPdf(b, optStr(o, 'axis', 'h')), files, o),
  ),
  PdfTool(
    id: 'nup',
    section: 2,
    title: 'Multiple Pages Per Sheet',
    desc: 'Place 2, 4, 6, 9 or 16 PDF pages on a single sheet to save paper.',
    cta: 'Arrange on sheets',
    doing: 'Laying out sheets',
    input: ToolInput.pdf,
    opts: const [
      SegOpt(
        'perSheet',
        'Pages per sheet',
        [('2', '2'), ('4', '4'), ('6', '6'), ('9', '9'), ('16', '16')],
        '4',
      ),
      ToggleOpt('lines', 'Thin lines between pages', false),
    ],
    run: (files, o) => _one(
      'n-up',
      (b, o) => nUpPdf(
        b,
        optStr(o, 'perSheet', '4'),
        lines: optBool(o, 'lines'),
      ),
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'crop',
    section: 2,
    title: 'Crop & Resize',
    desc:
        'Trim margins automatically or pull the corners in to keep just the part you want, or resize every page to a standard size (A4, Letter).',
    cta: 'Apply',
    doing: 'Resizing pages',
    input: ToolInput.pdf,
    opts: cropOpts,
    step: StepConfig(
      'Resize pages',
      [
        SegOpt(
          'size',
          'Page size',
          pageSizes.keys.map((k) => (k, k)).toList(),
          'A4',
        ),
      ],
      const {'mode': 'resize'},
    ),
    run: (files, o) => _one(
      'resized',
      (b, o) {
        final rawBoxes = (o['boxes'] as Map?) ?? const {};
        final boxes = <String, List<double>>{};
        for (final entry in rawBoxes.entries) {
          final list = (entry.value as List)
              .map((n) => (n as num).toDouble())
              .toList();
          boxes[entry.key.toString()] = list;
        }
        return cropResizePdf(
          b,
          optStr(o, 'mode', 'crop'),
          optStr(o, 'size', 'A4'),
          boxes,
        );
      },
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'zip',
    section: 1,
    title: 'PDF to ZIP',
    desc: 'Bundle multiple PDFs into a single compressed ZIP archive.',
    cta: 'Create ZIP',
    doing: 'Zipping',
    input: ToolInput.pdfs,
    min: 1,
    noPreview: true,
    run: (files, _) async => [
      ToolOutput('bundle', zipFiles(files), ext: 'zip'),
    ],
  ),
  PdfTool(
    id: 'fillSign',
    section: 3,
    title: 'Fill & Sign',
    desc:
        'Type straight onto a form and drop in a picture of your signature, anywhere on any page — a real form or a scan of one.',
    cta: 'Apply',
    doing: 'Writing on the pages',
    input: ToolInput.pdf,
    run: (files, o) => _one(
      'signed',
      (b, o) {
        final rawItems = (o['items'] as List?) ?? const [];
        final items = rawItems
            .map((e) => e is SignItem
                ? e
                : SignItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
        final rawImages = (o['images'] as Map?) ?? const {};
        final images = <String, Uint8List>{};
        for (final entry in rawImages.entries) {
          if (entry.value is Uint8List) {
            images[entry.key.toString()] = entry.value as Uint8List;
          }
        }
        return fillSignPdf(b, items, images);
      },
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'watermark',
    section: 3,
    title: 'Add Watermark',
    desc: 'Stamp diagonal text like CONFIDENTIAL or DRAFT across every page.',
    cta: 'Add watermark',
    doing: 'Stamping every page',
    input: ToolInput.pdf,
    opts: const [
      TextOpt('text', 'Watermark text', 'CONFIDENTIAL', placeholder: 'CONFIDENTIAL'),
      SegOpt(
        'scale',
        'Size',
        [('0.6', 'Small'), ('1', 'Medium'), ('1.4', 'Large')],
        '1',
      ),
      SegOpt(
        'opacity',
        'Opacity',
        [('0.1', '10%'), ('0.2', '20%'), ('0.35', '35%')],
        '0.2',
      ),
    ],
    run: (files, o) => _one(
      'watermarked',
      (b, o) => watermarkPdf(
        b,
        optStr(o, 'text', 'CONFIDENTIAL'),
        double.tryParse(optStr(o, 'opacity', '0.2')) ?? 0.2,
        double.tryParse(optStr(o, 'scale', '1')) ?? 1.0,
      ),
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'pageNumbers',
    section: 3,
    title: 'Add Page Numbers',
    desc: 'Number every page at the bottom, left, center or right.',
    cta: 'Add page numbers',
    doing: 'Numbering pages',
    input: ToolInput.pdf,
    opts: const [
      SegOpt(
        'position',
        'Position',
        [('left', 'Left'), ('center', 'Center'), ('right', 'Right')],
        'center',
      ),
      SegOpt(
        'format',
        'Format',
        [('n', '1, 2, 3'), ('of', 'Page 1 of N')],
        'n',
      ),
    ],
    run: (files, o) => _one(
      'numbered',
      (b, o) => pageNumbersPdf(
        b,
        optStr(o, 'position', 'center'),
        optStr(o, 'format', 'n'),
      ),
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'redact',
    section: 3,
    title: 'Redact PDF',
    desc:
        'Black out names, numbers or anything private for good, so it can’t be copied, searched or uncovered.',
    cta: 'Redact PDF',
    doing: 'Blacking out',
    input: ToolInput.pdf,
    run: (files, o) => _one(
      'redacted',
      (b, o) async {
        final rawBoxes = (o['boxes'] as Map?) ?? const {};
        final boxes = <String, List<List<double>>>{};
        for (final entry in rawBoxes.entries) {
          final rects = (entry.value as List)
              .map((r) => (r as List).map((n) => (n as num).toDouble()).toList())
              .toList();
          if (rects.isNotEmpty) boxes[entry.key.toString()] = rects;
        }
        return redactPdf(b, boxes);
      },
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'ocr',
    section: 4,
    title: 'OCR Scanned PDF',
    desc:
        'Read the text in a scanned PDF and lay it invisibly over the pages, so it can be searched, selected and copied. Runs on your phone.',
    cta: 'Make searchable',
    doing: 'Reading every page',
    input: ToolInput.pdf,
    run: (files, _) => _one('searchable', (b, _) => ocrPdf(b), files, const {}),
  ),
  PdfTool(
    id: 'unlock',
    section: 4,
    title: 'Remove Password',
    desc:
        'Save a copy of a locked PDF that opens without its password and has no restrictions.',
    cta: 'Remove password',
    doing: 'Unlocking',
    input: ToolInput.pdf,
    noPreview: true,
    run: (files, o) => _one(
      'unlocked',
      (b, o) => removePassword(
        b,
        password: optStr(o, 'unlockPassword').isEmpty
            ? null
            : optStr(o, 'unlockPassword'),
      ),
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'metadata',
    section: 3,
    title: 'Edit PDF Details',
    desc:
        'Change the title, author, subject and keywords other apps and Drive show for a PDF.',
    cta: 'Save details',
    doing: 'Saving details',
    input: ToolInput.pdf,
    noPreview: true,
    run: (files, o) => _one(
      'details',
      (b, o) => writeDetails(
        b,
        title: optStr(o, 'title'),
        author: optStr(o, 'author'),
        subject: optStr(o, 'subject'),
        keywords: optStr(o, 'keywords'),
      ),
      files,
      o,
    ),
  ),
  PdfTool(
    id: 'password',
    section: 4,
    title: 'Set Password',
    desc: 'Lock a PDF so it asks for a password before it opens.',
    cta: 'Set password',
    doing: 'Encrypting',
    input: ToolInput.pdf,
    noPreview: true,
    opts: const [
      TextOpt(
        'password',
        'Password',
        '',
        placeholder: 'Type a password',
        obscure: true,
      ),
    ],
    run: (files, o) => _one(
      'protected',
      (b, o) {
        final pw = optStr(o, 'password');
        if (pw.isEmpty) fail('Enter a password.');
        final out = setPdfPassword(b, pw);
        if (out == null) fail('This PDF already has a password.');
        return out;
      },
      files,
      o,
    ),
  ),
];
