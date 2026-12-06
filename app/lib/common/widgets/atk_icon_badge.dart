import 'package:atk/common/widgets/atk_copyable_icon.dart';
import 'package:material_ui/material_ui.dart';

/// Gives role and metric icons a consistent shape, hairline border, and optical size.
class AtkIconBadge extends StatelessWidget {
  const AtkIconBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 36,
    this.backgroundColor,
  });

  final IconData icon;
  final Color color;
  final double size;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: backgroundColor ?? color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(size * 0.28),
      border: Border.all(color: color.withValues(alpha: 0.16)),
    ),
    child: Center(
      child: AtkCopyableIcon(icon, size: size * 0.50, color: color),
    ),
  );
}
