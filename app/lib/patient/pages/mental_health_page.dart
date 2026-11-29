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

  static const Color ink = Color(0xFF283D3B);
  static const Color teal = Color(0xFF197278);

  int _tab = 0;
  int? _score;
  int? _initialScore;
  String? _name;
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
      await _showInitialScoreDialog(completed);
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
      await _showMentalScoreDialog(completed);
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

  Future<void> _showInitialScoreDialog(int score) async {
    final isOver30 = score > 30;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                color: Color(0xFF4F46E5),
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Initial Assessment Complete',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Your initial screening responses have been evaluated.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: const Color(0xFF4F46E5).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF4F46E5).withValues(alpha: 0.2),
                ),
              ),
              child: Column(
                children: [
                  const Text(
                    'CLINICAL SCORE',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4F46E5),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$score',
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w900,
                      color: ink,
                    ),
                  ),
                  Text(
                    'points',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isOver30
                    ? const Color(0xFFE8F5E9)
                    : const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    isOver30 ? Icons.psychology_rounded : Icons.info_outline,
                    color: isOver30
                        ? const Color(0xFF2E7D32)
                        : const Color(0xFFE65100),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isOver30
                          ? 'Score > 30: Proceeding to Mental Assessment...'
                          : 'Initial assessment recorded.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isOver30
                            ? const Color(0xFF1B5E20)
                            : const Color(0xFFBF360C),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF4F46E5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              isOver30 ? 'Proceed to Mental Assessment' : 'Continue',
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showMentalScoreDialog(int score) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: teal.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.psychology_rounded,
                color: teal,
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Mental Health Score',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Your mental health assessment has been calculated.',
              style: TextStyle(color: Colors.grey, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: teal.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: teal.withValues(alpha: 0.2)),
              ),
              child: Column(
                children: [
                  const Text(
                    'ASSESSMENT SCORE',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold,
                      color: teal,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$score',
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.w900,
                      color: ink,
                    ),
                  ),
                  Text(
                    'points',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            style: FilledButton.styleFrom(
              backgroundColor: teal,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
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
          ? ProfileScreen(onLogout: _logout)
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
