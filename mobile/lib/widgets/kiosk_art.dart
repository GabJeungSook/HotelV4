import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Hand-drawn vector art for the kiosk and the splash — no image files, sharp at
/// any size, Homi blues only. Every piece is a CustomPainter driven by one
/// AnimationController, so it costs nothing to ship and nothing to license.

// ── Shared drawing helpers ────────────────────────────────────────────────────

/// The part of [path] from 0 to [t] (0..1) of its length — used to "draw" a line.
Path _trace(Path path, double t) {
  final out = Path();
  if (t <= 0) return out;
  for (final m in path.computeMetrics()) {
    out.addPath(m.extractPath(0, m.length * t.clamp(0.0, 1.0)), Offset.zero);
  }
  return out;
}

/// [t] remapped so it runs 0→1 between [a] and [b], eased.
double _seg(double t, double a, double b, [Curve curve = Curves.easeOutCubic]) =>
    curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

const _cardTop = Color(0xFF33B4FF);
const _cardBottom = HomiColors.primary;

/// A hotel key card: blue gradient, a white stripe and the little "H".
void _paintKeyCard(Canvas canvas, Rect r, {double opacity = 1}) {
  final rr = RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide * 0.14));
  canvas.drawRRect(
    rr.shift(Offset(0, r.height * 0.08)),
    Paint()
      ..color = HomiColors.primary.withValues(alpha: 0.18 * opacity)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r.height * 0.12),
  );
  canvas.drawRRect(
    rr,
    Paint()
      ..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, [
        _cardTop.withValues(alpha: opacity),
        _cardBottom.withValues(alpha: opacity),
      ]),
  );
  // Magnetic stripe.
  canvas.drawRect(
    Rect.fromLTWH(r.left, r.top + r.height * 0.22, r.width, r.height * 0.16),
    Paint()..color = const Color(0xFF0B4F82).withValues(alpha: 0.55 * opacity),
  );
  // Chip.
  final chip = RRect.fromRectAndRadius(
    Rect.fromLTWH(r.left + r.width * 0.1, r.top + r.height * 0.52, r.width * 0.2, r.height * 0.26),
    Radius.circular(r.height * 0.05),
  );
  canvas.drawRRect(chip, Paint()..color = const Color(0xFFFFE3A3).withValues(alpha: opacity));
  // A short "name" line.
  final line = Paint()
    ..color = Colors.white.withValues(alpha: 0.75 * opacity)
    ..strokeWidth = r.height * 0.06
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(Offset(r.left + r.width * 0.42, r.top + r.height * 0.6),
      Offset(r.left + r.width * 0.85, r.top + r.height * 0.6), line);
  canvas.drawLine(Offset(r.left + r.width * 0.42, r.top + r.height * 0.76),
      Offset(r.left + r.width * 0.68, r.top + r.height * 0.76), line..color = Colors.white.withValues(alpha: 0.45 * opacity));
}

// ── Splash: a door, a lock, a key card that opens it ─────────────────────────

/// The splash animation: the door frame draws itself, the key card glides to the
/// lock, the light turns green and rings ripple out. Plays once ([onDone] fires
/// at the end), then rests on its last frame.
class DoorUnlockArt extends StatefulWidget {
  const DoorUnlockArt({super.key, this.size = 220, this.onDone});

  final double size;
  final VoidCallback? onDone;

  @override
  State<DoorUnlockArt> createState() => _DoorUnlockArtState();
}

class _DoorUnlockArtState extends State<DoorUnlockArt> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2100))
    ..forward().whenComplete(() => widget.onDone?.call());

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _DoorPainter(_c.value)),
      ),
    );
  }
}

class _DoorPainter extends CustomPainter {
  _DoorPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = w * 0.018;

