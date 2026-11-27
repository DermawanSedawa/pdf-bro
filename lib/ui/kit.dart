import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../l10n/app_strings.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';

// ── Formatting helpers ────────────────────────────────────────────────────────

String fmtTime(int ms) =>
    DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(ms));

String fmtSize(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1048576) return '${(bytes / 1024).round()} KB';
  return '${(bytes / 1048576).toStringAsFixed(1)} MB';
}

String fmtDay(int ms) =>
    DateFormat('dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(ms));

String fmtDate(int ms) => daysAgo(ms) == 0 ? fmtTime(ms) : fmtDay(ms);

String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';

String stem(String name) =>
    name.replaceAll(RegExp(r'\.(pdf|docx|jpg|jpeg|zip)$', caseSensitive: false), '');

int daysAgo(int ms) {
  DateTime noon(int t) {
    final d = DateTime.fromMillisecondsSinceEpoch(t);
    return DateTime(d.year, d.month, d.day, 12);
  }

  final diff = noon(DateTime.now().millisecondsSinceEpoch).difference(noon(ms));
  return diff.inDays;
}

String dayLabel(int ms) {
  final days = daysAgo(ms);
  final word = switch (days) {
    0 => 'Today',
    1 => 'Yesterday',
    >= 2 && <= 6 => DateFormat('EEEE').format(DateTime.fromMillisecondsSinceEpoch(ms)),
    _ => '',
  };
  return word.isNotEmpty ? '$word · ${fmtDay(ms)}' : fmtDay(ms);
}

List<MapEntry<String, List<T>>> groupByDay<T>(
  List<T> items,
  int Function(T) modified,
) {
  final out = <MapEntry<String, List<T>>>[];
  for (final item in items) {
    final label = dayLabel(modified(item));
    if (out.isEmpty || out.last.key != label) {
      out.add(MapEntry(label, [item]));
    } else {
      out.last.value.add(item);
    }
  }
  return out;
}

// ── Press feedback ────────────────────────────────────────────────────────────

class TapScale extends StatefulWidget {
  const TapScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.scaleTo = 0.97,
    this.pressedColor,
    this.borderRadius = BorderRadius.zero,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final double scaleTo;
  final Color? pressedColor;
  final BorderRadius borderRadius;
  final String? semanticLabel;

  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && (widget.onTap != null || widget.onLongPress != null);
    Widget inner = AnimatedScale(
      scale: _down && active ? widget.scaleTo : 1.0,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
      child: widget.pressedColor != null && _down && active
          ? DecoratedBox(
              decoration: BoxDecoration(
                color: widget.pressedColor,
                borderRadius: widget.borderRadius,
              ),
              child: widget.child,
            )
          : widget.child,
    );

    if (!active) return inner;

    return Semantics(
      label: widget.semanticLabel,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: inner,
      ),
    );
  }
}

// ── Glow & Grain Surfaces ─────────────────────────────────────────────────────

class _GrainPainter extends CustomPainter {
  const _GrainPainter(this.alpha);
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(42);
    final paint = Paint()..style = PaintingStyle.fill;
    final count = (size.width * size.height / 42).clamp(150, 900).toInt();
    for (var i = 0; i < count; i++) {
      final x = rnd.nextDouble() * size.width;
      final y = rnd.nextDouble() * size.height;
      final bright = rnd.nextBool();
      paint.color = (bright ? Colors.white : Colors.black)
          .withValues(alpha: alpha * (0.4 + rnd.nextDouble() * 0.6));
      canvas.drawRect(Rect.fromLTWH(x, y, 1.3, 1.3), paint);
    }
  }

  @override
  bool shouldRepaint(_GrainPainter old) => old.alpha != alpha;
}

class GrainOverlay extends StatelessWidget {
  const GrainOverlay({
    super.key,
    required this.child,
    this.alpha = 0.045,
  });

  final Widget child;
  final double alpha;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _GrainPainter(alpha)),
          ),
        ),
      ],
    );
  }
}

class GlowSurface extends StatelessWidget {
  const GlowSurface({
    super.key,
    required this.colors,
    required this.child,
    this.borderRadius = BorderRadius.zero,
    this.cx = 0.9,
    this.cy = 1.05,
  });

