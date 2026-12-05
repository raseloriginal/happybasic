import 'package:flutter/material.dart';

/// Motion of the "Happy অ্যাপ ডিজাইন" canvas: blocks rise in one after another, buttons shrink a little
/// when pressed, and some pages show a short loader the first time they open in an app session.

/// The design's easing: cubic-bezier(.2,.8,.2,1).
const kEase = Cubic(.2, .8, .2, 1);

/// True when the phone asks for less motion (then everything shows at once).
bool lowMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Fades [child] in while it slides up 14px; [index] staggers blocks (about 50 ms apart, like the design).
class Rise extends StatefulWidget {
  const Rise({super.key, required this.child, this.index = 0, this.delay = Duration.zero, this.dy = 14});
  final Widget child;
  final int index;
  final Duration delay;
  final double dy;
  @override
  State<Rise> createState() => _RiseState();
}

class _RiseState extends State<Rise> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: kEase);

  @override
  void initState() {
    super.initState();
    final ms = widget.delay.inMilliseconds + (widget.index * 50).clamp(0, 430);
    Future.delayed(Duration(milliseconds: ms), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (lowMotion(context)) _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        child: widget.child,
        builder: (_, child) => Opacity(
          opacity: _t.value,
          child: Transform.translate(
            offset: Offset(0, widget.dy * (1 - _t.value)),
            child: Transform.scale(scale: .985 + .015 * _t.value, child: child),
          ),
        ),
      );
}

/// Shrinks [child] to 97% while a finger is on it (does not take the tap itself).
class Press extends StatefulWidget {
  const Press({super.key, required this.child, this.enabled = true});
  final Widget child;
  final bool enabled;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _down = false;
  void _set(bool v) {
    if (widget.enabled && v != _down) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(scale: _down ? .97 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
      );
}

/// Shows [loader] over the page the first time [id] opens in this app session, then fades it out.
/// [builder] gets how long the loader still covers the page, so the page can start its own motion after it.
class IntroOnce extends StatefulWidget {
  const IntroOnce({super.key, required this.id, required this.loader, required this.builder, this.hold = const Duration(milliseconds: 1300)});
  final String id;
  final Widget loader;
  final Widget Function(BuildContext context, Duration delay) builder;
  /// How long the loader stays fully visible before it fades (0.45 s).
  final Duration hold;

  static final _seen = <String>{};

  @override
  State<IntroOnce> createState() => _IntroOnceState();
}

class _IntroOnceState extends State<IntroOnce> {
  late bool _show = !IntroOnce._seen.contains(widget.id);
  bool _fading = false;

  @override
  void initState() {
    super.initState();
    if (!_show) return;
    IntroOnce._seen.add(widget.id);
    Future.delayed(widget.hold, () {
      if (mounted) setState(() => _fading = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_show && lowMotion(context)) _show = false;
    final page = widget.builder(context, _show ? widget.hold : Duration.zero);
    if (!_show) return page;
    return Stack(children: [
      Positioned.fill(child: page),
      Positioned.fill(
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: _fading ? 0 : 1,
            duration: const Duration(milliseconds: 450),
            onEnd: () {
              if (mounted) setState(() => _show = false);
            },
            child: widget.loader,
          ),
        ),
      ),
    ]);
  }
}
