import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

enum LangPref { system, en, id }

class LocaleController extends ChangeNotifier {
  LangPref _pref = LangPref.system;
  LangPref get pref => _pref;

  Directory? _docsDir;

  Future<void> init([Directory? docsDir]) async {
    _docsDir = docsDir ?? await getApplicationDocumentsDirectory();
    try {
      final file = File('${_docsDir!.path}/locale.txt');
      if (await file.exists()) {
        final raw = (await file.readAsString()).trim().toLowerCase();
        _pref = switch (raw) {
          'en' => LangPref.en,
          'id' => LangPref.id,
          _ => LangPref.system,
        };
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setPref(LangPref value) async {
    if (_pref == value) return;
    _pref = value;
    notifyListeners();
    try {
      final dir = _docsDir ?? await getApplicationDocumentsDirectory();
      await File('${dir.path}/locale.txt').writeAsString(value.name);
    } catch (_) {}
  }

  bool isIndonesian(Locale? platformLocale) {
    return switch (_pref) {
      LangPref.id => true,
      LangPref.en => false,
      LangPref.system => platformLocale?.languageCode.toLowerCase() == 'id',
    };
  }

  Locale? resolvedLocale() {
    return switch (_pref) {
      LangPref.en => const Locale('en'),
      LangPref.id => const Locale('id'),
      LangPref.system => null,
    };
  }
}

class StringsScope extends InheritedWidget {
  const StringsScope({
    super.key,
    required this.strings,
    required super.child,
  });

  final AppStrings strings;

  @override
  bool updateShouldNotify(StringsScope oldWidget) =>
      strings.isId != oldWidget.strings.isId;
}

class AppStrings {
  const AppStrings(this.isId);

  final bool isId;

  static AppStrings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<StringsScope>();
    if (scope != null) return scope.strings;
    final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'en';
    return AppStrings(code.toLowerCase() == 'id');
  }

  String t(String en, String id) => isId ? id : en;

  // ── Common / Navigation ──
  String get appName => 'PDF Bro';
  String get tools => t('Tools', 'Alat');
  String get files => t('Files', 'Berkas');
  String get settings => t('Settings', 'Pengaturan');
  String get scanDocument => t('Scan a document', 'Pindai dokumen');
  String get cancel => t('Cancel', 'Batal');
  String get save => t('Save', 'Simpan');
  String get done => t('Done', 'Selesai');
  String get open => t('Open', 'Buka');
  String get discard => t('Discard', 'Buang');
  String get delete => t('Delete', 'Hapus');
  String get rename => t('Rename', 'Ubah nama');
  String get share => t('Share', 'Bagikan');
  String get back => t('Back', 'Kembali');
  String get close => t('Close', 'Tutup');
  String get clear => t('Clear', 'Hapus');
  String get create => t('Create', 'Buat');
  String get all => t('All', 'Semua');
  String get recent => t('Recent', 'Terbaru');
  String get allFiles => t('All files', 'Semua berkas');
  String get today => t('Today', 'Hari ini');
  String get yesterday => t('Yesterday', 'Kemarin');
  String get onPhone => t('On phone', 'Di ponsel');
  String get synced => t('Synced', 'Tersinkron');
  String get syncing => t('Syncing', 'Menyinkronkan');
  String get syncingEllipsis => t('Syncing…', 'Menyinkronkan…');

  String pluralFile(int n) => isId ? '$n berkas' : '$n file${n == 1 ? '' : 's'}';
  String pluralFolder(int n) =>
      isId ? '$n folder' : '$n folder${n == 1 ? '' : 's'}';

  // ── Home ──
  String homeSubtitle(int count) => isId
      ? '$count alat. Semua berjalan di ponsel ini.'
      : '$count tools. Everything runs on this phone.';
  String get searchToolsHint =>
      t('Merge, split, compress…', 'Gabung, pisah, kompres…');
  String get allTools => t('All tools', 'Semua alat');
  String get pinned => t('Pinned', 'Disematkan');
  String get openCamera => t('Open camera', 'Buka kamera');
  String get readyTo => t(' Ready to ', ' Siap ');
  String get scanQuestion => t(' scan?', ' memindai?');
  String greetingForHour(int h) {
    if (h >= 5 && h <= 11) return t('Good morning!', 'Selamat pagi!');
    if (h >= 12 && h <= 16) return t('Good afternoon!', 'Selamat siang!');
    return t('Good evening!', 'Selamat malam!');
  }

  String noMatchHome(String q) => isId
      ? 'Tidak ada alat atau berkas yang cocok dengan "$q". Coba "gabung", "pisah", atau "kompres".'
      : 'No tools or files match "$q". Try "merge", "split" or "compress".';

  // ── Onboarding ──
  String get skip => t('Skip', 'Lewati');
  String get next => t('Next', 'Lanjut');
  String get getStarted => t('Get started', 'Mulai');
  String get onboardTitle1 =>
      t('Every PDF tool,\none quiet app', 'Semua alat PDF,\ndalam satu aplikasi');
  String get onboardSub1 => t(
        'Scan, merge, split, sign, redact and compress PDFs right on your phone.',
        'Pindai, gabung, pisah, tanda tangan, sensor, dan kompres PDF langsung di ponsel Anda.',
      );
  String get onboardNote1 => t('Merge & Split\non device', 'Gabung & Pisah\ndi perangkat');
  String get onboardNote2 => t('Scan & OCR\nno internet', 'Pindai & OCR\ntanpa internet');
  String get onboardNote3 => t('No ads.\nNo tracking.', 'Tanpa iklan.\nTanpa pelacakan.');
  String get onboardFoot1 => t(
        '24 PDF tools and a document scanner, free forever.',
        '24 alat PDF dan pemindai dokumen, gratis selamanya.',
      );
  String get onboardTitle2 => t('Pin your\nfavourites', 'Sematkan\nfavorit Anda');
  String get onboardSub2 => t(
        'Tap any tools you reach for often to keep them at the top of Home.',
        'Ketuk alat yang sering dipakai agar tetap di bagian atas Beranda.',
      );
  String get onboardFoot2 => t(
        'You can pin or unpin any tool later on Home.',
        'Anda bisa menyematkan atau melepas alat kapan saja di Beranda.',
      );
  String get onboardTitle3 => t('Pick a look', 'Pilih tampilan');
  String get onboardSub3 => t(
        'Swipe to choose Daylight, Auto or Midnight.',
        'Geser untuk memilih Terang, Otomatis, atau Gelap.',
      );
  String get onboardFoot3 => t(
        'You can switch themes anytime in Settings.',
        'Anda dapat mengganti tema kapan saja di Pengaturan.',
      );

  // ── Main Shell / Draft ──
  String stillOpen(int count) => isId
      ? 'Masih terbuka · ${pluralFile(count)}'
      : 'Still open · ${pluralFile(count)}';
  String discardTitle(String toolTitle) =>
      isId ? 'Buang $toolTitle?' : 'Discard $toolTitle?';
  String discardMsg(int count) => isId
      ? '${pluralFile(count)} yang Anda pilih dan opsi yang diatur akan dibersihkan. Berkas asli Anda tidak tersentuh.'
      : 'The ${pluralFile(count)} you picked and the options you set will be cleared. Your files themselves aren\'t touched.';

  // ── Files Screen ──
  String get googleDrive => 'Google Drive';
  String get turnOnInSettings =>
      t('Turn on in Settings', 'Aktifkan di Pengaturan');
  String get noMatchingFiles =>
      t('No matching files', 'Tidak ada berkas yang cocok');
  String get emptyFolder => t('Empty folder', 'Folder kosong');
  String get searchFilesHint => t('Search files…', 'Cari berkas…');
  String get newFolder => t('New Folder', 'Folder Baru');
  String get newFolderSub =>
      t('Enter a name for this folder', 'Masukkan nama untuk folder ini');
  String get folderName => t('Folder name', 'Nama folder');
  String get foldersLabel => t('Folders', 'Folder');
  String get driveFolders => t('Drive folders', 'Folder Drive');
  String get filesInDrive => t('Files in Drive', 'Berkas di Drive');
  String get noSavedFilesYet =>
      t('No saved files yet', 'Belum ada berkas tersimpan');
  String get noFilesMatchFilter => t(
        'No files match this filter',
        'Tidak ada berkas yang cocok dengan filter ini',
      );
  String get noSavedFilesDesc => t(
        'PDFs you scan or create with any tool appear here.',
        'PDF yang Anda pindai atau buat akan muncul di sini.',
      );
  String get driveSyncOff =>
      t('Google Drive sync is off', 'Sinkronisasi Google Drive mati');
  String get driveSyncOffDesc => t(
        'Turn on Google Drive sync in Settings to back up your PDFs and folders.',
        'Aktifkan sinkronisasi Google Drive di Pengaturan untuk mencadangkan PDF dan folder Anda.',
      );
  String get openSettings => t('Open Settings', 'Buka Pengaturan');
  String get refreshDrive => t('Refresh Drive', 'Segarkan Drive');
  String get openInViewer => t('Open in viewer', 'Buka di penampil');
  String get renameFile => t('Rename file', 'Ubah nama berkas');
  String get fileNameHint => t('File name', 'Nama berkas');
  String get renameFolder => t('Rename folder', 'Ubah nama folder');
  String get moveToFolder => t('Move to folder', 'Pindahkan ke folder');
  String get mainFilesFolder => t('Main Files folder', 'Folder Berkas Utama');
  String get saveAsWord => t('Save as Word (.docx)', 'Simpan sebagai Word (.docx)');
  String get saveAsJpeg => t('Save as JPEG image', 'Simpan sebagai gambar JPEG');
  String get exporting => t('Exporting…', 'Mengekspor…');
  String get deleteFileTitle => t('Delete this file?', 'Hapus berkas ini?');
  String deleteFileMsg(String name) => isId
      ? '"$name" akan dihapus dari ponsel ini.'
      : '"$name" will be removed from this phone.';

  // ── Settings Screen ──
  String get appearance => t('Appearance', 'Tampilan');
  String get themeSystem => t('System', 'Sistem');
  String get themeLight => t('Light', 'Terang');
  String get themeDark => t('Dark', 'Gelap');
  String get language => t('Language', 'Bahasa');
  String get langSystem => t('System', 'Sistem');
  String get langEnglish => 'English';
  String get langIndonesian => 'Bahasa Indonesia';
  String get storage => t('Storage', 'Penyimpanan');
  String get savedFiles => t('Saved files', 'Berkas tersimpan');
  String get spaceUsed => t('Space used', 'Ruang terpakai');
  String get deleteAllFiles =>
      t('Delete all saved files', 'Hapus semua berkas tersimpan');
  String get deleting => t('Deleting…', 'Menghapus…');
  String get scanning => t('Scanning', 'Pemindaian');
  String get makeScansSearchable =>
      t('Make scans searchable', 'Buat hasil pindai bisa dicari');
  String get makeScansSearchableSub => t(
        'Reads the text when you save a scan, so you can search and copy it. Runs on this phone; saving takes a little longer.',
        'Membaca teks saat menyimpan pindaian agar bisa dicari dan disalin. Berjalan di ponsel ini; penyimpanan sedikit lebih lama.',
      );
  String get syncWithDrive =>
      t('Sync PDFs with Google Drive', 'Sinkronkan PDF dengan Google Drive');
  String get syncWithDriveSub => t(
        'Keeps your PDFs and folders the same on this phone and in your Drive',
        'Menjaga PDF dan folder tetap sama di ponsel ini dan di Drive Anda',
      );
  String get signedIn => t('Signed in', 'Masuk');
  String get statusLabel => t('Status', 'Status');
  String get off => t('Off', 'Mati');
  String get needsAttention => t('Needs attention', 'Perlu perhatian');
  String get notSyncedYet => t('Not synced yet', 'Belum disinkronkan');
  String get syncNow => t('Sync now', 'Sinkronkan sekarang');
  String get changeAccount => t('Change account', 'Ganti akun');
  String get changeAccountSub =>
      t('Sync with a different Google account', 'Sinkronkan dengan akun Google lain');
  String get privacy => t('Privacy', 'Privasi');
  String get processedOnPhone =>
      t('Processed on this phone', 'Diproses di ponsel ini');
  String get filesStayOnPhone =>
      t('Files stay on this phone', 'Berkas tetap di ponsel ini');
  String get privacyDriveOnSub => t(
        'Every tool runs on the device. Your PDFs sync only with your own Google Drive, and nobody else sees them.',
        'Semua alat berjalan di perangkat. PDF Anda hanya disinkronkan dengan Google Drive Anda sendiri.',
      );
  String get privacyDriveOffSub => t(
        'Every tool runs on the device. PDFs leave it only if you turn on Google Drive sync.',
        'Semua alat berjalan di perangkat. PDF hanya keluar jika Anda mengaktifkan sinkronisasi Google Drive.',
      );
  String get noAccountTracking => t(
        'No account needed, no tracking',
        'Tanpa akun, tanpa pelacakan',
      );
  String get noAccountTrackingSub =>
      t('No sign-up, no analytics, no ads.', 'Tanpa daftar, tanpa analitik, tanpa iklan.');
  String get worksOffline => t('Works offline', 'Bekerja offline');
  String get worksOfflineSub => t(
        'Every tool works in airplane mode. Syncing waits until you\'re online.',
        'Semua alat bekerja di mode pesawat. Sinkronisasi menunggu hingga Anda online.',
      );
  String get about => t('About', 'Tentang');
  String get versionLabel => t('Version', 'Versi');
  String get pdfEngine => t('PDF engine', 'Mesin PDF');
  String get turnOffDriveTitle =>
      t('Turn off Drive sync?', 'Matikan sinkronisasi Drive?');
  String get turnOffDriveMsg => t(
        'PDF Bro signs out of Google Drive. Your files stay on this phone and in your Drive, but stop syncing.',
        'PDF Bro keluar dari Google Drive. Berkas tetap di ponsel dan Drive Anda, tetapi berhenti menyinkronkan.',
      );
  String get turnOff => t('Turn off', 'Matikan');
  String get deleteAllConfirmTitle =>
      t('Delete all saved files?', 'Hapus semua berkas tersimpan?');
  String get deleteAllBtn => t('Delete all', 'Hapus semua');

  // ── Tool Screen / Viewer / Scanner / Review ──
  String get pickPdf => t('Pick a PDF', 'Pilih PDF');
  String get pickPdfs => t('Pick PDFs', 'Pilih PDF');
  String get choosePdf => t('Choose PDF', 'Pilih PDF');
  String get choosePdfs => t('Choose PDFs', 'Pilih PDF');
  String get changePdf => t('Change PDF', 'Ganti PDF');
  String get addMorePdfs => t('Add more PDFs', 'Tambah PDF lagi');
  String get fromFiles => t('From Files', 'Dari Berkas');
  String get finish => t('Finish', 'Selesai');
  String get previewResult => t('Preview result', 'Pratinjau hasil');
  String get buildingPreview =>
      t('Building preview…', 'Membuat pratinjau…');
  String get savedToFiles => t('Saved to Files', 'Tersimpan di Berkas');
  String get openPdf => t('Open PDF', 'Buka PDF');
  String get options => t('Options', 'Opsi');
  String get findTextHint =>
      t('Find text in document…', 'Cari teks dalam dokumen…');
  String get passwordRequired =>
      t('Password required', 'Kata sandi diperlukan');
  String get password => t('Password', 'Kata sandi');
  String get jumpToPage => t('Jump to page', 'Lompat ke halaman');
  String get go => t('Go', 'Buka');
  String get savePdf => t('Save PDF', 'Simpan PDF');
  String get rotate => t('Rotate', 'Putar');
  String get filter => t('Filter', 'Filter');
  String get adjust => t('Adjust', 'Sesuaikan');
  String get crop => t('Crop', 'Potong');
  String get markup => t('Markup', 'Coret');
  String get brightness => t('Brightness', 'Kecerahan');
  String get contrast => t('Contrast', 'Kontras');
  String get trimEdges => t('Trim edges', 'Potong tepi');
  String get undo => t('Undo', 'Urungkan');

  // ── Sections & Tool Catalog Translations ──
  String sectionName(int index, String fallback) {
    if (!isId) return fallback;
    return switch (index) {
      0 => 'Pindai',
      1 => 'Gabung & pisah',
      2 => 'Atur halaman',
      3 => 'Isi & tandai',
      4 => 'Lindungi & perkecil',
      5 => 'Otomatisasi',
      _ => fallback,
    };
  }

  String toolTitle(String id, String fallback) {
    if (!isId) return fallback;
    return switch (id) {
      'scan' => 'Pindai Dokumen',
      'workflow' => 'Pembuat Alur Kerja PDF',
      'merge' => 'Gabung PDF',
      'alternate' => 'Selang-Seling & Campur PDF',
      'compress' => 'Kompres PDF',
      'split' => 'Pisah PDF',
      'splitText' => 'Pisah PDF berdasar Teks',
      'splitBookmarks' => 'Pisah PDF berdasar Penanda',
      'splitHalf' => 'Belah PDF Menjadi Dua',
      'splitSize' => 'Pisah PDF berdasar Ukuran',
      'organize' => 'Atur Halaman',
      'rotate' => 'Putar PDF',
      'flip' => 'Balik PDF',
      'nup' => 'Banyak Halaman per Lembar',
      'crop' => 'Potong & Ubah Ukuran',
      'zip' => 'PDF ke ZIP',
      'fillSign' => 'Isi & Tanda Tangan',
      'watermark' => 'Tambah Tanda Air',
      'pageNumbers' => 'Tambah Nomor Halaman',
      'redact' => 'Sensor PDF',
      'ocr' => 'OCR PDF Hasil Pindai',
      'unlock' => 'Hapus Kata Sandi',
      'metadata' => 'Ubah Detail PDF',
      'password' => 'Pasang Kata Sandi',
      _ => fallback,
    };
  }

  String toolDesc(String id, String fallback) {
    if (!isId) return fallback;
    return switch (id) {
      'scan' =>
        'Gunakan kamera untuk memindai dokumen apa saja menjadi PDF langsung di ponsel Anda.',
      'workflow' =>
        'Pilih satu atau lebih PDF, lalu rangkai alat secara berurutan — gabung, tanda air, kompres, pisah, dan lainnya sekaligus.',
      'merge' =>
        'Gabungkan beberapa PDF menjadi satu dokumen. Urutkan berkas sebelum menggabung.',
      'alternate' =>
        'Selang-seling halaman dari dua atau lebih PDF, satu halaman bergantian.',
      'compress' =>
        'Perkecil ukuran foto dan pindaian dalam PDF agar berkas jauh lebih ringan. Teks tetap tajam.',
      'split' =>
        'Pisahkan PDF menjadi halaman satuan atau ekstrak rentang tertentu.',
      'splitText' =>
        'Mulai berkas baru di setiap halaman yang memuat frasa pilihan Anda.',
      'splitBookmarks' =>
        'Ubah setiap bab atau bagian berpenanda menjadi berkas PDF sendiri.',
      'splitHalf' =>
        'Potong PDF menjadi dua berkas, atau belah tiap halaman di tengah untuk pindaian buku.',
      'splitSize' =>
        'Pecah PDF besar menjadi bagian-bagian di bawah batas ukuran berkas.',
      'organize' =>
        'Putar, hapus, atau susun ulang halaman PDF dengan mudah.',
      'rotate' => 'Putar halaman tertentu atau seluruh PDF — 90°, 180°, 270°.',
      'flip' =>
        'Cerminkan setiap halaman PDF secara horizontal, vertikal, atau keduanya.',
      'nup' =>
        'Tempatkan 2, 4, 6, 9, atau 16 halaman PDF pada satu lembar untuk menghemat kertas.',
      'crop' =>
        'Potong tepi halaman atau ubah ukuran setiap halaman ke ukuran standar (A4, Letter).',
      'zip' => 'Kemas beberapa PDF ke dalam satu arsip ZIP terkompresi.',
      'fillSign' =>
        'Ketik langsung di formulir dan tempel gambar tanda tangan di halaman mana pun.',
      'watermark' =>
        'Bubuhkan teks diagonal seperti RAHASIA atau DRAF di setiap halaman.',
      'pageNumbers' =>
        'Beri nomor halaman di bagian bawah, kiri, tengah, atau kanan.',
      'redact' =>
        'Hitamkan nama, angka, atau bagian rahasia secara permanen agar tidak bisa disalin atau dicari.',
      'ocr' =>
        'Baca teks dalam PDF pindaian dan tempelkan lapisan teks tak terlihat agar bisa dicari dan disalin.',
      'unlock' =>
        'Simpan salinan PDF terkunci agar terbuka tanpa kata sandi dan tanpa batasan.',
      'metadata' =>
        'Ubah judul, penulis, subjek, dan kata kunci yang tampil di aplikasi lain.',
      'password' =>
        'Kunci PDF agar meminta kata sandi sebelum dibuka.',
      _ => fallback,
    };
  }

  String toolCta(String id, String fallback) {
    if (!isId) return fallback;
    return switch (id) {
      'scan' => 'Buat PDF',
      'workflow' => 'Jalankan alur kerja',
      'merge' => 'Gabung PDF',
      'alternate' => 'Campur halaman',
      'compress' => 'Kompres PDF',
      'split' => 'Pisah PDF',
      'splitText' => 'Pisah berdasar teks',
      'splitBookmarks' => 'Pisah berdasar penanda',
      'splitHalf' => 'Belah dua',
      'splitSize' => 'Pisah berdasar ukuran',
      'organize' => 'Simpan halaman',
      'rotate' => 'Putar PDF',
      'flip' => 'Balik PDF',
      'nup' => 'Susun di lembar',
      'crop' => 'Terapkan',
      'zip' => 'Buat ZIP',
      'fillSign' => 'Terapkan',
      'watermark' => 'Tambah tanda air',
      'pageNumbers' => 'Tambah nomor halaman',
      'redact' => 'Sensor PDF',
      'ocr' => 'Buat bisa dicari',
      'unlock' => 'Hapus kata sandi',
      'metadata' => 'Simpan detail',
      'password' => 'Pasang kata sandi',
      _ => fallback,
    };
  }
}
