import 'dart:async';

import 'package:atk/common/theme/atk_palette.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:atk/patient/pages/profile_page.dart';
import 'package:atk/patient/widgets/patient_dashboard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:atk/common/widgets/selectable_routes.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/bloc/survey_question_cubit.dart';
import 'package:atk/patient/models/survey_args.dart';
import 'package:atk/patient/models/survey_progress.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/widgets/responsive_content.dart';
import '../../common/widgets/live_sync_observer.dart';
import '../../common/widgets/lottie_progress_widgets.dart';

import 'survey_question_page.dart';

class MentalHealthPage extends StatefulWidget {
  const MentalHealthPage({super.key});

  @override
  State<MentalHealthPage> createState() => _MentalHealthPageState();
}

typedef _MentalDashboardState = ({
  int tab,
  int? score,
  String? name,
  int completedSurveys,
  int totalAnswers,
  int daysActive,
  bool loadingStatus,
  bool openingAssessment,
  String? assessmentStatus,
  SurveyProgressSummary progress,
});

class _MentalHealthPageState extends State<MentalHealthPage> {
  final _updates = StreamController<_MentalDashboardState>.broadcast();
  StreamSubscription<Map<String, dynamic>>? _profileSub;

  _MentalDashboardState get _currentState => (
    tab: _tab,
    score: _score,
    name: _name,
    completedSurveys: _completedSurveys,
    totalAnswers: _totalAnswers,
    daysActive: _daysActive,
    loadingStatus: _loadingStatus,
    openingAssessment: _openingAssessment,
    assessmentStatus: _assessmentStatus,
    progress: _progress,
  );

  void _updateState(VoidCallback update) {
    if (!mounted) return;
    update();
    _updates.add(_currentState);
  }

  static const Color teal = AtkPalette.clinical;

  int _tab = 0;
  int? _score;
  String? _name = ApiClient.cachedDisplayName;
  int _completedSurveys = 0;
  int _totalAnswers = 0;
  int _daysActive = 0;
  bool _loadingStatus = true;
  bool _openingAssessment = false;
  String? _assessmentStatus;
  SurveyProgressSummary _progress = const SurveyProgressSummary();

  @override
  void initState() {
    super.initState();
    _profileSub = ApiClient.profileUpdates.listen((profile) {
      final fullName = (profile['fullName'] as String?)?.trim();
      if (fullName != null && fullName.isNotEmpty) {
        _updateState(() => _name = fullName);
      }
    });
    _loadAssessmentStatus();
    _loadName();
  }

  Future<void> _loadName() async {
    try {
      final account = await ApiClient.getAccountProfile();
      final profile = account['profile'] as Map<String, dynamic>?;
      if (mounted) {
        _updateState(
          () => _name = (profile?['fullName'] ?? account['email']) as String?,
        );
      }
    } on ApiException {
      // The dashboard can render while account data is unavailable.
    }
  }

