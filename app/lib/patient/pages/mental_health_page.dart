import 'dart:async';

import 'package:atk/patient/pages/profile_page.dart';
import 'package:atk/patient/widgets/patient_dashboard.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/bloc/survey_question_cubit.dart';
import 'package:atk/patient/models/survey_args.dart';
import 'package:atk/patient/services/api_client.dart';
import 'package:atk/patient/widgets/responsive_content.dart';

import 'survey_question_page.dart';

class MentalHealthPage extends StatefulWidget {
  const MentalHealthPage({super.key});

  @override
  State<MentalHealthPage> createState() => _MentalHealthPageState();
}

typedef _MentalDashboardState = ({
  int? score,
  int? initialScore,
  bool? initialHasSubstanceUse,
  String? name,
  int completedSurveys,
  int totalAnswers,
  int daysActive,
  bool openingAssessment,
  String? assessmentStatus,
  String? initialStatus,
});

class _MentalHealthPageState extends State<MentalHealthPage> {
  final _updates = StreamController<_MentalDashboardState>();

  _MentalDashboardState get _currentState => (
    score: _score,
    initialScore: _initialScore,
    initialHasSubstanceUse: _initialHasSubstanceUse,
    name: _name,
    completedSurveys: _completedSurveys,
    totalAnswers: _totalAnswers,
    daysActive: _daysActive,
    openingAssessment: _openingAssessment,
    assessmentStatus: _assessmentStatus,
    initialStatus: _initialStatus,
  );

  void _updateState(VoidCallback update) {
    if (!mounted) return;
    update();
    _updates.add(_currentState);
  }

  static const Color teal = Color(0xFF197278);

  int _tab = 0;
  int? _score;
  int? _initialScore;
  bool? _initialHasSubstanceUse;
  String? _name = ApiClient.cachedDisplayName;
  int _completedSurveys = 0;
  int _totalAnswers = 0;
  int _daysActive = 0;
  bool _openingAssessment = false;
  String? _assessmentStatus;
  String? _initialStatus;