    // Soft floor shadow.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w * 0.5, h * 0.9), width: w * 0.62 * _seg(t, 0, 0.3), height: h * 0.06),
      Paint()
        ..color = HomiColors.primary.withValues(alpha: 0.10)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.02),
    );

    // Door panel fills in behind the line.
    final door = RRect.fromLTRBAndCorners(w * 0.28, h * 0.12, w * 0.72, h * 0.88,
        topLeft: Radius.circular(w * 0.06), topRight: Radius.circular(w * 0.06));
    final fill = _seg(t, 0.25, 0.5);
    canvas.drawRRect(
      door,
      Paint()
        ..shader = ui.Gradient.linear(door.outerRect.topCenter, door.outerRect.bottomCenter, [
          HomiColors.primary50.withValues(alpha: fill),
          const Color(0xFFD8ECFA).withValues(alpha: fill),
        ]),
    );

    // Panel insets and the handle.
    final inset = Paint()
      ..color = HomiColors.selectLine.withValues(alpha: 0.55 * fill)
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.6;
    canvas.drawRRect(RRect.fromLTRBR(w * 0.34, h * 0.2, w * 0.66, h * 0.46, Radius.circular(w * 0.03)), inset);
    canvas.drawRRect(RRect.fromLTRBR(w * 0.34, h * 0.54, w * 0.66, h * 0.8, Radius.circular(w * 0.03)), inset);

    // The door outline draws itself.
    final outline = Path()..addRRect(door);
    canvas.drawPath(
      _trace(outline, _seg(t, 0, 0.42, Curves.easeInOutCubic)),
      Paint()
        ..color = HomiColors.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Lock reader on the door.
    final lockIn = _seg(t, 0.35, 0.5);
    final lock = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(w * 0.62, h * 0.52), width: w * 0.08 * lockIn, height: h * 0.15 * lockIn),
      Radius.circular(w * 0.02),
    );
    canvas.drawRRect(lock, Paint()..color = HomiColors.ink);

    // The light: blue while waiting, green once the card arrives.
    final unlocked = _seg(t, 0.72, 0.8);
    final led = Color.lerp(_cardTop, const Color(0xFF12B76A), unlocked)!;
    if (lockIn > 0) {
      canvas.drawCircle(Offset(w * 0.62, h * 0.48), w * 0.012 * lockIn, Paint()..color = led);
    }

    // Ripples from the lock when it opens.
    final ripple = _seg(t, 0.74, 1.0, Curves.easeOut);
    if (ripple > 0 && ripple < 1) {
      for (var i = 0; i < 2; i++) {
        final p = (ripple - i * 0.25).clamp(0.0, 1.0);
        if (p <= 0) continue;
        canvas.drawCircle(
          Offset(w * 0.62, h * 0.52),
          w * (0.06 + 0.22 * p),
          Paint()
            ..color = const Color(0xFF12B76A).withValues(alpha: (1 - p) * 0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke * 0.7,
        );
      }
    }

    // The key card glides in from the lower right and taps the reader.
    final glide = _seg(t, 0.42, 0.72, Curves.easeOutBack);
    if (glide > 0) {
      final from = Offset(w * 1.05, h * 0.95);
      final to = Offset(w * 0.66, h * 0.5);
      final pos = Offset.lerp(from, to, glide)!;
      final settle = _seg(t, 0.8, 1.0);
      canvas.save();
      canvas.translate(pos.dx + w * 0.1 * settle, pos.dy + h * 0.06 * settle);
      canvas.rotate((-0.5 + 0.38 * glide) * (1 - settle * 0.4));
      _paintKeyCard(canvas, Rect.fromCenter(center: Offset.zero, width: w * 0.3, height: w * 0.19),
          opacity: _seg(t, 0.42, 0.5));
      canvas.restore();
    }

    // A few sparkles once it opens.
    final spark = _seg(t, 0.78, 1.0);
    if (spark > 0) {
      final sp = Paint()..color = HomiColors.brand.withValues(alpha: 1 - spark * 0.6);
      for (final o in const [Offset(0.18, 0.24), Offset(0.84, 0.2), Offset(0.86, 0.7), Offset(0.14, 0.62)]) {
        _sparkle(canvas, Offset(w * o.dx, h * o.dy), w * 0.025 * spark, sp);
      }
    }
  }

  @override
  bool shouldRepaint(_DoorPainter old) => old.t != t;
}

void _sparkle(Canvas canvas, Offset c, double r, Paint p) {
  final path = Path()
    ..moveTo(c.dx, c.dy - r)
    ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
    ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
    ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r)
    ..close();
  canvas.drawPath(path, p);
}

// ── Loader: a key card tapping a reader, over and over ───────────────────────

/// The busy indicator: a reader with a pulsing light and a key card that taps
/// it on a loop. Used by the blurred loading overlay.
class KeyCardLoader extends StatefulWidget {
  const KeyCardLoader({super.key, this.size = 140});

  final double size;

  @override
  State<KeyCardLoader> createState() => _KeyCardLoaderState();
}

class _KeyCardLoaderState extends State<KeyCardLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(painter: _LoaderPainter(_c.value)),
      ),
    );
  }
}

class _LoaderPainter extends CustomPainter {
  _LoaderPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final c = Offset(w * 0.5, h * 0.5);

    // Spinning arc around everything.
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.03
      ..strokeCap = StrokeCap.round
      ..shader = ui.Gradient.sweep(c, [HomiColors.primary.withValues(alpha: 0), HomiColors.primary],
          null, TileMode.clamp, 0, math.pi * 1.6);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(t * math.pi * 2);
    canvas.translate(-c.dx, -c.dy);
    canvas.drawArc(Rect.fromCircle(center: c, radius: w * 0.46), 0, math.pi * 1.6, false, arc);
    canvas.restore();

    // Reader.
    final reader = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.42, h * 0.52), width: w * 0.22, height: h * 0.36), Radius.circular(w * 0.05));
    canvas.drawRRect(reader, Paint()..color = HomiColors.ink);
    final tap = math.sin(t * math.pi * 2).clamp(0.0, 1.0);
    canvas.drawCircle(Offset(w * 0.42, h * 0.42), w * 0.022,
        Paint()..color = Color.lerp(const Color(0xFF475467), _cardTop, tap)!);
    canvas.drawCircle(Offset(w * 0.42, h * 0.42), w * 0.05 * tap,
        Paint()..color = _cardTop.withValues(alpha: 0.25 * tap));

    // Card bobbing towards the reader.
    final bob = (math.sin(t * math.pi * 2) + 1) / 2; // 0..1
    canvas.save();
    canvas.translate(w * (0.66 - 0.06 * bob), h * (0.56 - 0.04 * bob));
    canvas.rotate(-0.35 + 0.15 * bob);
    _paintKeyCard(canvas, Rect.fromCenter(center: Offset.zero, width: w * 0.36, height: w * 0.23));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LoaderPainter old) => old.t != t;
}

// ── Welcome hero: the hotel at night, windows lighting up ────────────────────

