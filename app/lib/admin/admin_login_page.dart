import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';

import 'admin_service.dart';
import '../common/widgets/lottie_progress_widgets.dart';

class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key});

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

typedef _AdminLoginState = ({
  bool loading,
  bool obscurePassword,
  String? error,
});

class _AdminLoginPageState extends State<AdminLoginPage> {
  final _updates = StreamController<_AdminLoginState>();

  _AdminLoginState get _currentState => (
    loading: _loading,
    obscurePassword: _obscurePassword,
    error: _error,
  );

  void _updateState(VoidCallback update) {
    if (!mounted) return;
    update();
    _updates.add(_currentState);
  }

  static const _background = Color(0xFFF5F7F8);
  static const _ink = Color(0xFF0F172A);
  static const _muted = Color(0xFF90A3BD);
  static const _purple = Color(0xFF4F35F3);

  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;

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
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  void _openDashboard() => Navigator.of(
    context,
  ).pushNamedAndRemoveUntil('/admin-dashboard', (_) => false);

  Future<void> _submit() async {
    if (_loading) return;
    final cleanId = _identifier.text.trim();
    if (cleanId.length < 2) {
      _updateState(() => _error = 'Enter your admin email or username.');
      return;
    }
    if (_password.text.isEmpty) {
      _updateState(() => _error = 'Enter your password.');
      return;
    }

    _updateState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AdminService.loginWithPassword(cleanId, _password.text);
      if (mounted) {
        _password.clear();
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
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Color(0xFFDDE5F0)),
    );

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.all(
                  MediaQuery.sizeOf(context).width < 480 ? 24 : 40,
                ),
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: BackNavigationButton(
                        fallbackRoute: '/login',
                        labelOnWide: true,
                        enabled: !state.loading,
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEEF1FF),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.lock_outline_rounded,
                          color: _purple,
                          size: 30,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      'Admin Portal',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _ink,
                        fontSize: 30,
                        height: 1.2,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.8,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Please enter your email or username and password to continue',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Color(0xFF60738E),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 32),
                    const Text(
                      'EMAIL OR USERNAME',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const ValueKey('admin_email_field'),
                      controller: _identifier,
                      readOnly: state.loading,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) {
                        if (_error != null) _updateState(() => _error = null);
                      },
                      decoration: InputDecoration(
                        hintText: 'admin@novtek.com or username',
                        hintStyle: const TextStyle(color: _muted),
                        filled: true,
                        fillColor: _background,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        border: border,
                        enabledBorder: border,
                        focusedBorder: border.copyWith(
                          borderSide: const BorderSide(
                            color: _purple,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'PASSWORD',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      key: const ValueKey('admin_password_field'),
                      controller: _password,
                      obscureText: state.obscurePassword,
                      readOnly: state.loading,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      onChanged: (_) {
                        if (_error != null) _updateState(() => _error = null);
                      },
                      onSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: '••••••••',
                        hintStyle: const TextStyle(color: _muted),
                        filled: true,
                        fillColor: _background,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        suffixIcon: IconButton(
                          tooltip: state.obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          style: IconButton.styleFrom(
                            overlayColor: Colors.transparent,
                          ),
                          icon: Icon(
                            state.obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: _muted,
                            size: 20,
                          ),
                          onPressed: () => _updateState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        border: border,
                        enabledBorder: border,
                        focusedBorder: border.copyWith(
                          borderSide: const BorderSide(
                            color: _purple,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    if (state.error case final error?) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          error,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    ElevatedButton(
                      key: const ValueKey('admin_auth_submit_button'),
                      onPressed: state.loading ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _purple,
                        foregroundColor: Colors.white,
                        overlayColor: Colors.transparent,
                        minimumSize: const Size.fromHeight(46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 4,
                      ),
                      child: state.loading
                          ? const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                LottieLoadingIndicator(
                                  size: 20,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 8),
                                Text('Authenticating…'),
                              ],
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Authenticate Securely',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                SizedBox(width: 4),
                                Icon(Icons.arrow_forward_rounded, size: 16),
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
    );
  }
}
