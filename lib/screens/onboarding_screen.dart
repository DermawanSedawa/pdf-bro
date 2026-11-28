import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../app_state.dart';
import '../l10n/app_strings.dart';
import '../theme/icons.dart';
import '../theme/theme.dart';
import '../tools/tool_catalog.dart';
import '../ui/art.dart';
import '../ui/kit.dart';

class _LookOption {
  const _LookOption(
    this.pref,
    this.tint,
    this.chip,
    this.body,
    this.bodyId,
    this.name,
    this.nameId,
    this.sub,
    this.subId,
  );

  final ThemePref pref;
  final Color tint;
  final String chip;
  final String body;
  final String bodyId;
  final String name;
  final String nameId;
  final String sub;
  final String subId;
}

const _looks = [
  _LookOption(
    ThemePref.light,
    Color(0xFFECECEC),
    'LIGHT',
    'Bright pages.\nClean paper.\nEasy daytime\nreading.',
    'Halaman cerah.\nKertas bersih.\nNyaman dibaca\nsiang hari.',
    'Daylight',
    'Terang',
    'Always light',
    'Selalu terang',
  ),
  _LookOption(
    ThemePref.system,
    Color(0xFFFBE4E5),
    'AUTO',
    'Follows your phone.\nLight by day,\ndark by night.\nNothing to set.',
    'Ikuti ponsel.\nTerang di siang hari,\ngelap di malam hari.',
    'Auto',
    'Otomatis',
    'Matches your phone',
    'Ikuti sistem',
  ),
  _LookOption(
    ThemePref.dark,
    Color(0xFFE0E0E0),
    'DARK',
    'Lights down low.\nEasy on the eyes\nfor late-night\nreading.',
    'Cahaya redup.\nNyaman di mata\nuntuk membaca\nmalam hari.',
    'Midnight',
    'Gelap',
    'Always dark',
    'Selalu gelap',
  ),
];