/// The welcome scene: a small hotel on a soft blue sky, its windows lighting up
/// one by one, a cloud drifting and a key card floating by. Loops slowly.
class HotelScene extends StatefulWidget {
  const HotelScene({super.key});

  @override
  State<HotelScene> createState() => _HotelSceneState();
}

class _HotelSceneState extends State<HotelScene> with TickerProviderStateMixin {
  late final AnimationController _enter = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward();
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 12))
    ..repeat();

  @override
  void dispose() {
    _enter.dispose();
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_enter, _loop]),
      builder: (_, __) => CustomPaint(painter: _HotelPainter(_enter.value, _loop.value), size: Size.infinite),
    );
  }
}

class _HotelPainter extends CustomPainter {
  _HotelPainter(this.enter, this.loop);

  final double enter;
  final double loop;

  // Windows that take turns lighting up (col, row) on the 4 × 5 tower grid.
  static const _order = [
    [1, 2], [3, 0], [0, 1], [2, 4], [3, 3], [1, 0], [2, 1], [0, 4], [3, 2], [0, 2], [2, 3], [1, 4],
  ];

  static const _stars = [Offset(46, 52), Offset(92, 30), Offset(150, 40), Offset(262, 36), Offset(352, 104), Offset(376, 48)];

  @override
  void paint(Canvas canvas, Size size) {
    // Everything is drawn on a 400 × 340 board, fitted and centred.
    const bw = 400.0;
    const bh = 340.0;
    final scale = math.min(size.width / bw, size.height / bh);
    canvas.save();
    canvas.translate((size.width - bw * scale) / 2, (size.height - bh * scale) / 2);
    canvas.scale(scale);

    final rise = _seg(enter, 0, 1, Curves.easeOutCubic);
    final a = rise; // the building group's opacity

    // Sky halo.
    canvas.drawCircle(
      const Offset(200, 176),
      172,
      Paint()
        ..shader = ui.Gradient.radial(const Offset(200, 150), 180, [
          const Color(0xFFD6ECFC),
          HomiColors.primary50.withValues(alpha: 0),
        ]),
    );

    // Twinkling stars.
    for (var i = 0; i < _stars.length; i++) {
      final tw = (math.sin((loop * 6 + i * 0.7) * math.pi * 2) + 1) / 2;
      _sparkle(canvas, _stars[i], 2.2 + 2.2 * tw, Paint()..color = HomiColors.brand.withValues(alpha: 0.25 + 0.5 * tw));
    }

    // Moon with a soft glow.
    canvas.drawCircle(
        const Offset(318, 74),
        30,
        Paint()
          ..color = const Color(0xFFFFF1C9).withValues(alpha: 0.35)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
    canvas.drawCircle(const Offset(318, 74), 17, Paint()..color = const Color(0xFFFFF1C9));
    canvas.drawCircle(const Offset(326, 68), 14.5, Paint()..color = const Color(0xFFE2F1FC));

    // Drifting clouds.
    final cx = loop * 520;
    _cloud(canvas, Offset(cx % 520 - 70, 58), 1.0);
    _cloud(canvas, Offset((cx + 250) % 520 - 70, 120), 0.7);

    // Far skyline.
    final sky = Paint()..color = const Color(0xFFCFE3F3).withValues(alpha: 0.75);
    for (final r in const [
      Rect.fromLTRB(22, 236, 50, 300),
      Rect.fromLTRB(46, 214, 70, 300),
      Rect.fromLTRB(290, 220, 316, 300),
      Rect.fromLTRB(312, 244, 344, 300),
      Rect.fromLTRB(340, 206, 362, 300),
      Rect.fromLTRB(358, 232, 382, 300),
    ]) {
      canvas.drawRRect(RRect.fromRectAndCorners(r, topLeft: const Radius.circular(3), topRight: const Radius.circular(3)), sky);
    }

    // Sidewalk.
    canvas.drawRRect(RRect.fromLTRBR(14, 298, 386, 312, const Radius.circular(7)), Paint()..color = const Color(0xFFD3E4F2));
    canvas.drawRRect(RRect.fromLTRBR(14, 298, 386, 301, const Radius.circular(2)), Paint()..color = Colors.white.withValues(alpha: 0.7));

    canvas.save();
    canvas.translate(0, (1 - rise) * 40);

    // Shadow under the building.
    canvas.drawOval(
        const Rect.fromLTRB(70, 292, 300, 306),
        Paint()
          ..color = HomiColors.primary.withValues(alpha: 0.12 * a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));

    // ── Low wing on the left ──
    const wing = Rect.fromLTRB(64, 190, 118, 300);
    canvas.drawRRect(RRect.fromRectAndCorners(wing, topLeft: const Radius.circular(6)),
        Paint()..color = const Color(0xFFDCEAF6).withValues(alpha: a));
    canvas.drawRRect(RRect.fromLTRBR(60, 184, 120, 192, const Radius.circular(3)),
        Paint()..color = const Color(0xFF9DBEDB).withValues(alpha: a));
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 2; c++) {
        final lit = ((loop * 5 + r * 1.3 + c * 2.1) % 5) < 2;
        _window(canvas, Rect.fromLTWH(74 + c * 22.0, 202 + r * 30.0, 14, 18), lit ? 1 : 0, a);
      }
    }

