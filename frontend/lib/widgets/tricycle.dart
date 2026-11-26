import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// One of the six tricycle pictures (red, blue, green, orange, forest, purple).
class TrikeImage extends StatelessWidget {
  final int index;
  final double width;
  const TrikeImage(this.index, {super.key, this.width = 120});

  @override
  Widget build(BuildContext context) => Image.asset(
        trikeAssets[index % trikeAssets.length],
        width: width,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      );
}

/// Dashed road line; `offset` scrolls the dashes so the road seems to move.
class RoadPainter extends CustomPainter {
  final double offset;
  final Color color;
  const RoadPainter(this.offset, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const dash = 18.0, gap = 14.0;
    var x = (offset % (dash + gap)) - (dash + gap);
    while (x < size.width) {
      canvas.drawLine(Offset(x, 1.5), Offset(x + dash, 1.5), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(RoadPainter old) => old.offset != offset || old.color != color;
}

/// A looping road: the six tricycles from the artwork drive across, one after another.
class RoadScene extends StatefulWidget {
  final double height;
  const RoadScene({super.key, this.height = 150});
  @override
  State<RoadScene> createState() => _RoadSceneState();
}

class _RoadSceneState extends State<RoadScene> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 36))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = PK.of(context);
    final h = widget.height;
    final tw = h * .86; // tricycle width
    return SizedBox(
      height: h,
      child: ClipRect(
        child: LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth;
          final span = w + tw + 40;
          return AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final t = _c.value;
              return Stack(children: [
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: CustomPaint(size: Size(w, 4), painter: RoadPainter(t * 1800, p.edge.withOpacity(.55))),
                ),
                // spread the six tricycles evenly along the road; they all drive from right to left
                for (var i = 0; i < trikeAssets.length; i++)
                  Positioned(
                    left: (w + 20) - span * ((t + i / trikeAssets.length) % 1.0),
                    bottom: 8 + (math.sin((t * 90 + i) * math.pi) > 0 ? 0.0 : 1.5),
                    child: TrikeImage(i, width: tw),
                  ),
              ]);
            },
          );
        }),
      ),
    );
  }
}

/// Small row with all six tricycles, used as a decoration (headers, empty states).
class TrikeParade extends StatelessWidget {
  final double width;
  const TrikeParade({super.key, this.width = 56});
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.end,
        children: [for (var i = 0; i < trikeAssets.length; i++) TrikeImage(i, width: width)],
      );
}
