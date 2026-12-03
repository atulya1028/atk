import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/models/survey_progress.dart';
import 'package:atk/patient/services/api_client.dart';

class HomeState {
  const HomeState({
    this.selectedTab = 0,
    this.name,
    this.completedSurveys,
    this.totalAnswers,
    this.surveyDays,
    this.progress = const SurveyProgressSummary(),
    this.loading = true,
    this.loggingOut = false,
    this.error,
    this.signedOut = false,
  });

  final int selectedTab;
  final String? name;
  final int? completedSurveys;
  final int? totalAnswers;
  final int? surveyDays;
  final SurveyProgressSummary progress;
  final bool loading;
  final bool loggingOut;
  final String? error;
  final bool signedOut;

  HomeState copyWith({
    int? selectedTab,
    String? name,
    int? completedSurveys,
    int? totalAnswers,
    int? surveyDays,
    SurveyProgressSummary? progress,
    bool? loading,
    bool? loggingOut,
    String? error,
    bool clearError = false,
    bool? signedOut,
  }) => HomeState(
    selectedTab: selectedTab ?? this.selectedTab,
    name: name ?? this.name,
    completedSurveys: completedSurveys ?? this.completedSurveys,
    totalAnswers: totalAnswers ?? this.totalAnswers,
    surveyDays: surveyDays ?? this.surveyDays,
    progress: progress ?? this.progress,
    loading: loading ?? this.loading,
    loggingOut: loggingOut ?? this.loggingOut,
    error: clearError ? null : error ?? this.error,
    signedOut: signedOut ?? this.signedOut,
  );
}

class HomeCubit extends Cubit<HomeState> {
  HomeCubit() : super(HomeState(name: ApiClient.cachedDisplayName)) {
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

  void selectTab(int index) => emit(state.copyWith(selectedTab: index));
  void clearError() => emit(state.copyWith(clearError: true));

  Future<void> loadSurveyStats() async {
    // Only show full-page loading before the initial stats arrive so
    // subsequent background refreshes keep the dashboard steady in place.
    emit(state.copyWith(loading: state.completedSurveys == null, clearError: true));
    try {
      final statusFuture = ApiClient.surveyStatus();
      final accountFuture = ApiClient.getAccountProfile().catchError(
        (_) => <String, dynamic>{},
      );
      final data = await statusFuture;
      final account = await accountFuture;
      if (isClosed) return;
      final stats = data['stats'] as Map<String, dynamic>;
      final profile = account['profile'] as Map<String, dynamic>?;
      final resolvedName =
          (profile?['fullName'] ?? account['email']) as String?;
      emit(
        state.copyWith(
          loading: false,
          name: resolvedName,
          completedSurveys: stats['completedSurveys'] as int,
          totalAnswers: stats['totalAnswers'] as int,
          surveyDays: stats['surveyDays'] as int,
          progress: SurveyProgressSummary.fromStatusJson(data),
        ),
      );
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await ApiClient.logout();
        if (!isClosed) emit(state.copyWith(loading: false, signedOut: true));
        return;
      }
      if (!isClosed) emit(state.copyWith(loading: false, error: error.message));
    } catch (_) {
      if (!isClosed) {
        emit(
          state.copyWith(
            loading: false,
            error: 'Could not load your survey progress.',
          ),
        );
      }
    }
  }

  Future<void> logout() async {
    if (state.loggingOut) return;
    emit(state.copyWith(loggingOut: true, clearError: true));
    try {
      await ApiClient.logout();
      if (isClosed) return;
      emit(state.copyWith(loggingOut: false, signedOut: true));
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          loggingOut: false,
          error: 'Could not sign out. Please try again.',
        ),
      );
    }
  }
}
