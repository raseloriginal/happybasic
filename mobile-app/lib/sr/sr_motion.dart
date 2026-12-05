import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../core/format.dart';
import '../ui/hkit.dart';
import '../ui/motion.dart';

/// Animated pieces of the SR design (SR1–SR5): page loaders, the photo pin, logo mark, fly-to-cart,
/// the "পাঠানো হচ্ছে" plane and the success badge with confetti.

double _iv(double t, double a, double b, [Curve c = Curves.linear]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

/// A controller that runs once ([repeat] = false) or loops, started after [delay].
mixin _Run<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController run;
  void startRun(Duration d, {bool repeat = false, bool reverse = false, Duration delay = Duration.zero}) {
    run = AnimationController(vsync: this, duration: d);
    Future.delayed(delay, () {
      if (!mounted) return;
      repeat ? run.repeat(reverse: reverse) : run.forward();
    });
  }

  @override
  void dispose() {
    run.dispose();
    super.dispose();
  }
}

// ───────────────────────── SR2 · map loader ─────────────────────────

/// "লোকেশন খোঁজা হচ্ছে…": a tilted map card draws its roads, drops shop dots, sweeps, drops a pin,
/// then flies at the camera. Covers the page for about 2 s the first time the order tab opens.
class MapLoader extends StatefulWidget {
  const MapLoader({super.key, required this.shops});
  final int shops;
  @override
  State<MapLoader> createState() => _MapLoaderState();
}

class _MapLoaderState extends State<MapLoader> with SingleTickerProviderStateMixin, _Run {
  @override
  void initState() {
    super.initState();
    startRun(const Duration(milliseconds: 2300));
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: HC.sky,
        child: AnimatedBuilder(
          animation: run,
          builder: (_, _) {
            final s = run.value * 2.3;
            final inP = _iv(s, 0, .8, Curves.easeOutBack);
            final outP = _iv(s, 1.75, 2.3, Curves.easeInOut);
            final rx = lerpDouble(lerpDouble(70, 52, inP), 0, outP)! * math.pi / 180;
            final rz = lerpDouble(lerpDouble(-60, -38, inP), 0, outP)! * math.pi / 180;
            final sc = lerpDouble(.4, 1, inP)! * lerpDouble(1, 4.5, outP)!;
            final t1 = _iv(s, .1, .35) * (1 - _iv(s, .9, 1.15));
            final t2 = _iv(s, 1.15, 1.4);
            return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Opacity(
                opacity: (inP * (1 - outP)).clamp(0.0, 1.0),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 1 / 700)
                    ..translateByDouble(0, lerpDouble(80, 0, inP)!, 0, 1)
                    ..rotateX(rx)
                    ..rotateZ(rz)
                    ..scaleByDouble(sc, sc, 1, 1),
                  child: Container(
                    width: 190, height: 190,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(34), boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 60, offset: Offset(0, 40), spreadRadius: -20)]),
                    clipBehavior: Clip.antiAlias,
                    child: CustomPaint(painter: _CardPainter(s)),
                  ),
                ),
              ),
              const SizedBox(height: 30),
              SizedBox(
                height: 24, width: 280,
                child: Stack(alignment: Alignment.center, children: [
                  Opacity(opacity: t1, child: Transform.translate(offset: Offset(0, 8 * (1 - _iv(s, .1, .35)) - 8 * _iv(s, .9, 1.15)),
                      child: Text('লোকেশন খোঁজা হচ্ছে…', style: hs(16, w: w7, color: Colors.white)))),
                  Opacity(opacity: t2, child: Transform.translate(offset: Offset(0, 8 * (1 - t2)),
                      child: Text('✓ কাছের ${bn(widget.shops)}টি দোকান পাওয়া গেছে', style: hs(16, w: w7, color: Colors.white)))),
                ]),
              ),
            ]);
          },
        ),
      );
}

class _CardPainter extends CustomPainter {
  _CardPainter(this.s);
  final double s;

