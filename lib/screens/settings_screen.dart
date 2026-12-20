import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/generated/gida_localizations.dart';
import '../widgets/gida_onboarding_background.dart';
import '../widgets/gida_widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    required this.deviceName,
    required this.brightness,
    required this.onBrightnessChanged,
    required this.onLocaleChanged,
    required this.onRevoke,
    super.key,
  });

  final String? deviceName;
  final Brightness brightness;
  final ValueChanged<Brightness> onBrightnessChanged;
  final ValueChanged<Locale> onLocaleChanged;
  final Future<void> Function()? onRevoke;

  Future<void> _confirmRevoke(
    BuildContext context,
    _SettingsColors colors,
  ) async {
    final revoke = onRevoke;
    if (revoke == null) return;
    final strings = GidaLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: colors.dialog,
        title: Text(
          strings.confirmRevokeTitle,
          style: TextStyle(color: colors.foreground),
        ),
        content: Text(
          strings.confirmRevokeDescription,
          style: TextStyle(color: colors.secondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            style: TextButton.styleFrom(foregroundColor: colors.foreground),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: _SettingsColors.revoke,
              foregroundColor: Colors.white,
            ),
            child: Text(strings.revokeAccess),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await revoke();
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(strings.profileRevokeError)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    final textTheme = Theme.of(context).textTheme;
    final colors = _SettingsColors(brightness == Brightness.dark);
    final locale = Locale(Localizations.localeOf(context).languageCode);
    const sectionPadding = EdgeInsets.symmetric(horizontal: 14);
    final sectionStyle = textTheme.labelLarge?.copyWith(
      color: colors.secondary,
      fontSize: 13,
      letterSpacing: 0.35,
    );
    final teacherNames = [
      (strings.placeholderTeacherOne, strings.placeholderTeacherOneDescription),
      (strings.placeholderTeacherTwo, strings.placeholderTeacherTwoDescription),
    ];
    final displayName = deviceName?.trim();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 430),
        child: ListView(
          key: const PageStorageKey('gida-settings'),
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
          children: [
            Semantics(
              header: true,
              child: Text(
                strings.settings,
                style: textTheme.headlineLarge?.copyWith(
                  color: colors.foreground,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              strings.settingsIntro,
              style: textTheme.bodyMedium?.copyWith(color: colors.secondary),
            ),
            const SizedBox(height: 20),
            Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: Text(strings.appPreferences, style: sectionStyle),
              ),
            ),
            const SizedBox(height: 10),
            GidaSurfaceCard(
              radius: 18,
              padding: sectionPadding,
              color: colors.card,
              border: Border.all(color: colors.outline),
              shadow: !colors.isDark,
              child: Column(
                children: [
                  _SettingsRow(
                    colors: colors,
                    badge: _ThemeIconBadge(colors: colors),
                    title: strings.theme,
                    description: strings.themeDescription,
                    trailing: _SettingsSelector<Brightness>(
                      segments: [
                        ButtonSegment(
                          value: Brightness.light,
                          label: Text(strings.themeLight),
                        ),
                        ButtonSegment(
                          value: Brightness.dark,
                          label: Text(strings.themeDark),
                        ),
                      ],
                      selected: brightness,
                      onChanged: onBrightnessChanged,
                      colors: colors,
                      selectedBackground: colors.isDark
                          ? gidaOnboardingTeal
                          : gidaOnboardingNavy,
                      selectedForeground: colors.isDark
                          ? gidaOnboardingNavy
                          : Colors.white,
                    ),
                  ),
                  Divider(height: 1, indent: 50, color: colors.divider),
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.translate_rounded,
                    iconColor: colors.languageIcon,
                    coolBadge: true,
                    title: strings.language,
                    description: strings.languageDescription,
                    trailing: _SettingsSelector<Locale>(
                      minOptionWidth: 38,
                      segments: const [
                        ButtonSegment(
                          value: Locale('tr'),
                          label: Text('TR'),
                          tooltip: 'Türkçe',
                        ),
                        ButtonSegment(
                          value: Locale('en'),
                          label: Text('EN'),
                          tooltip: 'English',
                        ),
                      ],
                      selected: locale,
                      onChanged: onLocaleChanged,
                      colors: colors,
                      selectedBackground: colors.isDark
                          ? gidaOnboardingTeal
                          : const Color(0xFF008379),
                      selectedForeground: colors.isDark
                          ? gidaOnboardingNavy
                          : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Semantics(
              header: true,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: Text(strings.profileConnections, style: sectionStyle),
              ),
            ),
            const SizedBox(height: 10),
            GidaSurfaceCard(
              radius: 18,
              padding: sectionPadding,
              color: colors.card,
              border: Border.all(color: colors.outline),
              shadow: !colors.isDark,
              child: Column(
                children: [
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.phone_android_rounded,
                    title: displayName == null || displayName.isEmpty
                        ? strings.unknownPhoneName
                        : displayName,
                    description: strings.devicePlatform,
                    trailing: GidaStatusPill(
                      label: strings.active,
                      background: colors.activeBadge,
                      foreground: colors.activeText,
                    ),
                  ),
                  Divider(height: 1, indent: 50, color: colors.divider),
                  _SettingsRow(
                    colors: colors,
                    icon: Icons.group_outlined,
                    title: strings.placeholderParentName,
                    description: strings.placeholderParentDescription,
                    trailing: GidaStatusPill(
                      label: strings.parentLinkStatus,
                      background: colors.pendingBadge,
                      foreground: colors.pendingText,
                    ),
                  ),
                  Divider(height: 1, indent: 50, color: colors.divider),
                  ListTileTheme.merge(
                    minVerticalPadding: 0,
                    child: ExpansionTile(
                      key: const PageStorageKey('gida-settings-teachers'),
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsetsDirectional.only(
                        start: 50,
                        bottom: 12,
                      ),
                      shape: const Border(),
                      collapsedShape: const Border(),
                      collapsedIconColor: colors.secondary,
                      iconColor: colors.secondary,
                      minTileHeight: 0,
                      title: _SettingsRow(
                        colors: colors,
                        icon: Icons.school_outlined,
                        coolBadge: true,
                        title: strings.linkedTeachers,
                        description: strings.exampleTeacherCount(
                          teacherNames.length,
                        ),
                      ),
                      children: [
                        for (final (name, details) in teacherNames)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  name,
                                  style: textTheme.labelLarge?.copyWith(
                                    color: colors.foreground,
                                  ),
                                ),
                                Text(
                                  details,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.secondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onRevoke == null
                  ? null
                  : () => _confirmRevoke(context, colors),
              icon: const Icon(Icons.link_off_rounded, size: 19),
              label: Text(strings.revokeAccess, textAlign: TextAlign.center),
              style: FilledButton.styleFrom(
                backgroundColor: colors.revokeSurface,
                foregroundColor: colors.revokeText,
                disabledBackgroundColor: colors.card,
                disabledForegroundColor: colors.secondary,
                side: BorderSide(color: colors.revokeOutline),
                minimumSize: const Size(0, 50),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: textTheme.titleMedium?.copyWith(fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSelector<T> extends StatelessWidget {
  const _SettingsSelector({
    required this.segments,
    required this.selected,
    required this.onChanged,
    required this.colors,
    required this.selectedBackground,
    required this.selectedForeground,
    this.minOptionWidth = 46,
  });

  final List<ButtonSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final _SettingsColors colors;
  final Color selectedBackground;
  final Color selectedForeground;
  final double minOptionWidth;

  @override
  Widget build(BuildContext context) => IntrinsicWidth(
    child: Stack(
      children: [
        Positioned.fill(
          top: 7,
          bottom: 7,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.selector,
              border: Border.all(color: colors.outline),
              borderRadius: BorderRadius.circular(11),
            ),
          ),
        ),
        Material(
          type: MaterialType.transparency,
          child: Row(
            children: [
              for (final segment in segments)
                Expanded(child: _buildOption(context, segment)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _buildOption(BuildContext context, ButtonSegment<T> segment) {
    final isSelected = segment.value == selected;
    final option = Semantics(
      selected: isSelected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          if (!isSelected) onChanged(segment.value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
          child: Ink(
            decoration: BoxDecoration(
              color: isSelected ? selectedBackground : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Container(
              constraints: BoxConstraints(
                minWidth: minOptionWidth,
                minHeight: 26,
              ),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: DefaultTextStyle.merge(
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: isSelected ? selectedForeground : colors.secondary,
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
                child: segment.label!,
              ),
            ),
          ),
        ),
      ),
    );
    final tooltip = segment.tooltip;
    return tooltip == null ? option : Tooltip(message: tooltip, child: option);
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.colors,
    required this.title,
    required this.description,
    this.icon,
    this.iconColor,
    this.badge,
    this.coolBadge = false,
    this.trailing,
  }) : assert((icon == null) != (badge == null));

  final _SettingsColors colors;
  final IconData? icon;
  final Color? iconColor;
  final Widget? badge;
  final String title;
  final String description;
  final bool coolBadge;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final heading = Row(
      children: [
        badge ??
            GidaIconBadge(
              icon: icon!,
              background: coolBadge ? colors.coolBadge : colors.tealBadge,
              foreground: iconColor ?? colors.foreground,
              size: 38,
              iconSize: 20,
            ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  color: colors.foreground,
                  height: 1.23,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: textTheme.bodySmall?.copyWith(
                  color: colors.secondary,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 68),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final action = trailing;
          if (action == null) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: heading,
            );
          }
          final stackAction =
              constraints.maxWidth < 245 ||
              MediaQuery.textScalerOf(context).scale(16) > 21;

          return Padding(
            padding: EdgeInsets.symmetric(vertical: stackAction ? 12 : 9),
            child: stackAction
                ? Column(
                    children: [
                      heading,
                      const SizedBox(height: 4),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: action,
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(child: heading),
                      const SizedBox(width: 8),
                      action,
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _ThemeIconBadge extends StatelessWidget {
  const _ThemeIconBadge({required this.colors});

  final _SettingsColors colors;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: colors.tealBadge, shape: BoxShape.circle),
    child: SizedBox.square(
      dimension: 38,
      child: Center(
        child: CustomPaint(
          size: const Size.square(21),
          painter: _ThemeIconPainter(
            isDark: colors.isDark,
            color: colors.themeIcon,
          ),
        ),
      ),
    ),
  );
}

class _ThemeIconPainter extends CustomPainter {
  const _ThemeIconPainter({required this.isDark, required this.color});

  final bool isDark;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const center = Offset(12, 12);
    final fill = Paint()..color = color;
    final rays = Paint()
      ..color = color
      ..strokeWidth = isDark ? 1.6 : 1.8
      ..strokeCap = isDark ? StrokeCap.square : StrokeCap.round;

    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);

    for (var index = 0; index < 8; index++) {
      if (isDark && index == 1) continue;
      final angle = index * math.pi / 4;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * 8.1,
        center + direction * 10.4,
        rays,
      );
    }

    if (isDark) {
      const moonCenter = Offset(18.4, 17.7);
      final sun = Path()..addOval(Rect.fromCircle(center: center, radius: 6));
      final moonGap = Path()
        ..addOval(Rect.fromCircle(center: moonCenter, radius: 6.3));
      canvas.drawPath(
        Path.combine(PathOperation.difference, sun, moonGap),
        fill,
      );

      final moon = Path()
        ..addOval(Rect.fromCircle(center: moonCenter, radius: 4.6));
      final crescentCut = Path()
        ..addOval(
          Rect.fromCircle(center: const Offset(20.4, 15.5), radius: 4.3),
        );
      canvas.drawPath(
        Path.combine(PathOperation.difference, moon, crescentCut),
        fill,
      );
    } else {
      final disc = Rect.fromCircle(center: center, radius: 5.1);
      canvas.drawCircle(
        center,
        5.1,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      canvas.drawArc(disc, math.pi / 2, math.pi, true, fill);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThemeIconPainter oldDelegate) =>
      oldDelegate.isDark != isDark || oldDelegate.color != color;
}

class _SettingsColors {
  const _SettingsColors(this.isDark);

  static const revoke = Color(0xFFC52B30);

  final bool isDark;

  Color get foreground => isDark ? Colors.white : gidaOnboardingNavy;
  Color get secondary =>
      isDark ? const Color(0xFFABBDD5) : const Color(0xFF536580);
  Color get card => isDark ? const Color(0xD6192F4D) : Colors.white;
  Color get dialog => isDark ? const Color(0xFF192F4D) : Colors.white;
  Color get outline =>
      isDark ? const Color(0x756687AC) : const Color(0xFFE1EAF3);
  Color get divider =>
      isDark ? const Color(0x496687AC) : const Color(0xFFE7ECF2);
  Color get selector =>
      isDark ? const Color(0xFF152640) : const Color(0xFFEFF4F9);
  Color get tealBadge =>
      isDark ? const Color(0x4535C6CC) : const Color(0xFFEAF9F6);
  Color get themeIcon => isDark ? gidaOnboardingTeal : const Color(0xFF007D74);
  Color get coolBadge =>
      isDark ? const Color(0x454988B6) : const Color(0xFFEAF3FD);
  Color get languageIcon =>
      isDark ? const Color(0xFFA8CFFF) : const Color(0xFF225EDF);
  Color get activeBadge =>
      isDark ? const Color(0xFF155347) : const Color(0xFFDDF6E5);
  Color get activeText =>
      isDark ? const Color(0xFF97E9CB) : const Color(0xFF176D3F);
  Color get pendingBadge =>
      isDark ? const Color(0xFF29415F) : const Color(0xFFEEF3F8);
  Color get pendingText =>
      isDark ? const Color(0xFFC0CFE4) : const Color(0xFF526580);
  Color get revokeSurface =>
      isDark ? const Color(0xFF392738) : const Color(0xFFFFF1F1);
  Color get revokeOutline =>
      isDark ? const Color(0xFF8F505D) : const Color(0xFFFFBFC2);
  Color get revokeText => isDark ? const Color(0xFFFFADB1) : revoke;
}
