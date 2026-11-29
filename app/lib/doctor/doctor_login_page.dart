import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../common/widgets/novtek_brand_widgets.dart';
import '../patient/widgets/responsive_action.dart';
import '../patient/widgets/responsive_content.dart';
import 'doctor_dashboard_page.dart';
import 'doctor_profile_setup_page.dart';
import 'doctor_service.dart';

class DoctorLoginPage extends StatefulWidget {
  const DoctorLoginPage({super.key});

  @override
  State<DoctorLoginPage> createState() => _DoctorLoginPageState();
}

typedef _DoctorLoginState = ({
  bool isOtpSent,
  bool isLoading,
  bool isRegisteredEmail,
  int secondsRemaining,
});

class _DoctorLoginPageState extends State<DoctorLoginPage> {
  final _updates = StreamController<_DoctorLoginState>();

  _DoctorLoginState get _currentState => (
    isOtpSent: _isOtpSent,
    isLoading: _isLoading,
    isRegisteredEmail: _isRegisteredEmail,
    secondsRemaining: _secondsRemaining,
  );

  void _updateState(VoidCallback update) {
    if (!mounted) return;
    update();
    _updates.add(_currentState);
  }

  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();

  bool _isOtpSent = false;
  bool _isLoading = false;
  bool _isRegisteredEmail = false;
  Timer? _resendTimer;
  int _secondsRemaining = 0;

  static const Color _primaryColor = Color(0xFF4F46E5);
  static const Color _inkColor = Color(0xFF0F172A);
  static const Color _mutedColor = Color(0xFF64748B);

