import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';
import 'package:material_ui/material_ui.dart';

/// Refined geometric clinical mark for Novtek ATK.
class NovtekLogoIcon extends StatelessWidget {
  final double size;
  final bool isDark;

  const NovtekLogoIcon({
    super.key,
    this.size = 32,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = size * 0.28;
    final crossLength = size * 0.52;
    final crossThickness = size * 0.20;
    final crossRadius = crossThickness / 2;

    return AtkCopyableGlyph(
      symbol: '✚',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AtkPalette.brand,
              AtkPalette.cyan,
              AtkPalette.emerald,
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: (isDark ? AtkPalette.cyan : AtkPalette.brand)
                  .withValues(alpha: isDark ? 0.34 : 0.24),
              blurRadius: size * 0.32,
              offset: Offset(0, size * 0.10),
            ),
          ],
          border: Border.all(
            color: Colors.white.withValues(alpha: isDark ? 0.26 : 0.18),
            width: 1,
          ),
        ),
        child: Center(
          child: SizedBox(
            width: crossLength,
            height: crossLength,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: crossLength,
                  height: crossThickness,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(crossRadius),
                  ),
                ),
                Container(
                  width: crossThickness,
                  height: crossLength,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(crossRadius),
                  ),
                ),
                Container(
                  width: size * 0.095,
                  height: size * 0.095,
                  decoration: const BoxDecoration(
                    color: AtkPalette.cyan,
                    shape: BoxShape.circle,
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

/// Horizontal brand lockup ("novtek" + "atk" badge + role subtitle).
class NovtekBrandLockup extends StatelessWidget {
  final double iconSize;
  final bool isDark;
  final String subtitle;

  const NovtekBrandLockup({
    super.key,
    this.iconSize = 32,
    this.isDark = false,
    this.subtitle = 'CLINICAL ADMIN',
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        NovtekLogoIcon(size: iconSize, isDark: isDark),
        const SizedBox(width: 11),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'novtek',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: iconSize * 0.45,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : AtkPalette.ink,
                    letterSpacing: -0.4,
                    height: 1.05,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : AtkPalette.brandTint,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.18)
                          : AtkPalette.brand.withValues(alpha: 0.16),
                    ),
                  ),
                  child: Text(
                    'atk',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : AtkPalette.brand,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: isDark ? const Color(0xFF94A3B8) : AtkPalette.muted,
                letterSpacing: 1.1,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Compact pill badge used across headers, hero banners, and clinical cards.
class AtkPillBadge extends StatelessWidget {
  const AtkPillBadge({
    super.key,
    required this.label,
    this.icon,
    this.color = AtkPalette.brand,
    this.backgroundColor,
    this.borderColor,
    this.onDark = false,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final Color? backgroundColor;
  final Color? borderColor;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final fg = onDark ? Colors.white : color;
    final bg =
        backgroundColor ??
        (onDark
            ? Colors.white.withValues(alpha: 0.12)
            : color.withValues(alpha: 0.09));
    final border =
        borderColor ??
        (onDark
            ? Colors.white.withValues(alpha: 0.18)
            : color.withValues(alpha: 0.22));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            AtkCopyableIcon(icon, size: 13, color: fg),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fg,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Removes Material hover, splash, highlight, and focus background overlays
/// around custom pill triggers such as AppBar profile dropdown menus.
class NoSplashMenuWrapper extends StatelessWidget {
  final Widget child;

  const NoSplashMenuWrapper({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        hoverColor: Colors.transparent,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        focusColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        navigationBarTheme: const NavigationBarThemeData(
          overlayColor: WidgetStatePropertyAll<Color?>(Colors.transparent),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AtkPalette.outline),
          ),
        ),
      ),
      child: child,
    );
  }
}

/// Tap target that keeps a pointer cursor on hover without any Material
/// hover, focus, highlight, or ripple background layers.
class NoSplashInkWell extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius? borderRadius;

  const NoSplashInkWell({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: child,
      ),
    );
  }
}