    // ── Main tower ──
    // Side face, for depth.
    final side = Path()
      ..moveTo(258, 96)
      ..lineTo(284, 108)
      ..lineTo(284, 300)
      ..lineTo(258, 300)
      ..close();
    canvas.drawPath(
        side,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(258, 96), const Offset(284, 300), [
            const Color(0xFFB4CFE8).withValues(alpha: a),
            const Color(0xFF9FC0DE).withValues(alpha: a),
          ]));
    // Side windows, in perspective.
    for (var r = 0; r < 5; r++) {
      final y = 112.0 + r * 30;
      canvas.drawPath(
        Path()
          ..moveTo(264, y + 2)
          ..lineTo(278, y + 8)
          ..lineTo(278, y + 26)
          ..lineTo(264, y + 20)
          ..close(),
        Paint()..color = const Color(0xFF8FB3D4).withValues(alpha: a),
      );
    }

    // Front face.
    const front = Rect.fromLTRB(118, 96, 258, 300);
    canvas.drawRect(
        front,
        Paint()
          ..shader = ui.Gradient.linear(front.topLeft, front.bottomRight, [
            Colors.white.withValues(alpha: a),
            const Color(0xFFEAF3FB).withValues(alpha: a),
          ]));
    // Floor bands.
    final band = Paint()..color = const Color(0xFFDDEAF5).withValues(alpha: a);
    for (var r = 0; r < 5; r++) {
      canvas.drawRect(Rect.fromLTWH(118, 128.0 + r * 30, 140, 1.5), band);
    }
    // Roof parapet, front and side.
    canvas.drawRRect(RRect.fromLTRBR(112, 88, 264, 98, const Radius.circular(3)), Paint()..color = HomiColors.ink.withValues(alpha: a));
    canvas.drawPath(
      Path()
        ..moveTo(264, 88)
        ..lineTo(290, 100)
        ..lineTo(290, 110)
        ..lineTo(264, 98)
        ..close(),
      Paint()..color = const Color(0xFF344054).withValues(alpha: a),
    );

    // Roof sign on two legs.
    final leg = Paint()
      ..color = HomiColors.ink.withValues(alpha: a)
      ..strokeWidth = 3;
    canvas.drawLine(const Offset(166, 88), const Offset(166, 78), leg);
    canvas.drawLine(const Offset(210, 88), const Offset(210, 78), leg);
    final sign = RRect.fromLTRBR(142, 56, 234, 80, const Radius.circular(7));
    canvas.drawRRect(
        sign.shift(const Offset(0, 2)),
        Paint()
          ..color = HomiColors.primary.withValues(alpha: 0.25 * a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
    canvas.drawRRect(
        sign,
        Paint()
          ..shader = ui.Gradient.linear(sign.outerRect.topLeft, sign.outerRect.bottomRight, [
            _cardTop.withValues(alpha: a),
            HomiColors.primary.withValues(alpha: a),
          ]));
    final tp = TextPainter(
      text: TextSpan(
        text: 'HOTEL',
        style: TextStyle(
            fontFamily: 'Geist', fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 3, color: Colors.white.withValues(alpha: a)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(188 - tp.width / 2 + 1.5, 68 - tp.height / 2));

    // Windows, lighting up in turn.
    final step = loop * _order.length;
    for (var r = 0; r < 5; r++) {
      for (var c = 0; c < 4; c++) {
        final idx = _order.indexWhere((p) => p[0] == c && p[1] == r);
        var glow = 0.0;
        if (idx >= 0) {
          final since = (step - idx) % _order.length;
          glow = since < 5 ? (since < 0.4 ? since / 0.4 : (since > 4.4 ? (5 - since) / 0.6 : 1.0)) : 0.0;
        }
        _window(canvas, Rect.fromLTWH(133 + c * 33.0, 104 + r * 30.0, 22, 20), glow, a);
      }
    }

    // ── Entrance ──
    // Glass doors with a warm light inside.
    final door = RRect.fromLTRBAndCorners(168, 262, 208, 298, topLeft: const Radius.circular(4), topRight: const Radius.circular(4));
    canvas.drawRRect(
        door,
        Paint()
          ..shader = ui.Gradient.linear(const Offset(188, 262), const Offset(188, 298), [
            const Color(0xFFFFF4D6).withValues(alpha: a),
            const Color(0xFFFFD98A).withValues(alpha: a),
          ]));
    canvas.drawLine(
        const Offset(188, 264),
        const Offset(188, 298),
        Paint()
          ..color = HomiColors.ink.withValues(alpha: 0.7 * a)
          ..strokeWidth = 1.5);
    canvas.drawRRect(
        door,
        Paint()
          ..color = HomiColors.ink.withValues(alpha: a)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5);
    // Striped awning with a scalloped edge.
    const aw = Rect.fromLTRB(152, 248, 224, 260);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(aw, const Radius.circular(3)));
    for (var i = 0; i < 9; i++) {
      canvas.drawRect(Rect.fromLTWH(aw.left + i * 8.0, aw.top, 8, aw.height),
          Paint()..color = (i.isEven ? HomiColors.primary : Colors.white).withValues(alpha: a));
    }
    canvas.restore();
    for (var i = 0; i < 9; i++) {
      canvas.drawCircle(Offset(aw.left + 4 + i * 8.0, aw.bottom), 4,
          Paint()..color = (i.isEven ? HomiColors.primary : const Color(0xFFE6F0F8)).withValues(alpha: a));
    }
    // Step.
    canvas.drawRRect(RRect.fromLTRBR(160, 296, 216, 301, const Radius.circular(2)),
        Paint()..color = const Color(0xFFB9CCDD).withValues(alpha: a));
    // Shrubs either side of the door.
    for (final x in const [148.0, 228.0]) {
      canvas.drawRRect(RRect.fromLTRBR(x - 8, 286, x + 8, 300, const Radius.circular(3)),
          Paint()..color = const Color(0xFFC9895A).withValues(alpha: a));
      canvas.drawCircle(Offset(x, 280), 11, Paint()..color = const Color(0xFF2E9E63).withValues(alpha: a));
      canvas.drawCircle(Offset(x - 4, 276), 5, Paint()..color = const Color(0xFF52C084).withValues(alpha: a));
    }
    canvas.restore();

    // ── Palm tree on the left, swaying ──
    final sway = math.sin(loop * math.pi * 2 * 2) * 0.04;
    canvas.save();
    canvas.translate(34, 300);
    canvas.rotate(sway * 0.4);
    final trunk = Path()
      ..moveTo(0, 0)
      ..quadraticBezierTo(-4, -40, 10, -80);
    canvas.drawPath(
        trunk,
        Paint()
          ..color = const Color(0xFFB7793F)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round);
    // Rings on the trunk, along the same curve.
    for (var i = 1; i <= 5; i++) {
      final t = i / 6;
      final p = Offset(-8 * (1 - t) * t + 10 * t * t, -80 * (1 - t) * t - 80 * t * t);
      canvas.drawLine(
          p - const Offset(3, 0),
          p + const Offset(3, 0),
          Paint()
            ..color = const Color(0xFF8E5A2B)
            ..strokeWidth = 1.5);
    }
    canvas.translate(10, -80);
    canvas.rotate(sway);
    final leaf = Paint()..color = const Color(0xFF2E9E63);
    final leafLight = Paint()..color = const Color(0xFF45B97A);
    for (final ang in const [-2.6, -1.9, -1.2, -0.5, 0.2]) {
      canvas.save();
      canvas.rotate(ang);
      final f = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(22, -12, 44, 4)
        ..quadraticBezierTo(22, -2, 0, 0)
        ..close();
      canvas.drawPath(f, ang.abs() > 1.5 ? leafLight : leaf);
      canvas.restore();
    }
    canvas.drawCircle(const Offset(-2, 4), 4, Paint()..color = const Color(0xFF7A4A22));
    canvas.restore();

    // ── Street lamp on the right, with its light ──
    canvas.drawPath(
      Path()
        ..moveTo(334, 232)
        ..lineTo(312, 298)
        ..lineTo(356, 298)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(334, 232), const Offset(334, 298), [
          const Color(0xFFFFE3A3).withValues(alpha: 0.55),
          const Color(0xFFFFE3A3).withValues(alpha: 0),
        ]),
    );
    final pole = Paint()
      ..color = HomiColors.ink
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(334, 300), const Offset(334, 226), pole);
    canvas.drawRRect(RRect.fromLTRBR(326, 220, 342, 232, const Radius.circular(4)), Paint()..color = HomiColors.ink);
    canvas.drawCircle(const Offset(334, 232), 4, Paint()..color = const Color(0xFFFFD98A));

    // ── Floating key card ──
    final bob = math.sin(loop * math.pi * 2 * 3) * 6;
    final cardIn = _seg(enter, 0.4, 1.0, Curves.easeOutBack);
    if (cardIn > 0) {
      canvas.save();
      canvas.translate(334, 160 + bob + (1 - cardIn) * 30);
      canvas.rotate(0.22);
      _paintKeyCard(canvas, Rect.fromCenter(center: Offset.zero, width: 70 * cardIn, height: 44 * cardIn));
      canvas.restore();
    }

    canvas.restore();
  }

  /// A window: a pale pane with a glint and a white sill, or lit (by [glow],
  /// 0..1) — warm glass, curtains drawn to the sides and a soft glow.
  void _window(Canvas canvas, Rect r, double glow, double alpha) {
    final rr = RRect.fromRectAndRadius(r, const Radius.circular(3));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFFCFE2F3).withValues(alpha: alpha));
    // Glint.
    canvas.drawPath(
      Path()
        ..moveTo(r.left + 3, r.bottom - 3)
        ..lineTo(r.left + r.width * 0.55, r.top + 3)
        ..lineTo(r.left + r.width * 0.75, r.top + 3)
        ..lineTo(r.left + r.width * 0.25, r.bottom - 3)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: 0.45 * alpha * (1 - glow)),
    );
    if (glow > 0) {
      canvas.drawRRect(
          rr.inflate(5),
          Paint()
            ..color = const Color(0xFFFFD98A).withValues(alpha: 0.32 * glow * alpha)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
      canvas.drawRRect(
          rr,
          Paint()
            ..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, [
              const Color(0xFFFFF0C2).withValues(alpha: glow * alpha),
              const Color(0xFFFFCF6E).withValues(alpha: glow * alpha),
            ]));
      final curtain = Paint()..color = const Color(0xFFF0A850).withValues(alpha: 0.75 * glow * alpha);
      canvas.drawRRect(RRect.fromLTRBR(r.left, r.top, r.left + r.width * 0.2, r.bottom, const Radius.circular(2)), curtain);
      canvas.drawRRect(RRect.fromLTRBR(r.right - r.width * 0.2, r.top, r.right, r.bottom, const Radius.circular(2)), curtain);
    }
    // Sill.
    canvas.drawRRect(RRect.fromLTRBR(r.left - 2, r.bottom, r.right + 2, r.bottom + 2.5, const Radius.circular(1)),
        Paint()..color = const Color(0xFFB9CCDD).withValues(alpha: alpha));
  }

  void _cloud(Canvas canvas, Offset o, double s) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.92);
    canvas.drawRRect(RRect.fromLTRBR(o.dx, o.dy, o.dx + 74 * s, o.dy + 20 * s, Radius.circular(10 * s)), p);
    canvas.drawCircle(Offset(o.dx + 26 * s, o.dy + 2 * s), 15 * s, p);
    canvas.drawCircle(Offset(o.dx + 48 * s, o.dy + 4 * s), 11 * s, p);
  }

  @override
  bool shouldRepaint(_HotelPainter old) => old.enter != enter || old.loop != loop;
}

