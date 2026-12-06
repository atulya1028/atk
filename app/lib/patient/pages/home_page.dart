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
import 'package:atk/common/widgets/atk_copyable_icon.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key, this.email = ''});

  final String email;

  static const _teal = AtkPalette.clinical;
  static const _ink = AtkPalette.clinicalInk;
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
            _dashboard(context, state),
            _progressTab(context, state),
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
                  icon: AtkCopyableIcon(LucideIcons.house),
                  selectedIcon: AtkCopyableIcon(LucideIcons.house),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: AtkCopyableIcon(LucideIcons.clipboardCheck),
                  label: 'View Progress',
                ),
                NavigationDestination(
                  icon: AtkCopyableIcon(LucideIcons.circleUserRound),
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
    return Container(
      padding: EdgeInsets.all(wide ? 24 : 18),
      decoration: BoxDecoration(
        color: AtkPalette.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AtkPalette.outline),
        boxShadow: AtkPalette.cardShadow(),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 56,
            height: 56,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AtkPalette.canvasWarm,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AtkPalette.outline),
            ),
            child: const Center(child: NovtekLogoIcon(size: 44)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome, $name',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    color: AtkPalette.ink,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    fontSize: wide ? 22 : 18,
                  ),
                ),
                const SizedBox(height: 8),
                NoSplashInkWell(
                  onTap: onAssessment,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AtkPalette.clinicalTint,
                      border: Border.all(
                        color: HomePage._teal.withValues(alpha: 0.28),
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AtkCopyableIcon(
                          LucideIcons.shieldPlus,
                          size: 16,
                          color: HomePage._teal,
                        ),
                        SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            'Addiction Assessment',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              color: HomePage._teal,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        SizedBox(width: 7),
                        AtkCopyableIcon(
                          LucideIcons.arrowLeftRight,
                          size: 15,
                          color: HomePage._teal,
                        ),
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
      ),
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
      constraints: const BoxConstraints(minHeight: 142),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      width: double.infinity,
      decoration: BoxDecoration(
        color: AtkPalette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AtkPalette.outline),
        boxShadow: AtkPalette.cardShadow(),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: valueColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: valueColor.withValues(alpha: 0.16)),
            ),
            child: AtkCopyableIcon(icon, color: valueColor, size: 22),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'Inter',
              color: AtkPalette.ink,
              fontWeight: FontWeight.w800,
              fontSize: 28,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Inter',
              color: AtkPalette.muted,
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
      padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AtkPalette.clinicalTint, AtkPalette.surface],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: HomePage._teal.withValues(alpha: 0.2)),
        boxShadow: AtkPalette.cardShadow(HomePage._teal),
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 44,
            decoration: BoxDecoration(
              color: HomePage._teal,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 16),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DAILY REFLECTION',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.9,
                    color: HomePage._teal,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  '"You are stronger than you think."',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    color: AtkPalette.ink,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w600,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
            ),
          ),
          AtkCopyableIcon(
            LucideIcons.quote,
            color: HomePage._teal.withValues(alpha: 0.28),
            size: 32,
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
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: NoSplashInkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [HomePage._teal, AtkPalette.clinicalDark],
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: AtkPalette.elevatedShadow(HomePage._teal),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.22),
                  ),
                ),
                child: const AtkCopyableIcon(
                  LucideIcons.clipboardCheck,
                  color: Colors.white,
                  size: 24,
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
                        fontFamily: 'Inter',
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      isCompleted
                          ? 'Review or update your clinical assessment.'
                          : 'Complete this first step in your journey.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        color: Colors.white.withValues(alpha: 0.86),
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const AtkCopyableIcon(
                  LucideIcons.arrowRight,
                  color: Colors.white,
                  size: 18,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
