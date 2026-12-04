import 'package:atk/common/theme/atk_palette.dart';
import 'package:material_ui/material_ui.dart';

/// Minimalist, Simple & Attractive Novtek ATK Logo Icon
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
    final crossLength = size * 0.54;
    final crossThickness = size * 0.22;
    final crossRadius = crossThickness / 2;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AtkPalette.brand, // Electric Indigo
            Color(0xFF06B6D4), // Cyan
            Color(0xFF10B981), // Healing Mint
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? const Color(0xFF06B6D4) : AtkPalette.brand)
                .withValues(alpha: isDark ? 0.36 : 0.28),
            blurRadius: size * 0.25,
            offset: Offset(0, size * 0.08),
          ),
        ],
        border: isDark
            ? Border.all(color: Colors.white.withValues(alpha: 0.22), width: 1)
            : null,
      ),
      child: Center(
        child: SizedBox(
          width: crossLength,
          height: crossLength,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Horizontal cross bar
              Container(
                width: crossLength,
                height: crossThickness,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(crossRadius),
                ),
              ),
              // Vertical cross bar
              Container(
                width: crossThickness,
                height: crossLength,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(crossRadius),
                ),
              ),
              // Central vital dot
              Container(
                width: size * 0.10,
                height: size * 0.10,
                decoration: const BoxDecoration(
                  color: Color(0xFF06B6D4),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Minimalist Horizontal Brand Lockup ("novtek" + "atk" badge)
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
        const SizedBox(width: 10),
        Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'novtek',
                  style: TextStyle(
                    fontSize: iconSize * 0.44,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : AtkPalette.ink,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: AtkPalette.brandTint,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'atk',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: AtkPalette.brand,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 8,
                fontWeight: FontWeight.bold,
                color: isDark ? const Color(0xFF94A3B8) : Colors.grey.shade600,
                letterSpacing: 1.0,
              ),
            ),
          ],
        ),
      ],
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
        popupMenuTheme: const PopupMenuThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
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
    // Use MouseRegion + GestureDetector instead of InkWell so Material never
    // allocates or paints any hover/splash overlay behind or above the card.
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
