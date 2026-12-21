import 'package:flutter/material.dart';

const gidaOnboardingNavy = Color(0xFF0E203E);
const gidaOnboardingTeal = Color(0xFF06BFB3);

class GidaOnboardingBackground extends CustomPainter {
  const GidaOnboardingBackground({
    required this.isDark,
    this.compactShield = false,
    this.compactLightWaves = false,
  });

  final bool isDark;
  final bool compactShield;
  final bool compactLightWaves;

  static const _bounds = Rect.fromLTWH(0, 0, 390, 844);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / _bounds.width, size.height / _bounds.height);
    if (isDark) {
      _paintDark(canvas);
    } else {
      _paintLight(canvas);
    }
    canvas.restore();
  }

  void _paintLight(Canvas canvas) {
    final backdrop = Paint();
    if (compactLightWaves) {
      backdrop.color = const Color(0xFFF5F7F9);
    } else {
      backdrop.shader = const LinearGradient(
        begin: Alignment(-0.65, -0.55),
        end: Alignment.bottomRight,
        colors: [Colors.white, Color(0xFFEDF3F7)],
      ).createShader(_bounds);
    }
    canvas.drawRect(_bounds, backdrop);
    if (compactLightWaves) canvas.scale(1, 0.75);

    final leftWave = Path()
      ..moveTo(0, 0)
      ..lineTo(230, 0)
      ..cubicTo(205, 104, 116, 53, 72, 111)
      ..cubicTo(47, 143, 54, 206, 0, 241)
      ..close();
    final rightWave = Path()
      ..moveTo(141, 0)
      ..lineTo(390, 0)
      ..lineTo(390, 249)
      ..cubicTo(330, 219, 347, 131, 288, 111)
      ..cubicTo(221, 88, 166, 121, 141, 0)
      ..close();
    final paint = Paint();

    canvas.drawPath(
      leftWave,
      paint
        ..color = compactLightWaves
            ? const Color(0x10637A9D)
            : const Color(0x1D637A9D),
    );
    canvas.drawPath(rightWave, paint..color = const Color(0x2506BFB3));

    final innerLeftWave = Path()
      ..moveTo(0, 0)
      ..lineTo(213, 0)
      ..cubicTo(186, 81, 118, 45, 73, 94)
      ..cubicTo(48, 119, 35, 158, 0, 163)
      ..close();
    final innerRightWave = Path()
      ..moveTo(179, 0)
      ..lineTo(390, 0)
      ..lineTo(390, 175)
      ..cubicTo(327, 169, 328, 106, 273, 85)
      ..cubicTo(238, 72, 197, 73, 179, 0)
      ..close();

    canvas.drawPath(
      innerLeftWave,
      paint
        ..color = compactLightWaves
            ? const Color(0x12637A9D)
            : const Color(0x22637A9D),
    );
    canvas.drawPath(
      innerRightWave,
      paint
        ..color = compactLightWaves
            ? const Color(0x3506BFB3)
            : const Color(0x2206BFB3),
    );
  }

  void _paintDark(Canvas canvas) {
    final paint = Paint();

    canvas.drawRect(
      _bounds,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0A3245), gidaOnboardingNavy, Color(0xFF0C1D38)],
          stops: [0, 0.52, 1],
        ).createShader(_bounds),
    );
    canvas.drawRect(
      _bounds,
      paint
        ..shader = const RadialGradient(
          center: Alignment(0.62, -0.64),
          radius: 0.74,
          colors: [Color(0x6805A39D), Color(0x0005A39D)],
        ).createShader(_bounds),
    );
    canvas.drawRect(
      _bounds,
      paint
        ..shader = const RadialGradient(
          center: Alignment(-0.68, 0.01),
          radius: 0.73,
          colors: [Color(0x48019695), Color(0x00019695)],
        ).createShader(_bounds),
    );

    final shield = Path()
      ..moveTo(184, 87)
      ..quadraticBezierTo(195, 79, 206, 87)
      ..cubicTo(239, 113, 279, 131, 322, 145)
      ..quadraticBezierTo(332, 148, 333, 161)
      ..cubicTo(341, 305, 297, 414, 201, 474)
      ..quadraticBezierTo(195, 478, 189, 474)
      ..cubicTo(93, 414, 49, 305, 57, 161)
      ..quadraticBezierTo(58, 148, 68, 145)
      ..cubicTo(111, 131, 151, 113, 184, 87)
      ..close();

    if (compactShield) {
      canvas.translate(195, 64);
      canvas.scale(0.55, 0.57);
      canvas.translate(-195, 0);
    }

    canvas.drawPath(
      shield,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x1374B2BD), Color(0x000E203E)],
        ).createShader(shield.getBounds()),
    );

    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x801BC9BF), Color(0x121BC9BF), Color(0x001BC9BF)],
        stops: [0, 0.59, 0.72],
      ).createShader(_bounds);

    final shieldScales = compactShield
        ? const [1.85, 1.56, 1.28, 1.0]
        : const [1.7, 1.46, 1.23, 1.0];
    for (final scale in shieldScales) {
      canvas.save();
      canvas.translate(195, 271);
      canvas.scale(scale);
      canvas.translate(-195, -271);
      paint.strokeWidth = 1.6 / scale;
      canvas.drawPath(shield, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(GidaOnboardingBackground oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.compactShield != compactShield ||
      oldDelegate.compactLightWaves != compactLightWaves;
}
