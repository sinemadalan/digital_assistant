import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/gida_runtime.dart';
import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_onboarding_background.dart';
import '../widgets/gida_widgets.dart';

class PermissionsScreen extends StatelessWidget {
  const PermissionsScreen({
    required this.runtime,
    required this.onContinue,
    required this.onSkip,
    this.brightness,
    super.key,
  });

  final GidaRuntime runtime;
  final VoidCallback onContinue;
  final VoidCallback onSkip;
  final Brightness? brightness;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(GidaLocalizations.of(context).permissionSettingsError),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenBrightness =
        brightness ?? MediaQuery.platformBrightnessOf(context);
    final colors = _PermissionsColors(screenBrightness == Brightness.dark);
    final iconBrightness = colors.isDark ? Brightness.light : Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: screenBrightness,
        systemNavigationBarColor: colors.background,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
      child: Scaffold(
        backgroundColor: colors.background,
        body: CustomPaint(
          painter: GidaOnboardingBackground(isDark: colors.isDark),
          child: SafeArea(
            child: AnimatedBuilder(
              animation: runtime,
              builder: (context, _) {
                final strings = GidaLocalizations.of(context);
                final missing =
                    (runtime.accessibilityEnabled ? 0 : 1) +
                    (runtime.usageAccessEnabled ? 0 : 1);
                final footer = _buildFooter(context, strings, colors, missing);

                return LayoutBuilder(
                  builder: (context, constraints) {
                    final largeText =
                        MediaQuery.textScalerOf(context).scale(16) > 21;
                    final scrollFooter =
                        constraints.maxHeight < 360 ||
                        (largeText && constraints.maxHeight < 480);
                    return Column(
                      children: [
                        _PermissionsHeader(colors: colors),
                        Expanded(
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 430),
                              child: _buildPermissionList(
                                context,
                                strings,
                                colors,
                                footer: scrollFooter ? footer : null,
                              ),
                            ),
                          ),
                        ),
                        if (!scrollFooter) footer,
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionList(
    BuildContext context,
    GidaLocalizations strings,
    _PermissionsColors colors, {
    Widget? footer,
  }) {
    final textTheme = Theme.of(context).textTheme;

    return LayoutBuilder(
      builder: (context, constraints) => CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              24,
              (constraints.maxHeight * 0.09).clamp(16.0, 52.0),
              24,
              18,
            ),
            sliver: SliverList.list(
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    strings.permissions,
                    style: textTheme.headlineLarge?.copyWith(
                      color: colors.foreground,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  strings.permissionsIntro,
                  style: textTheme.bodyLarge?.copyWith(
                    color: colors.secondary,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),
                _PermissionCard(
                  title: strings.accessibilityService,
                  description: strings.accessibilityDescription,
                  icon: Icons.visibility_outlined,
                  required: true,
                  granted: runtime.accessibilityEnabled,
                  actionLabel: strings.turnOnAccess,
                  onPressed: () =>
                      _run(context, runtime.openAccessibilitySettings),
                  colors: colors,
                ),
                const SizedBox(height: 11),
                _PermissionCard(
                  title: strings.usageAccess,
                  description: strings.usageDescription,
                  icon: Icons.hourglass_bottom_rounded,
                  required: true,
                  granted: runtime.usageAccessEnabled,
                  actionLabel: strings.turnOnAccess,
                  onPressed: () =>
                      _run(context, runtime.openUsageAccessSettings),
                  colors: colors,
                ),
                const SizedBox(height: 11),
                _PermissionCard(
                  title: strings.notifications,
                  description: strings.notificationsDescription,
                  icon: Icons.notifications_active_outlined,
                  required: false,
                  granted: runtime.notificationAllowed,
                  actionLabel: strings.allowAlerts,
                  onPressed: runtime.notificationAllowed
                      ? null
                      : () => _run(
                          context,
                          runtime.requestNotificationPermission,
                        ),
                  colors: colors,
                ),
              ],
            ),
          ),
          if (footer != null) SliverToBoxAdapter(child: footer),
        ],
      ),
    );
  }

  Widget _buildFooter(
    BuildContext context,
    GidaLocalizations strings,
    _PermissionsColors colors,
    int missing,
  ) {
    final textTheme = Theme.of(context).textTheme;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: colors.isDark
            ? Border(top: BorderSide(color: colors.outline))
            : null,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 5, 24, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: TextButton.icon(
                    onPressed: onSkip,
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                    label: Text(strings.skip),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.secondary,
                      textStyle: textTheme.titleMedium,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: missing == 0 ? onContinue : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.button,
                    foregroundColor: colors.onButton,
                    disabledBackgroundColor: colors.inactiveButton,
                    disabledForegroundColor: colors.onInactiveButton,
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: colors.isDark && missing > 0
                          ? BorderSide(color: colors.outline)
                          : BorderSide.none,
                    ),
                    textStyle: textTheme.labelLarge,
                  ),
                  child: Text(
                    missing == 0
                        ? strings.continueLabel
                        : strings.requiredPermissionsLeft(missing),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PermissionsHeader extends StatelessWidget {
  const _PermissionsHeader({required this.colors});

  final _PermissionsColors colors;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: colors.isDark
        ? const BoxDecoration()
        : const BoxDecoration(
            color: Color(0xD9FFFFFF),
            border: Border(bottom: BorderSide(color: Color(0xFFD5DCE5))),
          ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: SizedBox(
          height: colors.isDark ? 60 : 66,
          width: double.infinity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: GidaLogo(
                width: 100,
                horizontal: true,
                onDarkBackground: colors.isDark,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.required,
    required this.granted,
    required this.actionLabel,
    required this.onPressed,
    required this.colors,
  });

  final String title;
  final String description;
  final IconData icon;
  final bool required;
  final bool granted;
  final String actionLabel;
  final VoidCallback? onPressed;
  final _PermissionsColors colors;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final heading = Row(
      children: [
        GidaIconBadge(
          icon: icon,
          background: colors.iconBackground,
          foreground: colors.isDark ? gidaOnboardingTeal : gidaOnboardingNavy,
          size: 36,
          iconSize: 21,
          radius: colors.isDark ? 18 : 11,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  color: colors.foreground,
                  height: 1.2,
                ),
              ),
              if (!granted)
                Text(
                  required ? strings.required : strings.recommended,
                  style: textTheme.bodySmall?.copyWith(
                    color: required ? colors.requiredText : colors.secondary,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    final action = _buildAction(strings, textTheme);

    return GidaSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      radius: 18,
      color: colors.card,
      border: colors.isDark ? Border.all(color: colors.outline) : null,
      shadow: !colors.isDark,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stackAction =
              constraints.maxWidth < 258 ||
              MediaQuery.textScalerOf(context).scale(16) > 21;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (stackAction)
                heading
              else
                Row(
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * 0.48,
                      ),
                      child: action,
                    ),
                  ],
                ),
              const SizedBox(height: 6),
              Text(
                description,
                style: textTheme.bodySmall?.copyWith(
                  color: colors.secondary,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              if (stackAction)
                Align(alignment: AlignmentDirectional.centerEnd, child: action),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAction(GidaLocalizations strings, TextTheme textTheme) {
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 7);
    const shape = StadiumBorder();

    if (granted) {
      return TextButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.check_rounded, size: 16),
        label: Text(strings.enabled),
        style: TextButton.styleFrom(
          backgroundColor: colors.enabled,
          foregroundColor: colors.onEnabled,
          disabledBackgroundColor: colors.enabled,
          disabledForegroundColor: colors.onEnabled,
          side: colors.isDark
              ? BorderSide.none
              : const BorderSide(color: Color(0xFF8DDAAF)),
          shape: shape,
          minimumSize: const Size(0, 30),
          padding: padding,
          textStyle: textTheme.labelLarge,
        ),
      );
    }

    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colors.button,
        foregroundColor: colors.onButton,
        shape: shape,
        minimumSize: const Size(0, 36),
        padding: padding,
        textStyle: textTheme.labelLarge,
      ),
      child: Text(actionLabel, textAlign: TextAlign.center),
    );
  }
}

class _PermissionsColors {
  const _PermissionsColors(this.isDark);

  final bool isDark;

  Color get background => isDark ? gidaOnboardingNavy : const Color(0xFFF3F6FA);
  Color get foreground => isDark ? Colors.white : gidaOnboardingNavy;
  Color get secondary =>
      isDark ? const Color(0xFFB7C5D9) : const Color(0xFF52637D);
  Color get card => isDark ? const Color(0xD6192F4D) : Colors.white;
  Color get outline => const Color(0x756687AC);
  Color get iconBackground =>
      isDark ? const Color(0x3435C6CC) : const Color(0xFFDDF4F5);
  Color get requiredText =>
      isDark ? const Color(0xFFFF8C82) : const Color(0xFFB52229);
  Color get button => isDark ? gidaOnboardingTeal : gidaOnboardingNavy;
  Color get onButton => isDark ? gidaOnboardingNavy : Colors.white;
  Color get enabled =>
      isDark ? const Color(0xFF2ED181) : const Color(0xFFE2F8E9);
  Color get onEnabled => isDark ? gidaOnboardingNavy : const Color(0xFF14683A);
  Color get inactiveButton =>
      isDark ? const Color(0x99192F4D) : const Color(0xFFF0ECE9);
  Color get onInactiveButton =>
      isDark ? const Color(0xFF99ABC2) : const Color(0xFF746F73);
}
