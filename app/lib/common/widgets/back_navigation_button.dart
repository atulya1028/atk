import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

/// A consistent back control for portal headers and nested screens.
class BackNavigationButton extends StatelessWidget {
  const BackNavigationButton({
    super.key,
    this.fallbackRoute,
    this.onPressed,
    this.tooltip = 'Back',
    this.onDark = false,
    this.labelOnWide = false,
    this.enabled = true,
  });

  final String? fallbackRoute;
  final VoidCallback? onPressed;
  final String tooltip;
  final bool onDark;
  final bool labelOnWide;
  final bool enabled;

  void _goBack(BuildContext context) {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.maybePop();
    } else if (fallbackRoute != null) {
      navigator.pushReplacementNamed(fallbackRoute!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final foreground = onDark ? Colors.white : const Color(0xFF253550);
    final background = onDark ? const Color(0x20FFFFFF) : const Color(0xFFEDF2F9);
    final action = enabled ? onPressed ?? () => _goBack(context) : null;

    if (labelOnWide && MediaQuery.sizeOf(context).width >= 640) {
      return Tooltip(
        message: tooltip,
        child: TextButton.icon(
          onPressed: action,
          style: TextButton.styleFrom(
            foregroundColor: foreground,
            backgroundColor: background,
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            shape: const StadiumBorder(),
          ),
          icon: const Icon(LucideIcons.arrowLeft, size: 19),
          label: Text(tooltip, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      );
    }

    return IconButton(
      tooltip: tooltip,
      onPressed: action,
      style: IconButton.styleFrom(
        foregroundColor: foreground,
        backgroundColor: background,
        fixedSize: const Size(44, 44),
        iconSize: 21,
        shape: const CircleBorder(),
      ),
      icon: const Icon(LucideIcons.arrowLeft),
    );
  }
}
