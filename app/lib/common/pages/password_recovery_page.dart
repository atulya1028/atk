import 'dart:async';
import 'dart:convert';

import 'package:atk/common/services/http_helpers.dart';
import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/atk_icon_badge.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/common/widgets/lottie_progress_widgets.dart';
import 'package:atk/common/widgets/novtek_brand_widgets.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

class _RecoveryState {
  const _RecoveryState({
    this.busy = false,
    this.submitted = false,
    this.error,
  });

  final bool busy;
  final bool submitted;
  final String? error;
}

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
  final _updates = StreamController<_RecoveryState>.broadcast();
  _RecoveryState _state = const _RecoveryState();

  String get _loginRoute => '/${widget.portal.name}/login';

  Color get _portalAccent => switch (widget.portal) {
    PortalScope.patient => AtkPalette.brand,
    PortalScope.doctor => AtkPalette.clinical,
    PortalScope.admin => AtkPalette.adminInk,
  };

  String get _portalLabel => switch (widget.portal) {
    PortalScope.patient => 'PATIENT ACCOUNT SECURITY',
    PortalScope.doctor => 'CLINICIAN ACCOUNT SECURITY',
    PortalScope.admin => 'ADMIN ACCOUNT SECURITY',
  };

  void _emit(_RecoveryState next) {
    _state = next;
    if (!_updates.isClosed) _updates.add(next);
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    _updates.close();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_state.busy || !_form.currentState!.validate()) return;
    _emit(_RecoveryState(busy: true, submitted: _state.submitted));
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
      _emit(const _RecoveryState(busy: false, submitted: true));
    } catch (error) {
      if (mounted) {
        _emit(
          _RecoveryState(
            busy: false,
            submitted: _state.submitted,
            error: error.toString().replaceFirst('Exception: ', ''),
          ),
        );
      }
    }
  }

  void _goToLogin() {
    Navigator.of(context).pushReplacementNamed(_loginRoute);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_RecoveryState>(
      stream: _updates.stream,
      initialData: _state,
      builder: (context, snapshot) => _buildScaffold(
        context,
        snapshot.requireData,
      ),
    );
  }

  Widget _buildScaffold(BuildContext context, _RecoveryState state) {
    final invalidLink = widget.isReset && (widget.token?.isEmpty ?? true);
    final title = switch ((state.submitted, widget.isReset, invalidLink)) {
      (true, true, _) => 'Password updated',
      (true, false, _) => 'Check your email',
      (_, _, true) => 'Reset link unavailable',
      (_, true, _) => 'Set a new password',
      _ => 'Reset your password',
    };
    final description = switch ((state.submitted, widget.isReset, invalidLink)) {
      (true, true, _) => 'Sign in with your new password.',
      (true, false, _) =>
        'If this email is registered in this portal, you’ll receive a reset link. Check your inbox and spam folder. The link expires in 30 minutes.',
      (_, _, true) =>
        'Open the link in your reset email or request a new one.',
      (_, true, _) => 'Choose a new password for your account.',
      _ =>
        'Enter your account email and we’ll send you a secure reset link.',
    };
    final statusIcon = switch ((state.submitted, widget.isReset, invalidLink)) {
      (true, true, _) => LucideIcons.circleCheck,
      (true, false, _) => LucideIcons.mailCheck,
      (_, _, true) => LucideIcons.triangleAlert,
      _ => LucideIcons.keyRound,
    };
    final iconColor = switch ((state.submitted, invalidLink)) {
      (true, _) => AtkPalette.success,
      (_, true) => AtkPalette.warning,
      _ => _portalAccent,
    };

    return Scaffold(
      backgroundColor: AtkPalette.canvas,
      body: SafeArea(
        child: Stack(
          children: [
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 76, 20, 28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AtkPalette.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AtkPalette.outline),
                      boxShadow: AtkPalette.elevatedShadow(_portalAccent),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(23),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            height: 4,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [_portalAccent, AtkPalette.cyan],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    AtkIconBadge(
                                      icon: statusIcon,
                                      color: iconColor,
                                      size: 46,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: AtkPillBadge(
                                        label: _portalLabel,
                                        color: _portalAccent,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 10),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    description,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 14,
                                      color: AtkPalette.muted,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                                if (state.submitted || invalidLink) ...[
                                  const SizedBox(height: 24),
                                  if (state.submitted)
                                    FilledButton(
                                      onPressed: _goToLogin,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _portalAccent,
                                        minimumSize: const Size(
                                          double.infinity,
                                          50,
                                        ),
                                      ),
                                      child: const Text('Back to sign in'),
                                    )
                                  else
                                    FilledButton(
                                      onPressed: () => Navigator.of(context)
                                          .pushReplacementNamed(
                                            '/${widget.portal.name}/forgot-password',
                                          ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _portalAccent,
                                        minimumSize: const Size(
                                          double.infinity,
                                          50,
                                        ),
                                      ),
                                      child: const Text('Request a new link'),
                                    ),
                                  if (state.submitted && !widget.isReset) ...[
                                    const SizedBox(height: 8),
                                    TextButton(
                                      onPressed: () => _emit(
                                        const _RecoveryState(submitted: false),
                                      ),
                                      child: const Text('Use a different email'),
                                    ),
                                  ],
                                ] else ...[
                                  const SizedBox(height: 22),
                                  _buildForm(state),
                                ],
                              ],
                            ),
                          ),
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

  Widget _buildForm(_RecoveryState state) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.isReset) ...[
          TextFormField(
            controller: _password,
            enabled: !state.busy,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(
              labelText: 'New password',
              prefixIcon: AtkCopyableIcon(LucideIcons.lock, size: 18),
            ),
            validator: (value) {
              final length = value?.length ?? 0;
              return length >= 8 && length <= 128
                  ? null
                  : 'Use 8 to 128 characters.';
            },
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _confirmation,
            enabled: !state.busy,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Confirm new password',
              prefixIcon: AtkCopyableIcon(LucideIcons.shieldCheck, size: 18),
            ),
            validator: (value) => value != null && value == _password.text
                ? null
                : 'The passwords must match.',
          ),
        ] else
          TextFormField(
            controller: _email,
            enabled: !state.busy,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Account email',
              prefixIcon: AtkCopyableIcon(LucideIcons.mail, size: 18),
            ),
            validator: (value) => _emailPattern.hasMatch(value?.trim() ?? '')
                ? null
                : 'Enter a valid email address.',
          ),
        if (state.error case final message?) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AtkPalette.criticalTint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AtkPalette.criticalBorder),
            ),
            child: Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: AtkCopyableIcon(
                      LucideIcons.circleAlert,
                      size: 16,
                      color: AtkPalette.critical,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      message,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AtkPalette.critical,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.isReset)
            TextButton(
              onPressed: state.busy
                  ? null
                  : () => Navigator.of(context).pushReplacementNamed(
                      '/${widget.portal.name}/forgot-password',
                    ),
              child: const Text('Request a new link'),
            ),
        ],
        const SizedBox(height: 22),
        FilledButton(
          onPressed: state.busy ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: _portalAccent,
            minimumSize: const Size(double.infinity, 52),
          ),
          child: state.busy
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
