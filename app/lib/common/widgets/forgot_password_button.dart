import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/theme/atk_palette.dart';
import 'package:material_ui/material_ui.dart';

class ForgotPasswordButton extends StatelessWidget {
  const ForgotPasswordButton({
    super.key,
    required this.portal,
    required this.emailController,
    this.enabled = true,
    this.color,
  });

  final PortalScope portal;
  final TextEditingController emailController;
  final bool enabled;
  final Color? color;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: TextButton(
      onPressed: enabled
          ? () => Navigator.of(context).pushNamed(
              '/${portal.name}/forgot-password',
              arguments: emailController.text.trim(),
            )
          : null,
      style: TextButton.styleFrom(
        foregroundColor: color ?? AtkPalette.brand,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: const Text('Forgot password?'),
    ),
  );
}
