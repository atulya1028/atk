import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/atk_portal_art.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:atk/common/widgets/forgot_password_button.dart';
import 'package:atk/patient/bloc/login_cubit.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/widgets/responsive_action.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../../common/widgets/lottie_progress_widgets.dart';
import '../../common/widgets/novtek_brand_widgets.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

/// Patient email and password sign-in with OTP-verified registration.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const _teal = AtkPalette.brand;
  static const _slate = AtkPalette.ink;
  static const _ink = AtkPalette.ink;
  static const _muted = AtkPalette.muted;
  static const _border = AtkPalette.fieldOutline;
  static const _danger = AtkPalette.critical;

  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    ApiClient.loadSavedBaseUrl();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return 'Please enter your email address';
    if (!RegExp(r'^[^\s@A-Z]+@[^\s@A-Z]+\.[^\s@A-Z]+$').hasMatch(email)) {
      return 'Enter a valid lowercase email address';
    }
    return null;
  }

  String? _validatePassword(String? value, {required bool isRegisterMode}) {
    final password = value ?? '';
    if (password.isEmpty) return 'Please enter your password';
    if (isRegisterMode && password.length < 8) {
      return 'Password must be at least 8 characters';
    }
    return null;
  }

  String? _validateConfirmPassword(String? value) {
    final confirm = value ?? '';
    if (confirm.isEmpty) return 'Please confirm your password';
    if (confirm != _password.text) return 'Passwords do not match';
    return null;
  }

  String? _validateOtp(String? value) {
    final code = (value ?? '').trim();
    if (code.isEmpty) return 'Please enter the 6-digit OTP';
    if (code.length != 6) return 'OTP must be 6 digits';
    return null;
  }

  Future<void> _sendOtp() async {
    final cubit = context.read<LoginCubit>();
    cubit.clearError();
    final emailError = _validateEmail(_email.text);
    if (emailError != null) {
      cubit.showError(emailError);
      return;
    }
    try {
      await cubit.sendCode(_email.text.trim(), purpose: 'register');
      if (mounted && cubit.state.otpSent) {
        _otpFocusNode.requestFocus();
      }
    } catch (_) {}
  }

  Future<void> _signIn() async {
    final cubit = context.read<LoginCubit>();
    cubit.clearError();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    try {
      await cubit.signIn(_email.text.trim(), _password.text);
    } catch (_) {}
  }

  Future<void> _register() async {
    final cubit = context.read<LoginCubit>();
    cubit.clearError();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    try {
      await cubit.register(
        email: _email.text.trim(),
        password: _password.text,
        otp: _otpController.text.trim(),
      );
    } catch (_) {}
  }

  void _toggleAuthMode() {
    _password.clear();
    _confirmPassword.clear();
    _otpController.clear();
    context.read<LoginCubit>().toggleAuthMode();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.select((LoginCubit cubit) => cubit);
    return BlocListener<LoginCubit, LoginState>(
      listener: (context, state) {
        final profileComplete = state.profileComplete;
        if (profileComplete != null) {
          Navigator.pushNamedAndRemoveUntil(
            context,
            profileComplete ? '/home' : '/profile-setup',
            (_) => false,
            arguments: _email.text.trim(),
          );
        }
      },
      child: StreamBuilder<LoginState>(
        key: ObjectKey(cubit),
        stream: cubit.stream,
        initialData: cubit.state,
        builder: (context, snapshot) {
          final state = snapshot.requireData;
          final isFirst = ModalRoute.isFirstOf(context) ?? true;
          return PopScope<Object?>(
            canPop: !isFirst,
            onPopInvokedWithResult: (didPop, result) {
              if (!didPop && isFirst) {
                Navigator.of(context).pushReplacementNamed('/login');
              }
            },
            child: _buildLogin(context, state),
          );
        },
      ),
    );
  }

  Widget _buildLogin(BuildContext context, LoginState state) {
    return Scaffold(
      backgroundColor: _slate,
      body: Container(
        decoration: const BoxDecoration(
          gradient: AtkPalette.patientHeroGradient,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 450;
              final wide = constraints.maxWidth >= 768;
              return Column(
                children: [
                  if (constraints.maxHeight >= 150)
                    SizedBox(
                      height: compact
                          ? 76
                          : (constraints.maxHeight * 0.22).clamp(132.0, 192.0),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Center(
                            child: compact
                                ? const NovtekLogoIcon(size: 36, isDark: true)
                                : Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.10,
                                      ),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.18,
                                        ),
                                      ),
                                    ),
                                    child: const NovtekLogoIcon(
                                      size: 42,
                                      isDark: true,
                                    ),
                                  ),
                          ),
                          Positioned(
                            top: 20,
                            left: 20,
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: BackNavigationButton(
                                fallbackRoute: '/login',
                                onDark: true,
                                enabled: !state.loading,
                              ),
                            ),
                          ),
                          if (!compact && constraints.maxWidth >= 420)
                            const Positioned(
                              top: 26,
                              right: 20,
                              child: AtkPillBadge(
                                icon: LucideIcons.heartPulse,
                                label: 'PATIENT PORTAL',
                                onDark: true,
                              ),
                            ),
                        ],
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
                          maxWidth: 520,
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
                            child: Form(
                              key: _formKey,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (constraints.maxHeight < 150)
                                    Align(
                                      alignment: Alignment.centerLeft,
                                      child: BackNavigationButton(
                                        fallbackRoute: '/login',
                                        enabled: !state.loading,
                                      ),
                                    ),
                                  const Center(
                                    child: AtkPortalArt(
                                      illustration:
                                          AtkPortalIllustration.patient,
                                      size: 58,
                                      backgroundColor: AtkPalette.clinicalTint,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const Text(
                                    'Hello',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                      color: _ink,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Continue your journey to wellness',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 14.5,
                                      height: 1.45,
                                      color: _muted,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 22),
                                  TextFormField(
                                    key: const ValueKey('patient_email_field'),
                                    maxLength: 50,
                                    controller: _email,
                                    enabled: !state.loading,
                                    keyboardType: TextInputType.emailAddress,
                                    autofillHints: const [AutofillHints.email],
                                    autovalidateMode:
                                        AutovalidateMode.onUserInteraction,
                                    textInputAction: TextInputAction.next,
                                    onChanged: (_) => context
                                        .read<LoginCubit>()
                                        .clearError(),
                                    decoration: _fieldDecoration('Enter Email'),
                                    inputFormatters: [
                                      FilteringTextInputFormatter.deny(
                                        RegExp(r'\s'),
                                      ),
                                      TextInputFormatter.withFunction((
                                        oldValue,
                                        newValue,
                                      ) {
                                        return newValue.copyWith(
                                          text: newValue.text.toLowerCase(),
                                        );
                                      }),
                                    ],
                                    validator: _validateEmail,
                                  ),
                                  const SizedBox(height: 14),
                                  TextFormField(
                                    key: const ValueKey(
                                      'patient_password_field',
                                    ),
                                    controller: _password,
                                    enabled: !state.loading,
                                    obscureText: state.obscurePassword,
                                    autofillHints: [
                                      state.isRegisterMode
                                          ? AutofillHints.newPassword
                                          : AutofillHints.password,
                                    ],
                                    autovalidateMode:
                                        AutovalidateMode.onUserInteraction,
                                    textInputAction: state.isRegisterMode
                                        ? TextInputAction.next
                                        : TextInputAction.done,
                                    onFieldSubmitted:
                                        state.isRegisterMode || state.loading
                                        ? null
                                        : (_) => _signIn(),
                                    onChanged: (_) => context
                                        .read<LoginCubit>()
                                        .clearError(),
                                    decoration: _fieldDecoration(
                                      state.isRegisterMode
                                          ? 'Create Password'
                                          : 'Enter Password',
                                      icon: LucideIcons.lockKeyhole,
                                      suffixIcon: IconButton(
                                        onPressed: () => context
                                            .read<LoginCubit>()
                                            .togglePasswordVisibility(),
                                        icon: AtkCopyableIcon(
                                          state.obscurePassword
                                              ? LucideIcons.eyeOff
                                              : LucideIcons.eye,
                                          size: 19,
                                          color: _muted,
                                        ),
                                      ),
                                    ),
                                    validator: (v) => _validatePassword(
                                      v,
                                      isRegisterMode: state.isRegisterMode,
                                    ),
                                  ),
                                  if (!state.isRegisterMode)
                                    ForgotPasswordButton(
                                      portal: PortalScope.patient,
                                      emailController: _email,
                                      enabled: !state.loading,
                                    ),
                                  if (state.isRegisterMode) ...[
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      key: const ValueKey(
                                        'patient_confirm_password_field',
                                      ),
                                      controller: _confirmPassword,
                                      enabled: !state.loading,
                                      obscureText: state.obscureConfirmPassword,
                                      autofillHints: const [
                                        AutofillHints.newPassword,
                                      ],
                                      autovalidateMode:
                                          AutovalidateMode.onUserInteraction,
                                      textInputAction: TextInputAction.next,
                                      onChanged: (_) => context
                                          .read<LoginCubit>()
                                          .clearError(),
                                      decoration: _fieldDecoration(
                                        'Confirm Password',
                                        icon: LucideIcons.lockKeyhole,
                                        suffixIcon: IconButton(
                                          onPressed: () => context
                                              .read<LoginCubit>()
                                              .toggleConfirmPasswordVisibility(),
                                          icon: AtkCopyableIcon(
                                            state.obscureConfirmPassword
                                                ? LucideIcons.eyeOff
                                                : LucideIcons.eye,
                                            size: 19,
                                            color: _muted,
                                          ),
                                        ),
                                      ),
                                      validator: _validateConfirmPassword,
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: TextFormField(
                                            key: const ValueKey(
                                              'patient_otp_field',
                                            ),
                                            controller: _otpController,
                                            focusNode: _otpFocusNode,
                                            enabled: !state.loading,
                                            keyboardType: TextInputType.number,
                                            maxLength: 6,
                                            textInputAction:
                                                TextInputAction.done,
                                            onFieldSubmitted: state.loading
                                                ? null
                                                : (_) => _register(),
                                            onChanged: (_) => context
                                                .read<LoginCubit>()
                                                .clearError(),
                                            inputFormatters: [
                                              FilteringTextInputFormatter
                                                  .digitsOnly,
                                            ],
                                            decoration:
                                                _fieldDecoration(
                                                  'Enter OTP',
                                                  icon: LucideIcons.shieldCheck,
                                                ).copyWith(
                                                  counterText: '',
                                                  prefixIconConstraints:
                                                      const BoxConstraints(
                                                        minWidth: 40,
                                                        maxWidth: 40,
                                                      ),
                                                ),
                                            validator: _validateOtp,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 124,
                                            minHeight: 54,
                                          ),
                                          child: SizedBox(
                                            height: 54,
                                            child: OutlinedButton(
                                              key: const ValueKey(
                                                'patient_send_otp_button',
                                              ),
                                              onPressed:
                                                  state.loading ||
                                                      state.seconds > 0
                                                  ? null
                                                  : _sendOtp,
                                              style: OutlinedButton.styleFrom(
                                                backgroundColor:
                                                    AtkPalette.brandTint,
                                                foregroundColor: _teal,
                                                overlayColor:
                                                    Colors.transparent,
                                                side: BorderSide(
                                                  color: _teal.withValues(
                                                    alpha: 0.45,
                                                  ),
                                                  width: 1.4,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                    ),
                                              ),
                                              child: state.sendingOtp
                                                  ? const LottieLoadingIndicator(
                                                      size: 22,
                                                      color: _teal,
                                                      semanticsLabel:
                                                          'Sending OTP',
                                                    )
                                                  : FittedBox(
                                                      fit: BoxFit.scaleDown,
                                                      child: Text(
                                                        state.seconds > 0
                                                            ? 'Resend (${state.seconds}s)'
                                                            : 'Send OTP',
                                                        style: const TextStyle(
                                                          fontFamily: 'Inter',
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (state.otpSent) ...[
                                      const SizedBox(height: 10),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 9,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AtkPalette.successTint,
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          border: Border.all(
                                            color: AtkPalette.successBorder,
                                          ),
                                        ),
                                        child: const Row(
                                          children: [
                                            AtkCopyableIcon(
                                              LucideIcons.circleCheck,
                                              size: 15,
                                              color: AtkPalette.success,
                                            ),
                                            SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                'Verification code sent. Valid for 10 minutes.',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: AtkPalette.clinicalDark,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                  if (state.error != null) ...[
                                    const SizedBox(height: 12),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AtkPalette.criticalTint,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: AtkPalette.criticalBorder,
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Padding(
                                            padding: EdgeInsets.only(top: 1),
                                            child: AtkCopyableIcon(
                                              LucideIcons.circleAlert,
                                              size: 16,
                                              color: _danger,
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              state.error ?? '',
                                              style: const TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 13,
                                                color: _danger,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 24),
                                  ResponsiveAction(
                                    height: 54,
                                    child: FilledButton(
                                      key: const ValueKey(
                                        'patient_auth_submit_button',
                                      ),
                                      onPressed: state.loading
                                          ? null
                                          : (state.isRegisterMode
                                                ? _register
                                                : _signIn),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: _teal,
                                        overlayColor: Colors.transparent,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      child: state.loading && !state.sendingOtp
                                          ? const LottieLoadingIndicator(
                                              size: 24,
                                              color: Colors.white,
                                              semanticsLabel: 'Please wait',
                                            )
                                          : Text(
                                              state.isRegisterMode
                                                  ? 'Register'
                                                  : 'Sign in',
                                              style: const TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  Center(
                                    child: TextButton(
                                      key: const ValueKey(
                                        'patient_toggle_auth_mode_button',
                                      ),
                                      onPressed: state.loading
                                          ? null
                                          : _toggleAuthMode,
                                      child: Text.rich(
                                        TextSpan(
                                          text: state.isRegisterMode
                                              ? 'Already a user? '
                                              : "Don't have an account? ",
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 14,
                                            color: _muted,
                                          ),
                                          children: [
                                            TextSpan(
                                              text: state.isRegisterMode
                                                  ? 'Sign in'
                                                  : 'Register',
                                              style: const TextStyle(
                                                color: _teal,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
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
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration(
    String hint, {
    IconData icon = LucideIcons.mail,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      prefixIcon: AtkCopyableIcon(icon, size: 19, color: _muted),
      suffixIcon: suffixIcon,
      hintText: hint,
      filled: true,
      fillColor: AtkPalette.surface,
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _border, width: 1.3),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _border, width: 1.3),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _teal, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _danger, width: 1.4),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _danger, width: 1.8),
      ),
    );
  }
}
