import 'package:material_ui/material_ui.dart';

/// A consistent back control for portal headers and nested screens.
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
    final foreground = onDark ? Colors.white : const Color(0xFF253550);
    final background = onDark ? const Color(0x20FFFFFF) : const Color(0xFFEDF2F9);
    final action = enabled ? onPressed ?? () => _goBack(context) : null;

    return IconButton(
      tooltip: tooltip,
      onPressed: action,
      style: IconButton.styleFrom(
        foregroundColor: foreground,
        backgroundColor: background,
        fixedSize: const Size(44, 44),
        shape: const CircleBorder(),
      ),
      icon: Image.asset(
        'assets/icons/back.png',
        width: 24,
        height: 24,
        color: enabled ? foreground : foreground.withValues(alpha: 0.4),
        excludeFromSemantics: true,
      ),
    );
  }
}
