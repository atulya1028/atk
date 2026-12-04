import 'dart:async';

import 'package:atk/patient/widgets/responsive_action.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/back_navigation_button.dart';

import '../../common/widgets/live_sync_observer.dart';
import '../../common/widgets/lottie_progress_widgets.dart';
import '../../common/widgets/novtek_brand_widgets.dart';
import 'profile_setup_page.dart';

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
        MaterialPageRoute(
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
      backgroundColor: colorScheme.surface,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFFFFFFF), Color(0xFFF2F4F8)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: BackNavigationButton(
                    fallbackRoute: '/home',
                    labelOnWide: true,
                  ),
                ),
              ),
              Expanded(
                child: ResponsiveContent(
                  maxWidth: 760,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: primaryColor.withValues(alpha: 0.2),
                              width: 4,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 50,
                            backgroundColor: primaryColor.withValues(
                              alpha: 0.1,
                            ),
                            child: Icon(
                              Icons.person_rounded,
                              size: 48,
                              color: primaryColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: Colors.grey.shade200),
                          ),
                          child: StreamBuilder<_ProfileViewState>(
                            stream: _updates.stream,
                            initialData: _currentState,
                            builder: (context, snapshot) {
                              final view = snapshot.requireData;
                              if (view.isLoading) {
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LottieLoadingIndicator(
                                      size: 26,
                                      color: primaryColor,
                                    ),
                                    const SizedBox(width: 10),
                                    const Flexible(
                                      child: Text(
                                        'Loading profile…',
                                        overflow: TextOverflow.ellipsis,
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
                              final name = profile?['fullName'] as String?;
                              final email = view.account?['email'] as String?;
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (name != null)
                                    Text(
                                      name,
                                      style: theme.textTheme.titleMedium,
                                    ),
                                  if (email != null) Text(email),
                                  if (name == null && email == null)
                                    const Text('Account'),
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 48),

                        const Divider(height: 32),

                        _ProfileListTile(
                          icon: Icons.person_rounded,
                          title: 'Edit Profile',
                          subtitle: 'Update your personal information',
                          onTap: _editProfile,
                          color: Colors.blueAccent,
                        ),
                        const SizedBox(height: 24),

                        ResponsiveAction(
                          child: StreamBuilder<_ProfileViewState>(
                            stream: _updates.stream,
                            initialData: _currentState,
                            builder: (context, snapshot) {
                              final loggingOut = snapshot.requireData.isLoggingOut;
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  FilledButton.tonalIcon(
                                    onPressed: loggingOut ? null : _handleLogout,
                                    icon: const Icon(Icons.logout_rounded),
                                    label: Text(loggingOut ? 'Logging out…' : 'Logout'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 56),
                                      backgroundColor: Colors.red.shade50,
                                      foregroundColor: Colors.red,
                                      overlayColor: Colors.transparent,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(15),
                                      ),
                                    ),
                                  ),
                                  if (loggingOut) ...[
                                    const SizedBox(height: 10),
                                    LottieLinearProgressBar(
                                      value: 1.0,
                                      color: Colors.red.shade600,
                                      backgroundColor: Colors.red.shade50,
                                      height: 6,
                                    ),
                                  ],
                                ],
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
            color: Colors.white,
            borderRadius: BorderRadius.circular(15),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 20),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 20),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle!,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: Colors.grey[600]),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.arrow_forward_ios_rounded,
                color: Colors.grey[400],
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