// ── Room glyph: a little bed scene per room type ─────────────────────────────

/// A small room illustration in a soft rounded tile. [variant] picks the
/// furniture (0 bed, 1 bed + lamp, 2 bed + sofa, 3 twin beds) and the tint, so
/// each room type looks different without anyone uploading a photo.
class RoomGlyph extends StatelessWidget {
  const RoomGlyph({super.key, required this.variant, this.size = 84});

  final int variant;
  final double size;

  static const _tints = [
    [Color(0xFFEAF4FB), Color(0xFF6FB5E3)],
    [Color(0xFFECFDF3), Color(0xFF32A86B)],
    [Color(0xFFFBF1DC), Color(0xFFD69E2E)],
    [Color(0xFFFDF0EC), Color(0xFFE07A5F)],
  ];

  @override
  Widget build(BuildContext context) {
    final tint = _tints[variant % _tints.length];
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.26),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [tint[0], Colors.white]),
        border: Border.all(color: tint[1].withValues(alpha: 0.18)),
      ),
      child: CustomPaint(painter: _RoomPainter(variant % 4, tint[1])),
    );
  }
}

class _RoomPainter extends CustomPainter {
  _RoomPainter(this.variant, this.accent);

  final int variant;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    canvas.save();
    canvas.scale(s);

