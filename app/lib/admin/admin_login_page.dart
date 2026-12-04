import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../common/widgets/lottie_progress_widgets.dart';
import 'admin_service.dart';

class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key, this.initialRegisterMode = false});

  final bool initialRegisterMode;

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

typedef _AdminLoginState = ({
  bool isRegisterMode,
  bool isOtpSent,
  bool loading,
  bool obscurePassword,
  bool obscureConfirmPassword,
  int secondsRemaining,
  String? error,
  String? infoMessage,
});

class _AdminLoginPageState extends State<AdminLoginPage> {
  final _updates = StreamController<_AdminLoginState>();

  _AdminLoginState get _currentState => (
    isRegisterMode: _isRegisterMode,
    isOtpSent: _isOtpSent,
    loading: _loading,
    obscurePassword: _obscurePassword,
    obscureConfirmPassword: _obscureConfirmPassword,
    secondsRemaining: _secondsRemaining,
    error: _error,
    infoMessage: _infoMessage,
  );

  void _updateState(VoidCallback update) {
    if (!mounted) return;
    update();
    _updates.add(_currentState);
  }

  static const _background = Color(0xFFF5F7F8);
  static const _ink = Color(0xFF0F172A);
  static const _muted = Color(0xFF64748B);
  static const _purple = Color(0xFF4F35F3);

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();