const _quickPinIds = ['merge', 'split', 'compress', 'fillSign', 'ocr', 'organize'];

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pager = PageController();
  late final PageController _lookPager;
  int _page = 0;
  int _lookIndex = 1;
  final List<String> _pinned = [];

  @override
  void initState() {
    super.initState();
    _lookPager = PageController(initialPage: 1, viewportFraction: 0.72);
  }

  @override
  void dispose() {
    _pager.dispose();
    _lookPager.dispose();
    super.dispose();
  }

  void _finish() {
    final app = AppScope.of(context);
    if (_pinned.isNotEmpty) {
      app.pins.setAll(_pinned);
    }
    app.theme.setPref(_looks[_lookIndex].pref);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    const darkInk = Brand.charcoal;
    const sub = Color(0xFF707070);
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return PaletteScope(
      palette: lightPalette,
      child: Scaffold(
        backgroundColor: Brand.paper,
        body: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, top + 10, 20, 4),
              child: Row(
                children: [
                  if (_page > 0)
                    TapScale(
                      onTap: () => _pager.previousPage(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                      ),
                      child: MdiIcon(
                        MdiIcons.chevronLeft,
                        size: 24,
                        color: darkInk,
                      ),
                    )
                  else
                    const SizedBox(width: 24),
                  const Spacer(),
                  Row(
                    children: List.generate(3, (i) {
                      final active = i == _page;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 20 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: active ? Brand.red : const Color(0xFFD4D4D4),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      );
                    }),
                  ),
                  const Spacer(),
                  TapScale(
                    onTap: _finish,
                    child: Text(
                      s.skip,
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: sub,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _pager,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  _buildWelcomePage(s, darkInk, sub),
                  _buildPinPage(s, darkInk, sub),
                  _buildLookPage(s, darkInk, sub),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(28, 10, 28, bottom + 22),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: TapScale(
                      onTap: () {
                        if (_page < 2) {
                          _pager.nextPage(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOutCubic,
                          );
                        } else {
                          _finish();
                        }
                      },
                      scaleTo: 0.97,
                      child: Container(
                        height: 54,
                        decoration: BoxDecoration(
                          color: darkInk,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          _page < 2 ? s.next : s.getStarted,
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Brand.paper,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _page == 0
                        ? s.onboardFoot1
                        : _page == 1
                            ? s.onboardFoot2
                            : s.onboardFoot3,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 12,
                      color: sub,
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

  Widget _buildWelcomePage(AppStrings s, Color darkInk, Color sub) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Image.asset(
              'assets/icon/app_icon.png',
              width: 82,
              height: 82,
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 170,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.translate(
                  offset: const Offset(-54, -8),
                  child: Transform.rotate(
                    angle: -7 * math.pi / 180,
                    child: _StickyNote(
                      color: const Color(0xFFFBE4E5),
                      label: s.onboardNote1,
                    ),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(56, 10),
                  child: Transform.rotate(
                    angle: 6 * math.pi / 180,
                    child: _StickyNote(
                      color: Colors.white,
                      label: s.onboardNote2,
                    ),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, 26),
                  child: Transform.rotate(
                    angle: -1.5 * math.pi / 180,
                    child: _StickyNote(
                      color: const Color(0xFFEAEAEA),
                      label: s.onboardNote3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            s.onboardTitle1,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.w600,
              fontSize: 29,
              height: 1.2,
              letterSpacing: -0.7,
              color: darkInk,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            s.onboardSub1,
            textAlign: TextAlign.center,
            style: AppType.body.copyWith(color: sub),
          ),
        ],
      ),
    );
  }

  Widget _buildPinPage(AppStrings s, Color darkInk, Color sub) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Column(
        children: [
          const SizedBox(height: 8),
          Text(
            s.onboardTitle2,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.w600,
              fontSize: 30,
              height: 1.2,
              letterSpacing: -0.7,
              color: darkInk,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.onboardSub2,
            textAlign: TextAlign.center,
            style: AppType.small.copyWith(color: sub),
          ),
          const SizedBox(height: 20),
          ..._quickPinIds.map((id) {
            final t = toolById(id);
            if (t == null) return const SizedBox.shrink();
            final on = _pinned.contains(id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TapScale(
                onTap: () => setState(() {
                  if (on) {
                    _pinned.remove(id);
                  } else {
                    _pinned.add(id);
                  }
                }),
                scaleTo: 0.98,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: on ? const Color(0xFFFBE4E5) : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: on ? Brand.red : const Color(0xFFE0E0E0),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    children: [
                      ArtTile(t.id, size: 40, bg: Brand.paper),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          s.toolTitle(t.id, t.title),
                          style: AppType.item.copyWith(color: darkInk),
                        ),
                      ),
                      MdiIcon(
                        on ? MdiIcons.pin : MdiIcons.pinOutline,
                        size: 20,
                        color: on ? Brand.red : sub,
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildLookPage(AppStrings s, Color darkInk, Color sub) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          s.onboardTitle3,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontWeight: FontWeight.w600,
            fontSize: 30,
            height: 1.2,
            letterSpacing: -0.7,
            color: darkInk,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          s.onboardSub3,
          textAlign: TextAlign.center,
          style: AppType.small.copyWith(color: sub),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 250,
          child: PageView.builder(
            controller: _lookPager,
            itemCount: _looks.length,
            onPageChanged: (i) => setState(() => _lookIndex = i),
            itemBuilder: (_, i) {
              final look = _looks[i];
              final selected = i == _lookIndex;
              return AnimatedScale(
                scale: selected ? 1.0 : 0.92,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: look.tint,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(
                      color: selected ? darkInk : Colors.transparent,
                      width: 1.8,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          look.chip,
                          style: AppType.caption.copyWith(color: darkInk),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        s.isId ? look.bodyId : look.body,
                        style: AppType.item.copyWith(
                          color: darkInk,
                          height: 1.35,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        s.isId ? look.nameId : look.name,
                        style: AppType.bold.copyWith(
                          fontSize: 16,
                          color: darkInk,
                        ),
                      ),
                      Text(
                        s.isId ? look.subId : look.sub,
                        style: AppType.small.copyWith(
                          fontSize: 12,
                          color: darkInk.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _StickyNote extends StatelessWidget {
  const _StickyNote({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 144,
      height: 112,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'Caveat',
          fontSize: 21,
          height: 1.15,
          color: Brand.charcoal,
        ),
      ),
    );
  }
}
