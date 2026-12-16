import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_widgets.dart';

const _navy = Color(0xFF0E203E);
const _teal = Color(0xFF06BFB3);

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    required this.onGetStarted,
    required this.onLocaleChanged,
    super.key,
  });

  final VoidCallback onGetStarted;
  final ValueChanged<Locale> onLocaleChanged;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  Brightness? _selectedBrightness;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final brightness =
        _selectedBrightness ?? MediaQuery.platformBrightnessOf(context);
    final isDark = brightness == Brightness.dark;
    final background = isDark ? _navy : const Color(0xFFF0F5F8);
    final foreground = isDark ? Colors.white : _navy;
    final textTheme = Theme.of(context).textTheme;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: brightness,
        systemNavigationBarColor: background,
        systemNavigationBarIconBrightness: isDark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: background,
        body: CustomPaint(
          painter: _WelcomeBackground(isDark: isDark),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final height = constraints.maxHeight;
                    final logoWidth = math.min(
                      constraints.maxWidth * 0.44,
                      height * 0.34 * GidaLogo.aspectRatio,
                    );

                    return SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: height),
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            24,
                            height * 0.025,
                            24,
                            math.max(20, height * 0.085),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Wrap(
                                    alignment: WrapAlignment.end,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      _ThemeSelector(
                                        brightness: brightness,
                                        onChanged: (value) => setState(
                                          () => _selectedBrightness = value,
                                        ),
                                      ),
                                      _LanguageSelector(
                                        isDark: isDark,
                                        onChanged: widget.onLocaleChanged,
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: height * 0.08),
                                  Center(
                                    child: GidaLogo(
                                      width: logoWidth,
                                      onDarkBackground: isDark,
                                    ),
                                  ),
                                  SizedBox(height: height * 0.115),
                                  Text(
                                    strings.welcomeTitle,
                                    textAlign: TextAlign.center,
                                    style: textTheme.headlineLarge?.copyWith(
                                      color: foreground,
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    strings.welcomeSubtitle,
                                    textAlign: TextAlign.center,
                                    style: textTheme.bodyLarge?.copyWith(
                                      color: isDark
                                          ? const Color(0xFFBCCADC)
                                          : const Color(0xFF495A72),
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                ],
                              ),
                              FilledButton(
                                onPressed: widget.onGetStarted,
                                style: FilledButton.styleFrom(
                                  backgroundColor: isDark ? _teal : _navy,
                                  foregroundColor: isDark
                                      ? _navy
                                      : Colors.white,
                                  minimumSize: const Size(0, 54),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 14,
                                  ),
                                  shape: const StadiumBorder(),
                                  textStyle: textTheme.titleMedium,
                                ),
                                child: Text(strings.getStarted),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemeSelector extends StatelessWidget {
  const _ThemeSelector({required this.brightness, required this.onChanged});

  final Brightness brightness;
  final ValueChanged<Brightness> onChanged;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final isDark = brightness == Brightness.dark;
    final selectedColor = isDark ? _teal : const Color(0xFF007F78);
    final idleColor = isDark
        ? const Color(0xFFA9C5D1)
        : const Color(0xFF60738F);

    Widget option(Brightness value, IconData icon, String label) {
      final isSelected = brightness == value;

      return IconButton(
        tooltip: label,
        isSelected: isSelected,
        onPressed: () => onChanged(value),
        icon: Icon(icon, size: 21),
        style: IconButton.styleFrom(
          foregroundColor: isSelected ? selectedColor : idleColor,
          backgroundColor: isSelected
              ? (isDark ? const Color(0x33AED5DC) : Colors.white)
              : Colors.transparent,
          fixedSize: const Size.square(48),
        ),
      );
    }

    return Material(
      color: isDark ? const Color(0x28D2EBF3) : const Color(0xDDF6F8FB),
      shape: StadiumBorder(
        side: BorderSide(
          color: isDark ? const Color(0x45B9DCE6) : const Color(0xFFD2DCE6),
          width: 1.2,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            option(
              Brightness.light,
              Icons.light_mode_rounded,
              strings.lightTheme,
            ),
            option(Brightness.dark, Icons.dark_mode_rounded, strings.darkTheme),
          ],
        ),
      ),
    );
  }
}

class _LanguageSelector extends StatelessWidget {
  const _LanguageSelector({required this.isDark, required this.onChanged});

  final bool isDark;
  final ValueChanged<Locale> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<Locale>(
    segments: const [
      ButtonSegment(value: Locale('tr'), label: Text('TR'), tooltip: 'Türkçe'),
      ButtonSegment(value: Locale('en'), label: Text('EN'), tooltip: 'English'),
    ],
    selected: {Locale(Localizations.localeOf(context).languageCode)},
    onSelectionChanged: (selection) => onChanged(selection.single),
    showSelectedIcon: false,
    style: SegmentedButton.styleFrom(
      backgroundColor: isDark
          ? const Color(0x28D2EBF3)
          : const Color(0xDDF6F8FB),
      selectedBackgroundColor: isDark ? const Color(0x55AED5DC) : Colors.white,
      foregroundColor: isDark
          ? const Color(0xFFA9C5D1)
          : const Color(0xFF60738F),
      selectedForegroundColor: isDark ? _teal : const Color(0xFF007F78),
      side: BorderSide(
        color: isDark ? const Color(0x45B9DCE6) : const Color(0xFFD2DCE6),
        width: 1.2,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
      textStyle: Theme.of(context).textTheme.labelLarge,
    ),
  );
}

class _WelcomeBackground extends CustomPainter {
  const _WelcomeBackground({required this.isDark});

  final bool isDark;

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
    canvas.drawRect(
      _bounds,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment(-0.65, -0.55),
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFEDF3F7)],
        ).createShader(_bounds),
    );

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

    canvas.drawPath(leftWave, paint..color = const Color(0x1D637A9D));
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

    canvas.drawPath(innerLeftWave, paint..color = const Color(0x22637A9D));
    canvas.drawPath(innerRightWave, paint..color = const Color(0x2206BFB3));
  }

  void _paintDark(Canvas canvas) {
    final paint = Paint();

    canvas.drawRect(
      _bounds,
      paint
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF0A3245), _navy, Color(0xFF0C1D38)],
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

    for (final scale in [1.7, 1.46, 1.23, 1.0]) {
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
  bool shouldRepaint(_WelcomeBackground oldDelegate) =>
      oldDelegate.isDark != isDark;
}
