import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../models/models.dart';
import 'storage_service.dart';

const _driveApi = 'https://www.googleapis.com/drive/v3';
const _driveUpload = 'https://www.googleapis.com/upload/drive/v3';
const _rootFolderName = 'PDF Bro';
const _folderMime = 'application/vnd.google-apps.folder';
const _driveScope = 'https://www.googleapis.com/auth/drive.file';

class _DriveItem {
  _DriveItem({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.size,
    required this.modifiedTime,
  });

  final String id;
  final String name;
  final String mimeType;
  final int size;
  final String modifiedTime;
}

class _DriveException implements Exception {
  _DriveException(this.status, this.body);
  final int status;
  final String body;

  @override
  String toString() => 'Google Drive error $status: ${body.length > 180 ? body.substring(0, 180) : body}';
}

class BackupService extends ChangeNotifier {
  BackupService(this._storage);

  final StorageService _storage;
  final GoogleSignIn _signIn = GoogleSignIn(scopes: const [_driveScope]);

  BackupState _state = const BackupState();
  BackupState get state => _state;

  bool _syncing = false;
  bool get syncing => _syncing;

  DriveListing? _listing;
  DriveListing? get listing => _listing;

  Timer? _debounce;

  File get _stateFile => File(p.join(_storage.docsDir.path, 'drive-backup.json'));

  Future<void> init() async {
    try {
      if (await _stateFile.exists()) {
        final raw = jsonDecode(await _stateFile.readAsString()) as Map<String, dynamic>;
        _state = BackupState.fromJson(raw);
        notifyListeners();
      }
    } catch (_) {}
  }

  void _update(BackupState Function(BackupState) fn) {
    _state = fn(_state);
    notifyListeners();
    try {
      _stateFile.writeAsStringSync(jsonEncode(_state.toJson()));
    } catch (_) {}
  }

