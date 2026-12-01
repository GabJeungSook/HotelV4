import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'homi.dart';
import 'kiosk_art.dart';

/// The kiosk's own layout kit. The same screens run on a phone, a tablet and a
/// 24" Sunmi K2 standing in a lobby, so every size goes through [KioskSize.k],
/// which grows with the screen's short side (1.0 on a phone, up to 1.6 on the
/// big kiosk), and touch targets never drop under 56 px.

/// Pins the kiosk scale for everything below it — the roomboy phone screens
/// use the kit at 1.0 whatever the window size.
class KioskScaleScope extends InheritedWidget {
  const KioskScaleScope({super.key, required this.scale, required super.child});

  final double scale;

  @override
  bool updateShouldNotify(KioskScaleScope old) => old.scale != scale;
}

extension KioskSize on BuildContext {
  /// The kiosk scale for this screen.
  double get kioskScale {
    final pinned = dependOnInheritedWidgetOfExactType<KioskScaleScope>();
    if (pinned != null) return pinned.scale;
    final side = MediaQuery.sizeOf(this).shortestSide;
    return (side / 440).clamp(1.0, 1.6);
  }

  /// [v] logical pixels at kiosk scale.
  double k(double v) => v * kioskScale;

  /// Wide enough for two columns (a landscape tablet or desktop window).
  bool get kioskWide {
    final s = MediaQuery.sizeOf(this);
    return s.width >= 960 && s.width > s.height;
  }
}

// ── Background ────────────────────────────────────────────────────────────────

/// The kiosk ground: the page grey with a soft blue wash and two blurred light
/// blobs at the top, like a lit lobby. Purely decorative.
class KioskBackground extends StatelessWidget {
  const KioskBackground({super.key, required this.child, this.wash = 0.42});

  final Widget child;

  /// How far down the blue wash reaches, as a fraction of the height.
  final double wash;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [Color(0xFFDDEFFC), HomiColors.primary50, HomiColors.bg],
                stops: [0, wash * 0.55, wash],
              ),
            ),
          ),
        ),
        Positioned(top: -120, right: -80, child: _blob(320, const Color(0xFF9FD8FF))),
        Positioned(top: 60, left: -140, child: _blob(280, const Color(0xFFCDE9FF))),
        Positioned.fill(child: child),
      ],
    );
  }

  Widget _blob(double size, Color color) => IgnorePointer(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 60, sigmaY: 60),
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.55), shape: BoxShape.circle),
          ),
        ),
      );
}

// ── Press feedback ────────────────────────────────────────────────────────────

/// Shrinks its child a touch while pressed and springs back — every tappable
/// thing on the kiosk answers the finger this way.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, required this.onTap, this.scale = 0.97});

  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapUp: (_) => _set(false),
      onTapCancel: () => _set(false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

// ── Buttons ───────────────────────────────────────────────────────────────────

/// The one big action on a kiosk screen: solid Homi blue, rounded, with a soft
/// blue shadow and an arrow chip on the right.
class KioskButton extends StatelessWidget {
  const KioskButton({super.key, required this.label, required this.onPressed, this.icon = Icons.arrow_forward_rounded});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final h = context.k(64);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: PressScale(
        onTap: onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: h,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(h * 0.32),
            gradient: enabled
                ? const LinearGradient(colors: [Color(0xFF0A8BDB), HomiColors.primary])
                : const LinearGradient(colors: [Color(0xFFD7DCE4), Color(0xFFD7DCE4)]),
            boxShadow: enabled
                ? [BoxShadow(color: HomiColors.primary.withValues(alpha: 0.28), blurRadius: 24, offset: const Offset(0, 10))]
                : const [],
          ),
          padding: EdgeInsets.only(left: context.k(24), right: context.k(8)),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: enabled ? Colors.white : const Color(0xFF8B93A2),
                    fontSize: context.k(18),
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (icon != null)
                Container(
                  width: h - context.k(16),
                  height: h - context.k(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: enabled ? 0.18 : 0.5),
                    borderRadius: BorderRadius.circular((h - context.k(16)) * 0.3),
                  ),
                  child: Icon(icon, color: enabled ? Colors.white : const Color(0xFF8B93A2), size: context.k(24)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A round white icon button with a hairline border (Back, Close).
class KioskIconButton extends StatelessWidget {
  const KioskIconButton({super.key, required this.icon, required this.onTap, required this.label});

  final IconData icon;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final d = context.k(52);
    return Semantics(
      button: true,
      label: label,
      child: PressScale(
        onTap: onTap,
        scale: 0.92,
        child: Container(
          width: d,
          height: d,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: HomiColors.line),
            boxShadow: const [BoxShadow(color: Color(0x14101828), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: Icon(icon, color: HomiColors.ink, size: context.k(22)),
        ),
      ),
    );
  }
}

// ── Cards ─────────────────────────────────────────────────────────────────────

/// The kiosk card: white, 24 px radius, a hairline border and a soft long
/// shadow. Bigger and softer than the back-office HomiCard, same family.
class KioskCard extends StatelessWidget {
  const KioskCard({super.key, required this.child, this.padding, this.selected = false, this.onTap});

  final Widget child;
  final EdgeInsets? padding;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: padding ?? EdgeInsets.all(context.k(20)),
      decoration: BoxDecoration(
        color: selected ? HomiColors.primary50 : Colors.white,
        borderRadius: BorderRadius.circular(context.k(24)),
        border: Border.all(color: selected ? HomiColors.selectLine : HomiColors.line, width: selected ? 1.5 : 1),
        boxShadow: const [
          BoxShadow(color: Color(0x0A101828), blurRadius: 3, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x0F0B3B66), blurRadius: 28, offset: Offset(0, 12)),
        ],
      ),
      child: child,
    );
    // Always wrapped, tappable or not: changing the tree when onTap comes and
    // goes would rebuild the card's children and drop a text field's focus.
    return PressScale(onTap: onTap, scale: 0.985, child: card);
  }
}