  final List<Color> colors;
  final Widget child;
  final BorderRadius borderRadius;
  final double cx;
  final double cy;

  @override
  Widget build(BuildContext context) {
    final base = colors.isNotEmpty ? colors.first : Brand.charcoal;
    final mid = colors.length > 1 ? colors[1] : base;
    final glow = colors.length > 2 ? colors[2] : Brand.red;
    return ClipRRect(
      borderRadius: borderRadius,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: base,
          gradient: RadialGradient(
            center: Alignment(cx * 2 - 1, cy * 2 - 1),
            radius: 1.35,
            colors: [glow, mid, base],
            stops: const [0.0, 0.48, 1.0],
          ),
        ),
        child: GrainOverlay(alpha: 0.045, child: child),
      ),
    );
  }
}

// ── Screen & Layout Primitives ────────────────────────────────────────────────

class AppScreen extends StatelessWidget {
  const AppScreen({
    super.key,
    required this.children,
    this.bottomRoom = 112,
    this.useTopPadding = true,
    this.floatingBottom,
    this.controller,
  });

  final List<Widget> children;
  final double bottomRoom;
  final bool useTopPadding;
  final Widget? floatingBottom;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final topPad = useTopPadding ? MediaQuery.paddingOf(context).top : 0.0;
    final navBottom = MediaQuery.paddingOf(context).bottom;
    return SizedBox.expand(
      child: ColoredBox(
        color: p.bg,
        child: Stack(
          fit: StackFit.expand,
          children: [
            SingleChildScrollView(
              controller: controller,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                18,
                topPad + 6,
                18,
                bottomRoom + navBottom + (floatingBottom != null ? 84 : 0),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
            if (floatingBottom != null)
              Positioned(
                left: 14,
                right: 14,
                bottom: (bottomRoom - 20).clamp(14.0, 200.0) + navBottom,
                child: floatingBottom!,
              ),
          ],
        ),
      ),
    );
  }
}

class LargeTitle extends StatelessWidget {
  const LargeTitle(this.title, {super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppType.largeTitle.copyWith(color: p.ink)),
          if (subtitle != null && subtitle!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(subtitle!, style: AppType.small.copyWith(color: p.sub)),
            ),
        ],
      ),
    );
  }
}

class GroupLabel extends StatelessWidget {
  const GroupLabel(
    this.label, {
    super.key,
    this.action,
    this.onAction,
    this.first = false,
    this.caps = true,
  });

  final String label;
  final String? action;
  final VoidCallback? onAction;
  final bool first;
  final bool caps;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 26, bottom: 8, left: 4, right: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: Text(
              caps ? label.toUpperCase() : label,
              style: (caps ? AppType.caption : AppType.label)
                  .copyWith(color: p.sub),
            ),
          ),
          if (action != null)
            TapScale(
              onTap: onAction,
              scaleTo: 0.94,
              child: Text(
                action!,
                style: AppType.med.copyWith(color: p.accent),
              ),
            ),
        ],
      ),
    );
  }
}

class AppGroup extends StatelessWidget {
  const AppGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(AppRadius.group),
        border: Border.all(color: p.lineStrong, width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.title,
    this.lead,
    this.subtitle,
    this.value,
    this.first = false,
    this.danger = false,
    this.chevron = false,
    this.titleColor,
    this.onTap,
    this.onLongPress,
    this.trailing,
  });

  final String title;
  final Widget? lead;
  final String? subtitle;
  final String? value;
  final bool first;
  final bool danger;
  final bool chevron;
  final Color? titleColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final resolvedTitleColor = titleColor ?? (danger ? p.accent : p.ink);
    return TapScale(
      onTap: onTap,
      onLongPress: onLongPress,
      scaleTo: 0.985,
      pressedColor: p.sunken,
      child: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Row(
          children: [
            if (lead != null) ...[
              lead!,
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!first) Container(height: 0.6, color: p.line),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: 10,
                        bottom: 10,
                        right: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.item
                                      .copyWith(color: resolvedTitleColor),
                                ),
                                if (subtitle != null && subtitle!.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Text(
                                      subtitle!,
                                      maxLines: 5,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppType.small
                                          .copyWith(color: p.sub),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (value != null && value!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Text(
                                value!,
                                style: AppType.num.copyWith(color: p.sub),
                              ),
                            ),
                          ?trailing,
                          if (chevron)
                            MdiIcon(
                              MdiIcons.chevronRight,
                              size: 20,
                              color: p.faint,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class StepHead extends StatelessWidget {
  const StepHead(this.n, this.title, {super.key});

  final int n;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 12),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: Text(
              '$n',
              style: AppType.label.copyWith(
                fontSize: 11,
                color: p.onAccent,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: AppType.bold.copyWith(fontSize: 16, color: p.ink),
            ),
          ),
        ],
      ),
    );
  }
}

