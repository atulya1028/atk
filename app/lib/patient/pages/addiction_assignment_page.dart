import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/patient/widgets/patient_dashboard.dart';
import 'package:atk/patient/pages/profile_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/bloc/addiction_dashboard_cubit.dart';
import 'package:atk/patient/bloc/survey_question_cubit.dart';
import 'package:atk/patient/models/survey_args.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import '../../common/widgets/live_sync_observer.dart';
import '../../common/widgets/lottie_progress_widgets.dart';

import 'survey_question_page.dart';

/// Home screen of the Addiction path: welcome header, three stat cards, a
/// motivation quote, and big action cards for the surveys. A bottom bar has
/// Home, View Progress and Account.
class AddictionAssignmentPage extends StatefulWidget {
  const AddictionAssignmentPage({super.key});

  @override
  State<AddictionAssignmentPage> createState() =>
      _AddictionAssignmentPageState();
}

class _AddictionAssignmentPageState extends State<AddictionAssignmentPage> {
  static const _primary = AtkPalette.clinical;
  static const _dark = AtkPalette.clinicalInk;
  static const _red = Color(0xFFC44536);

  Future<void> _openSurvey(String type) async {
    final cubit = context.read<AddictionDashboardCubit>();
    if (cubit.state.openingSurvey) return;
    final hadCompletedMental = cubit.state.mentalDone;
    var statusRefreshed = false;
    cubit.setOpeningSurvey(true);
    try {
      final score = await _takeSurvey(type);
      if (!cubit.isClosed) {
        await cubit.loadSurveyStatus();
        statusRefreshed = true;
      }
      if (!mounted || type != 'INITIAL' || score == null) return;
      final unlockScore = cubit.state.unlockScore;
      if (score >= unlockScore && !hadCompletedMental) {
        Navigator.pushNamedAndRemoveUntil(
          context,
          '/mental_health',
          (_) => false,
        );
        return;
      }
      if (score < unlockScore) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Initial score: $score pts. Score $unlockScore+ to unlock Mental & Detailed assessments.',
            ),
          ),
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on FormatException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The survey data from the server is invalid.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not connect to the survey service.'),
          ),
        );
      }
    } finally {
      if (!cubit.isClosed) {
        if (!statusRefreshed) {
          try {
            await cubit.loadSurveyStatus();
          } catch (_) {}
        }
        if (!cubit.isClosed) cubit.setOpeningSurvey(false);
      }
    }
  }

  Future<int?> _takeSurvey(String type) async {
    final submission = await ApiClient.startSurvey(type);
    if (!mounted) return null;
    final args = SurveyArgs.fromJson(submission);
    return Navigator.push<int>(
      context,
      SelectablePageRoute(
        builder: (_) => BlocProvider(
          create: (_) => SurveyQuestionCubit(args),
          child: SurveyQuestionPage(args: args),
        ),
      ),
    );
  }

  Future<void> _logout() async {
    final signedOut = await showLottieSignOutProgress(
      context: context,
      accentColor: _primary,
      onSignOut: () async {
        try {
          await ApiClient.logout();
        } catch (_) {}
      },
    );
    if (signedOut && mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/patient/login', (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.select((AddictionDashboardCubit cubit) => cubit);
    return LiveSyncObserver(
      onResume: () => cubit.loadSurveyStatus(),
      child: BlocListener<AddictionDashboardCubit, AddictionDashboardState>(
      listenWhen: (previous, current) =>
          previous.error != current.error ||
          previous.signedOut != current.signedOut,
      listener: (context, state) {
        if (state.error != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.error ?? "")));
          context.read<AddictionDashboardCubit>().clearError();
        }
        if (state.signedOut) {
          Navigator.pushNamedAndRemoveUntil(context, '/patient/login', (_) => false);
        }
      },
      child: StreamBuilder<AddictionDashboardState>(
        key: ObjectKey(cubit),
        stream: cubit.stream,
        initialData: cubit.state,
        builder: (context, snapshot) => _buildDashboard(context, snapshot.requireData),
      ),
      ),
    );
  }

  Widget _buildDashboard(BuildContext context, AddictionDashboardState state) {
    return PatientDashboard(
      tab: state.tab,
      onTabSelected: context.read<AddictionDashboardCubit>().selectTab,
      color: _primary,
      name: state.name,
      title: 'Addiction Assessment',
      onLogout: _logout,
      onProfileUpdated: () =>
          context.read<AddictionDashboardCubit>().loadSurveyStatus(),
      home: _homeTab(state),
      progress: _progressTab(state),
      account: ProfileScreen(
        onLogout: _logout,
        onProfileUpdated: () =>
            context.read<AddictionDashboardCubit>().loadSurveyStatus(),
      ),
    );
  }

  Widget _homeTab(AddictionDashboardState state) => PatientDashboardHome(
    name: state.name,
    category: 'Addiction Assessment',
    categoryIcon: LucideIcons.shieldPlus,
    completedSurveys: state.completedSurveys,
    totalAnswers: state.totalAnswers,
    surveyDays: state.surveyDays,
    daysLabel: 'Days Active',
    quote: 'One day at a time.',
    onLogout: _logout,
    onOpenAccount: () => context.read<AddictionDashboardCubit>().selectTab(2),
    onProfileUpdated: () =>
        context.read<AddictionDashboardCubit>().loadSurveyStatus(),
    actions: _assessmentActions(state),
  );

  List<Widget> _assessmentActions(AddictionDashboardState state) {
    if (state.openingSurvey || state.loadingStatus) {
      return [
        LottieLoadingView(
          size: 44,
          message: state.loadingStatus
              ? 'Loading assessment status…'
              : 'Opening assessment…',
        ),
      ];
    }
    return [
      DashboardActionTile(
        icon: LucideIcons.clipboardCheck,
        title: state.initialInProgress
            ? 'Resume Initial Assessment'
            : state.initialDone
            ? 'Retake Initial Assessment'
            : 'Start Initial Assessment',
        description: state.initialInProgress
            ? 'Continue where you left off.'
            : state.initialDone
            ? 'Completed • Score: ${state.initialScore ?? 0} pts ${state.detailedUnlocked ? "(Stage 3 Unlocked)" : ""}'
            : 'Complete this first step in your journey.',
        color: _primary,
        onTap: () => _openSurvey('INITIAL'),
      ),
      if (state.detailedUnlocked) ...[
        const SizedBox(height: 16),
        DashboardActionTile(
          icon: LucideIcons.clipboardList,
          title: state.detailedInProgress
              ? 'Resume Detailed Assessment'
              : state.detailedDone
              ? 'Retake Detailed Assessment'
              : 'Start Detailed Assessment',
          description: state.detailedInProgress
              ? 'Continue where you left off.'
              : state.detailedDone
              ? 'Completed • Score: ${state.detailedScore ?? 0} pts'
              : 'Clinical addiction evaluation for deep behavioral profiling.',
          color: const Color(0xFF0284C7),
          onTap: () => _openSurvey('DETAILED'),
        ),
      ],
    ];
  }

  Widget _progressTab(AddictionDashboardState state) {
    return ResponsiveContent(
      maxWidth: 760,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
        children: [
          const Text(
            'View Progress',
            style: TextStyle(
              color: _dark,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 20),
          DashboardStatTile(
            icon: LucideIcons.clipboardCheck,
            label: 'Surveys Completed',
            value: '${state.completedSurveys}',
            color: _primary,
          ),
          const SizedBox(height: 12),
          DashboardStatTile(
            icon: LucideIcons.messagesSquare,
            label: 'Total Answers',
            value: '${state.totalAnswers}',
            color: _red,
          ),
          const SizedBox(height: 12),
          DashboardStatTile(
            icon: LucideIcons.calendar,
            label: 'Survey Days',
            value: '${state.surveyDays}',
            color: _dark,
          ),
          const SizedBox(height: 28),
          AssessmentProgressSection(
            summary: state.progressSummary,
            headingColor: _dark,
          ),
          const SizedBox(height: 28),
          const Text(
            'Actions',
            style: TextStyle(
              color: _dark,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 14),
          ..._assessmentActions(state),
        ],
      ),
    );
  }
}
