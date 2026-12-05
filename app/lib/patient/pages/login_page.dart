import 'package:atk/common/widgets/atk_portal_art.dart';
import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/patient/widgets/responsive_action.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:atk/patient/bloc/login_cubit.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:atk/patient/services/api_client.dart';

import '../../common/widgets/novtek_brand_widgets.dart';
import '../../common/widgets/lottie_progress_widgets.dart';

/// Patient email and password sign-in with OTP-verified registration.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const _teal = AtkPalette.brand; // Brand Electric Indigo
  static const _slate = AtkPalette.ink; // Dark Slate 900
  static const _ink = AtkPalette.ink;
  static const _muted = AtkPalette.muted;
  static const _border = AtkPalette.fieldOutline;
  static const _danger = Color(0xFFE11D48);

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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _restoreSession();
    });
  }

  Future<void> _restoreSession() async {
    try {
      final route = await ApiClient.resolveAuthenticatedRoute();
      if (!mounted || route == null) return;
      final email = await ApiClient.savedEmail();
      if (!mounted) return;
      Navigator.pushNamedAndRemoveUntil(
        context,
        route,
        (_) => false,
        arguments: email,
      );
    } catch (_) {}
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

  // ---------- Validation ----------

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

  // ---------- Actions ----------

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

  // ---------- UI ----------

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
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 450;
            return Column(
              children: [
                if (constraints.maxHeight >= 150)
                  SizedBox(
                    height: compact
                        ? 56
                        : (constraints.maxHeight * 0.24).clamp(112.0, 200.0),
                    child: Padding(
                      padding: compact
                          ? const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 6,
                            )
                          : const EdgeInsets.fromLTRB(24, 8, 24, 10),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SizedBox(
                                width: 44,
                                height: 44,
                                child: BackNavigationButton(
                                  fallbackRoute: '/login',
                                  onDark: true,
                                  enabled: !state.loading,
                                ),
                              ),
                              Flexible(
                                child: TextButton(
                                  onPressed: state.loading
                                      ? null
                                      : () => Navigator.of(context)
                                          .pushReplacementNamed('/login'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    minimumSize: Size.zero,
                                    maximumSize: const Size(double.infinity, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    'Choose a portal',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (!compact) const Spacer(),
                          if (!compact)
                            Container(
                              width: 60,
                              height: 60,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: const Center(
                                child: NovtekLogoIcon(size: 40),
                              ),
                            ),
                          if (!compact) const Spacer(),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: AtkPalette.canvas,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(15),
                      ),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
                      child: ResponsiveContent(
                        maxWidth: 600,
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
                              const Text(
                                'Hello',
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Continue your journey to wellness',
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 1.4,
                                  color: _muted,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              const Center(
                                child: AtkPortalArt(
                                  illustration: AtkPortalIllustration.patient,
                                ),
                              ),
                              const SizedBox(height: 18),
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
                                onChanged: (_) =>
                                    context.read<LoginCubit>().clearError(),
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
                                key: const ValueKey('patient_password_field'),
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
                                onFieldSubmitted: state.isRegisterMode || state.loading
                                    ? null
                                    : (_) => _signIn(),
                                onChanged: (_) =>
                                    context.read<LoginCubit>().clearError(),
                                decoration: _fieldDecoration(
                                  state.isRegisterMode
                                      ? 'Create Password'
                                      : 'Enter Password',
                                  icon: LucideIcons.lockKeyhole,
                                  suffixIcon: IconButton(
                                    onPressed: () => context
                                        .read<LoginCubit>()
                                        .togglePasswordVisibility(),
                                    icon: Icon(
                                      state.obscurePassword
                                          ? LucideIcons.eyeOff
                                          : LucideIcons.eye,
                                      color: _muted,
                                    ),
                                  ),
                                ),
                                validator: (v) => _validatePassword(
                                  v,
                                  isRegisterMode: state.isRegisterMode,
                                ),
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
                                  onChanged: (_) =>
                                      context.read<LoginCubit>().clearError(),
                                  decoration: _fieldDecoration(
                                    'Confirm Password',
                                    icon: LucideIcons.lockKeyhole,
                                    suffixIcon: IconButton(
                                      onPressed: () => context
                                          .read<LoginCubit>()
                                          .toggleConfirmPasswordVisibility(),
                                      icon: Icon(
                                        state.obscureConfirmPassword
                                            ? LucideIcons.eyeOff
                                            : LucideIcons.eye,
                                        color: _muted,
                                      ),
                                    ),
                                  ),
                                  validator: _validateConfirmPassword,
                                ),
                                const SizedBox(height: 14),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        key: const ValueKey('patient_otp_field'),
                                        controller: _otpController,
                                        focusNode: _otpFocusNode,
                                        enabled: !state.loading,
                                        keyboardType: TextInputType.number,
                                        maxLength: 6,
                                        textInputAction: TextInputAction.done,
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
                                        decoration: _fieldDecoration(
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
                                        maxWidth: 122,
                                        minHeight: 56,
                                      ),
                                      child: SizedBox(
                                        height: 56,
                                        child: OutlinedButton(
                                          key: const ValueKey(
                                            'patient_send_otp_button',
                                          ),
                                          onPressed:
                                              state.loading || state.seconds > 0
                                                  ? null
                                                  : _sendOtp,
                                          style: OutlinedButton.styleFrom(
                                            foregroundColor: _teal,
                                            overlayColor: Colors.transparent,
                                            side: const BorderSide(
                                              color: _teal,
                                              width: 1.5,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(15),
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                            ),
                                          ),
                                          child: state.sendingOtp
                                              ? const LottieLoadingIndicator(
                                                  size: 22,
                                                  color: _teal,
                                                  semanticsLabel: 'Sending OTP',
                                                )
                                              : FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  state.seconds > 0
                                                      ? 'Resend (${state.seconds}s)'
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
                                if (state.otpSent) ...[
                                  const SizedBox(height: 8),
                                  const Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Verification code sent. Valid for 10 minutes.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: _muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ],

                              if (state.error != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  state.error ?? "",
                                  style: const TextStyle(
                                    color: _danger,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],

                              const SizedBox(height: 28),
                              ResponsiveAction(
                                height: 56,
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
                                      borderRadius: BorderRadius.circular(15),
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
                                            fontSize: 16,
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
                              const SizedBox(height: 12),
                              const FlaticonCredit(),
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
    );
  }

  InputDecoration _fieldDecoration(
    String hint, {
    IconData icon = LucideIcons.mail,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      prefixIcon: Icon(icon, color: _muted),
      suffixIcon: suffixIcon,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _border, width: 1.5),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _border, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _teal, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _danger, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: const BorderSide(color: _danger, width: 2),
      ),
    );
  }
}
