import 'dart:async';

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
    this.mentalUnlocked = false,
    this.mentalScore,
    this.detailedDone = false,
    this.detailedInProgress = false,
    this.detailedUnlocked = false,
    this.detailedScore,
    this.unlockScore = 30,
    this.progress = const SurveyProgressSummary(),
    this.loadingStatus = false,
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
  final bool mentalUnlocked;
  final int? mentalScore;
  final bool detailedDone;
  final bool detailedInProgress;
  final bool detailedUnlocked;
  final int? detailedScore;
  final int unlockScore;
  final SurveyProgressSummary progress;
  final bool loadingStatus;
  final bool openingSurvey;
  final String? error;
  final bool signedOut;

  SurveyProgressSummary get progressSummary => progress;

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
    bool? mentalUnlocked,
    int? mentalScore,
    bool? detailedDone,
    bool? detailedInProgress,
    bool? detailedUnlocked,
    int? detailedScore,
    int? unlockScore,
    SurveyProgressSummary? progress,
    bool? loadingStatus,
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
    mentalUnlocked: mentalUnlocked ?? this.mentalUnlocked,
    mentalScore: mentalScore ?? this.mentalScore,
    detailedDone: detailedDone ?? this.detailedDone,
    detailedInProgress: detailedInProgress ?? this.detailedInProgress,
    detailedUnlocked: detailedUnlocked ?? this.detailedUnlocked,
    detailedScore: detailedScore ?? this.detailedScore,
    unlockScore: unlockScore ?? this.unlockScore,
    progress: progress ?? this.progress,
    loadingStatus: loadingStatus ?? this.loadingStatus,
    openingSurvey: openingSurvey ?? this.openingSurvey,
    error: clearError ? null : error ?? this.error,
    signedOut: signedOut ?? this.signedOut,
  );
}

class AddictionDashboardCubit extends Cubit<AddictionDashboardState> {
  AddictionDashboardCubit()
    : super(AddictionDashboardState(name: ApiClient.cachedDisplayName)) {
    _profileSub = ApiClient.profileUpdates.listen((profile) {
      final fullName = (profile['fullName'] as String?)?.trim();
      if (!isClosed && fullName != null && fullName.isNotEmpty) {
        emit(state.copyWith(name: fullName));
      }
    });
  }

  StreamSubscription<Map<String, dynamic>>? _profileSub;

  @override
  Future<void> close() async {
    await _profileSub?.cancel();
    return super.close();
  }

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

  int _statusRequest = 0;

  Future<void> loadSurveyStatus() async {
    final request = ++_statusRequest;
    emit(state.copyWith(loadingStatus: true, clearError: true));
    try {
      final statusFuture = ApiClient.surveyStatus();
      final accountFuture = ApiClient.getAccountProfile().catchError(
        (_) => <String, dynamic>{},
      );
      final data = await statusFuture;
      final account = await accountFuture;
      if (isClosed || request != _statusRequest) return;
      final initial = data['initial'] as Map<String, dynamic>?;
      final summary = SurveyProgressSummary.fromStatusJson(data);
      final stats = data['stats'] as Map<String, dynamic>?;
      final profile = account['profile'] as Map<String, dynamic>?;
      final resolvedName =
          (profile?['fullName'] ?? account['email']) as String?;
      emit(
        state.copyWith(
          name: resolvedName,
          initialDone: summary.initialDone,
          initialInProgress: summary.initialInProgress,
          initialHasSubstanceUse: initial?['hasSubstanceUse'] as bool?,
          initialScore: summary.initialScore,
          mentalDone: summary.mentalDone,
          mentalInProgress: summary.mentalInProgress,
          mentalUnlocked: summary.mentalUnlocked,
          mentalScore: summary.mentalScore,
          detailedDone: summary.detailedDone,
          detailedInProgress: summary.detailedInProgress,
          detailedScore: summary.detailedScore,
          detailedUnlocked: summary.detailedUnlocked,
          unlockScore: summary.unlockScore,
          progress: summary,
          completedSurveys: stats?['completedSurveys'] as int? ?? 0,
          totalAnswers: stats?['totalAnswers'] as int? ?? 0,
          surveyDays: stats?['surveyDays'] as int? ?? 0,
        ),
      );
    } on ApiException catch (error) {
      if (isClosed || request != _statusRequest) return;
      if (error.statusCode == 401) {
        await ApiClient.logout();
        if (!isClosed) emit(state.copyWith(signedOut: true));
        return;
      }
      if (!isClosed) emit(state.copyWith(error: error.message));
    } catch (_) {
      if (!isClosed && request == _statusRequest) {
        emit(state.copyWith(error: 'Could not load your survey status.'));
      }
    } finally {
      if (!isClosed && request == _statusRequest) {
        emit(state.copyWith(loadingStatus: false));
      }
    }
  }
}