    final ink = Paint()..color = HomiColors.ink;
    final white = Paint()..color = Colors.white;
    final acc = Paint()..color = accent;

    // Window on the wall.
    canvas.drawRRect(RRect.fromLTRBR(58, 16, 82, 36, const Radius.circular(3)), Paint()..color = const Color(0xFFD7EAF8));
    canvas.drawLine(const Offset(70, 16), const Offset(70, 36), Paint()..color = Colors.white..strokeWidth = 2);

    void bed(double x, double w) {
      // Headboard, mattress, blanket, pillow.
      canvas.drawRRect(RRect.fromLTRBR(x, 44, x + 8, 76, const Radius.circular(3)), ink);
      canvas.drawRRect(RRect.fromLTRBR(x + 4, 58, x + w, 72, const Radius.circular(4)), white);
      canvas.drawRRect(RRect.fromLTRBR(x + 18, 56, x + w, 72, const Radius.circular(4)), acc);
      canvas.drawRRect(RRect.fromLTRBR(x + 8, 52, x + 20, 60, const Radius.circular(3)), white);
      canvas.drawRRect(RRect.fromLTRBR(x + 4, 72, x + w, 76, const Radius.circular(2)), ink);
      canvas.drawRect(Rect.fromLTWH(x + w - 4, 76, 3, 6), ink);
    }

    switch (variant) {
      case 3: // twin beds
        bed(12, 34);
        bed(54, 34);
      case 2: // bed + sofa
        bed(10, 50);
        canvas.drawRRect(RRect.fromLTRBR(66, 60, 92, 76, const Radius.circular(5)), acc);
        canvas.drawRRect(RRect.fromLTRBR(66, 54, 92, 62, const Radius.circular(4)), Paint()..color = accent.withValues(alpha: 0.6));
        canvas.drawRect(const Rect.fromLTWH(68, 76, 3, 5), ink);
        canvas.drawRect(const Rect.fromLTWH(87, 76, 3, 5), ink);
      case 1: // bed + lamp
        bed(14, 54);
        canvas.drawRect(const Rect.fromLTWH(78, 48, 2.5, 30), ink);
        canvas.drawPath(Path()..moveTo(72, 50)..lineTo(86, 50)..lineTo(82, 40)..lineTo(76, 40)..close(), Paint()..color = const Color(0xFFFFD98A));
        canvas.drawRRect(RRect.fromLTRBR(72, 76, 86, 80, const Radius.circular(2)), ink);
      default: // one big bed
        bed(18, 64);
    }

    // Floor line.
    canvas.drawLine(const Offset(8, 82), const Offset(92, 82),
        Paint()..color = accent.withValues(alpha: 0.35)..strokeWidth = 2..strokeCap = StrokeCap.round);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoomPainter old) => old.variant != variant || old.accent != accent;
}

// ── Success: a ring fills, the tick draws, confetti pops ─────────────────────

/// The "room held" moment: a green disc grows, the tick draws itself and a ring
/// of confetti bursts out once.
class SuccessBurst extends StatefulWidget {
  const SuccessBurst({super.key, this.size = 120});