class AppChip extends StatelessWidget {
  const AppChip(
    this.label, {
    super.key,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return TapScale(
      onTap: onTap,
      scaleTo: 0.94,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? p.ink : p.surface,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? p.ink : p.lineStrong,
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: AppType.label.copyWith(
            color: selected ? p.onInk : p.sub,
          ),
        ),
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.placeholder,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String placeholder;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: p.sunken,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          MdiIcon(MdiIcons.magnify, size: 19, color: p.sub),
          const SizedBox(width: 8),
          Expanded(
            child: TextFormField(
              initialValue: value,
              onChanged: onChanged,
              style: AppType.body.copyWith(color: p.ink),
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                hintText: placeholder,
                hintStyle: AppType.body.copyWith(color: p.faint),
              ),
            ),
          ),
          if (value.isNotEmpty)
            IconBtn(
              MdiIcons.closeCircle,
              size: 18,
              color: p.sub,
              label: 'Clear',
              onTap: () => onChanged(''),
            ),
        ],
      ),
    );
  }
}

enum BtnKind { primary, secondary, danger, accent }

class AppButton extends StatelessWidget {
  const AppButton(
    this.label, {
    super.key,
    this.icon,
    this.kind = BtnKind.primary,
    this.busy = false,
    this.enabled = true,
    this.height = 52,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final BtnKind kind;
  final bool busy;
  final bool enabled;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final (bg, fg) = switch (kind) {
      BtnKind.primary => (p.ink, p.onInk),
      BtnKind.secondary => (Colors.transparent, p.ink),
      BtnKind.danger || BtnKind.accent => (p.accent, p.onAccent),
    };
    final active = enabled && !busy;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: enabled ? 1.0 : 0.35,
      child: TapScale(
        onTap: active ? onTap : null,
        enabled: active,
        scaleTo: 0.97,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            border: kind == BtnKind.secondary
                ? Border.all(color: p.lineStrong, width: 1.0)
                : null,
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (busy) ...[
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 10),
              ] else if (icon != null) ...[
                MdiIcon(icon!, size: 19, color: fg),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.button.copyWith(color: fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class IconBtn extends StatelessWidget {
  const IconBtn(
    this.glyph, {
    super.key,
    this.size = 20,
    this.color,
    this.label,
    this.enabled = true,
    required this.onTap,
  });

  final IconData glyph;
  final double size;
  final Color? color;
  final String? label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return TapScale(
      onTap: enabled ? onTap : null,
      enabled: enabled,
      scaleTo: 0.88,
      pressedColor: p.sunken,
      borderRadius: BorderRadius.circular(999),
      semanticLabel: label,
      child: SizedBox(
        width: size + 16,
        height: size + 16,
        child: Center(
          child: MdiIcon(glyph, size: size, color: color ?? p.ink),
        ),
      ),
    );
  }
}

class RoundBtn extends StatelessWidget {
  const RoundBtn(
    this.glyph, {
    super.key,
    required this.bg,
    required this.fg,
    this.size = 44,
    this.label,
    required this.onTap,
  });

  final IconData glyph;
  final Color bg;
  final Color fg;
  final double size;
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TapScale(
      onTap: onTap,
      scaleTo: 0.86,
      semanticLabel: label,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: MdiIcon(glyph, size: size * 0.46, color: fg),
      ),
    );
  }
}

class AppToggle extends StatelessWidget {
  const AppToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Switch.adaptive(
      value: value,
      onChanged: onChanged,
      activeTrackColor: p.accent,
      activeThumbColor: Colors.white,
      inactiveTrackColor: p.sunken,
      inactiveThumbColor: p.sub,
    );
  }
}

class BackBar extends StatelessWidget {
  const BackBar(this.label, {super.key, required this.onBack, this.trailing});