  late bool _isRegisterMode = widget.initialRegisterMode;
  bool _isOtpSent = false;
  bool _loading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  Timer? _resendTimer;
  int _secondsRemaining = 0;
  String? _error;
  String? _infoMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreSession();
    });
  }

  Future<void> _restoreSession() async {
    try {
      final signedIn = await AdminService.isLoggedIn();
      if (mounted && signedIn && !_loading) _openDashboard();
    } catch (_) {}
  }

  @override
  void dispose() {
    _updates.close();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _otpController.dispose();
    _otpFocusNode.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  void _openDashboard() => Navigator.of(
    context,
  ).pushNamedAndRemoveUntil('/admin-dashboard', (_) => false);

  String? _validateEmail(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Enter your admin email address';
    if (!RegExp(r'^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(email)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    _updateState(() => _secondsRemaining = 45);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        _updateState(() => _secondsRemaining--);
      } else {
        _resendTimer?.cancel();
      }
    });
  }

  Future<void> _sendOtp() async {
    if (_loading || _secondsRemaining > 0) return;
    final emailError = _validateEmail(_emailController.text);
    if (emailError != null) {
      _updateState(() {
        _error = emailError;
        _infoMessage = null;
      });
      return;
    }

    _updateState(() {
      _loading = true;
      _error = null;
      _infoMessage = null;
    });
    try {
      final email = _emailController.text.trim().toLowerCase();
      final result = await AdminService.sendOtp(email, purpose: 'register');
      if (!mounted) return;
      final serverMsg =
          result['message'] as String? ??
          'Verification code sent. Valid for 10 minutes.';
      _updateState(() {
        _isOtpSent = true;
        _infoMessage = serverMsg;
      });
      _startResendTimer();
      _otpFocusNode.requestFocus();
    } catch (error) {
      if (mounted) {
        _updateState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) _updateState(() => _loading = false);
    }
  }

  Future<void> _signIn() async {
    if (_loading || !(_formKey.currentState?.validate() ?? false)) return;

    _updateState(() {
      _loading = true;
      _error = null;
      _infoMessage = null;
    });
    try {
      await AdminService.loginWithPassword(
        _emailController.text.trim(),
        _passwordController.text,
      );
      if (mounted) {
        _passwordController.clear();
        _openDashboard();
      }
    } catch (error) {
      if (mounted) {
        _updateState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) _updateState(() => _loading = false);
    }
  }

  Future<void> _register() async {
    if (_loading || !(_formKey.currentState?.validate() ?? false)) return;

    _updateState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AdminService.registerWithOtp(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        otp: _otpController.text.trim(),
      );
      if (mounted) {
        _passwordController.clear();
        _confirmPasswordController.clear();
        _otpController.clear();
        _openDashboard();
      }
    } catch (error) {
      if (mounted) {
        _updateState(
          () => _error = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) _updateState(() => _loading = false);
    }
  }

  void _toggleAuthMode() {
    _resendTimer?.cancel();
    _passwordController.clear();
    _confirmPasswordController.clear();
    _otpController.clear();
    _updateState(() {
      _isRegisterMode = !_isRegisterMode;
      _isOtpSent = false;
      _obscurePassword = true;
      _obscureConfirmPassword = true;
      _secondsRemaining = 0;
      _error = null;
      _infoMessage = null;
    });
  }

  InputDecoration _fieldDecoration(
    String label,
    String hint,
    IconData icon, {
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFDDE5F0)),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      hintStyle: const TextStyle(color: Color(0xFF94A3B8)),
      prefixIcon: Icon(icon, color: _muted),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: _background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _purple, width: 2),
      ),
      errorMaxLines: 3,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_AdminLoginState>(
      stream: _updates.stream,
      initialData: _currentState,
      builder: (context, snapshot) =>
          _buildLogin(context, snapshot.requireData),
    );
  }

  Widget _buildLogin(BuildContext context, _AdminLoginState state) {
    final compact = MediaQuery.sizeOf(context).width < 480;

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.all(compact ? 22 : 36),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xFFEDF2F7)),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x18000000),
                      blurRadius: 25,
                      offset: Offset(0, 16),
                    ),
                    BoxShadow(
                      color: Color(0x12000000),
                      blurRadius: 8,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF1FF),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Icon(
                              state.isRegisterMode
                                  ? Icons.admin_panel_settings_outlined
                                  : Icons.lock_outline_rounded,
                              color: _purple,
                              size: 28,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          state.isRegisterMode
                              ? 'Admin Registration'
                              : 'Admin Portal',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 28,
                            height: 1.2,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.6,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          state.isRegisterMode
                              ? 'Create an admin account with email OTP verification'
                              : 'Sign in with your admin email and password',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF60738E),
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 26),
                        TextFormField(
                          key: const ValueKey('admin_email_field'),
                          controller: _emailController,
                          readOnly: state.loading,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.email],
                          autocorrect: false,
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          inputFormatters: [
                            FilteringTextInputFormatter.deny(RegExp(r'\s')),
                            TextInputFormatter.withFunction(
                              (_, value) =>
                                  value.copyWith(text: value.text.toLowerCase()),
                            ),
                          ],
                          decoration: _fieldDecoration(
                            'Email',
                            'admin@novtek.com',
                            Icons.mail_outline_rounded,
                          ),
                          validator: _validateEmail,
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          key: const ValueKey('admin_password_field'),
                          controller: _passwordController,
                          readOnly: state.loading,
                          obscureText: state.obscurePassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          textInputAction: state.isRegisterMode
                              ? TextInputAction.next
                              : TextInputAction.done,
                          autofillHints: [
                            state.isRegisterMode
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          onFieldSubmitted: (_) {
                            if (!state.isRegisterMode) _signIn();
                          },
                          decoration: _fieldDecoration(
                            'Password',
                            state.isRegisterMode
                                ? 'At least 8 characters'
                                : 'Enter your password',
                            Icons.lock_outline_rounded,
                            suffixIcon: IconButton(
                              onPressed: () => _updateState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                              icon: Icon(
                                state.obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                                color: _muted,
                              ),
                            ),
                          ),
                          validator: (value) {
                            final password = value ?? '';
                            if (password.isEmpty) return 'Enter your password';
                            if (state.isRegisterMode && password.length < 8) {
                              return 'Password must be at least 8 characters';
                            }
                            return null;
                          },
                        ),
                        if (state.isRegisterMode) ...[
                          const SizedBox(height: 14),
                          TextFormField(
                            key: const ValueKey('admin_confirm_password_field'),
                            controller: _confirmPasswordController,
                            readOnly: state.loading,
                            obscureText: state.obscureConfirmPassword,
                            autocorrect: false,
                            enableSuggestions: false,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.newPassword],
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            decoration: _fieldDecoration(
                              'Confirm Password',
                              'Re-enter your password',
                              Icons.lock_outline_rounded,
                              suffixIcon: IconButton(
                                onPressed: () => _updateState(
                                  () => _obscureConfirmPassword =
                                      !_obscureConfirmPassword,
                                ),
                                icon: Icon(
                                  state.obscureConfirmPassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  color: _muted,
                                ),
                              ),
                            ),
                            validator: (value) {
                              final confirm = value ?? '';
                              if (confirm.isEmpty) {
                                return 'Confirm your password';
                              }
                              if (confirm != _passwordController.text) {
                                return 'Passwords do not match';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: TextFormField(
                                  key: const ValueKey('admin_otp_field'),
                                  controller: _otpController,
                                  focusNode: _otpFocusNode,
                                  readOnly: state.loading,
                                  keyboardType: TextInputType.number,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [
                                    AutofillHints.oneTimeCode,
                                  ],
                                  autovalidateMode:
                                      AutovalidateMode.onUserInteraction,
                                  onFieldSubmitted: (_) => _register(),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(6),
                                  ],
                                  decoration: _fieldDecoration(
                                    'OTP',
                                    '6-digit code',
                                    Icons.verified_user_outlined,
                                  ).copyWith(
                                    prefixIconConstraints: const BoxConstraints(
                                      minWidth: 40,
                                      maxWidth: 40,
                                    ),
                                  ),
                                  validator: (value) {
                                    if (value?.length != 6) {
                                      return 'Enter the 6-digit OTP';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                              const SizedBox(width: 10),
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 122,
                                  minHeight: 50,
                                ),
                                child: SizedBox(
                                  height: 50,
                                  child: OutlinedButton(
                                    key: const ValueKey(
                                      'admin_send_otp_button',
                                    ),
                                    onPressed:
                                        state.loading ||
                                                state.secondsRemaining > 0
                                            ? null
                                            : _sendOtp,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _purple,
                                      overlayColor: Colors.transparent,
                                      side: const BorderSide(
                                        color: _purple,
                                        width: 1.5,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                    ),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        state.secondsRemaining > 0
                                            ? 'Resend (${state.secondsRemaining}s)'
                                            : 'Send OTP',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (state.infoMessage case final info?) ...[
                            const SizedBox(height: 8),
                            Text(
                              info,
                              style: const TextStyle(
                                color: Color(0xFF059669),
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ] else if (state.isOtpSent) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Verification code sent. Valid for 10 minutes.',
                              style: TextStyle(color: _muted, fontSize: 12),
                            ),
                          ],
                        ],
                        if (state.error case final error?) ...[
                          const SizedBox(height: 12),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              error,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),
                        ElevatedButton(
                          key: const ValueKey('admin_auth_submit_button'),
                          onPressed: state.loading
                              ? null
                              : (state.isRegisterMode ? _register : _signIn),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _purple,
                            foregroundColor: Colors.white,
                            overlayColor: Colors.transparent,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                          ),
                          child: state.loading
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const LottieLoadingIndicator(
                                      size: 20,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      state.isRegisterMode
                                          ? 'Registering…'
                                          : 'Signing in…',
                                    ),
                                  ],
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        state.isRegisterMode
                                            ? 'Register'
                                            : 'Sign in',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 16,
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: TextButton(
                            key: const ValueKey(
                              'admin_toggle_auth_mode_button',
                            ),
                            onPressed: state.loading ? null : _toggleAuthMode,
                            style: TextButton.styleFrom(
                              foregroundColor: _purple,
                              overlayColor: Colors.transparent,
                            ),
                            child: Text(
                              state.isRegisterMode
                                  ? 'Already have an account? Sign in'
                                  : "Don't have an account? Register",
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
