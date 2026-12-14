import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app/gida_strings.dart';
import '../app/gida_theme.dart';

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
    height: height,
    child: FilledButton(
      onPressed: busy ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: GidaColors.primary,
        foregroundColor: GidaColors.white,
        disabledBackgroundColor: GidaColors.primary.withValues(alpha: 0.6),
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
                Text(label),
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
    super.key,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: foreground,
        fontWeight: FontWeight.w700,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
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

class GidaPageHeader extends StatelessWidget {
  const GidaPageHeader({
    required this.title,
    required this.onProfile,
    super.key,
  });

  final String title;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(title, style: Theme.of(context).textTheme.headlineLarge),
      ),
      Material(
        color: GidaColors.white,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onProfile,
          customBorder: const CircleBorder(),
          child: const SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              Icons.account_circle,
              size: 23,
              color: GidaColors.primary,
            ),
          ),
        ),
      ),
    ],
  );
}

class GidaBottomNavigationBar extends StatelessWidget {
  const GidaBottomNavigationBar({
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: GidaColors.white,
      border: Border(top: BorderSide(color: Color(0x33DEC0B6))),
    ),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 58,
        child: Row(
          children: [
            _NavigationItem(
              icon: Icons.home_outlined,
              selectedIcon: Icons.home,
              label: GidaStrings.home,
              selected: selectedIndex == 0,
              onTap: () => onSelected(0),
            ),
            _NavigationItem(
              icon: Icons.bar_chart_outlined,
              selectedIcon: Icons.bar_chart,
              label: GidaStrings.usage,
              selected: selectedIndex == 1,
              onTap: () => onSelected(1),
            ),
          ],
        ),
      ),
    ),
  );
}

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? GidaColors.primary : GidaColors.onSurfaceVariant;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          color: GidaColors.white,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? selectedIcon : icon, color: color, size: 21),
              const SizedBox(height: 2),
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
  const GidaLogo({super.key, this.light = false, this.compact = false});

  final bool light;
  final bool compact;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      CustomPaint(
        size: Size(compact ? 23 : 27, compact ? 19 : 22),
        painter: _LeafMarkPainter(),
      ),
      const SizedBox(width: 7),
      Text(
        GidaStrings.brand,
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          color: light ? GidaColors.white : GidaColors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _LeafMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final center = Offset(size.width * 0.5, size.height * 0.86);
    final left = Path()
      ..moveTo(center.dx, center.dy)
      ..quadraticBezierTo(
        size.width * 0.05,
        size.height * 0.73,
        size.width * 0.12,
        size.height * 0.12,
      )
      ..quadraticBezierTo(
        size.width * 0.81,
        size.height * 0.1,
        center.dx,
        center.dy,
      );
    paint.color = const Color(0xFF6BA65A);
    canvas.drawPath(left, paint);

    final right = Path()
      ..moveTo(center.dx, center.dy)
      ..quadraticBezierTo(
        size.width * 0.95,
        size.height * 0.73,
        size.width * 0.88,
        size.height * 0.12,
      )
      ..quadraticBezierTo(
        size.width * 0.19,
        size.height * 0.1,
        center.dx,
        center.dy,
      );
    paint.color = const Color(0xFF8AB965);
    canvas.drawPath(right, paint);
    canvas.drawLine(
      Offset(center.dx, size.height * 0.4),
      center,
      Paint()
        ..color = const Color(0xFF4C8654)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