  @override
  void dispose() {
    _updates.close();
    _emailController.dispose();
    _otpController.dispose();
    _resendTimer?.cancel();
    super.dispose();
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
    if (_isLoading) return;
    if (!_isOtpSent && !(_formKey.currentState?.validate() ?? false)) return;
    _updateState(() => _isLoading = true);

    try {
      final email = _emailController.text.trim().toLowerCase();
      final result = await DoctorService.sendOtp(email);
      if (!mounted) return;

      final isRegistered = result['isRegistered'] as bool? ?? false;
      final serverMessage =
          result['message'] as String? ??
          (isRegistered
              ? 'This email ID is already registered. Verification code sent.'
              : 'New doctor registration. Verification code sent.');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                isRegistered
                    ? Icons.check_circle_outline
                    : Icons.mark_email_read_outlined,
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
          backgroundColor: isRegistered
              ? _primaryColor
              : Colors.indigo.shade700,
          duration: const Duration(seconds: 4),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );

      _updateState(() {
        _isRegisteredEmail = isRegistered;
        _isOtpSent = true;
      });
      _startResendTimer();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } finally {
      if (mounted) _updateState(() => _isLoading = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (_isLoading || !(_formKey.currentState?.validate() ?? false)) return;
    final otp = _otpController.text.trim();
    final email = _emailController.text.trim();

    _updateState(() => _isLoading = true);

    try {
      final result = await DoctorService.verifyOtp(email, otp);
      if (!mounted) return;

      final isProfileComplete = result['isProfileComplete'] as bool? ?? false;
      final user = result['user'] as Map<String, dynamic>? ?? {};
      final doctorData = {
        'id': user['id'],
        'email': user['email'] ?? email,
        'name': email.split('@')[0],
      };

      if (!isProfileComplete) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DoctorProfileSetupPage(
              email: email,
              doctorId: user['id'] as String?,
            ),
          ),
        );
      } else {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => DoctorDashboardPage(initialDoctor: doctorData),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) _updateState(() => _isLoading = false);
    }
  }

  void _goBack() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.maybePop();
    } else {
      navigator.pushReplacementNamed('/login');
    }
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
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final compact = viewport.maxHeight < 450;
            return Column(
              children: [
                if (viewport.maxHeight >= 150)
                  SizedBox(
                    height: compact ? 56 : viewport.maxHeight * 0.4,
                    child: _buildHeader(compact),
                  ),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF5F7F6),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(15),
                      ),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                      child: ResponsiveContent(
                        maxWidth: 600,
                        child: _buildForm(state),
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

  Widget _buildHeader(bool compact) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, compact ? 6 : 12, 24, compact ? 6 : 20),
      child: Column(
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SizedBox.square(
              dimension: 44,
              child: BackButton(color: Colors.white, onPressed: _goBack),
            ),
          ),
          if (!compact) ...[
            const Spacer(),
            const CircleAvatar(
              radius: 36,
              backgroundColor: Color(0x1FFFFFFF),
              child: NovtekLogoIcon(size: 48),
            ),
            const Spacer(),
          ],
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String label, String hint, IconData icon) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(15),
      borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _mutedColor),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _primaryColor, width: 2),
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
            Text(
              state.isOtpSent ? 'Check your email' : 'Doctor Login',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _inkColor,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              state.isOtpSent
                  ? (state.isRegisteredEmail
                        ? 'Enter the code we sent to sign in.'
                        : 'Enter the code we sent to continue setting up your account.')
                  : 'Enter your email to receive a sign-in code.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _mutedColor,
                fontSize: 15,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 36),
            TextFormField(
              controller: _emailController,
              readOnly: state.isOtpSent || state.isLoading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onFieldSubmitted: (_) {
                if (!state.isOtpSent) _sendOtp();
              },
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'\s')),
                TextInputFormatter.withFunction(
                  (_, value) => value.copyWith(text: value.text.toLowerCase()),
                ),
              ],
              decoration: _fieldDecoration(
                'Doctor email address',
                'doctor@hospital.org',
                Icons.mail_outline_rounded,
              ),
              validator: (value) {
                final email = (value ?? '').trim();
                if (email.isEmpty) return 'Enter your doctor email address';
                if (!RegExp(r'^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$')
                    .hasMatch(email)) {
                  return 'Enter a valid email address';
                }
                return null;
              },
            ),
            if (state.isOtpSent) ...[
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: state.isLoading ? null : _changeEmail,
                  child: const Text('Change email'),
                ),
              ),
              TextFormField(
                controller: _otpController,
                readOnly: state.isLoading,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                autovalidateMode: AutovalidateMode.onUserInteraction,
                onFieldSubmitted: (_) => _verifyOtp(),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: _fieldDecoration(
                  'Verification code',
                  '6 digits',
                  Icons.lock_outline_rounded,
                ),
                validator: (value) {
                  if (value?.length != 6) {
                    return 'Enter the 6-digit verification code';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 32),
            ResponsiveAction(
              child: FilledButton(
                onPressed: state.isLoading
                    ? null
                    : (state.isOtpSent ? _verifyOtp : _sendOtp),
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 56),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
                child: state.isLoading
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _primaryColor,
                          semanticsLabel: 'Please wait',
                        ),
                      )
                    : Text(
                        state.isOtpSent
                            ? 'Verify and sign in'
                            : 'Send verification code',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            if (state.isOtpSent) ...[
              const SizedBox(height: 12),
              Center(
                child: state.secondsRemaining > 0
                    ? Text(
                        'Resend code in ${state.secondsRemaining}s',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _mutedColor),
                      )
                    : TextButton(
                        onPressed: state.isLoading ? null : _sendOtp,
                        child: const Text('Resend code'),
                      ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Verification codes expire in 10 minutes.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _mutedColor, fontSize: 12),
              ),
            ],
            const SizedBox(height: 18),
            Center(
              child: TextButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushReplacementNamed('/login'),
                icon: const Icon(Icons.person_outline_rounded, size: 18),
                label: const Text(
                  'Sign in as a patient',
                  textAlign: TextAlign.center,
                ),
                style: TextButton.styleFrom(foregroundColor: _primaryColor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _changeEmail() {
    _resendTimer?.cancel();
    _updateState(() {
      _isOtpSent = false;
      _otpController.clear();
      _secondsRemaining = 0;
    });
  }
}
