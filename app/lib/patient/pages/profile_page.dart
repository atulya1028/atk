import 'dart:async';

import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/patient/widgets/responsive_action.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';

import '../../common/widgets/live_sync_observer.dart';
import '../../common/widgets/lottie_progress_widgets.dart';
import '../../common/widgets/novtek_brand_widgets.dart';
import 'profile_setup_page.dart';
import 'package:atk/common/widgets/atk_copyable_icon.dart';

typedef _ProfileViewState = ({
  bool isLoading,
  bool isLoggingOut,
  Map<String, dynamic>? account,
  Object? error,
});

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.onLogout,
    this.onProfileUpdated,
  });

  final FutureOr<void> Function() onLogout;
  final VoidCallback? onProfileUpdated;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _updates = StreamController<_ProfileViewState>.broadcast();
  StreamSubscription<Map<String, dynamic>>? _profileSub;
  bool _isLoading = true;
  bool _isLoggingOut = false;
  Map<String, dynamic>? _accountData;
  Object? _loadError;
  bool _openingEdit = false;

  _ProfileViewState get _currentState => (
    isLoading: _isLoading,
    isLoggingOut: _isLoggingOut,
    account: _accountData,
    error: _loadError,
  );

  void _emitState(VoidCallback update) {
    if (!mounted) return;
    update();
    if (!_updates.isClosed) {
      _updates.add(_currentState);
    }
  }

  @override
  void initState() {
    super.initState();
    _profileSub = ApiClient.profileUpdates.listen((savedProfile) {
      _emitState(() {
        _isLoading = false;
        _loadError = null;
        _accountData = {
          ...?_accountData,
          'profile': savedProfile,
        };
      });
    });
    _loadAccount();
  }

  @override
  void dispose() {
    _profileSub?.cancel();
    _updates.close();
    super.dispose();
  }

  /// Loads the account profile; passes [showLoader] = false on background
  /// reloads so existing profile fields stay visible without spinner flicker.
  Future<void> _loadAccount({bool showLoader = false}) async {
    if (showLoader || _accountData == null) {
      _emitState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final data = await ApiClient.getAccountProfile();
      _emitState(() {
        _isLoading = false;
        _accountData = data;
      });
    } catch (e) {
      if (_accountData == null) {
        _emitState(() {
          _isLoading = false;
          _loadError = e;
        });
      }
    }
  }

  void _reload() => _loadAccount();

  Future<void> _handleLogout() async {
    if (_isLoggingOut) return;
    _emitState(() => _isLoggingOut = true);
    try {
      await Future.sync(widget.onLogout);
    } finally {
      if (mounted) {
        _emitState(() => _isLoggingOut = false);
      }
    }
  }

  Future<void> _editProfile() async {
    if (_openingEdit) return;
    _openingEdit = true;
    try {
      final saved = await Navigator.of(context).push<bool>(
        SelectablePageRoute(
          builder: (_) => const ProfileSetupPage(isEditing: true),
        ),
      );
      if (mounted && saved == true) {
        unawaited(_loadAccount(showLoader: false));
        widget.onProfileUpdated?.call();
      }
    } catch (_) {
    } finally {
      _openingEdit = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final primaryColor = colorScheme.primary;

    return LiveSyncObserver(
      onResume: () => _loadAccount(showLoader: false),
      child: Scaffold(
      backgroundColor: AtkPalette.canvas,
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: BackNavigationButton(
                  fallbackRoute: '/home',
                ),
              ),
            ),
            Expanded(
              child: ResponsiveContent(
                maxWidth: 720,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: AtkPalette.surface,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AtkPalette.outline),
                          boxShadow: AtkPalette.cardShadow(),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(23),
                          child: Column(
                            children: [
                              Container(
                                height: 76,
                                decoration: const BoxDecoration(
                                  gradient: AtkPalette.patientHeroGradient,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  24,
                                  0,
                                  24,
                                  24,
                                ),
                                child: Column(
                                  children: [
                                    Transform.translate(
                                      offset: const Offset(0, -34),
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: AtkPalette.surface,
                                          border: Border.all(
                                            color: AtkPalette.outline,
                                            width: 2,
                                          ),
                                          boxShadow: AtkPalette.cardShadow(),
                                        ),
                                        child: CircleAvatar(
                                          radius: 36,
                                          backgroundColor:
                                              AtkPalette.brandTint,
                                          child: AtkCopyableIcon(
                                            LucideIcons.userRound,
                                            size: 34,
                                            color: primaryColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                    StreamBuilder<_ProfileViewState>(
                                      stream: _updates.stream,
                                      initialData: _currentState,
                                      builder: (context, snapshot) {
                                        final view = snapshot.requireData;
                                        if (view.isLoading) {
                                          return Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              LottieLoadingIndicator(
                                                size: 24,
                                                color: primaryColor,
                                              ),
                                              const SizedBox(width: 10),
                                              const Flexible(
                                                child: Text(
                                                  'Loading profile…',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          );
                                        }
                                        if (view.error != null) {
                                          final error = view.error;
                                          return Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                error is ApiException
                                                    ? error.message
                                                    : 'Could not load your account.',
                                              ),
                                              TextButton(
                                                onPressed: _reload,
                                                child: const Text('Retry'),
                                              ),
                                            ],
                                          );
                                        }
                                        final profile =
                                            view.account?['profile']
                                                as Map<String, dynamic>?;
                                        final name =
                                            profile?['fullName'] as String?;
                                        final email =
                                            view.account?['email'] as String?;
                                        return Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (name != null)
                                              Text(
                                                name,
                                                textAlign: TextAlign.center,
                                                style: theme
                                                    .textTheme
                                                    .titleLarge
                                                    ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: AtkPalette.ink,
                                                    ),
                                              ),
                                            if (email != null) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                email,
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 13.5,
                                                  color: AtkPalette.muted,
                                                ),
                                              ),
                                            ],
                                            if (name == null && email == null)
                                              const Text('Account'),
                                            const SizedBox(height: 12),
                                            const AtkPillBadge(
                                              icon: LucideIcons.shieldCheck,
                                              label: 'Verified Patient Account',
                                              color: AtkPalette.clinical,
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      _ProfileListTile(
                        icon: LucideIcons.userRound,
                        title: 'Edit Profile',
                        subtitle: 'Update your personal information',
                        onTap: _editProfile,
                        color: AtkPalette.brand,
                      ),
                      const SizedBox(height: 12),
                      ResponsiveAction(
                        child: StreamBuilder<_ProfileViewState>(
                          stream: _updates.stream,
                          initialData: _currentState,
                          builder: (context, snapshot) {
                            final loggingOut =
                                snapshot.requireData.isLoggingOut;
                            return FilledButton.tonalIcon(
                              onPressed: loggingOut ? null : _handleLogout,
                              icon: loggingOut
                                  ? const LottieLoadingIndicator(
                                      size: 22,
                                      color: AtkPalette.critical,
                                      semanticsLabel: 'Signing out',
                                    )
                                  : const AtkCopyableIcon(LucideIcons.logOut, size: 19),
                              label: Text(
                                loggingOut ? 'Logging out…' : 'Logout',
                              ),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                backgroundColor: AtkPalette.criticalTint,
                                foregroundColor: AtkPalette.critical,
                                overlayColor: Colors.transparent,
                                elevation: 0,
                                side: const BorderSide(
                                  color: AtkPalette.criticalBorder,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _ProfileListTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Color color;

  const _ProfileListTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    // Keep bottom spacing outside tap bounds and render via NoSplashInkWell
    // (MouseRegion + GestureDetector) with no Material hover layer.
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: NoSplashInkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: AtkPalette.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AtkPalette.outline),
            boxShadow: AtkPalette.cardShadow(),
          ),
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: 0.16)),
                ),
                child: AtkCopyableIcon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AtkPalette.ink,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AtkPalette.muted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const AtkCopyableIcon(
                LucideIcons.chevronRight,
                color: AtkPalette.subtle,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