  @override
  void initState() {
    super.initState();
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
        if (!_openingAssessment && _assessmentStatus == null) {
          _assessmentStatus = status['standaloneMentalStatus'] as String? ??
              (status['mental'] as Map<String, dynamic>?)?['status'] as String?;
          final mental = status['mental'] as Map<String, dynamic>?;
          if (_assessmentStatus == 'COMPLETED') {
            _score = mental?['score'] as int?;
          }
        }
        final initial = status['initial'] as Map<String, dynamic>?;
        _initialStatus = initial?['status'] as String?;
        if (initial?['hasCompleted'] == true) {
          _initialStatus = 'COMPLETED';
        }
        _initialHasSubstanceUse = initial?['hasSubstanceUse'] as bool?;
        _initialScore = initial?['score'] as int?;
      });
    } on ApiException {
      // The assessment action can still be used if status is unavailable.
    }
  }

  Future<void> _openInitialAssessment() async {
    _updateState(() => _openingAssessment = true);
    try {
      final response = await ApiClient.startSurvey('INITIAL');
      if (!mounted) return;
      final args = SurveyArgs.fromJson(response);
      _updateState(() => _initialStatus = 'IN_PROGRESS');
      final completed = await Navigator.of(context).push<int>(
        MaterialPageRoute(
          builder: (_) => BlocProvider(
            create: (_) => SurveyQuestionCubit(args),
            child: SurveyQuestionPage(args: args),
          ),
        ),
      );
      if (!mounted || completed == null) return;
      _updateState(() {
        _initialStatus = 'COMPLETED';
        _initialScore = completed;
      });
      if (mounted) await _loadAssessmentStatus();
      if (completed > 30 && mounted) {
        await _openMentalAssessment();
      }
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
      if (mounted) _updateState(() => _openingAssessment = false);
    }
  }

  Future<void> _openMentalAssessment() async {
    _updateState(() => _openingAssessment = true);
    try {
      final response = await ApiClient.startSurvey('MENTAL_STANDALONE');
      if (!mounted) return;
      final args = SurveyArgs.fromJson(response);
      _updateState(() => _assessmentStatus = 'IN_PROGRESS');
      final completed = await Navigator.of(context).push<int>(
        MaterialPageRoute(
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
      if (mounted) await _loadAssessmentStatus();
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
      if (mounted) _updateState(() => _openingAssessment = false);
    }
  }

  Future<void> _logout() async {
    await ApiClient.logout();
    if (mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
    }
  }

  @override
  void dispose() {
    _updates.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_MentalDashboardState>(
      stream: _updates.stream,
      initialData: _currentState,
      builder: (context, snapshot) => _buildDashboard(context, snapshot.requireData),
    );
  }

  Widget _buildDashboard(BuildContext context, _MentalDashboardState state) {
    final status = switch (state.assessmentStatus) {
      'IN_PROGRESS' => 'In progress',
      'COMPLETED' => 'Completed',
      _ => 'Not started',
    };
    return PatientDashboard(
      tab: _tab,
      onTabSelected: (tab) => setState(() => _tab = tab),
      color: teal,
      name: state.name,
      title: 'Mental Health',
      onLogout: _logout,
      onProfileUpdated: _loadName,
      home: PatientDashboardHome(
        name: state.name,
        category: 'Mental Health',
        categoryIcon: Icons.psychology,
        completedSurveys: state.completedSurveys,
        totalAnswers: state.totalAnswers,
        surveyDays: state.daysActive,
        daysLabel: 'Days Active',
        quote: 'One day at a time.',
        onLogout: _logout,
        onOpenAccount: () => setState(() => _tab = 2),
        onProfileUpdated: _loadName,
        actions: [
          DashboardActionTile(
            icon: Icons.assignment_turned_in,
            title: state.openingAssessment
                ? 'Opening assessment…'
                : switch (state.initialStatus) {
                    'IN_PROGRESS' => 'Resume Initial Assessment',
                    'COMPLETED' => 'Retake Initial Assessment',
                    _ => 'Start Initial Assessment',
                  },
            description: state.initialStatus == 'IN_PROGRESS'
                ? 'Continue where you left off.'
                : state.initialStatus == 'COMPLETED'
                    ? 'Completed • Score: ${state.initialScore ?? 0} pts'
                    : 'Complete this first step in your journey.',
            color: const Color(0xFF4F46E5),
            onTap: state.openingAssessment ? null : _openInitialAssessment,
          ),
          const SizedBox(height: 16),
          if (!(state.initialStatus == 'COMPLETED' &&
              state.initialHasSubstanceUse == false &&
              (state.initialScore ?? 0) <= 30))
            DashboardActionTile(
              icon: Icons.psychology_outlined,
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
                      : 'Emotional balance, anxiety, stress, and wellbeing telemetry.',
              color: teal,
              onTap: state.openingAssessment ? null : _openMentalAssessment,
            ),
        ],
      ),
      progress: _dashboardList([
        Text('View Progress', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: const Icon(
              Icons.assignment_turned_in_outlined,
              color: Color(0xFF4F46E5),
            ),
            title: const Text('Initial Assessment'),
            subtitle: Text(switch (state.initialStatus) {
              'IN_PROGRESS' => 'In progress',
              'COMPLETED' => 'Completed',
              _ => 'Not started',
            }),
            trailing:
                state.initialScore == null ? null : Text('${state.initialScore} points'),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(
              Icons.psychology_outlined,
              color: teal,
            ),
            title: const Text('Mental Assessment'),
            subtitle: Text(status),
            trailing: state.score == null ? null : Text('${state.score} points'),
          ),
        ),
      ]),
      account: _tab == 2
          ? ProfileScreen(onLogout: _logout, onProfileUpdated: _loadName)
          : const SizedBox.shrink(),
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