// ── Header and steps ──────────────────────────────────────────────────────────

/// The three-step bar under a flow screen's title: Room · Details · Done.
class KioskSteps extends StatelessWidget {
  const KioskSteps({super.key, required this.current});

  /// 1, 2 or 3.
  final int current;

  static const _labels = ['Room', 'Your details', 'Done'];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) SizedBox(width: context.k(8)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 400),
                  height: context.k(5),
                  decoration: BoxDecoration(
                    color: i < current ? HomiColors.primary : HomiColors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                SizedBox(height: context.k(6)),
                Text(
                  _labels[i],
                  style: TextStyle(
                    fontSize: context.k(12.5),
                    fontWeight: i + 1 == current ? FontWeight.w600 : FontWeight.w500,
                    color: i + 1 == current ? HomiColors.primaryInk : HomiColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A flow screen's frame: the lit background, a back button, the big title,
/// the step bar, the scrolling body and an optional pinned bottom bar.
class KioskFrame extends StatelessWidget {
  const KioskFrame({
    super.key,
    required this.title,
    required this.step,
    required this.body,
    this.subtitle,
    this.bottom,
    this.onBack,
    this.maxWidth = 720,
  });

  final String title;
  final String? subtitle;
  final int step;
  final Widget body;
  final Widget? bottom;
  final VoidCallback? onBack;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final pad = context.k(20);
    final width = context.kioskWide ? maxWidth * 1.6 : maxWidth * context.kioskScale;
    return Scaffold(
      backgroundColor: HomiColors.bg,
      body: KioskBackground(
        wash: 0.32,
        child: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, context.k(12), pad, 0),
                    child: Row(
                      children: [
                        if (onBack != null)
                          KioskIconButton(icon: Icons.arrow_back_rounded, label: 'Back', onTap: onBack!)
                        else
                          SizedBox(height: context.k(52)),
                        const Spacer(),
                        const _HeaderMark(),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, context.k(18), pad, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: TextStyle(
                                color: HomiColors.ink,
                                fontSize: context.k(30),
                                height: 1.1,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.9)),
                        if (subtitle != null) ...[
                          SizedBox(height: context.k(6)),
                          Text(subtitle!, style: TextStyle(color: HomiColors.muted, fontSize: context.k(15.5), height: 1.35)),
                        ],
                        SizedBox(height: context.k(18)),
                        KioskSteps(current: step),
                      ],
                    ),
                  ),
                  Expanded(child: body),
                  if (bottom != null) bottom!,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderMark extends StatelessWidget {
  const _HeaderMark();

  @override
  Widget build(BuildContext context) {
    return HomiLogo(size: context.k(22));
  }
}

/// The pinned bottom bar of a flow screen: a frosted white panel with a top
/// hairline, holding the main action (and whatever sits beside it).
class KioskBottomBar extends StatelessWidget {
  const KioskBottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.82),
            border: const Border(top: BorderSide(color: HomiColors.line)),
          ),
          padding: EdgeInsets.fromLTRB(
              context.k(20), context.k(14), context.k(20), context.k(14) + MediaQuery.paddingOf(context).bottom),
          child: child,
        ),
      ),
    );
  }
}

