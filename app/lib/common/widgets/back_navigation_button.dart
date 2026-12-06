import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

/// A consistent circular back control for portal headers and nested screens.
class BackNavigationButton extends StatelessWidget {
  const BackNavigationButton({
    super.key,
    this.fallbackRoute,
    this.onPressed,
    this.tooltip = 'Back',
    this.onDark = false,
    this.enabled = true,
  });

  final String? fallbackRoute;
  final VoidCallback? onPressed;
  final String tooltip;
  final bool onDark;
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
    final foreground = onDark ? Colors.white : AtkPalette.ink;
    final background = onDark
        ? Colors.white.withValues(alpha: 0.14)
        : AtkPalette.surface;
    final border = onDark
        ? Colors.white.withValues(alpha: 0.22)
        : AtkPalette.outline;
    final action = enabled ? onPressed ?? () => _goBack(context) : null;

    return IconButton(
      tooltip: tooltip,
      onPressed: action,
      style: IconButton.styleFrom(
        foregroundColor: foreground,
        backgroundColor: background,
        fixedSize: const Size(44, 44),
        shape: CircleBorder(side: BorderSide(color: border)),
      ),
      icon: const AtkCopyableIcon(LucideIcons.chevronLeft, size: 22),
    );
  }
}
