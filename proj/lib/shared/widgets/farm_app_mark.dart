import 'package:flutter/material.dart';

/// Compact Agricore brand mark shared across launch and authentication screens.
class FarmAppMark extends StatelessWidget {
  const FarmAppMark({super.key, this.size = 112});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Agricore',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * 0.24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF1C7548), Color(0xFF103D2B)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF103D2B).withValues(alpha: 0.18),
                blurRadius: size * 0.16,
                offset: Offset(0, size * 0.06),
              ),
            ],
          ),
          child: CustomPaint(
            painter: _AgricoreMarkPainter(),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _AgricoreMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width;
    canvas.save();
    canvas.scale(scale, scale);

    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.075
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final core = Path()
      ..moveTo(0.20, 0.78)
      ..lineTo(0.49, 0.19)
      ..lineTo(0.79, 0.78)
      ..moveTo(0.34, 0.55)
      ..lineTo(0.65, 0.55);
    canvas.drawPath(core, stroke);

    final leaf = Path()
      ..moveTo(0.48, 0.25)
      ..cubicTo(0.47, 0.12, 0.62, 0.10, 0.73, 0.14)
      ..cubicTo(0.70, 0.27, 0.60, 0.33, 0.48, 0.25)
      ..close();
    canvas.drawPath(
      leaf,
      Paint()
        ..color = const Color(0xFFB9E66A)
        ..style = PaintingStyle.fill,
    );

    final vein = Paint()
      ..color = const Color(0xFF103D2B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.018
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(0.52, 0.24), const Offset(0.68, 0.16), vein);

    final circuit = Paint()
      ..color = const Color(0xFFE5C66B)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(0.79, 0.36), 0.035, circuit);
    canvas.drawCircle(const Offset(0.23, 0.84), 0.025, circuit);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
