import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/models/survey_progress.dart';
import 'package:atk/patient/services/api_client.dart';

class AddictionDashboardState {
  const AddictionDashboardState({
    this.tab = 0,
    this.name,
    this.completedSurveys = 0,
    this.totalAnswers = 0,
    this.surveyDays = 0,
    this.initialDone = false,
    this.initialInProgress = false,
    this.initialHasSubstanceUse,
    this.initialScore,
    this.mentalDone = false,
    this.mentalInProgress = false,
    this.mentalScore,
    this.detailedDone = false,
    this.detailedInProgress = false,
    this.detailedUnlocked = false,
    this.detailedScore,
    this.openingSurvey = false,
    this.error,
    this.signedOut = false,
  });

  final int tab;
  final String? name;
  final int completedSurveys;
  final int totalAnswers;
  final int surveyDays;
  final bool initialDone;
  final bool initialInProgress;
  final bool? initialHasSubstanceUse;
  final int? initialScore;
  final bool mentalDone;
  final bool mentalInProgress;
  final int? mentalScore;
  final bool detailedDone;
  final bool detailedInProgress;
  final bool detailedUnlocked;
  final int? detailedScore;
  final bool openingSurvey;
  final String? error;
  final bool signedOut;

  SurveyProgressSummary get progressSummary => SurveyProgressSummary(
    initialDone: initialDone,
    initialInProgress: initialInProgress,
    initialScore: initialScore,
    mentalDone: mentalDone,
    mentalInProgress: mentalInProgress,
    mentalScore: mentalScore,
    detailedDone: detailedDone,
    detailedInProgress: detailedInProgress,
    detailedUnlocked: detailedUnlocked,
    detailedScore: detailedScore,
  );

  AddictionDashboardState copyWith({
    int? tab,
    String? name,
    int? completedSurveys,
    int? totalAnswers,
    int? surveyDays,
    bool? initialDone,
    bool? initialInProgress,
    bool? initialHasSubstanceUse,
    int? initialScore,
    bool? mentalDone,
    bool? mentalInProgress,
    int? mentalScore,
    bool? detailedDone,
    bool? detailedInProgress,
    bool? detailedUnlocked,
    int? detailedScore,
    bool? openingSurvey,
    String? error,
    bool clearError = false,
    bool? signedOut,
  }) => AddictionDashboardState(
    tab: tab ?? this.tab,
    name: name ?? this.name,
    completedSurveys: completedSurveys ?? this.completedSurveys,
    totalAnswers: totalAnswers ?? this.totalAnswers,
    surveyDays: surveyDays ?? this.surveyDays,
    initialDone: initialDone ?? this.initialDone,
    initialInProgress: initialInProgress ?? this.initialInProgress,
    initialHasSubstanceUse:
        initialHasSubstanceUse ?? this.initialHasSubstanceUse,
    initialScore: initialScore ?? this.initialScore,
    mentalDone: mentalDone ?? this.mentalDone,
    mentalInProgress: mentalInProgress ?? this.mentalInProgress,
    mentalScore: mentalScore ?? this.mentalScore,
    detailedDone: detailedDone ?? this.detailedDone,
    detailedInProgress: detailedInProgress ?? this.detailedInProgress,
    detailedUnlocked: detailedUnlocked ?? this.detailedUnlocked,
    detailedScore: detailedScore ?? this.detailedScore,
    openingSurvey: openingSurvey ?? this.openingSurvey,
    error: clearError ? null : error ?? this.error,
    signedOut: signedOut ?? this.signedOut,
  );
}

class AddictionDashboardCubit extends Cubit<AddictionDashboardState> {
  AddictionDashboardCubit()
    : super(AddictionDashboardState(name: ApiClient.cachedDisplayName));

  void selectTab(int index) => emit(state.copyWith(tab: index));
  void setOpeningSurvey(bool opening) =>
      emit(state.copyWith(openingSurvey: opening));
  void clearError() => emit(state.copyWith(clearError: true));

  bool _loggingOut = false;

  Future<void> logout() async {
    if (_loggingOut) return;
    _loggingOut = true;
    try {
      await ApiClient.logout();
      if (isClosed) return;
      emit(state.copyWith(signedOut: true));
    } catch (_) {
      if (isClosed) return;
      emit(state.copyWith(error: 'Could not sign out. Please try again.'));
    } finally {
      _loggingOut = false;
    }
  }

  Future<void> loadSurveyStatus() async {
    try {
      final statusFuture = ApiClient.surveyStatus();
      final accountFuture = ApiClient.getAccountProfile().catchError(
        (_) => <String, dynamic>{},
      );
      final data = await statusFuture;
      final account = await accountFuture;
      if (isClosed) return;
      final initial = data['initial'] as Map<String, dynamic>?;
      final mental = data['mental'] as Map<String, dynamic>?;
      final detailed = data['detailed'] as Map<String, dynamic>?;
      final detailedLatest = detailed?['latest'] as Map<String, dynamic>?;
      final stats = data['stats'] as Map<String, dynamic>;
      final profile = account['profile'] as Map<String, dynamic>?;
      final resolvedName =
          (profile?['fullName'] ?? account['email']) as String?;
      emit(
        state.copyWith(
          name: resolvedName,
          initialDone:
              initial?['hasCompleted'] == true ||
              initial?['status'] == 'COMPLETED',
          initialInProgress: initial?['status'] == 'IN_PROGRESS',
          initialHasSubstanceUse: initial?['hasSubstanceUse'] as bool?,
          initialScore: initial?['score'] as int?,
          mentalDone: mental?['status'] == 'COMPLETED',
          mentalInProgress: mental?['status'] == 'IN_PROGRESS',
          mentalScore: mental?['score'] as int?,
          detailedDone: detailedLatest?['status'] == 'COMPLETED',
          detailedInProgress: detailedLatest?['status'] == 'IN_PROGRESS',
          detailedScore: detailedLatest?['score'] as int?,
          detailedUnlocked: detailed?['unlocked'] as bool? ?? false,
          completedSurveys: stats['completedSurveys'] as int,
          totalAnswers: stats['totalAnswers'] as int,
          surveyDays: stats['surveyDays'] as int,
        ),
      );
    } on ApiException catch (error) {
      if (!isClosed) emit(state.copyWith(error: error.message));
    } catch (_) {
      if (!isClosed) {
        emit(state.copyWith(error: 'Could not load your survey status.'));
      }
    }
  }
}