  Future<void> _loadAssessmentStatus() async {
    try {
      final status = await ApiClient.surveyStatus();
      final stats = status['stats'] as Map<String, dynamic>?;
      if (!mounted) return;
      _updateState(() {
        _completedSurveys = stats?['completedSurveys'] as int? ?? 0;
        _totalAnswers = stats?['totalAnswers'] as int? ?? 0;
        _daysActive = stats?['surveyDays'] as int? ?? 0;
        _progress = SurveyProgressSummary.fromStatusJson(status);
        if (!_openingAssessment) {
          _assessmentStatus = status['standaloneMentalStatus'] as String? ??
              (status['mental'] as Map<String, dynamic>?)?['status'] as String?;
          final mental = status['mental'] as Map<String, dynamic>?;
          if (_assessmentStatus == 'COMPLETED') {
            _score = mental?['score'] as int?;
          } else {
            _score = null;
          }
        }
      });
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await ApiClient.logout();
        if (mounted) {
          Navigator.of(context).pushNamedAndRemoveUntil('/patient/login', (_) => false);
        }
      }
      // The assessment action can still be used if status is unavailable.
    } catch (_) {
      // Keeps locked default if status could not be loaded.
    } finally {
      if (mounted && _loadingStatus) {
        _updateState(() => _loadingStatus = false);
      }
    }
  }

  Future<void> _openMentalAssessment() async {
    if (!_progress.mentalUnlocked) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Complete the Initial Assessment with a score of ${_progress.unlockScore}+ first.',
            ),
          ),
        );
        Navigator.of(context).pushNamedAndRemoveUntil('/addiction', (_) => false);
      }
      return;
    }
    if (_openingAssessment) return;
    _updateState(() => _openingAssessment = true);
    try {
      final response = await ApiClient.startSurvey('MENTAL_STANDALONE');
      if (!mounted) return;
      final args = SurveyArgs.fromJson(response);
      final completed = await Navigator.of(context).push<int>(
        SelectablePageRoute(
          builder: (_) => BlocProvider(
            create: (_) => SurveyQuestionCubit(args),
            child: SurveyQuestionPage(args: args),
          ),
        ),
      );
      if (!mounted || completed == null) return;
      _updateState(() {
        _assessmentStatus = 'COMPLETED';
        _score = completed;
        _tab = 1;
      });
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on FormatException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The assessment data is invalid.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not connect to the assessment.')),
        );
      }
    } finally {
      if (mounted) {
        _updateState(() => _openingAssessment = false);
        await _loadAssessmentStatus();
      }
    }
  }

  Future<void> _logout() async {
    final signedOut = await showLottieSignOutProgress(
      context: context,
      accentColor: teal,
      onSignOut: () async {
        try {
          await ApiClient.logout();
        } catch (_) {}
      },
    );
    if (signedOut && mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/patient/login', (_) => false);
    }
  }

  @override
  void dispose() {
    _profileSub?.cancel();
    _updates.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LiveSyncObserver(
      onResume: () {
        _loadAssessmentStatus();
        _loadName();
      },
      child: StreamBuilder<_MentalDashboardState>(
        stream: _updates.stream,
        initialData: _currentState,
        builder: (context, snapshot) => _buildDashboard(context, snapshot.requireData),
      ),
    );
  }

  Widget _buildDashboard(BuildContext context, _MentalDashboardState state) {
    return PatientDashboard(
      tab: state.tab,
      onTabSelected: (tab) => _updateState(() => _tab = tab),
      color: teal,
      name: state.name,
      title: 'Mental Health',
      onLogout: _logout,
      onProfileUpdated: _loadName,
      home: PatientDashboardHome(
        name: state.name,
        category: 'Mental Health',
        categoryIcon: LucideIcons.brain,
        completedSurveys: state.completedSurveys,
        totalAnswers: state.totalAnswers,
        surveyDays: state.daysActive,
        daysLabel: 'Days Active',
        quote: 'One day at a time.',
        onLogout: _logout,
        onOpenAccount: () => _updateState(() => _tab = 2),
        onProfileUpdated: _loadName,
        actions: [
          if (state.loadingStatus)
            const DashboardActionTile(
              icon: LucideIcons.hourglass,
              title: 'Checking Assessment Status…',
              description: 'Verifying your Initial Assessment progress.',
              color: AtkPalette.muted,
              onTap: null,
            )
          else if (!state.progress.mentalUnlocked)
            DashboardActionTile(
              icon: LucideIcons.lockKeyhole,
              title: 'Complete Initial Assessment First',
              description:
                  'Score ${state.progress.unlockScore}+ in Initial Assessment to unlock Mental Assessment.',
              color: AtkPalette.muted,
              onTap: _openMentalAssessment,
            )
          else
            DashboardActionTile(
              icon: LucideIcons.brain,
              title: state.openingAssessment
                  ? 'Opening assessment…'
                  : switch (state.assessmentStatus) {
                      'IN_PROGRESS' => 'Resume Mental Assessment',
                      'COMPLETED' => 'Retake Mental Assessment',
                      _ => 'Start Mental Assessment',
                    },
              description: state.assessmentStatus == 'IN_PROGRESS'
                  ? 'Continue where you left off.'
                  : state.assessmentStatus == 'COMPLETED'
                      ? 'Completed • Score: ${state.score ?? 0} pts'
                      : 'Initial score ${state.progress.initialScore ?? state.progress.unlockScore} pts • Mental Assessment unlocked.',
              color: teal,
              onTap: state.openingAssessment ? null : _openMentalAssessment,
            ),
        ],
      ),
      progress: _dashboardList([
        Text('View Progress', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        DashboardStatTile(
          icon: LucideIcons.clipboardCheck,
          label: 'Surveys Completed',
          value: '${state.completedSurveys}',
          color: teal,
        ),
        const SizedBox(height: 12),
        DashboardStatTile(
          icon: LucideIcons.messagesSquare,
          label: 'Total Answers',
          value: '${state.totalAnswers}',
          color: const Color(0xFFC44536),
        ),
        const SizedBox(height: 12),
        DashboardStatTile(
          icon: LucideIcons.calendar,
          label: 'Days Active',
          value: '${state.daysActive}',
          color: AtkPalette.clinicalInk,
        ),
        const SizedBox(height: 24),
        AssessmentProgressSection(summary: state.progress),
      ]),
      account: ProfileScreen(onLogout: _logout, onProfileUpdated: _loadName),
    );
  }

  Widget _dashboardList(List<Widget> children) {
    return ResponsiveContent(
      maxWidth: 1400,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 40),
        children: children,
      ),
    );
  }
}