  final double size;

  @override
  State<SuccessBurst> createState() => _SuccessBurstState();
}

class _SuccessBurstState extends State<SuccessBurst> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _SuccessPainter(_c.value))),
    );
  }
}

class _SuccessPainter extends CustomPainter {
  _SuccessPainter(this.t);

  final double t;

  static const _confetti = [
    HomiColors.brand, Color(0xFF12B76A), Color(0xFFFFC94D), HomiColors.primary, Color(0xFFE07A5F),
    Color(0xFF12B76A), HomiColors.brand, Color(0xFFFFC94D), Color(0xFFE07A5F), HomiColors.primary,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width * 0.3;

    // Confetti.
    final burst = _seg(t, 0.25, 1.0, Curves.easeOutCubic);
    if (burst > 0 && burst < 1) {
      for (var i = 0; i < _confetti.length; i++) {
        final a = i / _confetti.length * math.pi * 2 + 0.3;
        final d = r * (1.0 + 0.65 * burst);
        final p = c + Offset(math.cos(a), math.sin(a)) * d;
        final paint = Paint()..color = _confetti[i].withValues(alpha: 1 - burst);
        if (i.isEven) {
          canvas.drawCircle(p, size.width * 0.022, paint);
        } else {
          canvas.save();
          canvas.translate(p.dx, p.dy);
          canvas.rotate(a + burst * 3);
          canvas.drawRRect(
              RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: size.width * 0.05, height: size.width * 0.022),
                  const Radius.circular(2)),
              paint);
          canvas.restore();
        }
      }
    }

    // Halo + disc.
    final grow = _seg(t, 0, 0.4, Curves.easeOutBack);
    canvas.drawCircle(c, r * 1.32 * grow, Paint()..color = const Color(0xFF12B76A).withValues(alpha: 0.12));
    canvas.drawCircle(
      c,
      r * grow,
      Paint()..shader = ui.Gradient.linear(c - Offset(r, r), c + Offset(r, r), [const Color(0xFF32D583), const Color(0xFF079455)]),
    );

    // Tick.
    final tick = Path()
      ..moveTo(c.dx - r * 0.42, c.dy + r * 0.02)
      ..lineTo(c.dx - r * 0.1, c.dy + r * 0.34)
      ..lineTo(c.dx + r * 0.46, c.dy - r * 0.3);
    canvas.drawPath(
      _trace(tick, _seg(t, 0.3, 0.6)),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.17
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SuccessPainter old) => old.t != t;
}

// ── Roomboy: a cleaning cart, bubbles rising ─────────────────────────────────

/// The housekeeping hero: a cart with a bucket, a leaning mop that sways and
/// soap bubbles drifting up. Loops gently.
class CleaningCartArt extends StatefulWidget {
  const CleaningCartArt({super.key, this.size = 120});

  final double size;

  @override
  State<CleaningCartArt> createState() => _CleaningCartArtState();
}

class _CleaningCartArtState extends State<CleaningCartArt> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _CartPainter(_c.value))),
    );
  }
}

class _CartPainter extends CustomPainter {
  _CartPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 120;
    canvas.save();
    canvas.scale(s);

