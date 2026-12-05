import 'dart:convert';

import 'package:atk/common/services/http_helpers.dart';
import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/common/widgets/lottie_progress_widgets.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

class PasswordRecoveryPage extends StatefulWidget {
  const PasswordRecoveryPage({
    super.key,
    required this.portal,
    required this.isReset,
    this.email = '',
    this.token,
  });

  final PortalScope portal;
  final bool isReset;
  final String email;
  final String? token;

  @override
  State<PasswordRecoveryPage> createState() => _PasswordRecoveryPageState();
}

class _PasswordRecoveryPageState extends State<PasswordRecoveryPage> {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(
    text: _emailPattern.hasMatch(widget.email) ? widget.email : '',
  );
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  bool _busy = false;
  bool _submitted = false;
  String? _error;

  String get _loginRoute => '/${widget.portal.name}/login';

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final action = widget.isReset
          ? 'reset-password'
          : 'request-password-reset';
      final uri = Uri.parse(
        '${ApiClient.baseUrl}/auth/${widget.portal.name}/$action',
      );
      final response = await AtkHttpHelpers.sendSafe(
        () => http
            .post(
              uri,
              headers: const {'Content-Type': 'application/json'},
              body: jsonEncode(
                widget.isReset
                    ? {'token': widget.token, 'password': _password.text}
                    : {'email': _email.text.trim().toLowerCase()},
              ),
            )
            .timeout(const Duration(seconds: 30)),
      );
      if (response.statusCode != (widget.isReset ? 204 : 200)) {
        final error = AtkHttpHelpers.safeJsonDecode(response.body)['error'];
        throw Exception(
          error is String
              ? error
              : 'Unable to complete your request. Try again.',
        );
      }
      if (!mounted) return;
      _password.clear();
      _confirmation.clear();
      setState(() => _submitted = true);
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

  void _goToLogin() {
    Navigator.of(context).pushReplacementNamed(_loginRoute);
  }

  @override
  Widget build(BuildContext context) {
    final invalidLink = widget.isReset && (widget.token?.isEmpty ?? true);
    final title = switch ((_submitted, widget.isReset, invalidLink)) {
      (true, true, _) => 'Password updated',
      (true, false, _) => 'Check your email',
      (_, _, true) => 'Reset link unavailable',
      (_, true, _) => 'Set a new password',
      _ => 'Reset your password',
    };
    final description = switch ((_submitted, widget.isReset, invalidLink)) {
      (true, true, _) => 'Sign in with your new password.',
      (true, false, _) => 'If this email is registered in this portal, you’ll receive a reset link. Check your inbox and spam folder. The link expires in 30 minutes.',
      (_, _, true) => 'Open the link in your reset email or request a new one.',
      (_, true, _) => 'Choose a new password for your account.',
      _ => 'Enter your account email and we’ll send you a secure reset link.',
    };

    return Scaffold(
      backgroundColor: AtkPalette.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 76, 20, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 12),
                          Semantics(liveRegion: true, child: Text(description)),
                          if (_submitted || invalidLink) ...[
                            const SizedBox(height: 24),
                            if (_submitted)
                              FilledButton(
                                onPressed: _goToLogin,
                                child: const Text('Back to sign in'),
                              )
                            else
                              FilledButton(
                                onPressed: () => Navigator.of(context)
                                    .pushReplacementNamed(
                                      '/${widget.portal.name}/forgot-password',
                                    ),
                                child: const Text('Request a new link'),
                              ),
                            if (_submitted && !widget.isReset)
                              TextButton(
                                onPressed: () =>
                                    setState(() => _submitted = false),
                                child: const Text('Use a different email'),
                              ),
                          ] else ...[
                            const SizedBox(height: 20),
                            _buildForm(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 20,
              left: 20,
              child: BackNavigationButton(fallbackRoute: _loginRoute),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isReset) ...[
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
        ] else
          TextFormField(
            controller: _email,
            enabled: !_busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Account email'),
            validator: (value) => _emailPattern.hasMatch(value?.trim() ?? '')
                ? null
                : 'Enter a valid email address.',
          ),
        if (_error case final message?) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
          if (widget.isReset)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).pushReplacementNamed(
                      '/${widget.portal.name}/forgot-password',
                    ),
              child: const Text('Request a new link'),
            ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? LottieLoadingIndicator(
                  color: Theme.of(context).colorScheme.onPrimary,
                  semanticsLabel: 'Working',
                )
              : Text(widget.isReset ? 'Reset password' : 'Email reset link'),
        ),
      ],
    ),
  );
}
