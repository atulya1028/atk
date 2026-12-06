import 'dart:async';

import 'package:atk/common/widgets/forgot_password_button.dart';
import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/widgets/atk_portal_art.dart';
import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';

import '../common/widgets/novtek_brand_widgets.dart';
import '../common/widgets/lottie_progress_widgets.dart';
import '../patient/widgets/responsive_action.dart';
import '../patient/widgets/responsive_content.dart';
import 'doctor_service.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

class DoctorLoginPage extends StatefulWidget {
  const DoctorLoginPage({super.key});

  @override
  State<DoctorLoginPage> createState() => _DoctorLoginPageState();
}

typedef _DoctorLoginState = ({
  bool isRegisterMode,
  bool isOtpSent,
  bool isLoading,
  bool isSendingOtp,
  bool obscurePassword,
  bool obscureConfirmPassword,
  int secondsRemaining,
});

class _DoctorLoginPageState extends State<DoctorLoginPage> {
  final _updates = StreamController<_DoctorLoginState>();

  _DoctorLoginState get _currentState => (
    isRegisterMode: _isRegisterMode,
    isOtpSent: _isOtpSent,
    isLoading: _isLoading,
    isSendingOtp: _isSendingOtp,
    obscurePassword: _obscurePassword,
    obscureConfirmPassword: _obscureConfirmPassword,
    secondsRemaining: _secondsRemaining,
  );

  void _updateState(VoidCallback update) {
    if (!mounted) return;
    update();
    _updates.add(_currentState);
  }

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();

  bool _isRegisterMode = false;
  bool _isOtpSent = false;
  bool _isLoading = false;
  bool _isSendingOtp = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  Timer? _resendTimer;
  int _secondsRemaining = 0;

  static const Color _primaryColor = AtkPalette.brand;
  static const Color _inkColor = AtkPalette.ink;
  static const Color _mutedColor = AtkPalette.muted;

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

  String? _validateEmail(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Enter your doctor email address';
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

  void _showErrorSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Future<void> _sendOtp() async {
    if (_isLoading || _secondsRemaining > 0) return;
    final emailError = _validateEmail(_emailController.text);
    if (emailError != null) {
      _showErrorSnack(emailError);
      return;
    }
    _updateState(() {
      _isLoading = true;
      _isSendingOtp = true;
    });

    try {
      final email = _emailController.text.trim().toLowerCase();
      final result = await DoctorService.sendOtp(email, purpose: 'register');
      if (!mounted) return;

      final serverMessage =
          result['message'] as String? ?? 'Verification code sent.';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const AtkCopyableIcon(
                LucideIcons.mailCheck,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  serverMessage,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: _primaryColor,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );

      _updateState(() => _isOtpSent = true);
      _startResendTimer();
      _otpFocusNode.requestFocus();
    } catch (e) {
      _showErrorSnack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      _updateState(() {
        _isLoading = false;
        _isSendingOtp = false;
      });
    }
  }

  void _handleAuthSuccess(Map<String, dynamic> result, String email) {
    final isProfileComplete = result['isProfileComplete'] as bool? ?? false;
    final user = result['user'] as Map<String, dynamic>? ?? {};
    final doctorData = {
      'id': user['id'],
      'email': user['email'] ?? email,
      'name': email.split('@')[0],
    };

    if (!isProfileComplete) {
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/doctor-setup',
        (_) => false,
        arguments: <String, dynamic>{
          'email': email,
          'doctorId': user['id']?.toString(),
        },
      );
    } else {
      Navigator.of(context).pushNamedAndRemoveUntil(
        '/doctor-dashboard',
        (_) => false,
        arguments: doctorData,
      );
    }
  }

