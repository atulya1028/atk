import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'doctor_dashboard_page.dart';
import 'doctor_profile_setup_page.dart';
import 'doctor_service.dart';

class DoctorLoginPage extends StatefulWidget {
  const DoctorLoginPage({super.key});

  @override
  State<DoctorLoginPage> createState() => _DoctorLoginPageState();
}

class _DoctorLoginPageState extends State<DoctorLoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();

  bool _isOtpSent = false;
  bool _isLoading = false;
  bool _isRegisteredEmail = false;
  Timer? _resendTimer;
  int _secondsRemaining = 0;

  static const Color _primaryColor = Color(0xFF197278);
  static const Color _inkColor = Color(0xFF173332);
  static const Color _mutedColor = Color(0xFF4F6463);

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    _resendTimer?.cancel();
    super.dispose();
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _secondsRemaining = 45);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_secondsRemaining > 0) {
        setState(() => _secondsRemaining--);
      } else {
        _resendTimer?.cancel();
      }
    });
  }

  Future<void> _sendOtp() async {
    if (_isLoading) return;
    if (!_isOtpSent && !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isLoading = true);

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

      setState(() {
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (_isLoading || !(_formKey.currentState?.validate() ?? false)) return;
    final otp = _otpController.text.trim();
    final email = _emailController.text.trim();

    setState(() => _isLoading = true);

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
      if (mounted) setState(() => _isLoading = false);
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
    return Scaffold(
      backgroundColor: const Color(0xFFEDF4F3),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) {
            final wide = viewport.maxWidth >= 840;
            final gutter = wide ? 32.0 : 16.0;
            final form = Padding(
              padding: EdgeInsets.all(wide ? 40 : 24),
              child: _buildForm(),
            );

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (viewport.maxHeight - 32).clamp(
                    0.0,
                    double.infinity,
                  ),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 960 : 520),
                    child: Material(
                      color: Colors.white,
                      elevation: 3,
                      shadowColor: const Color(0x33173332),
                      borderRadius: BorderRadius.circular(24),
                      clipBehavior: Clip.antiAlias,
                      child: wide
                          ? IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(flex: 4, child: _buildHeader(wide)),
                                  Expanded(flex: 5, child: Center(child: form)),
                                ],
                              ),
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [_buildHeader(wide), form],
                            ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(bool wide) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF10494D), Color(0xFF177579)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 8),
            child: BackButton(color: Colors.white, onPressed: _goBack),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              wide ? 36 : 24,
              wide ? 40 : 4,
              wide ? 36 : 24,
              wide ? 48 : 24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: wide ? 68 : 48,
                  height: wide ? 68 : 48,
                  decoration: BoxDecoration(
                    color: const Color(0x24FFFFFF),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x42FFFFFF)),
                  ),
                  child: Icon(
                    Icons.medical_services_outlined,
                    color: Colors.white,
                    size: wide ? 32 : 24,
                  ),
                ),
                SizedBox(height: wide ? 26 : 12),
                Text(
                  'Doctor Portal',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: wide ? 38 : 26,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Novtek Healthcare Assessment',
                  style: TextStyle(color: Color(0xFFE0F2F1), height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration(String label, String hint, IconData icon) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFCBDAD8)),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: _primaryColor),
      filled: true,
      fillColor: const Color(0xFFF6F9F9),
      border: border,
      enabledBorder: border,
      disabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: _primaryColor, width: 2),
      ),
      errorMaxLines: 3,
    );
  }

  Widget _buildForm() {
    return AutofillGroup(
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isOtpSent ? 'Check your email' : 'Doctor Login',
              style: const TextStyle(
                color: _inkColor,
                fontSize: 26,
                fontWeight: FontWeight.w700,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _isOtpSent
                  ? (_isRegisteredEmail
                        ? 'Enter the code we sent to sign in.'
                        : 'Enter the code we sent to continue setting up your account.')
                  : 'Enter your email to receive a sign-in code.',
              style: const TextStyle(color: _mutedColor, height: 1.5),
            ),
            const SizedBox(height: 24),
            TextFormField(
              controller: _emailController,
              readOnly: _isOtpSent || _isLoading,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onFieldSubmitted: (_) {
                if (!_isOtpSent) _sendOtp();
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
            if (_isOtpSent) ...[
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: _isLoading ? null : _changeEmail,
                  child: const Text('Change email'),
                ),
              ),
              TextFormField(
                controller: _otpController,
                readOnly: _isLoading,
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
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _isLoading
                  ? null
                  : (_isOtpSent ? _verifyOtp : _sendOtp),
              style: FilledButton.styleFrom(
                backgroundColor: _primaryColor,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: _isLoading
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _primaryColor,
                        semanticsLabel: 'Please wait',
                      ),
                    )
                  : Text(
                      _isOtpSent
                          ? 'Verify and sign in'
                          : 'Send verification code',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
            if (_isOtpSent) ...[
              const SizedBox(height: 12),
              Center(
                child: _secondsRemaining > 0
                    ? Text(
                        'Resend code in ${_secondsRemaining}s',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: _mutedColor),
                      )
                    : TextButton(
                        onPressed: _isLoading ? null : _sendOtp,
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
            const Divider(height: 1, color: Color(0xFFE0EBE9)),
            const SizedBox(height: 8),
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
    setState(() {
      _isOtpSent = false;
      _otpController.clear();
      _secondsRemaining = 0;
    });
  }
}
