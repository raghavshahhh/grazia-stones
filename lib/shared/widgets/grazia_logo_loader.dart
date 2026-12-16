import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The gold Grazia emblem breathing inside a turning gold ring: shown while an AI image is made.
class GraziaLogoLoader extends StatefulWidget {
  final double size;
  const GraziaLogoLoader({super.key, this.size = 120});

  @override
  State<GraziaLogoLoader> createState() => _GraziaLogoLoaderState();
}

class _GraziaLogoLoaderState extends State<GraziaLogoLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduce Motion: a still logo.
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Semantics(
      label: 'Creating image',
      child: SizedBox.square(
        dimension: s,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, child) {
            final breathe = (math.sin(_c.value * 2 * math.pi) + 1) / 2;
            return Stack(alignment: Alignment.center, children: [
              // Soft gold glow that swells with the breath.
              Container(
                width: s * 0.78,
                height: s * 0.78,
                decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFD4AF37).withValues(alpha: 0.18 + 0.22 * breathe),
                    blurRadius: s * 0.35,
                    spreadRadius: s * 0.02,
                  ),
                ]),
              ),
              Transform.rotate(
                angle: _c.value * 2 * math.pi,
                child: CustomPaint(size: Size.square(s), painter: _RingPainter()),
              ),
              Transform.scale(scale: 0.94 + 0.08 * breathe, child: child),
            ]);
          },
          child: Image.asset('assets/brand/grazia-emblem-gold.png', width: s * 0.52, height: s * 0.52, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final stroke = size.width * 0.03;
    final r = rect.deflate(stroke);
    canvas.drawCircle(r.center, r.width / 2, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.5
      ..color = const Color(0x33D4AF37));
    canvas.drawArc(r, 0, math.pi * 1.4, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(
        colors: [Color(0x00D4AF37), Color(0xFFF5D37A), Color(0xFFD4AF37)],
        stops: [0, 0.7, 1],
        endAngle: math.pi * 1.4,
      ).createShader(r));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
