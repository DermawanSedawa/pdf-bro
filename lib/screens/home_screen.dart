import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_state.dart';
import '../l10n/app_strings.dart';
import '../models/models.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../tools/tool_catalog.dart';
import '../ui/art.dart';
import '../ui/kit.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.bottomRoom,
    required this.onOpenTool,
    required this.onOpenScan,
    required this.onOpenViewer,
  });

  final double bottomRoom;
  final void Function(String toolId, {bool resume}) onOpenTool;
  final VoidCallback onOpenScan;
  final void Function(String path, String name) onOpenViewer;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _query = '';
  int _section = -1; // -1 = all

  bool _matches(String target, List<String> tokens) {
    final lower = target.toLowerCase();
    return tokens.every((t) => lower.contains(t));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);

    return AnimatedBuilder(
      animation: Listenable.merge([app.storage, app.pins, app.backup]),
      builder: (context, _) {
        final files = app.storage.listAllFiles();
        final tokens = _query
            .trim()
            .toLowerCase()
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .toList();
        final searching = tokens.isNotEmpty;
        final tools = searching
            ? allTools.where((t) {
                final locTitle = s.toolTitle(t.id, t.title);
                final locDesc = s.toolDesc(t.id, t.desc);
                return _matches('${t.title} ${t.desc} $locTitle $locDesc', tokens);
              }).toList()
            : allTools;
        final foundFiles = searching
            ? files.where((f) => _matches(f.name, tokens)).toList()
            : const <SavedFile>[];

        final availableSections = <int>[];
        for (var si = 0; si < toolSections.length; si++) {
          if (allTools.any((t) => t.section == si && t.id != 'scan')) {
            availableSections.add(si);
          }
        }

        final pinned = app.pins.ids
            .map(toolById)
            .whereType<PdfTool>()
            .toList();

        return AppScreen(
          bottomRoom: widget.bottomRoom,
          children: [
            LargeTitle(
              s.tools,
              subtitle: s.homeSubtitle(allTools.length),
            ),
            SearchField(
              value: _query,
              onChanged: (v) => setState(() => _query = v),
              placeholder: s.searchToolsHint,
            ),
            if (!searching) ...[
              Stagger(
                index: 0,
                child: _HeroCard(
                  files: files,
                  driveEnabled: app.backup.state.enabled,
                  driveSyncing: app.backup.syncing,
                  onScan: widget.onOpenScan,
                ),
              ),
              if (files.isNotEmpty)
                Stagger(
                  index: 1,
                  child: _RecentPanel(
                    recent: files.take(3).toList(),
                    onAll: () => app.setTab(AppTab.files),
                    onOpen: (f) => widget.onOpenViewer(f.path, f.name),
                    onShare: (f) => app.storage.shareFile(f.path, f.name),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 22),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      AppChip(
                        s.allTools,
                        selected: _section == -1,
                        onTap: () => setState(() => _section = -1),
                      ),
                      for (final si in availableSections) ...[
                        const SizedBox(width: 8),
                        AppChip(
                          s.sectionName(si, toolSections[si]),
                          selected: _section == si,
                          onTap: () => setState(() => _section = si),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            if (foundFiles.isNotEmpty) ...[
              GroupLabel(
                s.files,
                action: s.allFiles,
                onAction: () => app.setTab(AppTab.files),
              ),
              AppGroup(
                children: [
                  for (var i = 0; i < foundFiles.take(5).length; i++)
                    Builder(
                      builder: (_) {
                        final f = foundFiles[i];
                        return AppListRow(
                          title: stem(f.name),
                          first: i == 0,
                          lead: DocGlyph(kind: kindOf(f.name)),
                          subtitle:
                              '${fmtSize(f.size)} · ${fmtDate(f.modified)}',
                          onTap: () => widget.onOpenViewer(f.path, f.name),
                          trailing: IconBtn(
                            MdiIcons.shareVariantOutline,
                            size: 18,
                            color: p.sub,
                            label: s.share,
                            onTap: () => app.storage.shareFile(f.path, f.name),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
            if (!searching && _section == -1 && pinned.isNotEmpty)
              Stagger(
                index: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GroupLabel('${s.pinned} · ${pinned.length}'),
                    _ToolGrid(
                      items: pinned,
                      pinnedIds: app.pins.ids,
                      onOpen: (t) => widget.onOpenTool(t.id),
                      onTogglePin: (t) => app.pins.toggle(t.id),
                    ),
                  ],
                ),
              ),
            for (var si = 0; si < toolSections.length; si++)
              if (!(!searching && _section != -1 && _section != si))
                Builder(
                  builder: (_) {
                    final items = tools
                        .where(
                          (t) => t.section == si && (searching || t.id != 'scan'),
                        )
                        .toList();
                    if (items.isEmpty) return const SizedBox.shrink();
                    return Stagger(
                      index: si + 3,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          GroupLabel(
                            '${s.sectionName(si, toolSections[si])} · ${items.length}',
                          ),
                          _ToolGrid(
                            items: items,
                            pinnedIds: app.pins.ids,
                            onOpen: (t) {
                              if (t.id == 'scan') {
                                widget.onOpenScan();
                              } else {
                                widget.onOpenTool(t.id);
                              }
                            },
                            onTogglePin: (t) => app.pins.toggle(t.id),
                          ),
                        ],
                      ),
                    );
                  },
                ),
            if (tools.isEmpty && foundFiles.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 40, 24, 0),
                child: Text(
                  s.noMatchHome(_query.trim()),
                  textAlign: TextAlign.center,
                  style: AppType.body.copyWith(color: p.sub),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.files,
    required this.driveEnabled,
    required this.driveSyncing,
    required this.onScan,
  });

  final List<SavedFile> files;
  final bool driveEnabled;
  final bool driveSyncing;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);
    final todayCount =
        files.where((f) => dayLabel(f.modified).startsWith('Today')).length;
    final bytes = files.fold<int>(0, (sum, f) => sum + f.size);
    final dateStr = DateFormat('EEE, d MMM').format(DateTime.now());

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TapScale(
        onTap: onScan,
        scaleTo: 0.98,
        semanticLabel: s.scanDocument,
        child: GlowSurface(
          colors: p.hero,
          borderRadius: BorderRadius.circular(AppRadius.hero),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        dateStr,
                        style: AppType.bold.copyWith(
                          fontSize: 15.5,
                          color: Brand.paper.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                    if (driveEnabled)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Brand.paper.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            MdiIcon(
                              MdiIcons.googleDrive,
                              size: 14,
                              color: Brand.paper,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              driveSyncing ? s.syncing : s.synced,
                              style: AppType.num.copyWith(color: Brand.paper),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text.rich(
                  TextSpan(
                    style: AppType.hero.copyWith(color: Brand.paper),
                    children: [
                      TextSpan(text: s.greetingForHour(DateTime.now().hour)),
                      TextSpan(
                        text: s.readyTo,
                        style: TextStyle(
                          color: Brand.paper.withValues(alpha: 0.78),
                        ),
                      ),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: MdiIcon(
                            MdiIcons.cameraOutline,
                            size: 25,
                            color: Brand.paper,
                          ),
                        ),
                      ),
                      TextSpan(text: s.scanQuestion),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          _HeroStat(
                            label: s.today,
                            value: s.pluralFile(todayCount),
                          ),
                          const SizedBox(width: 16),
                          _HeroStat(
                            label: s.onPhone,
                            value: files.isEmpty ? '0 KB' : fmtSize(bytes),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
                      decoration: BoxDecoration(
                        color: Brand.paper,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            s.openCamera,
                            style: AppType.label.copyWith(color: Brand.charcoal),
                          ),
                          const SizedBox(width: 4),
                          MdiIcon(
                            MdiIcons.arrowRight,
                            size: 16,
                            color: Brand.charcoal,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppType.num.copyWith(
            fontSize: 11.8,
            color: Brand.paper.withValues(alpha: 0.72),
          ),
        ),
        Text(
          value,
          style: AppType.bold.copyWith(color: Brand.paper),
        ),
      ],
    );
  }
}

class _RecentPanel extends StatelessWidget {
  const _RecentPanel({
    required this.recent,
    required this.onAll,
    required this.onOpen,
    required this.onShare,
  });

  final List<SavedFile> recent;
  final VoidCallback onAll;
  final void Function(SavedFile) onOpen;
  final void Function(SavedFile) onShare;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    const cardBg = Brand.charcoal;
    const ink = Brand.paper;
    final dim = ink.withValues(alpha: 0.65);

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Container(
          color: cardBg,
          child: GrainOverlay(
            alpha: 0.035,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.recent.toUpperCase(),
                          style: AppType.caption.copyWith(color: dim),
                        ),
                      ),
                      TapScale(
                        onTap: onAll,
                        scaleTo: 0.92,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          child: Text(
                            s.allFiles,
                            style: AppType.small.copyWith(color: dim),
                          ),
                        ),
                      ),
                    ],
                  ),
                  for (final f in recent)
                    TapScale(
                      onTap: () => onOpen(f),
                      scaleTo: 0.98,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    stem(f.name),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppType.item.copyWith(color: ink),
                                  ),
                                  Text(
                                    '${kindOf(f.name).name.toUpperCase()} · ${fmtSize(f.size)} · ${fmtDate(f.modified)}',
                                    maxLines: 1,
                                    style: AppType.small.copyWith(
                                      fontSize: 11.5,
                                      color: dim,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            RoundBtn(
                              MdiIcons.shareVariantOutline,
                              bg: Brand.red,
                              fg: Brand.paper,
                              size: 34,
                              label: s.share,
                              onTap: () => onShare(f),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolGrid extends StatelessWidget {
  const _ToolGrid({
    required this.items,
    required this.pinnedIds,
    required this.onOpen,
    required this.onTogglePin,
  });

  final List<PdfTool> items;
  final List<String> pinnedIds;
  final void Function(PdfTool) onOpen;
  final void Function(PdfTool) onTogglePin;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      final first = items[i];
      final second = i + 1 < items.length ? items[i + 1] : null;
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + 2 < items.length ? 10 : 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _ToolCard(
                    tool: first,
                    pinned: pinnedIds.contains(first.id),
                    onTap: () => onOpen(first),
                    onPin: () => onTogglePin(first),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: second != null
                      ? _ToolCard(
                          tool: second,
                          pinned: pinnedIds.contains(second.id),
                          onTap: () => onOpen(second),
                          onPin: () => onTogglePin(second),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.tool,
    required this.pinned,
    required this.onTap,
    required this.onPin,
  });

  final PdfTool tool;
  final bool pinned;
  final VoidCallback onTap;
  final VoidCallback onPin;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);
    final title = s.toolTitle(tool.id, tool.title);
    final desc = s.toolDesc(tool.id, tool.desc);

    return TapScale(
      onTap: onTap,
      scaleTo: 0.96,
      semanticLabel: title,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(AppRadius.group),
          border: Border.all(color: p.lineStrong, width: 0.7),
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ArtTile(tool.id, size: 46),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bold.copyWith(color: p.ink),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.small.copyWith(
                      fontSize: 12,
                      height: 1.4,
                      color: p.sub,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconBtn(
                pinned ? MdiIcons.pin : MdiIcons.pinOutline,
                size: 18,
                color: pinned ? p.accent : p.faint,
                label: title,
                onTap: onPin,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