// ── Busy overlay ──────────────────────────────────────────────────────────────

/// Blurs whatever is under it and shows the key-card loader with a short line
/// ("Holding your room…") while [busy] is true. Fades in and out.
class BusyOverlay extends StatelessWidget {
  const BusyOverlay({super.key, required this.busy, required this.label, required this.child});

  final bool busy;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            ignoring: !busy,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              child: busy
                  ? BackdropFilter(
                      key: const ValueKey('busy'),
                      filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                      child: Material(
                        type: MaterialType.transparency,
                        child: Container(
                        color: Colors.white.withValues(alpha: 0.55),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            KeyCardLoader(size: context.k(150)),
                            SizedBox(height: context.k(16)),
                            Text(label,
                                style: TextStyle(
                                    color: HomiColors.ink, fontSize: context.k(17), fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Live dot ──────────────────────────────────────────────────────────────────

/// A status dot that breathes — for live figures like "36 rooms free now".
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, required this.color, this.size = 10});

  final Color color;
  final double size;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox.square(
      dimension: s * 2.4,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: s * (1 + 1.4 * _c.value),
              height: s * (1 + 1.4 * _c.value),
              decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.35 * (1 - _c.value)), shape: BoxShape.circle),
            ),
            Container(width: s, height: s, decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
          ],
        ),
      ),
    );
  }
}

// ── Entrance ──────────────────────────────────────────────────────────────────

/// Slides and fades its child up once when it first appears, after [delay].
/// Used to stagger a screen's blocks in on arrival — never on scroll.
class EnterUp extends StatefulWidget {
  const EnterUp({super.key, required this.child, this.delay = Duration.zero, this.offset = 24});

  final Widget child;
  final Duration delay;
  final double offset;

  @override
  State<EnterUp> createState() => _EnterUpState();
}

class _EnterUpState extends State<EnterUp> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(widget.delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        final v = Curves.easeOutCubic.transform(_c.value);
        return Opacity(
          opacity: v,
          child: Transform.translate(offset: Offset(0, widget.offset * (1 - v)), child: child),
        );
      },
      child: widget.child,
    );
  }
}

// ── Page transition ───────────────────────────────────────────────────────────

/// The kiosk's page change: the new screen fades in while rising slightly.
Route<T> kioskRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 380),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, a, __, child) {
        final v = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
        return FadeTransition(
          opacity: v,
          child: SlideTransition(
            position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(v),
            child: child,
          ),
        );
      },
    );

// ── Idle reset ────────────────────────────────────────────────────────────────

/// Sends the kiosk back to its welcome screen after [timeout] with no touch, so
/// the next guest never finds the last guest's half-filled form. Matches the
/// web kiosk's idle reset. Watches every pointer in the app.
class KioskIdleGuard extends StatefulWidget {
  const KioskIdleGuard({
    super.key,
    required this.enabled,
    required this.navigatorKey,
    required this.child,
    this.timeout = const Duration(seconds: 60),
  });

  final bool enabled;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  final Duration timeout;

  @override
  State<KioskIdleGuard> createState() => _KioskIdleGuardState();
}

class _KioskIdleGuardState extends State<KioskIdleGuard> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(KioskIdleGuard old) {
    super.didUpdateWidget(old);
    if (old.enabled != widget.enabled) _arm();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _arm() {
    _timer?.cancel();
    if (!widget.enabled) return;
    _timer = Timer(widget.timeout, () {
      final nav = widget.navigatorKey.currentState;
      if (nav != null && nav.canPop()) nav.popUntil((r) => r.isFirst);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _arm(),
      child: widget.child,
    );
  }
}

// ── Offline ───────────────────────────────────────────────────────────────────

/// Whether the kiosk has lost the server (screen 31b). Any kiosk screen that
/// can't reach the API calls [goOffline]; the welcome screen shows "The kiosk is
/// offline · Trying to reconnect…", keeps retrying, and clears it on the first
/// answer — the same as the web kiosk's heartbeat.
class KioskStatus {
  KioskStatus._();

  static final ValueNotifier<bool> offline = ValueNotifier(false);

  /// Marks the kiosk offline and returns to the welcome screen.
  static void goOffline(BuildContext context) {
    offline.value = true;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }
}