  void syncSoon() {
    if (!_state.enabled) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      syncNow();
    });
  }

  bool hasDriveCopies(List<String> localPaths) {
    if (!_state.enabled) return false;
    final rootPath = p.canonicalize(_storage.rootFolderSync().path);
    for (final lp in localPaths) {
      final rel = p.relative(p.canonicalize(lp), from: rootPath).replaceAll('\\', '/');
      if (_state.entries.containsKey(rel)) return true;
    }
    return false;
  }

  void keepInDriveOnly(List<String> localPaths) {
    final rootPath = p.canonicalize(_storage.rootFolderSync().path);
    final nextDriveOnly = Map<String, bool>.from(_state.driveOnly);
    final nextEntries = Map<String, SyncedEntry>.from(_state.entries);
    for (final lp in localPaths) {
      final rel = p.relative(p.canonicalize(lp), from: rootPath).replaceAll('\\', '/');
      final entry = nextEntries.remove(rel);
      if (entry != null) nextDriveOnly[entry.id] = true;
    }
    _update((s) => s.copyWith(entries: nextEntries, driveOnly: nextDriveOnly));
  }

  Future<String> _getToken({bool interactive = false}) async {
    GoogleSignInAccount? account = _signIn.currentUser;
    account ??= await _signIn.signInSilently();
    if (account == null && interactive) {
      account = await _signIn.signIn();
    }
    if (account == null) {
      throw UserError('Sign in to Google Drive in Settings first.');
    }
    final auth = await account.authentication;
    final token = auth.accessToken;
    if (token == null || token.isEmpty) {
      throw UserError('Could not obtain a Google Drive access token.');
    }
    return token;
  }

  Future<void> connect() async {
    try {
      final account = await _signIn.signIn();
      if (account == null) {
        throw UserError('Google sign-in was cancelled.');
      }
      final auth = await account.authentication;
      if (auth.accessToken == null || auth.accessToken!.isEmpty) {
        throw UserError('Could not access Google Drive.');
      }
      _update((s) => s.copyWith(
            enabled: true,
            email: account.email,
            clearError: true,
          ));
      await syncNow();
    } catch (e) {
      if (e is UserError) rethrow;
      throw UserError(describe(e));
    }
  }

  Future<void> disable() async {
    _debounce?.cancel();
    try {
      await _signIn.signOut();
    } catch (_) {}
    _listing = null;
    _update((_) => const BackupState(enabled: false));
  }

  String describe(Object e) {
    if (e is UserError) return e.message;
    final msg = e.toString();
    if (msg.contains('sign_in_failed') || msg.contains('ApiException: 10')) {
      return 'Google Sign-In is not configured for this build (OAuth client SHA-1 required).';
    }
    if (msg.contains('SocketException')) {
      return 'No internet connection. Sync will retry when online.';
    }
    return msg;
  }

  Future<Map<String, dynamic>> _call(
    String token,
    String url, {
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final headers = <String, String>{
      'Authorization': 'Bearer $token',
      if (body != null) 'Content-Type': 'application/json',
    };
    final uri = Uri.parse(url);
    late http.Response res;
    switch (method) {
      case 'POST':
        res = await http.post(uri, headers: headers, body: body != null ? jsonEncode(body) : null);
        break;
      case 'PATCH':
        res = await http.patch(uri, headers: headers, body: body != null ? jsonEncode(body) : null);
        break;
      default:
        res = await http.get(uri, headers: headers);
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _DriveException(res.statusCode, res.body);
    }
    if (res.body.trim().isEmpty) return {};
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<List<_DriveItem>> _listChildren(String token, String parentId) async {
    final q = Uri.encodeQueryComponent("'$parentId' in parents and trashed=false");
    final out = <_DriveItem>[];
    String pageToken = '';
    do {
      final url =
          '$_driveApi/files?q=$q&pageSize=1000&fields=nextPageToken,files(id,name,mimeType,size,modifiedTime)'
          '${pageToken.isNotEmpty ? '&pageToken=$pageToken' : ''}';
      final res = await _call(token, url);
      final files = (res['files'] as List?) ?? const [];
      for (final raw in files.whereType<Map<String, dynamic>>()) {
        out.add(
          _DriveItem(
            id: (raw['id'] as String?) ?? '',
            name: (raw['name'] as String?) ?? '',
            mimeType: (raw['mimeType'] as String?) ?? '',
            size: int.tryParse('${raw['size'] ?? 0}') ?? 0,
            modifiedTime: (raw['modifiedTime'] as String?) ?? '',
          ),
        );
      }
      pageToken = (res['nextPageToken'] as String?) ?? '';
    } while (pageToken.isNotEmpty);
    return out;
  }

  Future<String> _ensureRoot(String token, String? known) async {
    if (known != null && known.isNotEmpty) {
      try {
        final res = await _call(token, '$_driveApi/files/$known?fields=id,trashed');
        if (res['trashed'] != true) return known;
      } catch (e) {
        if (e is! _DriveException || e.status != 404) rethrow;
      }
    }
    final q = Uri.encodeQueryComponent(
      "name='$_rootFolderName' and mimeType='$_folderMime' and 'root' in parents and trashed=false",
    );
    final res = await _call(token, '$_driveApi/files?q=$q&fields=files(id)');
    final files = (res['files'] as List?) ?? const [];
    if (files.isNotEmpty) {
      return (files.first as Map<String, dynamic>)['id'] as String;
    }
    final created = await _call(
      token,
      '$_driveApi/files?fields=id',
      method: 'POST',
      body: {'name': _rootFolderName, 'mimeType': _folderMime},
    );
    return created['id'] as String;
  }

  Future<String> _createFolder(String token, String parentId, String name) async {
    final res = await _call(
      token,
      '$_driveApi/files?fields=id',
      method: 'POST',
      body: {
        'name': name,
        'mimeType': _folderMime,
        'parents': [parentId],
      },
    );
    return res['id'] as String;
  }

  Future<void> _trashFile(String token, String id) async {
    try {
      await _call(token, '$_driveApi/files/$id', method: 'PATCH', body: {'trashed': true});
    } catch (e) {
      if (e is! _DriveException || e.status != 404) rethrow;
    }
  }

  Future<_DriveItem> _uploadFile(
    String token, {
    String? existingId,
    required String parentId,
    required String name,
    required File file,
  }) async {
    final bytes = await file.readAsBytes();
    final meta = jsonEncode({
      'name': name,
      if (existingId == null) 'parents': [parentId],
    });
    final boundary = 'pdftools_${DateTime.now().microsecondsSinceEpoch}';
    final bodyBytes = <int>[
      ...utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'),
      ...utf8.encode('--$boundary\r\nContent-Type: application/pdf\r\n\r\n'),
      ...bytes,
      ...utf8.encode('\r\n--$boundary--'),
    ];
    final url = existingId == null
        ? '$_driveUpload/files?uploadType=multipart&fields=id,name,mimeType,size,modifiedTime'
        : '$_driveUpload/files/$existingId?uploadType=multipart&fields=id,name,mimeType,size,modifiedTime';
    final uri = Uri.parse(url);
    final req = http.Request(existingId == null ? 'POST' : 'PATCH', uri)
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Content-Type'] = 'multipart/related; boundary=$boundary'
      ..bodyBytes = bodyBytes;
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _DriveException(res.statusCode, res.body);
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    return _DriveItem(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? name,
      mimeType: (json['mimeType'] as String?) ?? 'application/pdf',
      size: int.tryParse('${json['size'] ?? bytes.length}') ?? bytes.length,
      modifiedTime: (json['modifiedTime'] as String?) ?? '',
    );
  }

  Future<Uint8List> _downloadBytes(String token, String id) async {
    final res = await http.get(
      Uri.parse('$_driveApi/files/$id?alt=media'),
      headers: {'Authorization': 'Bearer $token'},
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw _DriveException(res.statusCode, res.body);
    }
    return res.bodyBytes;
  }

  Future<void> syncNow() async {
    if (!_state.enabled || _syncing) return;
    _syncing = true;
    notifyListeners();
    try {
      final token = await _getToken();
      final rootId = await _ensureRoot(token, _state.folderId);
      final rootDir = _storage.rootFolderSync();

      // Gather Drive state
      final topItems = await _listChildren(token, rootId);
      final driveFolders = <String, String>{};
      final driveFiles = <String, _DriveItem>{}; // relPath -> item

      for (final item in topItems) {
        if (item.mimeType == _folderMime) {
          driveFolders[item.name] = item.id;
          final sub = await _listChildren(token, item.id);
          for (final sf in sub) {
            if (sf.mimeType != _folderMime) {
              driveFiles['${item.name}/${sf.name}'] = sf;
            }
          }
        } else {
          driveFiles[item.name] = item;
        }
      }

      // Gather local PDFs
      final localFolders = <String, Directory>{};
      final localFiles = <String, File>{}; // relPath -> File
      for (final entity in rootDir.listSync()) {
        if (entity is Directory) {
          final folderName = p.basename(entity.path);
          localFolders[folderName] = entity;
          for (final sub in entity.listSync().whereType<File>()) {
            if (sub.path.toLowerCase().endsWith('.pdf')) {
              localFiles['$folderName/${p.basename(sub.path)}'] = sub;
            }
          }
        } else if (entity is File && entity.path.toLowerCase().endsWith('.pdf')) {
          localFiles[p.basename(entity.path)] = entity;
        }
      }

      // Ensure local folders exist in Drive
      final nextFolders = Map<String, String>.from(driveFolders);
      for (final folderName in localFolders.keys) {
        if (!nextFolders.containsKey(folderName)) {
          nextFolders[folderName] = await _createFolder(token, rootId, folderName);
        }
      }

      final nextEntries = <String, SyncedEntry>{};
      final nextDriveOnly = Map<String, bool>.from(_state.driveOnly);

      // Upload local files that are new or changed
      for (final entry in localFiles.entries) {
        final rel = entry.key;
        final file = entry.value;
        final stat = file.statSync();
        final localMod = stat.modified.millisecondsSinceEpoch;
        final size = stat.size;
        final prev = _state.entries[rel];
        final remote = driveFiles[rel];

        final parts = rel.split('/');
        final parentId = parts.length == 2 ? (nextFolders[parts[0]] ?? rootId) : rootId;
        final fileName = parts.last;

        if (prev != null &&
            remote != null &&
            prev.localModified == localMod &&
            prev.size == size &&
            prev.driveModified == remote.modifiedTime) {
          nextEntries[rel] = prev;
        } else if (remote != null && prev != null && prev.localModified == localMod && remote.modifiedTime != prev.driveModified) {
          // Remote updated -> download
          final bytes = await _downloadBytes(token, remote.id);
          await file.writeAsBytes(bytes, flush: true);
          final newStat = file.statSync();
          nextEntries[rel] = SyncedEntry(
            id: remote.id,
            driveModified: remote.modifiedTime,
            localModified: newStat.modified.millisecondsSinceEpoch,
            size: newStat.size,
          );
          _storage.refreshOnly();
        } else {
          final uploaded = await _uploadFile(
            token,
            existingId: remote?.id,
            parentId: parentId,
            name: fileName,
            file: file,
          );
          driveFiles[rel] = uploaded;
          nextEntries[rel] = SyncedEntry(
            id: uploaded.id,
            driveModified: uploaded.modifiedTime,
            localModified: localMod,
            size: size,
          );
          nextDriveOnly.remove(uploaded.id);
        }
      }

      // Handle files previously synced that were deleted locally (trash on Drive unless driveOnly)
      for (final prevEntry in _state.entries.entries) {
        final rel = prevEntry.key;
        if (!localFiles.containsKey(rel) && driveFiles.containsKey(rel)) {
          final remote = driveFiles[rel]!;
          if (nextDriveOnly[remote.id] != true) {
            await _trashFile(token, remote.id);
            driveFiles.remove(rel);
          }
        }
      }

      // Build listing for Files -> Google Drive tab
      final listedFiles = driveFiles.entries.map((e) {
        final parts = e.key.split('/');
        final folder = parts.length == 2 ? parts[0] : '';
        final df = e.value;
        final modMs = DateTime.tryParse(df.modifiedTime)?.millisecondsSinceEpoch ?? 0;
        return DriveFile(
          id: df.id,
          name: df.name,
          folder: folder,
          size: df.size,
          modified: modMs,
          modifiedTime: df.modifiedTime,
        );
      }).toList()
        ..sort((a, b) => b.modified.compareTo(a.modified));

      _listing = DriveListing(
        folders: nextFolders.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())),
        files: listedFiles,
      );

      _update((s) => s.copyWith(
            folderId: rootId,
            entries: nextEntries,
            folders: nextFolders,
            driveOnly: nextDriveOnly,
            lastSync: DateTime.now().millisecondsSinceEpoch,
            clearError: true,
          ));
    } catch (e) {
      _update((s) => s.copyWith(error: describe(e)));
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<SavedFile> downloadDriveFile(DriveFile file) async {
    final token = await _getToken();
    final bytes = await _downloadBytes(token, file.id);
    String? folderPath;
    if (file.folder.isNotEmpty) {
      final dir = Directory(p.join(_storage.rootFolderSync().path, cleanName(file.folder)));
      if (!dir.existsSync()) dir.createSync(recursive: true);
      folderPath = dir.path;
    }
    final stem = p.basenameWithoutExtension(file.name);
    final ext = p.extension(file.name).replaceFirst('.', '');
    final saved = _storage.saveBytes(
      stem,
      ext.isEmpty ? 'pdf' : ext,
      bytes,
      folder: folderPath,
    );
    final rel = file.folder.isNotEmpty ? '${file.folder}/${saved.name}' : saved.name;
    final nextEntries = Map<String, SyncedEntry>.from(_state.entries);
    nextEntries[rel] = SyncedEntry(
      id: file.id,
      driveModified: file.modifiedTime,
      localModified: saved.modified,
      size: saved.size,
    );
    final nextDriveOnly = Map<String, bool>.from(_state.driveOnly)..remove(file.id);
    _update((s) => s.copyWith(entries: nextEntries, driveOnly: nextDriveOnly));
    return saved;
  }

  Future<void> deleteDriveFile(DriveFile file) async {
    final token = await _getToken();
    await _trashFile(token, file.id);
    final rel = file.folder.isNotEmpty ? '${file.folder}/${file.name}' : file.name;
    final nextEntries = Map<String, SyncedEntry>.from(_state.entries)..remove(rel);
    _update((s) => s.copyWith(entries: nextEntries));
    await syncNow();
  }

  Future<void> deleteFolder(String folderName) async {
    final token = await _getToken();
    final id = _state.folders[folderName];
    if (id != null) {
      await _trashFile(token, id);
    }
    _storage.removeFolder(p.join(_storage.rootFolderSync().path, folderName));
    await syncNow();
  }

  Future<void> deleteEverything() async {
    final token = await _getToken();
    if (_state.folderId != null) {
      await _trashFile(token, _state.folderId!);
    }
    _storage.clearFiles();
    _listing = const DriveListing(folders: [], files: []);
    _update((s) => s.copyWith(
          entries: const {},
          folders: const {},
          driveOnly: const {},
          clearFolderId: true,
          clearError: true,
        ));
  }
}