  Future<void> _signIn() async {
    if (_isLoading || !(_formKey.currentState?.validate() ?? false)) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    _updateState(() => _isLoading = true);

    try {
      final result = await DoctorService.loginWithPassword(email, password);
      if (!mounted) return;
      _handleAuthSuccess(result, email);
    } catch (e) {
      _showErrorSnack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) _updateState(() => _isLoading = false);
    }
  }

  Future<void> _register() async {
    if (_isLoading || !(_formKey.currentState?.validate() ?? false)) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final otp = _otpController.text.trim();

    _updateState(() => _isLoading = true);

    try {
      final result = await DoctorService.registerWithOtp(
        email: email,
        password: password,
        otp: otp,
      );
      if (!mounted) return;
      _handleAuthSuccess(result, email);
    } catch (e) {
      _showErrorSnack(e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) _updateState(() => _isLoading = false);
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
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_DoctorLoginState>(
      stream: _updates.stream,
      initialData: _currentState,
      builder: (context, snapshot) =>
          _buildLogin(context, snapshot.requireData),
    );
  }

  Widget _buildLogin(BuildContext context, _DoctorLoginState state) {
    return Scaffold(
      backgroundColor: _inkColor,
      body: Container(
        decoration: const BoxDecoration(gradient: AtkPalette.doctorHeroGradient),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, viewport) {
              final compact = viewport.maxHeight < 450;
              final wide = viewport.maxWidth >= 768;
              return Column(
                children: [
                  if (viewport.maxHeight >= 150)
                    SizedBox(
                      height: compact
                          ? 72
                          : (viewport.maxHeight * 0.23).clamp(124.0, 196.0),
                      child: _buildHeader(
                        compact,
                        viewport.maxWidth >= 420,
                        state.isLoading,
                      ),
                    ),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AtkPalette.canvas,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 24,
                            offset: const Offset(0, -6),
                          ),
                        ],
                      ),
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          24,
                          wide ? 28 : 22,
                          24,
                          24,
                        ),
                        child: ResponsiveContent(
                          maxWidth: 540,
                          child: Container(
                            padding: wide
                                ? const EdgeInsets.all(32)
                                : EdgeInsets.zero,
                            decoration: wide
                                ? BoxDecoration(
                                    color: AtkPalette.surface,
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: AtkPalette.outline,
                                    ),
                                    boxShadow: AtkPalette.cardShadow(),
                                  )
                                : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (viewport.maxHeight < 150)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: BackNavigationButton(
                                      fallbackRoute: '/login',
                                      enabled: !state.isLoading,
                                    ),
                                  ),
                                _buildForm(state),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(bool compact, bool showBadge, bool isLoading) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Center(
          child: compact
              ? const NovtekLogoIcon(size: 36, isDark: true)
              : Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: const NovtekLogoIcon(size: 46, isDark: true),
                ),
        ),
        Positioned(
          top: 20,
          left: 20,
          child: BackNavigationButton(
            fallbackRoute: '/login',
            onDark: true,
            enabled: !isLoading,
          ),
        ),
        if (!compact && showBadge)
          const Positioned(
            top: 26,
            right: 20,
            child: AtkPillBadge(
              icon: LucideIcons.stethoscope,
              label: 'CLINICAL PORTAL',
              onDark: true,
            ),
          ),
      ],
    );
  }

  InputDecoration _fieldDecoration(
    String label,
    String hint,
    IconData icon, {
    Widget? suffixIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AtkPalette.fieldOutline, width: 1.3),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: AtkCopyableIcon(icon, size: 19, color: _mutedColor),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AtkPalette.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _primaryColor, width: 1.8),
      ),
      errorMaxLines: 3,
    );
  }

  Widget _buildForm(_DoctorLoginState state) {
    return AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(
              child: AtkPortalArt(
                illustration: AtkPortalIllustration.doctor,
                size: 58,
                backgroundColor: AtkPalette.brandTint,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              state.isRegisterMode ? 'Doctor Register' : 'Doctor Login',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                color: _inkColor,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              state.isRegisterMode
                  ? 'Register with your email, password, and OTP verification.'
                  : 'Sign in with your doctor email and password.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Inter',
                color: _mutedColor,
                fontSize: 14.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 26),
            TextFormField(
              key: const ValueKey('doctor_email_field'),
              controller: _emailController,
              readOnly: state.isLoading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'\s')),
                TextInputFormatter.withFunction(
                  (_, value) => value.copyWith(text: value.text.toLowerCase()),
                ),
              ],
              decoration: _fieldDecoration(
                'Doctor email address',
                'doctor@hospital.org',
                LucideIcons.mail,
              ),
              validator: _validateEmail,
            ),
            const SizedBox(height: 14),
            TextFormField(
              key: const ValueKey('doctor_password_field'),
              controller: _passwordController,
              readOnly: state.isLoading,
              obscureText: state.obscurePassword,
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
                state.isRegisterMode ? 'Create password' : 'Password',
                state.isRegisterMode
                    ? 'At least 8 characters'
                    : 'Enter your password',
                LucideIcons.lockKeyhole,
                suffixIcon: IconButton(
                  onPressed: () => _updateState(
                    () => _obscurePassword = !_obscurePassword,
                  ),
                  icon: AtkCopyableIcon(
                    state.obscurePassword
                        ? LucideIcons.eyeOff
                        : LucideIcons.eye,
                    color: _mutedColor,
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
            if (!state.isRegisterMode)
              ForgotPasswordButton(
                portal: PortalScope.doctor,
                emailController: _emailController,
                enabled: !state.isLoading,
              ),
            if (state.isRegisterMode) ...[
              const SizedBox(height: 14),
              TextFormField(
                key: const ValueKey('doctor_confirm_password_field'),
                controller: _confirmPasswordController,
                readOnly: state.isLoading,
                obscureText: state.obscureConfirmPassword,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                autovalidateMode: AutovalidateMode.onUserInteraction,
                decoration: _fieldDecoration(
                  'Confirm password',
                  'Re-enter your password',
                  LucideIcons.lockKeyhole,
                  suffixIcon: IconButton(
                    onPressed: () => _updateState(
                      () => _obscureConfirmPassword = !_obscureConfirmPassword,
                    ),
                    icon: AtkCopyableIcon(
                      state.obscureConfirmPassword
                          ? LucideIcons.eyeOff
                          : LucideIcons.eye,
                      color: _mutedColor,
                    ),
                  ),
                ),
                validator: (value) {
                  final confirm = value ?? '';
                  if (confirm.isEmpty) return 'Confirm your password';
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
                      key: const ValueKey('doctor_otp_field'),
                      controller: _otpController,
                      focusNode: _otpFocusNode,
                      readOnly: state.isLoading,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      autovalidateMode: AutovalidateMode.onUserInteraction,
                      onFieldSubmitted: (_) => _register(),
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      decoration: _fieldDecoration(
                        'OTP code',
                        '6 digits',
                        LucideIcons.shieldCheck,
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
                      minHeight: 56,
                    ),
                    child: SizedBox(
                      height: 56,
                      child: OutlinedButton(
                        key: const ValueKey('doctor_send_otp_button'),
                        onPressed:
                            state.isLoading || state.secondsRemaining > 0
                                ? null
                                : _sendOtp,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AtkPalette.brandTint,
                          foregroundColor: _primaryColor,
                          overlayColor: Colors.transparent,
                          side: BorderSide(
                            color: _primaryColor.withValues(alpha: 0.45),
                            width: 1.4,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: state.isSendingOtp
                            ? const LottieLoadingIndicator(
                                size: 22,
                                color: _primaryColor,
                                semanticsLabel: 'Sending OTP',
                              )
                            : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                state.secondsRemaining > 0
                                    ? 'Resend (${state.secondsRemaining}s)'
                                    : 'Send OTP',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                      ),
                    ),
                  ),
                ],
              ),
              if (state.isOtpSent) ...[
                const SizedBox(height: 8),
                const Text(
                  'Verification codes expire in 10 minutes.',
                  style: TextStyle(color: _mutedColor, fontSize: 12),
                ),
              ],
            ],
            const SizedBox(height: 28),
            ResponsiveAction(
              child: FilledButton(
                key: const ValueKey('doctor_auth_submit_button'),
                onPressed: state.isLoading
                    ? null
                    : (state.isRegisterMode ? _register : _signIn),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                  overlayColor: Colors.transparent,
                  minimumSize: const Size(0, 56),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                child: state.isLoading && !state.isSendingOtp
                    ? const LottieLoadingIndicator(
                        size: 24,
                        color: Colors.white,
                        semanticsLabel: 'Please wait',
                      )
                    : Text(
                        state.isRegisterMode ? 'Register' : 'Sign in',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: TextButton(
                key: const ValueKey('doctor_toggle_auth_mode_button'),
                onPressed: state.isLoading ? null : _toggleAuthMode,
                child: Text(
                  state.isRegisterMode
                      ? 'Already a user? Sign in'
                      : "Don't have an account? Register",
                  style: const TextStyle(
                    color: _primaryColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