    // Floor shadow.
    canvas.drawOval(
        const Rect.fromLTRB(14, 104, 106, 114),
        Paint()
          ..color = const Color(0xFF0B3B66).withValues(alpha: 0.18)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));

    // Mop leaning on the cart, swaying.
    final sway = math.sin(t * math.pi * 2) * 0.05;
    canvas.save();
    canvas.translate(88, 106);
    canvas.rotate(-0.32 + sway);
    canvas.drawLine(
        Offset.zero,
        const Offset(0, -86),
        Paint()
          ..color = const Color(0xFFB7793F)
          ..strokeWidth = 3.5
          ..strokeCap = StrokeCap.round);
    canvas.drawRRect(RRect.fromLTRBR(-9, -4, 9, 4, const Radius.circular(3)), Paint()..color = Colors.white);
    for (var i = 0; i < 6; i++) {
      canvas.drawLine(
          Offset(-8 + i * 3.2, 3),
          Offset(-9 + i * 3.4, 10),
          Paint()
            ..color = const Color(0xFFE8EEF5)
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round);
    }
    canvas.restore();

    // Cart body.
    final body = RRect.fromLTRBR(16, 58, 82, 98, const Radius.circular(8));
    canvas.drawRRect(body,
        Paint()..shader = ui.Gradient.linear(const Offset(16, 58), const Offset(82, 98), [Colors.white, const Color(0xFFD8E9F7)]));
    canvas.drawRRect(
        body,
        Paint()
          ..color = HomiColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2);
    // Shelf line and folded towels.
    canvas.drawLine(
        const Offset(18, 78),
        const Offset(80, 78),
        Paint()
          ..color = HomiColors.ink
          ..strokeWidth = 1.6);
    canvas.drawRRect(RRect.fromLTRBR(24, 82, 44, 94, const Radius.circular(3)), Paint()..color = const Color(0xFF6FB5E3));
    canvas.drawRRect(RRect.fromLTRBR(26, 86, 42, 88, const Radius.circular(1)), Paint()..color = Colors.white.withValues(alpha: 0.6));
    canvas.drawRRect(RRect.fromLTRBR(48, 84, 66, 94, const Radius.circular(3)), Paint()..color = const Color(0xFFFFC94D));
    // Spray bottle on the top shelf.
    canvas.drawRRect(RRect.fromLTRBR(56, 62, 66, 76, const Radius.circular(2)), Paint()..color = const Color(0xFF32A86B));
    canvas.drawRRect(RRect.fromLTRBR(58, 56, 66, 62, const Radius.circular(1.5)), Paint()..color = HomiColors.ink);
    canvas.drawRect(const Rect.fromLTWH(52, 57, 6, 2.5), Paint()..color = HomiColors.ink);

    // Bucket on top.
    final bucket = Path()
      ..moveTo(22, 40)
      ..lineTo(50, 40)
      ..lineTo(47, 60)
      ..lineTo(25, 60)
      ..close();
    canvas.drawPath(bucket, Paint()..color = HomiColors.primary);
    canvas.drawRRect(RRect.fromLTRBR(20, 37, 52, 42, const Radius.circular(2)), Paint()..color = HomiColors.primaryInk);
    canvas.drawArc(
        const Rect.fromLTRB(24, 26, 48, 50),
        math.pi,
        math.pi,
        false,
        Paint()
          ..color = HomiColors.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6);
    // Foam on the water.
    for (final o in const [Offset(28, 37), Offset(35, 35), Offset(42, 37), Offset(47, 36)]) {
      canvas.drawCircle(o, 3.6, Paint()..color = Colors.white);
    }

    // Wheels.
    for (final x in const [26.0, 72.0]) {
      canvas.drawCircle(Offset(x, 102), 6, Paint()..color = HomiColors.ink);
      canvas.drawCircle(Offset(x, 102), 2.2, Paint()..color = HomiColors.faint);
    }

    // Bubbles rising from the bucket.
    for (var i = 0; i < 5; i++) {
      final p = (t + i / 5) % 1.0;
      final x = 30 + i * 4.5 + math.sin((p + i) * math.pi * 2) * 4;
      final y = 34 - p * 34;
      final r = 2.2 + i % 3 * 1.2;
      final fade = p < 0.8 ? 1.0 : (1 - p) / 0.2;
      canvas.drawCircle(Offset(x, y), r, Paint()..color = Colors.white.withValues(alpha: 0.9 * fade));
      canvas.drawCircle(
          Offset(x, y),
          r,
          Paint()
            ..color = const Color(0xFF6FB5E3).withValues(alpha: 0.8 * fade)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_CartPainter old) => old.t != t;
}

// ── Roomboy: all clear — a made bed, sparkling ───────────────────────────────

/// The empty-queue picture: a freshly made bed with sparkles twinkling around
/// it. Loops slowly.
class AllClearArt extends StatefulWidget {
  const AllClearArt({super.key, this.size = 160});

  final double size;

  @override
  State<AllClearArt> createState() => _AllClearArtState();
}

class _AllClearArtState extends State<AllClearArt> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(animation: _c, builder: (_, __) => CustomPaint(painter: _AllClearPainter(_c.value))),
    );
  }
}

class _AllClearPainter extends CustomPainter {
  _AllClearPainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 160;
    canvas.save();
    canvas.scale(s);

    canvas.drawCircle(
        const Offset(80, 84),
        66,
        Paint()
          ..shader = ui.Gradient.radial(const Offset(80, 84), 66, [const Color(0xFFDDEFFC), HomiColors.primary50.withValues(alpha: 0)]));

    // Bed: headboard, mattress, blanket, pillow, frame.
    canvas.drawRRect(RRect.fromLTRBR(26, 60, 38, 116, const Radius.circular(4)), Paint()..color = HomiColors.ink);
    canvas.drawRRect(RRect.fromLTRBR(30, 88, 134, 108, const Radius.circular(6)), Paint()..color = Colors.white);
    canvas.drawRRect(
        RRect.fromLTRBR(62, 84, 134, 108, const Radius.circular(6)),
        Paint()
          ..shader = ui.Gradient.linear(const Offset(62, 84), const Offset(134, 108), [_cardTop, HomiColors.primary]));
    canvas.drawRRect(RRect.fromLTRBR(62, 84, 76, 108, const Radius.circular(4)), Paint()..color = Colors.white.withValues(alpha: 0.35));
    canvas.drawRRect(RRect.fromLTRBR(38, 76, 60, 90, const Radius.circular(6)), Paint()..color = Colors.white);
    canvas.drawRRect(
        RRect.fromLTRBR(38, 76, 60, 90, const Radius.circular(6)),
        Paint()
          ..color = HomiColors.lineStrong
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
    canvas.drawRRect(RRect.fromLTRBR(30, 108, 134, 114, const Radius.circular(3)), Paint()..color = HomiColors.ink);
    canvas.drawRect(const Rect.fromLTWH(128, 114, 4, 8), Paint()..color = HomiColors.ink);

    // Sparkles.
    const spots = [Offset(52, 50), Offset(104, 42), Offset(132, 66), Offset(80, 30), Offset(20, 92)];
    for (var i = 0; i < spots.length; i++) {
      final tw = (math.sin((t + i / spots.length) * math.pi * 2) + 1) / 2;
      _sparkle(canvas, spots[i], 3 + 5 * tw,
          Paint()..color = (i.isEven ? HomiColors.brand : const Color(0xFFFFC94D)).withValues(alpha: 0.35 + 0.65 * tw));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AllClearPainter old) => old.t != t;
}
