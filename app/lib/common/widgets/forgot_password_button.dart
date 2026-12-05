import 'dart:convert';

import 'package:atk/common/services/http_helpers.dart';
import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/widgets/lottie_progress_widgets.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:http/http.dart' as http;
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

  Future<void> _openRecovery(BuildContext context) async {
    final email = emailController.text.trim();
    final resetEmail = await showSelectableDialog<String>(
      context: context,
      builder: (_) => _PasswordRecoveryDialog(
        portal: portal,
        email: _PasswordRecoveryDialog.emailPattern.hasMatch(email)
            ? email
            : '',
      ),
    );
    if (!context.mounted || resetEmail == null) return;
    emailController.text = resetEmail;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Password reset. Sign in with your new password.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerRight,
    child: TextButton(
      onPressed: enabled ? () => _openRecovery(context) : null,
      child: const Text('Forgot password?'),
    ),
  );
}

class _PasswordRecoveryDialog extends StatefulWidget {
  const _PasswordRecoveryDialog({required this.portal, required this.email});

  static final emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  final PortalScope portal;
  final String email;

  @override
  State<_PasswordRecoveryDialog> createState() =>
      _PasswordRecoveryDialogState();
}

class _PasswordRecoveryDialogState extends State<_PasswordRecoveryDialog> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _codeSent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit({bool resend = false}) async {
    if (_busy || (!resend && !_form.currentState!.validate())) return;
    final confirming = _codeSent && !resend;
    final email = _email.text.trim().toLowerCase();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final action = confirming ? 'reset-password' : 'request-password-reset';
      final uri = Uri.parse(
        '${ApiClient.baseUrl}/auth/${widget.portal.name}/$action',
      );
      final response = await AtkHttpHelpers.sendSafe(
        () => http
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode({
                'email': email,
                if (confirming) ...{
                  'otp': _code.text.trim(),
                  'password': _password.text,
                },
              }),
            )
            .timeout(const Duration(seconds: 30)),
      );
      if (response.statusCode != (confirming ? 204 : 200)) {
        final error = AtkHttpHelpers.safeJsonDecode(response.body)['error'];
        throw Exception(
          error is String ? error : 'Unable to reset your password. Try again.',
        );
      }
      if (!mounted) return;
      if (confirming) {
        Navigator.of(context).pop(email);
      } else {
        setState(() => _codeSent = true);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Reset your password'),
    content: SizedBox(
      width: 360,
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _codeSent
                  ? 'If this email is registered in this portal, check your inbox for a six-digit code. The code expires in 10 minutes.'
                  : 'Enter the email address registered in this portal to request a reset code.',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              enabled: !_busy && !_codeSent,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Account email'),
              validator: (value) =>
                  _PasswordRecoveryDialog.emailPattern.hasMatch(
                    value?.trim() ?? '',
                  )
                  ? null
                  : 'Enter a valid email address.',
            ),
            if (_codeSent) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _code,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                decoration: const InputDecoration(labelText: 'Reset code'),
                validator: (value) =>
                    RegExp(r'^\d{6}$').hasMatch(value?.trim() ?? '')
                    ? null
                    : 'Enter the six-digit email code.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                enabled: !_busy,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                decoration: const InputDecoration(labelText: 'New password'),
                validator: (value) {
                  final length = value?.length ?? 0;
                  return length >= 8 && length <= 128
                      ? null
                      : 'Use 8 to 128 characters.';
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmation,
                enabled: !_busy,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm new password',
                ),
                validator: (value) => value != null && value == _password.text
                    ? null
                    : 'The passwords must match.',
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy ? null : () => _submit(resend: true),
                  child: const Text('Send code again'),
                ),
              ),
            ],
            if (_error case final message?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _submit,
        child: _busy
            ? SizedBox(
                width: 24,
                height: 24,
                child: LottieLoadingIndicator(
                  color: Theme.of(context).colorScheme.onPrimary,
                  semanticsLabel: 'Working',
                ),
              )
            : Text(_codeSent ? 'Reset password' : 'Send code'),
      ),
    ],
  );
}
