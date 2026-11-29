# PDF Bro (v1.0.0)

A pure Flutter/Dart PDF toolkit and document scanner for **Android** and **iOS** — 24 on-device PDF tools, a document scanner, an in-app PDF viewer, local file management, optional two-way Google Drive sync, and full English & Indonesian (`Bahasa Indonesia`) support.

## Features

- **Document Scanner**: Live camera preview with Document, Book, ID Card, Business Card, and Whiteboard modes, flash, front/back camera flip, gallery import, crop, 90° rotate, image filters (Original, Auto, Light Text, Grayscale, Whiteboard), brightness/contrast sliders, markup brush, and optional on-device OCR (`google_mlkit_text_recognition`).
- **24 PDF Tools**:
  - **Combine & split**: Merge, Alternate & Mix, Split, Split by Text, Split by Bookmarks, Split in Half, Split by Size, PDF to ZIP
  - **Arrange pages**: Organize Pages (reorder, rotate, delete), Rotate, Flip, Multiple Pages Per Sheet (N-up), Crop & Resize
  - **Fill & mark up**: Fill & Sign (text + drawn/image signature), Add Watermark, Add Page Numbers, Redact PDF, Edit PDF Details
  - **Protect & shrink**: Compress PDF (by level or target MB), OCR Scanned PDF, Set Password, Remove Password
  - **Automate**: PDF Workflow Builder (chain multiple tools in sequence)
- **In-App PDF Viewer**: Powered by `pdfrx` with smooth zoom/scroll, text selection, in-document text search, page jump dialog, password unlocking, and sharing.
- **Files & Google Drive**: Folders, search, filters (`All`, `PDF`, `ZIP`, `Recent`), rename, move, share, export to Word (`.docx`) or JPEG, and optional two-way Google Drive sync (`drive.file` scope).
- **Languages & Themes**: English and Indonesian (`Bahasa Indonesia`), plus Light, Dark, and System themes using the `#B8141B`, `#1C1C1C`, and `#F5F5F5` palette.

## Getting Started

```bash
flutter pub get
flutter test
flutter run
```

## License

[MIT](LICENSE)
