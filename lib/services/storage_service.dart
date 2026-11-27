import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' hide PickedFile;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/models.dart';

final _badFileChars = RegExp(r'[\\/:*?"<>|]+');

String cleanName(String s) => s.replaceAll(_badFileChars, '_').trim();

class StorageService extends ChangeNotifier {
  int _version = 0;
  int get version => _version;

  Directory? _docsDir;
  Directory? _cacheDir;
  VoidCallback? onLocalChange;

  Future<void> init([Directory? customDocsDir, Directory? customCacheDir]) async {
    _docsDir = customDocsDir ?? await getApplicationDocumentsDirectory();
    _cacheDir = customCacheDir ?? await getTemporaryDirectory();
    await rootFolder();
    notifyListeners();
  }

  Directory get docsDir {
    final d = _docsDir;
    if (d == null) {
      throw StateError('StorageService not initialized');
    }
    return d;
  }

  Directory get cacheDir => _cacheDir ?? Directory.systemTemp;

  Future<Directory> rootFolder() async {
    final dir = Directory(p.join(docsDir.path, 'PDF Bro'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Directory rootFolderSync() {
    final dir = Directory(p.join(docsDir.path, 'PDF Bro'));
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    return dir;
  }

  void changed() {
    _version++;
    notifyListeners();
    onLocalChange?.call();
  }

  void refreshOnly() {
    _version++;
    notifyListeners();
  }

  bool _insideRoot(String targetPath) {
    final root = p.canonicalize(rootFolderSync().path);
    final canon = p.canonicalize(targetPath);
    return canon == root || p.isWithin(root, canon);
  }

  File _freeFile(String base, String ext, [Directory? dir]) {
    final targetDir = dir ?? rootFolderSync();
    if (!targetDir.existsSync()) targetDir.createSync(recursive: true);
    final clean = cleanName(base);
    final stemName = clean.isEmpty ? 'document' : clean;
    var candidate = File(p.join(targetDir.path, '$stemName.$ext'));
    var i = 2;
    while (candidate.existsSync()) {
      candidate = File(p.join(targetDir.path, '$stemName (${i++}).$ext'));
    }
    return candidate;
  }

  AppFolder createFolder(String name) {
    final clean = cleanName(name);
    final base = clean.isEmpty ? 'New Folder' : clean;
    final root = rootFolderSync();
    var d = Directory(p.join(root.path, base));
    var i = 2;
    while (d.existsSync()) {
      d = Directory(p.join(root.path, '$base (${i++})'));
    }
    d.createSync(recursive: true);
    changed();
    return AppFolder(name: p.basename(d.path), path: d.path);
  }

  List<AppFolder> listFolders() {
    if (_docsDir == null) return const [];
    final root = rootFolderSync();
    final dirs = root
        .listSync()
        .whereType<Directory>()
        .map((d) => AppFolder(name: p.basename(d.path), path: d.path))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return dirs;
  }

  void renameFolder(String folderPath, String newName) {
    final clean = cleanName(newName);
    final d = Directory(folderPath);
    if (clean.isEmpty || !d.existsSync() || p.basename(d.path) == clean) return;
    final target = Directory(p.join(rootFolderSync().path, clean));
    if (target.existsSync()) return;
    d.renameSync(target.path);
    changed();
  }

  void removeFolder(String folderPath) {
    if (!_insideRoot(folderPath)) return;
    final d = Directory(folderPath);
    if (d.existsSync()) d.deleteSync(recursive: true);
    changed();
  }

  void removeFile(String filePath) {
    if (!_insideRoot(filePath)) return;
    final f = File(filePath);
    if (f.existsSync()) f.deleteSync();
    changed();
  }

  void clearFiles() {
    final root = rootFolderSync();
    if (root.existsSync()) root.deleteSync(recursive: true);
    rootFolderSync();
    changed();
  }

  SavedFile _toSaved(File f) {
    final stat = f.statSync();
    return SavedFile(
      name: p.basename(f.path),
      path: f.path,
      size: stat.size,
      modified: stat.modified.millisecondsSinceEpoch,
    );
  }

  SavedFile saveBytes(
    String base,
    String ext,
    Uint8List bytes, {
    String? folder,
  }) {
    final dir = folder != null ? Directory(folder) : rootFolderSync();
    final f = _freeFile(base, ext, dir);
    f.writeAsBytesSync(bytes, flush: true);
    changed();
    return _toSaved(f);
  }

  SavedFile renameFile(SavedFile file, String newName) {
    final ext = p.extension(file.name).replaceFirst('.', '');
    final resolvedExt = ext.isEmpty ? 'pdf' : ext;
    final base = newName
        .trim()
        .replaceAll(RegExp('\\.$resolvedExt\$', caseSensitive: false), '');
    if (base.isEmpty || '$base.$resolvedExt' == file.name) return file;
    final src = File(file.path);
    final dest = _freeFile(base, resolvedExt, src.parent);
    src.renameSync(dest.path);
    changed();
    return _toSaved(dest);
  }

  void moveFile(String filePath, String folderPath) {
    final src = File(filePath);
    if (!src.existsSync()) return;
    final name = p.basename(src.path);
    final ext = p.extension(name).replaceFirst('.', '');
    final base = p.basenameWithoutExtension(name);
    final target = _freeFile(
      base,
      ext.isEmpty ? 'pdf' : ext,
      Directory(folderPath),
    );
    try {
      src.renameSync(target.path);
    } catch (_) {
      src.copySync(target.path);
      src.deleteSync();
    }
    changed();
  }

  void moveFileToRoot(String filePath) =>
      moveFile(filePath, rootFolderSync().path);

  List<SavedFile> listFiles([String? folder]) {
    if (_docsDir == null) return const [];
    final dir = folder != null ? Directory(folder) : rootFolderSync();
    if (!dir.existsSync()) return const [];
    final items = dir
        .listSync()
        .whereType<File>()
        .map(_toSaved)
        .toList()
      ..sort((a, b) => b.modified.compareTo(a.modified));
    return items;
  }

  List<SavedFile> listAllFiles() {
    if (_docsDir == null) return const [];
    final all = <SavedFile>[...listFiles()];
    for (final folder in listFolders()) {
      all.addAll(listFiles(folder.path));
    }
    all.sort((a, b) => b.modified.compareTo(a.modified));
    return all;
  }

  File saveTemp(String name, Uint8List bytes) {
    final dir = Directory(p.join(cacheDir.path, 'preview'));
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final existing = dir.listSync().whereType<File>().toList()
      ..sort(
        (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
      );
    for (final old in existing.skip(6)) {
      try {
        old.deleteSync();
      } catch (_) {}
    }
    final clean = cleanName(name);
    final out = File(
      p.join(
        dir.path,
        '${DateTime.now().millisecondsSinceEpoch}-${clean.isEmpty ? 'preview.pdf' : clean}',
      ),
    );
    out.writeAsBytesSync(bytes, flush: true);
    return out;
  }

  Future<List<PickedFile>> pickPdfs({required bool multi}) async {
    final files = multi
        ? await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: const ['pdf'],
          )
        : [
            ?await FilePicker.pickFile(
              type: FileType.custom,
              allowedExtensions: const ['pdf'],
            ),
          ];
    if (files.isEmpty) return const [];
    final picked = <PickedFile>[];
    for (final f in files) {
      final path = f.path;
      if (path == null) continue;
      final copied = await _copyToCache(File(path), f.name);
      if (copied != null) picked.add(copied);
    }
    return picked;
  }

  Future<List<PickedFile>> pickImages({required bool multi}) async {
    final picker = ImagePicker();
    if (multi) {
      final imgs = await picker.pickMultiImage();
      final out = <PickedFile>[];
      for (final x in imgs) {
        final copied = await _copyToCache(File(x.path), x.name);
        if (copied != null) out.add(copied);
      }
      return out;
    } else {
      final img = await picker.pickImage(source: ImageSource.gallery);
      if (img == null) return const [];
      final copied = await _copyToCache(File(img.path), img.name);
      return copied == null ? const [] : [copied];
    }
  }

  Future<PickedFile?> _copyToCache(File src, String name) async {
    try {
      if (!await src.exists()) return null;
      final dir = Directory(
        p.join(cacheDir.path, 'picked', '${DateTime.now().microsecondsSinceEpoch}'),
      );
      await dir.create(recursive: true);
      final clean = cleanName(name);
      final dest = File(p.join(dir.path, clean.isEmpty ? 'file' : clean));
      await src.copy(dest.path);
      return PickedFile(
        name: name,
        path: dest.path,
        size: await dest.length(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> shareFile(String filePath, [String? name]) async {
    final fileName = name ?? p.basename(filePath);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath, name: fileName)],
      ),
    );
  }

  Future<void> openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

class PinsStore extends ChangeNotifier {
  List<String> _ids = [];
  List<String> get ids => List.unmodifiable(_ids);

  Directory? _docsDir;

  Future<void> init(Directory docsDir, bool Function(String) isValidTool) async {
    _docsDir = docsDir;
    try {
      final f = File(p.join(docsDir.path, 'pinned-tools.txt'));
      if (await f.exists()) {
        _ids = (await f.readAsLines())
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty && isValidTool(e))
            .toList();
        notifyListeners();
      }
    } catch (_) {}
  }

  void toggle(String id) {
    if (_ids.contains(id)) {
      _ids = _ids.where((e) => e != id).toList();
    } else {
      _ids = [..._ids, id];
    }
    notifyListeners();
    _save();
  }

  void setAll(List<String> ids) {
    _ids = List.of(ids);
    notifyListeners();
    _save();
  }

  void _save() {
    final dir = _docsDir;
    if (dir == null) return;
    try {
      File(p.join(dir.path, 'pinned-tools.txt')).writeAsStringSync(_ids.join('\n'));
    } catch (_) {}
  }
}

class DraftsStore extends ChangeNotifier {
  ToolDraft? _current;
  ToolDraft? get current => _current;

  Directory? _docsDir;

  Future<void> init(Directory docsDir) async {
    _docsDir = docsDir;
    try {
      final f = File(p.join(docsDir.path, 'tool-draft.json'));
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        final draft = ToolDraft.fromJson(raw);
        final alive = draft.files.where((pf) => File(pf.path).existsSync()).toList();
        if (alive.isNotEmpty) {
          _current = ToolDraft(tool: draft.tool, files: alive, opts: draft.opts);
          notifyListeners();
        }
      }
    } catch (_) {}
  }

  void set(ToolDraft? draft) {
    _current = draft;
    notifyListeners();
    final dir = _docsDir;
    if (dir == null) return;
    try {
      final f = File(p.join(dir.path, 'tool-draft.json'));
      if (draft == null) {
        if (f.existsSync()) f.deleteSync();
      } else {
        f.writeAsStringSync(jsonEncode(draft.toJson()));
      }
    } catch (_) {}
  }
}

class OnboardingStore extends ChangeNotifier {
  bool _seen = false;
  bool get seen => _seen;

  Directory? _docsDir;

  Future<void> init(Directory docsDir) async {
    _docsDir = docsDir;
    try {
      final f = File(p.join(docsDir.path, 'onboarding.json'));
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        _seen = (raw['seen'] as bool?) ?? false;
        notifyListeners();
      }
    } catch (_) {}
  }

  void complete() {
    _seen = true;
    notifyListeners();
    final dir = _docsDir;
    if (dir == null) return;
    try {
      File(p.join(dir.path, 'onboarding.json')).writeAsStringSync(
        jsonEncode({
          'seen': true,
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
      );
    } catch (_) {}
  }
}

class ScanPrefsStore extends ChangeNotifier {
  bool _searchable = true;
  bool get searchable => _searchable;

  Directory? _docsDir;

  Future<void> init(Directory docsDir) async {
    _docsDir = docsDir;
    try {
      final f = File(p.join(docsDir.path, 'scan-prefs.json'));
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        _searchable = (raw['searchable'] as bool?) ?? true;
        notifyListeners();
      }
    } catch (_) {}
  }

  void setSearchable(bool value) {
    if (_searchable == value) return;
    _searchable = value;
    notifyListeners();
    final dir = _docsDir;
    if (dir == null) return;
    try {
      File(p.join(dir.path, 'scan-prefs.json'))
          .writeAsStringSync(jsonEncode({'searchable': value}));
    } catch (_) {}
  }
}
