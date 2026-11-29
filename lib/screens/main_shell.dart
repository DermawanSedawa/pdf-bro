import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../l10n/app_strings.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../tools/tool_catalog.dart';
import '../ui/art.dart';
import '../ui/kit.dart';
import 'files_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';

class MainShell extends StatelessWidget {
  const MainShell({
    super.key,
    required this.onOpenTool,
    required this.onOpenScan,
    required this.onOpenViewer,
  });

  final void Function(String toolId, {bool resume}) onOpenTool;
  final VoidCallback onOpenScan;
  final void Function(String path, String name) onOpenViewer;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);
    // Use viewPaddingOf so keyboard opening in Files/Home never pushes or shifts the bottom bar.
    final bottom = MediaQuery.viewPaddingOf(context).bottom;

    return AnimatedBuilder(
      animation: Listenable.merge([app, app.drafts]),
      builder: (context, _) {
        final draft = app.drafts.current;
        final draftTool = draft != null ? toolById(draft.tool) : null;
        final bottomRoom = draftTool != null ? 180.0 : 112.0;

        return PopScope(
          canPop: app.tab == AppTab.tools,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && app.tab != AppTab.tools) {
              app.setTab(AppTab.tools);
            }
          },
          child: Scaffold(
            backgroundColor: p.bg,
            resizeToAvoidBottomInset: false,
            body: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 240),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  child: switch (app.tab) {
                    AppTab.tools => KeyedSubtree(
                        key: const ValueKey('tab-tools'),
                        child: HomeScreen(
                          bottomRoom: bottomRoom,
                          onOpenTool: onOpenTool,
                          onOpenScan: onOpenScan,
                          onOpenViewer: onOpenViewer,
                        ),
                      ),
                    AppTab.files => KeyedSubtree(
                        key: const ValueKey('tab-files'),
                        child: FilesScreen(
                          bottomRoom: bottomRoom,
                          onOpenViewer: onOpenViewer,
                        ),
                      ),
                    AppTab.settings => KeyedSubtree(
                        key: const ValueKey('tab-settings'),
                        child: SettingsScreen(bottomRoom: bottomRoom),
                      ),
                  },
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: bottom + 14,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (draft != null && draftTool != null)
                        _ResumeBar(
                          tool: draftTool,
                          filesCount: draft.files.length,
                          onResume: () => onOpenTool(draftTool.id, resume: true),
                          onDiscard: () async {
                            final title = s.toolTitle(draftTool.id, draftTool.title);
                            final ok = await showConfirmDialog(
                              context: context,
                              title: s.discardTitle(title),
                              message: s.discardMsg(draft.files.length),
                              confirmLabel: s.discard,
                              danger: true,
                            );
                            if (ok) app.drafts.set(null);
                          },
                        ),
                      _NavPill(
                        activeTab: app.tab,
                        onSelectTab: app.setTab,
                        onOpenScan: onOpenScan,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ResumeBar extends StatelessWidget {
  const _ResumeBar({
    required this.tool,
    required this.filesCount,
    required this.onResume,
    required this.onDiscard,
  });

  final PdfTool tool;
  final int filesCount;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);
    final title = s.toolTitle(tool.id, tool.title);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: TapScale(
        onTap: onResume,
        scaleTo: 0.98,
        semanticLabel: title,
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(color: p.lineStrong, width: 0.7),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1E000000),
                blurRadius: 14,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              ArtTile(tool.id, size: 42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bold.copyWith(color: p.ink),
                    ),
                    Text(
                      s.stillOpen(filesCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.small.copyWith(
                        fontSize: 12,
                        color: p.sub,
                      ),
                    ),
                  ],
                ),
              ),
              TapScale(
                onTap: onDiscard,
                scaleTo: 0.9,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  child: Text(
                    s.discard,
                    style: AppType.label.copyWith(color: p.sub),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: p.ink,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  s.open,
                  style: AppType.label.copyWith(color: p.onInk),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavPill extends StatelessWidget {
  const _NavPill({
    required this.activeTab,
    required this.onSelectTab,
    required this.onOpenScan,
  });

  final AppTab activeTab;
  final ValueChanged<AppTab> onSelectTab;
  final VoidCallback onOpenScan;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final s = AppStrings.of(context);
    final slots = <(AppTab?, IconData, String)>[
      (AppTab.tools, MdiIcons.viewGridOutline, s.tools),
      (null, MdiIcons.cameraPlusOutline, s.scanDocument),
      (AppTab.files, MdiIcons.folderOutline, s.files),
      (AppTab.settings, MdiIcons.cogOutline, s.settings),
    ];
    final activeIndex = slots.indexWhere((slot) => slot.$1 == activeTab);
    final glassAlpha = p.dark ? 0.72 : 0.85;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Container(
        height: 62,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: p.panel.withValues(alpha: glassAlpha),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                  width: 1.0,
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final slotW = constraints.maxWidth / slots.length;
                  final capsuleW = math.min(slotW - 4, 76.0);
                  final left = slotW * activeIndex + (slotW - capsuleW) / 2;

                  return Stack(
                    children: [
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutBack,
                        left: left,
                        top: 0,
                        bottom: 0,
                        width: capsuleW,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: p.accent,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final (tab, glyph, label) in slots)
                            Expanded(
                              child: TapScale(
                                onTap: () {
                                  if (tab == null) {
                                    onOpenScan();
                                  } else {
                                    onSelectTab(tab);
                                  }
                                },
                                scaleTo: 0.86,
                                semanticLabel: label,
                                child: Center(
                                  child: MdiIcon(
                                    glyph,
                                    size: tab != null && tab == activeTab
                                        ? 19
                                        : 18,
                                    color: tab != null && tab == activeTab
                                        ? Brand.paper
                                        : p.onPanel.withValues(alpha: 0.82),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
