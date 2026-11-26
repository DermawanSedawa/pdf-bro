import 'dart:typed_data';
import 'dart:ui' show Color;

/// A user-facing error whose message is shown directly in the UI.
class UserError implements Exception {
  UserError(this.message);
  final String message;

  @override
  String toString() => message;
}

Never fail(String message) => throw UserError(message);

class NamedBytes {
  NamedBytes(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

class ToolOutput {
  ToolOutput(
    this.name,
    this.bytes, {
    this.ext = 'pdf',
    this.full = false,
  });

  final String name;
  final Uint8List bytes;
  final String ext;
  final bool full;
}

class SavedFile {
  const SavedFile({
    required this.name,
    required this.path,
    required this.size,
    required this.modified,
  });

  final String name;
  final String path;
  final int size;
  final int modified;
}

class AppFolder {
  const AppFolder({required this.name, required this.path});
  final String name;
  final String path;
}

class PickedFile {
  const PickedFile({
    required this.name,
    required this.path,
    this.size,
  });

  final String name;
  final String path;
  final int? size;

  Map<String, dynamic> toJson() => {
        'name': name,
        'uri': path,
        if (size != null) 'size': size,
      };

  factory PickedFile.fromJson(Map<String, dynamic> json) => PickedFile(
        name: (json['name'] as String?) ?? 'document.pdf',
        path: (json['uri'] as String?) ?? '',
        size: (json['size'] as num?)?.toInt(),
      );
}

class ToolDraft {
  const ToolDraft({
    required this.tool,
    required this.files,
    required this.opts,
  });

  final String tool;
  final List<PickedFile> files;
  final Map<String, dynamic> opts;

  Map<String, dynamic> toJson() => {
        'tool': tool,
        'files': files.map((f) => f.toJson()).toList(),
        'opts': opts,
      };

  factory ToolDraft.fromJson(Map<String, dynamic> json) => ToolDraft(
        tool: (json['tool'] as String?) ?? '',
        files: ((json['files'] as List<dynamic>?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PickedFile.fromJson)
            .toList(),
        opts: Map<String, dynamic>.from(
          (json['opts'] as Map?) ?? const <String, dynamic>{},
        ),
      );
}

class WorkflowStep {
  const WorkflowStep({
    required this.id,
    required this.op,
    required this.opts,
  });

  final String id;
  final String op;
  final Map<String, dynamic> opts;

  WorkflowStep copyWith({
    String? id,
    String? op,
    Map<String, dynamic>? opts,
  }) =>
      WorkflowStep(
        id: id ?? this.id,
        op: op ?? this.op,
        opts: opts ?? this.opts,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'op': op,
        'opts': opts,
      };

  factory WorkflowStep.fromJson(Map<String, dynamic> json) => WorkflowStep(
        id: (json['id'] as String?) ?? '',
        op: (json['op'] as String?) ?? '',
        opts: Map<String, dynamic>.from(
          (json['opts'] as Map?) ?? const <String, dynamic>{},
        ),
      );
}

class PageOrder {
  const PageOrder({
    required this.index,
    this.rotate = 0,
  });

  final int index;
  final int rotate;

  PageOrder copyWith({int? index, int? rotate}) => PageOrder(
        index: index ?? this.index,
        rotate: rotate ?? this.rotate,
      );

  Map<String, dynamic> toJson() => {'index': index, 'rotate': rotate};

  factory PageOrder.fromJson(Map<String, dynamic> json) => PageOrder(
        index: (json['index'] as num?)?.toInt() ?? 0,
        rotate: (json['rotate'] as num?)?.toInt() ?? 0,
      );
}

class SignItem {
  const SignItem({
    required this.id,
    required this.kind,
    required this.page,
    required this.x,
    required this.y,
    required this.w,
    required this.h,
    this.text = '',
    this.fontSize = 16,
    this.uri = '',
  });

  final String id;
  final String kind; // 'text' | 'image'
  final int page;
  final double x;
  final double y;
  final double w;
  final double h;
  final String text;
  final double fontSize;
  final String uri;

  SignItem copyWith({
    String? id,
    String? kind,
    int? page,
    double? x,
    double? y,
    double? w,
    double? h,
    String? text,
    double? fontSize,
    String? uri,
  }) =>
      SignItem(
        id: id ?? this.id,
        kind: kind ?? this.kind,
        page: page ?? this.page,
        x: x ?? this.x,
        y: y ?? this.y,
        w: w ?? this.w,
        h: h ?? this.h,
        text: text ?? this.text,
        fontSize: fontSize ?? this.fontSize,
        uri: uri ?? this.uri,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'page': page,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'text': text,
        'fontSize': fontSize,
        'uri': uri,
      };

  factory SignItem.fromJson(Map<String, dynamic> json) => SignItem(
        id: (json['id'] as String?) ?? '',
        kind: (json['kind'] as String?) ?? 'text',
        page: (json['page'] as num?)?.toInt() ?? 0,
        x: (json['x'] as num?)?.toDouble() ?? 0.1,
        y: (json['y'] as num?)?.toDouble() ?? 0.1,
        w: (json['w'] as num?)?.toDouble() ?? 0.3,
        h: (json['h'] as num?)?.toDouble() ?? 0.1,
        text: (json['text'] as String?) ?? '',
        fontSize: (json['fontSize'] as num?)?.toDouble() ?? 16,
        uri: (json['uri'] as String?) ?? '',
      );
}

enum ScanMode {
  document('Document'),
  book('Book'),
  idCard('ID Card'),
  businessCard('Business'),
  whiteboard('Whiteboard');

  const ScanMode(this.label);
  final String label;
}

enum ScanFilter {
  original('Original'),
  auto('Auto'),
  lightText('Light text'),
  grayscale('Grayscale'),
  whiteboard('Whiteboard');

  const ScanFilter(this.label);
  final String label;
}

class BrushStroke {
  const BrushStroke({
    required this.points,
    required this.color,
    required this.width,
  });

  final List<(double, double)> points; // normalized 0..1 coordinates
  final Color color;
  final double width;
}

class ScannedPage {
  ScannedPage({
    required this.id,
    required this.sourcePath,
    this.rotation = 0,
    this.filter = ScanFilter.auto,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.crop = const [0.0, 0.0, 1.0, 1.0],
    this.strokes = const [],
    this.processedBytes,
  });

  final String id;
  final String sourcePath;
  int rotation; // 0, 90, 180, 270
  ScanFilter filter;
  double brightness; // -0.5 .. 0.5
  double contrast; // 0.5 .. 2.0
  List<double> crop; // [left, top, right, bottom] normalized 0..1
  List<BrushStroke> strokes;
  Uint8List? processedBytes;
}

class SyncedEntry {
  const SyncedEntry({
    required this.id,
    required this.driveModified,
    required this.localModified,
    required this.size,
  });

  final String id;
  final String driveModified;
  final int localModified;
  final int size;

  Map<String, dynamic> toJson() => {
        'id': id,
        'driveModified': driveModified,
        'localModified': localModified,
        'size': size,
      };

  factory SyncedEntry.fromJson(Map<String, dynamic> json) => SyncedEntry(
        id: (json['id'] as String?) ?? '',
        driveModified: (json['driveModified'] as String?) ?? '',
        localModified: (json['localModified'] as num?)?.toInt() ?? 0,
        size: (json['size'] as num?)?.toInt() ?? 0,
      );
}

class DriveFile {
  const DriveFile({
    required this.id,
    required this.name,
    required this.folder,
    required this.size,
    required this.modified,
    required this.modifiedTime,
  });

  final String id;
  final String name;
  final String folder;
  final int size;
  final int modified;
  final String modifiedTime;
}

class DriveListing {
  const DriveListing({
    required this.folders,
    required this.files,
  });

  final List<String> folders;
  final List<DriveFile> files;
}

class BackupState {
  const BackupState({
    this.enabled = false,
    this.email,
    this.folderId,
    this.entries = const {},
    this.folders = const {},
    this.driveOnly = const {},
    this.lastSync,
    this.error,
  });

  final bool enabled;
  final String? email;
  final String? folderId;
  final Map<String, SyncedEntry> entries;
  final Map<String, String> folders;
  final Map<String, bool> driveOnly;
  final int? lastSync;
  final String? error;

  BackupState copyWith({
    bool? enabled,
    String? email,
    String? folderId,
    Map<String, SyncedEntry>? entries,
    Map<String, String>? folders,
    Map<String, bool>? driveOnly,
    int? lastSync,
    String? error,
    bool clearError = false,
    bool clearEmail = false,
    bool clearFolderId = false,
    bool clearLastSync = false,
  }) =>
      BackupState(
        enabled: enabled ?? this.enabled,
        email: clearEmail ? null : (email ?? this.email),
        folderId: clearFolderId ? null : (folderId ?? this.folderId),
        entries: entries ?? this.entries,
        folders: folders ?? this.folders,
        driveOnly: driveOnly ?? this.driveOnly,
        lastSync: clearLastSync ? null : (lastSync ?? this.lastSync),
        error: clearError ? null : (error ?? this.error),
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        if (email != null) 'email': email,
        if (folderId != null) 'folderId': folderId,
        'entries': entries.map((k, v) => MapEntry(k, v.toJson())),
        'folders': folders,
        'driveOnly': driveOnly,
        if (lastSync != null) 'lastSync': lastSync,
        if (error != null) 'error': error,
      };

  factory BackupState.fromJson(Map<String, dynamic> json) => BackupState(
        enabled: (json['enabled'] as bool?) ?? false,
        email: json['email'] as String?,
        folderId: json['folderId'] as String?,
        entries: ((json['entries'] as Map?) ?? const {})
            .map((k, v) => MapEntry(
                  k.toString(),
                  SyncedEntry.fromJson(Map<String, dynamic>.from(v as Map)),
                )),
        folders: ((json['folders'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k.toString(), v.toString())),
        driveOnly: ((json['driveOnly'] as Map?) ?? const {})
            .map((k, v) => MapEntry(k.toString(), v == true)),
        lastSync: (json['lastSync'] as num?)?.toInt(),
        error: json['error'] as String?,
      );
}
