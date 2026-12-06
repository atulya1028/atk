import 'dart:async';

import 'package:atk/common/services/session_router.dart';
import 'package:atk/common/theme/atk_palette.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';
import 'package:atk/common/widgets/atk_portal_art.dart';
import 'package:atk/common/widgets/forgot_password_button.dart';
import 'package:atk/common/widgets/novtek_brand_widgets.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:material_ui/material_ui.dart';

import '../common/widgets/lottie_progress_widgets.dart';
import 'admin_service.dart';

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

  static const _ink = AtkPalette.ink;
  static const _muted = AtkPalette.muted;
  static const _purple = AtkPalette.brand;

  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _obscurePassword = true;
  String? _error;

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
      borderRadius: BorderRadius.circular(13),
      borderSide: const BorderSide(color: AtkPalette.fieldOutline, width: 1.2),
    );
    final compact = MediaQuery.sizeOf(context).width < 480;

    return Scaffold(
      backgroundColor: AtkPalette.adminInk,
      body: Container(
        decoration: const BoxDecoration(gradient: AtkPalette.adminHeroGradient),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 452),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: NovtekBrandLockup(
                        iconSize: 34,
                        subtitle: 'CLINICAL GOVERNANCE',
                        isDark: true,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: AtkPalette.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.14),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.34),
                            blurRadius: 36,
                            offset: const Offset(0, 18),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(23),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              height: 4,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    AtkPalette.brand,
                                    AtkPalette.cyan,
                                    AtkPalette.emerald,
                                  ],
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(compact ? 24 : 36),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Center(
                                    child: AtkPortalArt(
                                      illustration: AtkPortalIllustration.admin,
                                      size: 62,
                                      backgroundColor: AtkPalette.brandTint,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  const Center(
                                    child: AtkPillBadge(
                                      icon: LucideIcons.shieldCheck,
                                      label: 'RESTRICTED CONSOLE',
                                      color: AtkPalette.brand,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  const Text(
                                    'Admin Portal',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      color: _ink,
                                      fontSize: 28,
                                      height: 1.2,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: -0.7,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'Please enter your email or username and password to continue',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      color: _muted,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w500,
                                      height: 1.45,
                                    ),
                                  ),
                                  const SizedBox(height: 28),
                                  const Text(
                                    'EMAIL OR USERNAME',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      color: _muted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.2,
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
                                      if (_error != null) {
                                        _updateState(() => _error = null);
                                      }
                                    },
                                    decoration: InputDecoration(
                                      prefixIcon: const AtkCopyableIcon(
                                        LucideIcons.userRound,
                                        size: 18,
                                        color: _muted,
                                      ),
                                      hintText: 'admin@novtek.com or username',
                                      hintStyle: const TextStyle(
                                        color: AtkPalette.subtle,
                                      ),
                                      filled: true,
                                      fillColor: AtkPalette.field,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 14,
                                          ),
                                      border: border,
                                      enabledBorder: border,
                                      focusedBorder: border.copyWith(
                                        borderSide: const BorderSide(
                                          color: _purple,
                                          width: 1.8,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  const Text(
                                    'PASSWORD',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      color: _muted,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.2,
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
                                      if (_error != null) {
                                        _updateState(() => _error = null);
                                      }
                                    },
                                    onSubmitted: (_) => _submit(),
                                    decoration: InputDecoration(
                                      prefixIcon: const AtkCopyableIcon(
                                        LucideIcons.lockKeyhole,
                                        size: 18,
                                        color: _muted,
                                      ),
                                      hintText: '••••••••',
                                      hintStyle: const TextStyle(
                                        color: AtkPalette.subtle,
                                      ),
                                      filled: true,
                                      fillColor: AtkPalette.field,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 14,
                                          ),
                                      suffixIcon: IconButton(
                                        tooltip: state.obscurePassword
                                            ? 'Show password'
                                            : 'Hide password',
                                        style: IconButton.styleFrom(
                                          overlayColor: Colors.transparent,
                                        ),
                                        icon: AtkCopyableIcon(
                                          state.obscurePassword
                                              ? LucideIcons.eye
                                              : LucideIcons.eyeOff,
                                          color: _muted,
                                          size: 19,
                                        ),
                                        onPressed: () => _updateState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        ),
                                      ),
                                      border: border,
                                      enabledBorder: border,
                                      focusedBorder: border.copyWith(
                                        borderSide: const BorderSide(
                                          color: _purple,
                                          width: 1.8,
                                        ),
                                      ),
                                    ),
                                  ),
                                  ForgotPasswordButton(
                                    portal: PortalScope.admin,
                                    emailController: _identifier,
                                    enabled: !state.loading,
                                  ),
                                  if (state.error case final error?) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AtkPalette.criticalTint,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: AtkPalette.criticalBorder,
                                        ),
                                      ),
                                      child: Semantics(
                                        liveRegion: true,
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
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
                                                error,
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: AtkPalette.critical,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 22),
                                  ElevatedButton(
                                    key: const ValueKey(
                                      'admin_auth_submit_button',
                                    ),
                                    onPressed: state.loading ? null : _submit,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _purple,
                                      foregroundColor: Colors.white,
                                      overlayColor: Colors.transparent,
                                      minimumSize: const Size.fromHeight(50),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(13),
                                      ),
                                      elevation: 0,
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
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  'Authenticate Securely',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily: 'Inter',
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 15,
                                                  ),
                                                ),
                                              ),
                                              SizedBox(width: 6),
                                              AtkCopyableIcon(
                                                LucideIcons.arrowRight,
                                                size: 17,
                                              ),
                                            ],
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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
    );
  }
}
