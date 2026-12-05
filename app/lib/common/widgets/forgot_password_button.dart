import 'package:atk/common/services/session_router.dart';
import 'package:material_ui/material_ui.dart';

class ForgotPasswordButton extends StatelessWidget {
  const ForgotPasswordButton({
    super.key,
    required this.portal,
    required this.emailController,
    this.enabled = true,
  });

  final PortalScope portal;
  final TextEditingController emailController;
  final bool enabled;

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
      child: const Text('Forgot password?'),
    ),
  );
}
