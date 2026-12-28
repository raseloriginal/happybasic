import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'hkit.dart';

/// Route line for a delivery map: [done] is a solid green line (already travelled shop to shop),
/// [next] is a dashed blue line whose dashes keep flowing toward the next shop.
class FlowLine extends StatefulWidget {
  const FlowLine({super.key, required this.done, required this.next});
  final List<LatLng> done, next;
  @override
  State<FlowLine> createState() => _FlowLineState();
}

class _FlowLineState extends State<FlowLine> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cam = MapCamera.of(context);
    List<Offset> px(List<LatLng> l) => [for (final p in l) cam.latLngToScreenOffset(p)];
    final done = px(widget.done), next = px(widget.next);
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _a,
          builder: (_, _) => CustomPaint(size: Size.infinite, painter: _P(done, next, _a.value)),
        ),
      ),
    );
  }
}

class _P extends CustomPainter {
  _P(this.done, this.next, this.t);
  final List<Offset> done, next;
  final double t;
  static const _dash = 14.0, _gap = 11.0, _green = Color(0xFF12A150);

  ui.Path _path(List<Offset> pts) {
    final p = ui.Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final o in pts.skip(1)) {
      p.lineTo(o.dx, o.dy);
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    Paint stroke(Color c, double w) => Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    if (done.length > 1) {
      final p = _path(done);
      canvas.drawPath(p, stroke(Colors.white, 9));
      canvas.drawPath(p, stroke(_green, 5));
    }
    if (next.length > 1) {
      final path = _path(next);
      final dashes = ui.Path();
      final period = _dash + _gap;
      for (final m in path.computeMetrics()) {
        for (var d = -period + t * period; d < m.length; d += period) {
          final s = d.clamp(0.0, m.length), e = (d + _dash).clamp(0.0, m.length);
          if (e > s) dashes.addPath(m.extractPath(s, e), Offset.zero);
        }
      }
      canvas.drawPath(dashes, stroke(Colors.white, 9));
      canvas.drawPath(dashes, stroke(HC.blue, 5));
    }
  }

  @override
  bool shouldRepaint(_P o) => true;
}
