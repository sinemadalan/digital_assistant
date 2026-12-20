import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_onboarding_background.dart';
import '../widgets/gida_widgets.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({
    required this.brightness,
    required this.onBrightnessChanged,
    required this.onGetStarted,
    required this.onLocaleChanged,
    super.key,
  });

  final Brightness brightness;
  final ValueChanged<Brightness> onBrightnessChanged;
  final VoidCallback onGetStarted;
  final ValueChanged<Locale> onLocaleChanged;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final isDark = brightness == Brightness.dark;
    final background = isDark ? gidaOnboardingNavy : const Color(0xFFF0F5F8);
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
          painter: GidaOnboardingBackground(isDark: isDark),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final height = constraints.maxHeight;
                    final logoWidth = math.min(
                      constraints.maxWidth * 0.34,
                      height * 0.26 * GidaLogo.aspectRatio,
                    );

                    return CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              24,
                              height * 0.025,
                              24,
                              0,
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _ThemeSelector(
                                  brightness: brightness,
                                  onChanged: onBrightnessChanged,
                                ),
                                _LanguageSelector(
                                  isDark: isDark,
                                  onChanged: onLocaleChanged,
                                ),
                              ],
                            ),
                          ),
                        ),
                        SliverLayoutBuilder(
                          builder: (context, sliverConstraints) =>
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: Padding(
                                  padding: EdgeInsets.fromLTRB(
                                    24,
                                    0,
                                    24,
                                    math.max(20, height * 0.085),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _WelcomeBranding(
                                          logoWidth: logoWidth,
                                          isDark: isDark,
                                          controlsHeight: sliverConstraints
                                              .precedingScrollExtent,
                                        ),
                                      ),
                                      FilledButton(
                                        onPressed: onGetStarted,
                                        style: FilledButton.styleFrom(
                                          backgroundColor: isDark
                                              ? gidaOnboardingTeal
                                              : gidaOnboardingNavy,
                                          foregroundColor: isDark
                                              ? gidaOnboardingNavy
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
                        ),
                      ],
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

class _WelcomeBranding extends StatelessWidget {
  const _WelcomeBranding({
    required this.logoWidth,
    required this.isDark,
    required this.controlsHeight,
  });

  final double logoWidth;
  final bool isDark;
  final double controlsHeight;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Center(
          child: GidaLogo(width: logoWidth, onDarkBackground: isDark),
        ),
        const SizedBox(height: 8),
        Text(
          strings.welcomeTitle,
          textAlign: TextAlign.center,
          style: textTheme.headlineLarge?.copyWith(
            color: isDark ? Colors.white : gidaOnboardingNavy,
            fontSize: 30,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          strings.welcomeSubtitle,
          textAlign: TextAlign.center,
          style: textTheme.bodyLarge?.copyWith(
            color: isDark ? const Color(0xFFBCCADC) : const Color(0xFF495A72),
          ),
        ),
        const SizedBox(height: 16),
        // Balance the height of the top controls using only spare space.
        Flexible(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: controlsHeight),
            child: const Align(),
          ),
        ),
      ],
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
    final selectedColor = isDark ? gidaOnboardingTeal : const Color(0xFF007F78);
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
      selectedForegroundColor: isDark
          ? gidaOnboardingTeal
          : const Color(0xFF007F78),
      side: BorderSide(
        color: isDark ? const Color(0x45B9DCE6) : const Color(0xFFD2DCE6),
        width: 1.2,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
      textStyle: Theme.of(context).textTheme.labelLarge,
    ),
  );
}
