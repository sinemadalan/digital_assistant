import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app/gida_strings.dart';
import '../app/gida_theme.dart';
import '../l10n/generated/gida_localizations.dart';
import 'gida_onboarding_background.dart';

class GidaSurfaceCard extends StatelessWidget {
  const GidaSurfaceCard({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(16),
    this.color = GidaColors.white,
    this.border,
    this.radius = 24,
    this.shadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Border? border;
  final double radius;
  final bool shadow;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: border,
      boxShadow: shadow
          ? const [
              BoxShadow(
                color: Color(0x0D241915),
                blurRadius: 16,
                offset: Offset(0, 4),
              ),
            ]
          : null,
    ),
    child: child,
  );
}

class GidaPrimaryButton extends StatelessWidget {
  const GidaPrimaryButton({
    required this.label,
    required this.onPressed,
    super.key,
    this.icon,
    this.busy = false,
    this.height = 48,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: GidaColors.primary,
        foregroundColor: GidaColors.white,
        disabledBackgroundColor: GidaColors.primary.withValues(alpha: 0.6),
        minimumSize: Size(0, height),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: Theme.of(context).textTheme.labelLarge,
      ),
      child: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: GidaColors.white,
              ),
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(child: Text(label, textAlign: TextAlign.center)),
                if (icon != null) ...[
                  const SizedBox(width: 8),
                  Icon(icon, size: 18),
                ],
              ],
            ),
    ),
  );
}

class GidaIconBadge extends StatelessWidget {
  const GidaIconBadge({
    required this.icon,
    required this.background,
    required this.foreground,
    super.key,
    this.size = 44,
    this.iconSize = 22,
    this.radius,
    this.imageBytes,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
  final double size;
  final double iconSize;
  final double? radius;
  final Uint8List? imageBytes;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(radius ?? size / 2),
    ),
    child: imageBytes == null
        ? Icon(icon, color: foreground, size: iconSize)
        : Image.memory(
            imageBytes!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) =>
                Icon(icon, color: foreground, size: iconSize),
          ),
  );
}

class GidaStatusPill extends StatelessWidget {
  const GidaStatusPill({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
    this.borderColor,
    super.key,
  });

  final String label;
  final Color background;
  final Color foreground;
  final IconData? icon;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: foreground,
        fontWeight: FontWeight.w700,
      ),
      maxLines: icon == null ? 1 : null,
      overflow: icon == null ? TextOverflow.ellipsis : null,
    );

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: icon == null ? 5 : 3,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: icon == null
          ? text
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: foreground, size: 14),
                const SizedBox(width: 4),
                Flexible(child: text),
              ],
            ),
    );
  }
}

class GidaSectionHeading extends StatelessWidget {
  const GidaSectionHeading({
    required this.title,
    super.key,
    this.trailing,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        ?trailing,
      ],
    ),
  );
}

class GidaBottomNavigationBar extends StatelessWidget {
  const GidaBottomNavigationBar({
    required this.isDark,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final bool isDark;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final strings = GidaLocalizations.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0x756687AC) : const Color(0xFFD5DCE5),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Material(
          color: isDark ? gidaOnboardingNavy : Colors.white,
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                _NavigationItem(
                  icon: Icons.home_outlined,
                  selectedIcon: Icons.home,
                  label: strings.home,
                  isDark: isDark,
                  selected: selectedIndex == 0,
                  onTap: () => onSelected(0),
                ),
                _NavigationItem(
                  icon: Icons.settings_outlined,
                  selectedIcon: Icons.settings,
                  label: strings.settings,
                  isDark: isDark,
                  selected: selectedIndex == 1,
                  onTap: () => onSelected(1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.isDark,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool isDark;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? (isDark ? gidaOnboardingTeal : gidaOnboardingNavy)
        : (isDark ? const Color(0xFFA3B4CE) : const Color(0xFF63748F));

    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 9, 6, 9),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Ink(
                      width: 64,
                      height: 34,
                      decoration: BoxDecoration(
                        color: selected && !isDark
                            ? const Color(0xFFC9F8EF)
                            : null,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Icon(
                        selected ? selectedIcon : icon,
                        color: color,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: color,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (isDark && selected)
                Positioned(
                  top: 0,
                  child: Container(
                    width: 64,
                    height: 2,
                    decoration: BoxDecoration(
                      color: gidaOnboardingTeal,
                      borderRadius: BorderRadius.circular(2),
                      boxShadow: const [
                        BoxShadow(color: Color(0x6506BFB3), blurRadius: 10),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class GidaLogo extends StatelessWidget {
  const GidaLogo({
    super.key,
    this.width = 48,
    this.onDarkBackground = false,
    this.horizontal = false,
  });

  static const aspectRatio = 435 / 578;
  static const _asset = 'assets/images/gida_logo.png';

  final double width;
  final bool onDarkBackground;
  final bool horizontal;

  // The source has a white matte. Both brand colors have a low red channel,
  // so the alpha row subtracts red from source alpha to remove the matte.
  static const _lightFilter = ColorFilter.matrix(<double>[
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    -1.135,
    0,
    0,
    1.135,
    0,
  ]);

  // The green/red difference distinguishes the teal from the navy, which
  // becomes white on dark backgrounds.
  static const _darkFilter = ColorFilter.matrix(<double>[
    2,
    -2,
    0,
    0,
    300,
    0.37,
    -0.37,
    0,
    0,
    262,
    0.46,
    -0.46,
    0,
    0,
    265,
    -1.135,
    0,
    0,
    1.135,
    0,
  ]);

  @override
  Widget build(BuildContext context) => ColorFiltered(
    colorFilter: onDarkBackground ? _darkFilter : _lightFilter,
    child: horizontal
        ? Semantics(
            image: true,
            label: GidaStrings.brand,
            child: SizedBox(
              width: width,
              child: FittedBox(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _logoPart(const Rect.fromLTRB(73, 28, 364, 382), 1),
                    const SizedBox(width: 75),
                    _logoPart(const Rect.fromLTRB(20, 426, 417, 553), 1.6),
                  ],
                ),
              ),
            ),
          )
        : Image.asset(
            _asset,
            width: width,
            height: width / aspectRatio,
            fit: BoxFit.contain,
            semanticLabel: GidaStrings.brand,
          ),
  );

  // Crop the stacked asset into the symbol and wordmark for the header.
  Widget _logoPart(Rect source, double scale) => SizedBox(
    width: source.width * scale,
    height: source.height * scale,
    child: Stack(
      children: [
        Positioned(
          left: -source.left * scale,
          top: -source.top * scale,
          child: Image.asset(
            _asset,
            width: 435 * scale,
            height: 578 * scale,
            fit: BoxFit.contain,
            excludeFromSemantics: true,
          ),
        ),
      ],
    ),
  );
}