  void _road(Canvas c, Path p, Color color, double w, double t) {
    if (t <= 0) return;
    final paint = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = w;
    for (final m in p.computeMetrics()) {
      c.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  void paint(Canvas c, Size size) {
    c.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFEEF2FB));
    c.drawRRect(RRect.fromLTRBR(14, 16, 70, 56, const Radius.circular(8)), Paint()..color = const Color(0xFFDCE5F7));
    c.drawRRect(RRect.fromLTRBR(112, 118, 174, 170, const Radius.circular(8)), Paint()..color = const Color(0xFFD7EDDF));
    _road(c, Path()..moveTo(0, 98)..lineTo(190, 88), Colors.white, 12, _iv(s, .35, 1.25, Curves.ease));
    _road(c, Path()..moveTo(92, 0)..lineTo(100, 190), Colors.white, 10, _iv(s, .5, 1.4, Curves.ease));
    _road(c, Path()..moveTo(0, 150)..cubicTo(60, 130, 120, 170, 190, 140), const Color(0xFFC9D7F6), 9, _iv(s, .65, 1.55, Curves.ease));
    // radar sweep
    final a = s * 2 * math.pi / 1.3;
    c.drawLine(const Offset(95, 95), Offset(95 + 75 * math.sin(a), 95 - 75 * math.cos(a)), Paint()..color = HC.sky.withValues(alpha: .5)..strokeWidth = 2);
    // shop dots
    const dots = [Offset(40, 68), Offset(146, 50), Offset(56, 134), Offset(156, 110)];
    for (var i = 0; i < dots.length; i++) {
      final k = _iv(s, .7 + i * .1, 1.05 + i * .1, Curves.easeOutBack);
      if (k <= 0) continue;
      c.drawCircle(dots[i], 7.5 * k, Paint()..color = Colors.white);
      c.drawCircle(dots[i], 5 * k, Paint()..color = HC.sky);
    }
    // pin drop
    final pk = _iv(s, .9, 1.4, Curves.elasticOut);
    if (pk > 0) {
      final y = 95 - 60 * (1 - pk);
      final pin = Path()
        ..moveTo(95, y)
        ..cubicTo(95, y, 82, y - 12, 82, y - 22)
        ..arcToPoint(Offset(108, y - 22), radius: const Radius.circular(13))
        ..cubicTo(108, y - 12, 95, y, 95, y)
        ..close();
      c.drawPath(pin, Paint()..color = HC.red2);
      c.drawCircle(Offset(95, y - 22), 5.5, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_CardPainter o) => o.s != s;
}

// ───────────────────────── SR3 · products loader ─────────────────────────

/// "পণ্য সাজানো হচ্ছে…": blue header, bouncing box, pulsing product cards.
class ProductsLoader extends StatefulWidget {
  const ProductsLoader({super.key});
  @override
  State<ProductsLoader> createState() => _ProductsLoaderState();
}

class _ProductsLoaderState extends State<ProductsLoader> with SingleTickerProviderStateMixin, _Run {
  @override
  void initState() {
    super.initState();
    startRun(const Duration(milliseconds: 600), repeat: true, reverse: true);
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: HC.bg,
        child: Stack(children: [
          Positioned(left: 0, right: 0, top: 0, height: 132 + MediaQuery.of(context).padding.top,
              child: const DecoratedBox(decoration: BoxDecoration(color: HC.sky, borderRadius: BorderRadius.vertical(bottom: Radius.circular(30))))),
          Center(
            child: AnimatedBuilder(
              animation: run,
              builder: (_, _) => Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 40),
                Transform.translate(
                  offset: Offset(0, -8 * run.value),
                  child: Transform.rotate(angle: -4 * math.pi / 180 * run.value, child: SvgPicture.string(_box, width: 64, height: 64)),
                ),
                const SizedBox(height: 22),
                Text('পণ্য সাজানো হচ্ছে…', style: hs(16, w: w7)),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Column(children: [
                    for (var r = 0; r < 2; r++)
                      Padding(
                        padding: EdgeInsets.only(top: r == 0 ? 0 : 12),
                        child: Row(children: [
                          for (var k = 0; k < 2; k++) ...[
                            if (k == 1) const SizedBox(width: 12),
                            Expanded(child: Opacity(
                              opacity: 1 - .55 * (k == 1 ? 1 - run.value : run.value),
                              child: Container(height: 170, decoration: BoxDecoration(color: const Color(0xFFE4E9F2), borderRadius: BorderRadius.circular(20))),
                            )),
                          ],
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      );

  static const _box = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><path d="M8 20l24-12 24 12v26L32 58 8 46z" fill="#1A3FD6"/>'
      '<path d="M8 20l24 12 24-12M32 32v26" stroke="#fff" stroke-width="3" fill="none"/></svg>';
}

// ───────────────────────── SR5 · summary loader ─────────────────────────

/// "হিসাব তৈরি হচ্ছে…": four bars grow one after another.
class ChartLoader extends StatefulWidget {
  const ChartLoader({super.key});
  @override
  State<ChartLoader> createState() => _ChartLoaderState();
}

class _ChartLoaderState extends State<ChartLoader> with SingleTickerProviderStateMixin, _Run {
  @override
  void initState() {
    super.initState();
    startRun(const Duration(milliseconds: 1300));
  }

  @override
  Widget build(BuildContext context) {
    const bars = [(40.0, HC.sky), (64.0, Color(0xFF4C6BE6)), (52.0, HC.sky), (86.0, Color(0xFF17A34A))];
    return ColoredBox(
      color: HC.bg,
      child: Center(
        child: AnimatedBuilder(
          animation: run,
          builder: (_, _) => Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 90,
              child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var i = 0; i < bars.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Container(
                    width: 20, height: bars[i].$1 * _iv(run.value * 1.3, i * .12, .9 + i * .12, Curves.easeOutBack),
                    decoration: BoxDecoration(color: bars[i].$2, borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(4))),
                  ),
                ],
              ]),
            ),
            const SizedBox(height: 22),
            Text('হিসাব তৈরি হচ্ছে…', style: hs(16, w: w7)),
            const SizedBox(height: 8),
            Text('আজকের সব মেমো মিলানো হচ্ছে', style: hs(12.5, color: HC.muted)),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────── SR2 · my pin ─────────────────────────

/// Red map pin with the SR's photo; drops in, its shadow breathes and red ripples spread 3 times.
/// Laid out on a 120×140 box whose centre is the position (see [MeLayer.pin]).
class SrMePin extends StatefulWidget {
  const SrMePin({super.key, this.photo, required this.letter, this.delay = Duration.zero});
  final ImageProvider? photo;
  final String letter;
  final Duration delay;
  @override
  State<SrMePin> createState() => _SrMePinState();
}

class _SrMePinState extends State<SrMePin> with SingleTickerProviderStateMixin, _Run {
  // 0–0.6 s drop, ripples 0.3–4.5 s, shadow breathes on a 1.8 s cycle (driven by the same clock, looped)
  static const _len = 5.4;

  @override
  void initState() {
    super.initState();
    startRun(const Duration(milliseconds: 5400), repeat: true, delay: widget.delay);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: run,
        builder: (_, _) {
          final s = run.value * _len;
          final first = run.lastElapsedDuration == null || (run.lastElapsedDuration!.inMilliseconds < 5400);
          final drop = first ? _iv(s, 0, .6, Curves.easeOutBack) : 1.0;
          final breathe = (math.sin(s / 1.8 * 2 * math.pi - math.pi / 2) + 1) / 2;
          Widget ripple(double start) {
            if (!first) return const SizedBox.shrink();
            final k = (s - start) / 1.4;
            if (k < 0 || k > 3) return const SizedBox.shrink();
            final f = k - k.floor();
            return Positioned(
              left: 15, top: 25,
              child: Opacity(
                opacity: .55 * (1 - f),
                child: Transform.scale(scale: .2 + 3.0 * f, child: Container(width: 90, height: 90,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: HC.red2.withValues(alpha: .12), border: Border.all(color: HC.red2, width: 2)))),
              ),
            );
          }

          return Stack(clipBehavior: Clip.none, children: [
            ripple(.3),
            ripple(.8),
            Positioned(
              left: 51, top: 66.5,
              child: Opacity(opacity: .35 - .2 * breathe,
                  child: Transform.scale(scale: 1 + .6 * breathe, child: Container(width: 18, height: 7, decoration: const BoxDecoration(color: HC.red2, borderRadius: BorderRadius.all(Radius.elliptical(9, 3.5)))))),
            ),
            Positioned(
              left: 31, top: 0,
              child: Opacity(
                opacity: drop.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(0, -30 * (1 - drop)),
                  child: SizedBox(
                    width: 58, height: 70,
                    child: Stack(children: [
                      Positioned.fill(child: SvgPicture.string(_pin)),
                      Positioned(
                        left: 9, top: 7,
                        child: ClipOval(child: SizedBox(width: 40, height: 40,
                            child: widget.photo != null
                                ? Image(image: widget.photo!, fit: BoxFit.cover, errorBuilder: (_, _, _) => _letter())
                                : _letter())),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ]);
        },
      );

  Widget _letter() => ColoredBox(color: HC.sky, child: Center(child: Text(widget.letter, style: hs(18, w: w8, color: Colors.white, h: 1))));

  static const _pin = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 58 70"><path d="M29 70C29 70 3 46 3 27a26 26 0 0 1 52 0c0 19-26 43-26 43z" fill="#E5322D"/>'
      '<circle cx="29" cy="27" r="22" fill="#fff"/></svg>';
}

/// Pops [child] in (scale 0 → 1.08 → 1) after [delay] — the shop pins on SR2.
class PopIn extends StatefulWidget {
  const PopIn({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;
  @override
  State<PopIn> createState() => _PopInState();
}

class _PopInState extends State<PopIn> with SingleTickerProviderStateMixin, _Run {
  @override
  void initState() {
    super.initState();
    startRun(const Duration(milliseconds: 550), delay: widget.delay);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: run,
        child: widget.child,
        builder: (_, child) {
          final k = Curves.easeOutBack.transform(run.value);
          return Opacity(opacity: run.value.clamp(0.0, 1.0), child: Transform.scale(scale: k, alignment: Alignment.bottomCenter, child: child));
        },
      );
}

// ───────────────────────── SR1 · logo mark ─────────────────────────

/// The Happy mark in white at 14%, flying in and then floating (SR1 hero card).
class HappyMark extends StatefulWidget {
  const HappyMark({super.key, this.size = 210});
  final double size;
  @override
  State<HappyMark> createState() => _HappyMarkState();
}

class _HappyMarkState extends State<HappyMark> with SingleTickerProviderStateMixin, _Run {
  @override
  void initState() {
    super.initState();
    startRun(const Duration(milliseconds: 4500), repeat: true);
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: lowMotion(context) ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 950),
        curve: const Interval(.16, 1, curve: kEase),
        builder: (_, k, child) => Opacity(
          opacity: k,
          child: Transform.translate(offset: Offset(24 * (1 - k), 24 * (1 - k)), child: Transform.rotate(angle: 8 * math.pi / 180 * (1 - k), child: child)),
        ),
        child: AnimatedBuilder(
          animation: run,
          child: SvgPicture.string(_mark, width: widget.size, height: widget.size),
          builder: (_, child) {
            final f = (math.sin(run.value * 2 * math.pi - math.pi / 2) + 1) / 2;
            return Transform.translate(offset: Offset(0, -5 * f), child: Transform.rotate(angle: -4 * math.pi / 180 * f, child: child));
          },
        ),
      );

  static const _mark = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 210 210"><path transform="translate(14 20) scale(.95)" fill-rule="evenodd" fill="#fff" fill-opacity=".14" '
      'd="M45 163C57 158 61 149 62 131L62 117 57 116C54 116 51 115 51 115C50 115 50 120 50 127C50 138 50 140 48 144C42 156 23 156 17 144C14 138 14 31 17 24C23 13 40 12 47 23C49 26 50 27 50 47L50 68 53 70C55 70 58 71 59 72L62 72 62 49L62 25 59 19C47 -4 13 -2 5 21C2 29 2 139 5 146C10 162 29 170 45 163ZM163 163C169 160 176 153 179 146C182 138 182 28 178 21C167 -4 132 -3 123 22C121 26 121 30 121 50L121 72 124 72C125 71 128 70 130 69L133 68 133 49C133 27 134 24 140 19C148 12 162 15 166 24C169 30 169 138 166 144C162 154 148 156 139 148C134 144 133 140 133 126C133 115 133 115 131 115C130 116 127 116 125 117L121 117 121 129C121 142 122 146 126 152C133 164 150 169 163 163ZM116 102C126 101 139 96 148 92C156 89 158 86 156 82C154 77 151 77 142 81C110 96 76 96 43 82C32 77 29 77 27 82C25 86 27 88 33 91C45 97 63 102 79 104C86 105 108 104 116 102Z"/></svg>';
}

/// Fills from 0 to [value] (0–1) once, like the design's progress line.
class GrowBar extends StatelessWidget {
  const GrowBar({super.key, required this.value, this.height = 10, this.track = const Color(0x2EFFFFFF), this.fill = Colors.white});
  final double value, height;
  final Color track, fill;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: lowMotion(context) ? value : 0, end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 1300),
        curve: const Interval(.23, 1, curve: kEase),
        builder: (_, v, _) => Container(
          height: height, alignment: Alignment.centerLeft,
          decoration: BoxDecoration(color: track, borderRadius: BorderRadius.circular(999)),
          child: FractionallySizedBox(widthFactor: v, child: Container(decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(999)))),
        ),
      );
}

// ───────────────────────── SR3 · fly to cart ─────────────────────────

/// Flies [image] from [from] to [to] (global positions) while it shrinks; resolves when it lands.
Future<void> flyToCart(BuildContext context, Widget image, Offset from, Offset to) async {
  if (lowMotion(context)) return;
  final overlay = Overlay.of(context);
  final c = AnimationController(vsync: overlay, duration: const Duration(milliseconds: 650));
  final t = CurvedAnimation(parent: c, curve: const Cubic(.5, 0, .75, .4));
  final entry = OverlayEntry(
    builder: (_) => AnimatedBuilder(
      animation: t,
      builder: (_, _) {
        final p = Offset.lerp(from, to, t.value)!;
        return Positioned(
          left: p.dx - 40, top: p.dy - 40,
          child: IgnorePointer(child: Opacity(
            opacity: 1 - .7 * t.value,
            child: Transform.scale(scale: lerpDouble(1, .25, t.value)!, child: SizedBox(width: 80, height: 80, child: image)),
          )),
        );
      },
    ),
  );
  overlay.insert(entry);
  await c.forward();
  entry.remove();
  c.dispose();
}

/// Scales [child] 1 → [peak] → 1 each time [tick] changes (cart bar and its badge after an add).
class Bump extends StatelessWidget {
  const Bump({super.key, required this.tick, required this.child, this.peak = 1.08});
  final int tick;
  final double peak;
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        key: ValueKey(tick),
        tween: Tween(begin: tick == 0 ? 1 : 0, end: 1),
        duration: const Duration(milliseconds: 450),
        builder: (_, k, c) => Transform.scale(scale: 1 + (peak - 1) * math.sin(k * math.pi), child: c),
        child: child,
      );
}

/// Arrange mode: the card rocks ±1.2° (phase by [index]).
class Wiggle extends StatefulWidget {
  const Wiggle({super.key, required this.on, required this.index, required this.child});
  final bool on;
  final int index;
  final Widget child;
  @override
  State<Wiggle> createState() => _WiggleState();
}

class _WiggleState extends State<Wiggle> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 250));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(Wiggle old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on) _sync();
  }

  void _sync() {
    if (widget.on) {
      Future.delayed(Duration(milliseconds: widget.index * 40), () {
        if (mounted && widget.on) _c.repeat(reverse: true);
      });
    } else {
      _c.stop();
      _c.value = .5;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) => Transform.rotate(angle: widget.on ? (_c.value - .5) * 2.4 * math.pi / 180 : 0, child: child),
      );
}

// ───────────────────────── SR3 · sending / success ─────────────────────────

/// Paper plane flying with speed lines ("পাঠানো হচ্ছে…").
class PlaneFly extends StatefulWidget {
  const PlaneFly({super.key});
  @override
  State<PlaneFly> createState() => _PlaneFlyState();
}

class _PlaneFlyState extends State<PlaneFly> with SingleTickerProviderStateMixin, _Run {
  @override
  void initState() {
    super.initState();
    startRun(const Duration(milliseconds: 1100), repeat: true);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 130, height: 110,
        child: AnimatedBuilder(
          animation: run,
          builder: (_, _) {
            final t = Curves.easeInOut.transform(run.value);
            final o = t < .3 ? t / .3 : 1 - (t - .3) / .7;
            final lo = t < .5 ? t / .5 : 1 - (t - .5) / .5;
            return Stack(children: [
              Opacity(opacity: lo, child: Transform.translate(offset: Offset(10 - 24 * t, 0), child: SvgPicture.string(_lines, width: 130, height: 110))),
              Opacity(
                opacity: o.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset(lerpDouble(-30, 40, t)!, lerpDouble(20, -30, t)!),
                  child: Transform.rotate(angle: lerpDouble(-8, 4, t)! * math.pi / 180, child: SvgPicture.string(_plane, width: 130, height: 110)),
                ),
              ),
            ]);
          },
        ),
      );

  static const _lines = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 130 110"><g stroke="#0A1640" stroke-width="3" stroke-linecap="round"><path d="M14 62l14-8M18 80l16-10M34 90l10-8"/></g></svg>';
  static const _plane = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 130 110"><path d="M40 60L118 22 78 92 68 68z" fill="#1A3FD6"/>'
      '<path d="M68 68L118 22 58 84z" fill="#0F2BA8"/><path d="M58 84l10-16 6 10z" fill="#0A1640"/></svg>';
}

/// Blue rosette that pops in, draws its tick and throws four confetti squares.
class SuccessBadge extends StatefulWidget {
  const SuccessBadge({super.key});
  @override
  State<SuccessBadge> createState() => _SuccessBadgeState();
}

class _SuccessBadgeState extends State<SuccessBadge> with SingleTickerProviderStateMixin, _Run {
  @override
  void initState() {
    super.initState();
    startRun(const Duration(milliseconds: 1050));
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 110, height: 110,
        child: AnimatedBuilder(
          animation: run,
          builder: (_, _) {
            final s = run.value * 1.05;
            final pop = _iv(s, 0, .55, Curves.easeOutBack);
            final tick = _iv(s, .4, .75, Curves.easeOut);
            final cf = _iv(s, .25, 1.05, Curves.easeOut);
            const conf = [(Offset(-60, -40), HC.sky), (Offset(58, -46), Color(0xFFF5B400)), (Offset(-50, 46), HC.red2), (Offset(62, 36), Color(0xFF1FA055))];
            return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              for (final (o, col) in conf)
                if (cf > 0 && cf < 1)
                  Transform.translate(offset: o * cf, child: Opacity(opacity: 1 - cf, child: Transform.scale(scale: cf,
                      child: Container(width: 8, height: 8, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(2)))))),
              Transform.rotate(
                angle: (1 - pop) * -40 * math.pi / 180,
                child: Transform.scale(
                  scale: pop,
                  child: SizedBox(width: 96, height: 96, child: Stack(children: [
                    SvgPicture.string(_rosette, width: 96, height: 96),
                    CustomPaint(size: const Size(96, 96), painter: _TickPainter(tick)),
                  ])),
                ),
              ),
            ]);
          },
        ),
      );

  static const _rosette = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96"><path d="M48 4l9 7 11-2 4 11 10 5-2 11 7 9-7 9 2 11-10 5-4 11-11-2-9 7-9-7-11 2-4-11-10-5 2-11-7-9 7-9-2-11 10-5 4-11 11 2z" fill="#1A3FD6"/></svg>';
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.t);
  final double t;
  @override
  void paint(Canvas c, Size s) {
    if (t <= 0) return;
    final p = Path()..moveTo(34, 48.5)..lineTo(43.5, 58)..lineTo(62.5, 39);
    final paint = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 7..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    for (final m in p.computeMetrics()) {
      c.drawPath(m.extractPath(0, m.length * t), paint);
    }
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.t != t;
}

/// The Happy mark, flat (receipt header).
Widget happyLogo(double size, {Color color = Colors.white}) {
  final hex = '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  final svg = _HappyMarkState._mark.replaceFirst('fill="#fff" fill-opacity=".14"', 'fill="$hex"').replaceFirst('viewBox="0 0 210 210"', 'viewBox="14 18 176 166"');
  return SvgPicture.string(svg, width: size, height: size);
}

/// Map coming into focus after the loader (scale 1.35 → 1, fade in), or a sheet sliding up ([slide]).
class Arrive extends StatefulWidget {
  const Arrive({super.key, required this.child, this.delay = Duration.zero, this.slide = false});
  final Widget child;
  final Duration delay;
  final bool slide;
  @override
  State<Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<Arrive> with SingleTickerProviderStateMixin, _Run {
  @override
  void initState() {
    super.initState();
    startRun(Duration(milliseconds: widget.slide ? 700 : 1000), delay: widget.delay);
    if (widget.delay == Duration.zero) run.value = 1; // nothing to arrive from: show at once
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: run,
        child: widget.child,
        builder: (_, child) {
          final k = kEase.transform(run.value);
          if (widget.slide) return FractionalTranslation(translation: Offset(0, 1.05 * (1 - k)), child: child);
          return Opacity(opacity: .3 + .7 * k, child: Transform.scale(scale: 1.35 - .35 * k, child: child));
        },
      );
}