  final String label;
  final VoidCallback onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Row(
        children: [
          TapScale(
            onTap: onBack,
            scaleTo: 0.94,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MdiIcon(MdiIcons.chevronLeft, size: 26, color: p.ink),
                Text(
                  label,
                  style: AppType.item.copyWith(fontSize: 16, color: p.ink),
                ),
              ],
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class Stagger extends StatefulWidget {
  const Stagger({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<Stagger> createState() => _StaggerState();
}

class _StaggerState extends State<Stagger> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    final delay = Duration(milliseconds: 55 * math.min(widget.index, 8));
    Future.delayed(delay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) => Opacity(
        opacity: _anim.value,
        child: Transform.translate(
          offset: Offset(0, (1 - _anim.value) * 20),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

// ── Dialogs ───────────────────────────────────────────────────────────────────

Future<T?> showAppDialog<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required Widget Function(BuildContext) builder,
}) {
  final p = AppPalette.of(context);
  final s = AppStrings.of(context);
  return showDialog<T>(
    context: context,
    builder: (ctx) => StringsScope(
      strings: s,
      child: PaletteScope(
        palette: p,
        child: Dialog(
        backgroundColor: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(color: p.lineStrong, width: 0.8),
        ),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: AppType.title.copyWith(fontSize: 20, color: p.ink),
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(subtitle, style: AppType.small.copyWith(color: p.sub)),
              ],
              builder(ctx),
            ],
          ),
        ),
      ),
    ),
    ),
  );
}

Future<bool> showConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  required String confirmLabel,
  bool danger = false,
  String? requireTyping,
}) async {
  String typed = '';
  final ok = await showAppDialog<bool>(
    context: context,
    title: title,
    subtitle: message,
    builder: (ctx) {
      final p = AppPalette.of(ctx);
      final s = AppStrings.of(ctx);
      return StatefulBuilder(
        builder: (ctx, setState) {
          final canConfirm = requireTyping == null ||
              typed.trim().toLowerCase() == requireTyping.toLowerCase();
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (requireTyping != null) ...[
                const SizedBox(height: 14),
                TextField(
                  onChanged: (v) => setState(() => typed = v),
                  style: AppType.body.copyWith(color: p.ink),
                  decoration: InputDecoration(
                    hintText: s.isId
                        ? 'Ketik "$requireTyping" untuk konfirmasi'
                        : 'Type "$requireTyping" to confirm',
                    hintStyle: AppType.small.copyWith(color: p.faint),
                    filled: true,
                    fillColor: p.sunken,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      s.cancel,
                      kind: BtnKind.secondary,
                      height: 46,
                      onTap: () => Navigator.of(ctx).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton(
                      confirmLabel,
                      kind: danger ? BtnKind.danger : BtnKind.primary,
                      enabled: canConfirm,
                      height: 46,
                      onTap: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      );
    },
  );
  return ok ?? false;
}

Future<String?> showPromptDialog({
  required BuildContext context,
  required String title,
  String? subtitle,
  required String hint,
  String initialValue = '',
  String confirmLabel = 'Save',
  bool obscureText = false,
}) async {
  final controller = TextEditingController(text: initialValue);
  final result = await showAppDialog<String>(
    context: context,
    title: title,
    subtitle: subtitle,
    builder: (ctx) {
      final p = AppPalette.of(ctx);
      final s = AppStrings.of(ctx);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 14),
          TextField(
            controller: controller,
            autofocus: true,
            obscureText: obscureText,
            style: AppType.body.copyWith(color: p.ink),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: AppType.body.copyWith(color: p.faint),
              filled: true,
              fillColor: p.sunken,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(AppRadius.control),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  s.cancel,
                  kind: BtnKind.secondary,
                  height: 46,
                  onTap: () => Navigator.of(ctx).pop(null),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppButton(
                  confirmLabel,
                  height: 46,
                  onTap: () => Navigator.of(ctx).pop(controller.text),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
  controller.dispose();
  return result;
}
