import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/patient/pages/profile_page.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/widgets/patient_dashboard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/bloc/home_cubit.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import '../../common/widgets/live_sync_observer.dart';
import '../../common/widgets/lottie_progress_widgets.dart';
import '../../common/widgets/novtek_brand_widgets.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, this.email = ''});

  final String email;

  static const _teal = AtkPalette.clinical;
  static const _ink = AtkPalette.clinicalInk;
  static const _muted = Color(0xFF777D7C);
  static const _canvas = AtkPalette.canvas;

  Future<void> _logout(BuildContext context) async {
    final signedOut = await showLottieSignOutProgress(
      context: context,
      accentColor: HomePage._teal,
      onSignOut: () async {
        try {
          await ApiClient.logout();
        } catch (_) {}
      },
    );
    if (signedOut && context.mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/patient/login', (_) => false);
    }
  }

  Future<void> _openAssessment(BuildContext context) async {
    try {
      await Navigator.pushNamed<void>(context, '/path_selection');
      if (context.mounted) await context.read<HomeCubit>().loadSurveyStats();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.select((HomeCubit cubit) => cubit);
    return LiveSyncObserver(
      onResume: () => cubit.loadSurveyStats(),
      child: BlocListener<HomeCubit, HomeState>(
      listenWhen: (previous, current) =>
          previous.error != current.error ||
          previous.signedOut != current.signedOut,
      listener: (context, state) {
        if (state.error != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.error ?? "")));
          context.read<HomeCubit>().clearError();
        }
        if (state.signedOut) {
          Navigator.pushNamedAndRemoveUntil(context, '/patient/login', (_) => false);
        }
      },
      child: StreamBuilder<HomeState>(
        key: ObjectKey(cubit),
        stream: cubit.stream,
        initialData: cubit.state,
        builder: (context, snapshot) => _buildHome(context, snapshot.requireData),
      ),
      ),
    );
  }

  Widget _buildHome(BuildContext context, HomeState state) {
    final isWide = MediaQuery.sizeOf(context).width >= kPatientWideBreakpoint;
    final firstName = formatPatientFirstName(state.name, fallbackEmail: email);
    return Scaffold(
      backgroundColor: HomePage._canvas,
      appBar: isWide
          ? null
          : PatientMobileAppBar(
              firstName: firstName,
            ),
      drawer: isWide
          ? null
          : PatientMobileDrawer(
              firstName: firstName,
              subtitle: 'Clinical Assessment',
              tab: state.selectedTab,
              onTabSelected: context.read<HomeCubit>().selectTab,
              color: HomePage._teal,
              onLogout: () => _logout(context),
              onProfileUpdated: () =>
                  context.read<HomeCubit>().loadSurveyStats(),
            ),
      body: SafeArea(
        child: IndexedStack(
          index: state.selectedTab,
          children: [
            if (state.loading) ...[
              const LottieLoadingView(message: 'Loading your dashboard…'),
              const LottieLoadingView(message: 'Loading your progress…'),
            ] else ...[
              _dashboard(context, state),
              _progressTab(context, state),
            ],
            ProfileScreen(
              onLogout: () => _logout(context),
              onProfileUpdated: () =>
                  context.read<HomeCubit>().loadSurveyStats(),
            ),
          ],
        ),
      ),
      bottomNavigationBar: isWide
          ? NoSplashMenuWrapper(
              child: NavigationBar(
                selectedIndex: state.selectedTab,
                backgroundColor: Colors.white,
                overlayColor: const WidgetStatePropertyAll<Color?>(Colors.transparent),
                onDestinationSelected: context.read<HomeCubit>().selectTab,
              destinations: const [
                NavigationDestination(
                  icon: Icon(LucideIcons.house),
                  selectedIcon: Icon(LucideIcons.house),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(LucideIcons.clipboardCheck),
                  label: 'View Progress',
                ),
                NavigationDestination(
                  icon: Icon(LucideIcons.circleUserRound),
                  label: 'Account',
                ),
              ],
            ),
            )
          : null,
    );
  }

  Widget _dashboard(BuildContext context, HomeState state) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        final pagePadding = wide ? 32.0 : 20.0;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(pagePadding, 24, pagePadding, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1500),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Header(
                    name: formatPatientFirstName(
                      state.name,
                      fallbackEmail: email,
                    ),
                    onAssessment: () => _openAssessment(context),
                    onLogout: () => _logout(context),
                    onOpenAccount: () =>
                        context.read<HomeCubit>().selectTab(2),
                    onProfileUpdated: () =>
                        context.read<HomeCubit>().loadSurveyStats(),
                    wide: wide,
                  ),
                  const SizedBox(height: 34),
                  if (wide)
                    Row(
                      children: [
                        Expanded(
                          child: _StatCard.completed(
                            value: state.completedSurveys?.toString() ?? '—',
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _StatCard.answers(
                            value: state.totalAnswers?.toString() ?? '—',
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _StatCard.days(
                            value: state.surveyDays?.toString() ?? '—',
                          ),
                        ),
                      ],
                    )
                  else ...[
                    _StatCard.completed(
                      value: state.completedSurveys?.toString() ?? '—',
                    ),
                    const SizedBox(height: 12),
                    _StatCard.answers(
                      value: state.totalAnswers?.toString() ?? '—',
                    ),
                    const SizedBox(height: 12),
                    _StatCard.days(value: state.surveyDays?.toString() ?? '—'),
                  ],
                  const SizedBox(height: 24),
                  const _QuoteCard(),
                  const SizedBox(height: 28),
                  const Text(
                    'Actions',
                    style: TextStyle(
                      color: HomePage._ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 24,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _AssessmentCard(
                    onTap: () => _openAssessment(context),
                    isCompleted: (state.completedSurveys ?? 0) > 0,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _progressTab(BuildContext context, HomeState state) {
    return ResponsiveContent(
      maxWidth: 760,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          const Text(
            'View Progress',
            style: TextStyle(
              color: HomePage._ink,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 20),
          _StatCard.completed(value: state.completedSurveys?.toString() ?? '—'),
          const SizedBox(height: 12),
          _StatCard.answers(value: state.totalAnswers?.toString() ?? '—'),
          const SizedBox(height: 12),
          _StatCard.days(value: state.surveyDays?.toString() ?? '—'),
          const SizedBox(height: 24),
          AssessmentProgressSection(
            summary: state.progress,
            headingColor: HomePage._ink,
          ),
          const SizedBox(height: 24),
          _AssessmentCard(
            onTap: () => _openAssessment(context),
            isCompleted: (state.completedSurveys ?? 0) > 0,
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.name,
    required this.onAssessment,
    required this.onLogout,
    required this.onOpenAccount,
    required this.onProfileUpdated,
    required this.wide,
  });

  final String name;
  final VoidCallback onAssessment;
  final VoidCallback onLogout;
  final VoidCallback onOpenAccount;
  final VoidCallback onProfileUpdated;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 56,
          height: 56,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: AtkPalette.brand.withValues(alpha: 0.12),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: const NovtekLogoIcon(size: 46),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome, $name',
                style: TextStyle(
                  color: HomePage._ink,
                  fontWeight: FontWeight.w700,
                  fontSize: wide ? 20 : 17,
                ),
              ),
              const SizedBox(height: 8),
              NoSplashInkWell(
                onTap: onAssessment,
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F1F1),
                    border: Border.all(color: const Color(0xFFB5D1D2)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.shieldPlus,
                        size: 17,
                        color: HomePage._teal,
                      ),
                      SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          'Addiction Assessment',
                          style: TextStyle(
                            color: HomePage._teal,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      SizedBox(width: 7),
                      Icon(LucideIcons.arrowLeftRight, size: 17, color: HomePage._teal),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (wide)
          PatientProfileMenu(
            firstName: name,
            color: HomePage._teal,
            onLogout: onLogout,
            onOpenAccount: onOpenAccount,
            onProfileUpdated: onProfileUpdated,
          ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard._({
    required this.icon,
    required this.valueColor,
    required this.label,
    required this.value,
  });
  const _StatCard.completed({required String value})
    : this._(
        icon: LucideIcons.clipboardCheck,
        valueColor: HomePage._teal,
        label: 'Surveys Completed',
        value: value,
      );
  const _StatCard.answers({required String value})
    : this._(
        icon: LucideIcons.messagesSquare,
        valueColor: const Color(0xFFC9483B),
        label: 'Total Answers',
        value: value,
      );
  const _StatCard.days({required String value})
    : this._(
        icon: LucideIcons.calendarDays,
        valueColor: HomePage._ink,
        label: 'Survey Days',
        value: value,
      );

  final IconData icon;
  final Color valueColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 148),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 18,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: valueColor.withValues(alpha: 0.1),
            child: Icon(icon, color: valueColor, size: 23),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontWeight: FontWeight.w700,
              fontSize: 28,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: HomePage._muted,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _QuoteCard extends StatelessWidget {
  const _QuoteCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: const Column(
        children: [
          Icon(LucideIcons.quote, color: Color(0xFF9BC5C5), size: 34),
          SizedBox(height: 10),
          Text(
            '"You are stronger than you think."',
            style: TextStyle(
              color: HomePage._ink,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }
}

class _AssessmentCard extends StatelessWidget {
  const _AssessmentCard({
    required this.onTap,
    this.isCompleted = false,
  });
  final VoidCallback onTap;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HomePage._teal,
      borderRadius: BorderRadius.circular(15),
      child: NoSplashInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 28,
                backgroundColor: Color(0x447FFFFF),
                child: Icon(
                  LucideIcons.clipboardCheck,
                  color: Colors.white,
                  size: 27,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isCompleted
                          ? 'Retake Initial Assessment'
                          : 'Start Initial Assessment',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      isCompleted
                          ? 'Review or update your clinical assessment.'
                          : 'Complete this first step in your journey.',
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ],
                ),
              ),
              const Icon(LucideIcons.arrowRight, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}
