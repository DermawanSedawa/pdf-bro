import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../app_state.dart';
import '../l10n/app_strings.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../ui/kit.dart';

class ViewerScreen extends StatefulWidget {
  const ViewerScreen({
    super.key,
    required this.path,
    required this.name,
  });

  final String path;
  final String name;

  @override
  State<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends State<ViewerScreen> {
  final PdfViewerController _controller = PdfViewerController();
  late final PdfTextSearcher _searcher;
  final TextEditingController _searchInput = TextEditingController();

  bool _showSearch = false;
  int _currentPage = 1;
  int _pageCount = 0;
  String? _cachedPassword;

  @override
  void initState() {
    super.initState();
    _searcher = PdfTextSearcher(_controller)..addListener(_onSearchChanged);
    _controller.addListener(_onViewerChanged);
  }

  @override
  void dispose() {
    _searcher.removeListener(_onSearchChanged);
    _searcher.dispose();
    _controller.removeListener(_onViewerChanged);
    _searchInput.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  void _onViewerChanged() {
    if (!mounted || !_controller.isReady) return;
    final page = _controller.pageNumber ?? 1;
    final count = _controller.pageCount;
    if (page != _currentPage || count != _pageCount) {
      setState(() {
        _currentPage = page;
        _pageCount = count;
      });
    }
  }

  Future<String?> _askPassword() async {
    if (_cachedPassword != null) return _cachedPassword;
    if (!mounted) return null;
    final s = AppStrings.of(context);
    final pw = await showPromptDialog(
      context: context,
      title: s.passwordRequired,
      subtitle: widget.name,
      hint: s.password,
      confirmLabel: s.open,
      obscureText: true,
    );
    _cachedPassword = pw;
    return pw;
  }

  Future<void> _jumpToPage() async {
    if (_pageCount <= 1) return;
    final s = AppStrings.of(context);
    final raw = await showPromptDialog(
      context: context,
      title: s.jumpToPage,
      subtitle: '1 – $_pageCount',
      hint: '$_currentPage',
      confirmLabel: s.go,
    );
    if (raw == null) return;
    final target = int.tryParse(raw.trim());
    if (target != null && target >= 1 && target <= _pageCount) {
      await _controller.goToPage(pageNumber: target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final app = AppScope.of(context);
    final s = AppStrings.of(context);
    final top = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: p.bg,
      body: Column(
        children: [
          Container(
            padding: EdgeInsets.fromLTRB(8, top + 6, 8, 8),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border(bottom: BorderSide(color: p.line, width: 0.7)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    IconBtn(
                      MdiIcons.chevronLeft,
                      size: 26,
                      label: 'Back',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stem(widget.name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bold.copyWith(color: p.ink),
                          ),
                          if (_pageCount > 0)
                            TapScale(
                              onTap: _jumpToPage,
                              child: Text(
                                'Page $_currentPage of $_pageCount',
                                style: AppType.num.copyWith(
                                  fontSize: 11.5,
                                  color: p.sub,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconBtn(
                      MdiIcons.magnify,
                      size: 21,
                      color: _showSearch ? p.accent : p.ink,
                      label: 'Search in PDF',
                      onTap: () {
                        setState(() {
                          _showSearch = !_showSearch;
                          if (!_showSearch) {
                            _searchInput.clear();
                            _searcher.resetTextSearch();
                          }
                        });
                      },
                    ),
                    IconBtn(
                      MdiIcons.shareVariantOutline,
                      size: 20,
                      label: 'Share',
                      onTap: () =>
                          app.storage.shareFile(widget.path, widget.name),
                    ),
                  ],
                ),
                if (_showSearch)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: p.sunken,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchInput,
                              autofocus: true,
                              style: AppType.small.copyWith(color: p.ink),
                              decoration: InputDecoration(
                                border: InputBorder.none,
                                isDense: true,
                                hintText: s.findTextHint,
                                hintStyle:
                                    AppType.small.copyWith(color: p.faint),
                              ),
                              onSubmitted: (q) {
                                if (q.trim().isNotEmpty) {
                                  _searcher.startTextSearch(
                                    q.trim(),
                                    caseInsensitive: true,
                                  );
                                }
                              },
                            ),
                          ),
                          if (_searcher.matches.isNotEmpty) ...[
                            Text(
                              '${(_searcher.currentIndex ?? 0) + 1}/${_searcher.matches.length}',
                              style: AppType.num.copyWith(color: p.sub),
                            ),
                            IconBtn(
                              MdiIcons.chevronUp,
                              size: 18,
                              onTap: () => _searcher.goToPrevMatch(),
                            ),
                            IconBtn(
                              MdiIcons.chevronDown,
                              size: 18,
                              onTap: () => _searcher.goToNextMatch(),
                            ),
                          ] else if (_searchInput.text.isNotEmpty) ...[
                            IconBtn(
                              MdiIcons.magnify,
                              size: 18,
                              color: p.accent,
                              onTap: () => _searcher.startTextSearch(
                                _searchInput.text.trim(),
                                caseInsensitive: true,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: PdfViewer.file(
              widget.path,
              controller: _controller,
              passwordProvider: _askPassword,
              params: PdfViewerParams(
                backgroundColor: p.bg,
                textSelectionParams: const PdfTextSelectionParams(),
                pagePaintCallbacks: [
                  _searcher.pageTextMatchPaintCallback,
                ],
                viewerOverlayBuilder: (context, size, handleLinkTap) => [
                  PdfViewerScrollThumb(
                    controller: _controller,
                    orientation: ScrollbarOrientation.right,
                    thumbSize: const Size(44, 28),
                    thumbBuilder: (context, thumbSize, pageNumber, controller) {
                      return Container(
                        decoration: BoxDecoration(
                          color: p.panel,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '$pageNumber',
                          style: AppType.num.copyWith(color: p.onPanel),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
