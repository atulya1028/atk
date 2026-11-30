import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:atk/patient/models/survey_args.dart';
import 'package:atk/patient/pages/survey_questions.dart';
import 'package:atk/patient/services/api_client.dart';

class SurveyQuestionState {
  const SurveyQuestionState({
    required this.page,
    required this.answers,
    this.busy = false,
    this.error,
    this.numberError,
    this.completed = false,
    this.score,
  });

  final int page;
  final Map<String, String> answers;
  final bool busy;
  final String? error;
  final String? numberError;
  final bool completed;
  final int? score;

  SurveyQuestionState copyWith({
    int? page,
    Map<String, String>? answers,
    bool? busy,
    String? error,
    bool clearError = false,
    String? numberError,
    bool clearNumberError = false,
    bool? completed,
    int? score,
  }) => SurveyQuestionState(
    page: page ?? this.page,
    answers: answers ?? this.answers,
    busy: busy ?? this.busy,
    error: clearError ? null : error ?? this.error,
    numberError: clearNumberError ? null : numberError ?? this.numberError,
    completed: completed ?? this.completed,
    score: score ?? this.score,
  );
}

class SurveyQuestionCubit extends Cubit<SurveyQuestionState> {
  SurveyQuestionCubit(this.args)
    : super(
        SurveyQuestionState(
          page: _initialPage(
            _visibleItemsFor(args, args.answers),
            args.answers,
          ),
          answers: _pruneHiddenAnswers(args, args.answers),
        ),
      );

  static int _initialPage(
    List<SurveyItem> visible,
    Map<String, String> answers,
  ) {
    if (visible.isEmpty) return -1;
    final unanswered = _firstUnanswered(visible, answers);
    return unanswered == -1 ? visible.length - 1 : unanswered;
  }

  final SurveyArgs args;

  static final _logicDependencies = <({RegExp pattern, String questionId, String expected})>[
    (
      pattern: RegExp(r'past substance use\?\s*=\s*yes', caseSensitive: false),
      questionId: '36',
      expected: 'yes',
    ),
    (
      pattern: RegExp(
        r'recently reduced or stopped drinking\s*=\s*yes',
        caseSensitive: false,
      ),
      questionId: '52',
      expected: 'yes',
    ),
    (
      pattern: RegExp(r'withdrawal symptoms\s*=\s*yes', caseSensitive: false),
      questionId: '62',
      expected: 'yes',
    ),
    (
      pattern: RegExp(
        r'ever needed medical help\s*=\s*yes',
        caseSensitive: false,
      ),
      questionId: '58',
      expected: 'yes',
    ),
    (
      pattern: RegExp(
        r'past treatment for substance use\?\s*=\s*yes',
        caseSensitive: false,
      ),
      questionId: '37',
      expected: 'yes',
    ),
  ];

  static final _alwaysShowPattern = RegExp(
    r'^always show$',
    caseSensitive: false,
  );
  static final _femaleGenderPattern = RegExp(
    r'gender\s*=\s*female',
    caseSensitive: false,
  );

  static List<SurveyItem> _visibleItemsFor(
    SurveyArgs args,
    Map<String, String> answers,
  ) {
    if (args.type != 'INITIAL') return args.questions;
    final byId = {for (final q in args.questions) q.id: q};
    final memo = <String, bool>{};

    bool isVisible(SurveyItem question, Set<String> visiting) {
      final cached = memo[question.id];
      if (cached != null) return cached;
      if (visiting.contains(question.id)) return true;

      final logic = (question.logic ?? '').trim();
      if (logic.isEmpty || _alwaysShowPattern.hasMatch(logic)) {
        memo[question.id] = true;
        return true;
      }

      visiting.add(question.id);
      var visible = true;

      for (final depRule in _logicDependencies) {
        if (depRule.pattern.hasMatch(logic)) {
          final dep = byId[depRule.questionId];
          if (dep == null || !isVisible(dep, visiting)) {
            visible = false;
            break;
          }
          final answer = (answers[dep.id] ?? '').trim().toLowerCase();
          if (answer != depRule.expected) {
            visible = false;
            break;
          }
        }
      }

      if (visible && _femaleGenderPattern.hasMatch(logic)) {
        final genderQuestion = byId['2'];
        if (genderQuestion != null) {
          visible = (answers[genderQuestion.id] ?? '').trim().toLowerCase() ==
              'female';
        } else if (args.patientGender != null &&
            args.patientGender!.trim().isNotEmpty) {
          visible = args.patientGender!.trim().toLowerCase() == 'female';
        }
      }

      visiting.remove(question.id);
      memo[question.id] = visible;
      return visible;
    }

    return args.questions
        .where((question) => isVisible(question, <String>{}))
        .toList();
  }

  static Map<String, String> _pruneHiddenAnswers(
    SurveyArgs args,
    Map<String, String> answers,
  ) {
    final visibleIds = _visibleItemsFor(args, answers)
        .map((question) => question.id)
        .toSet();
    return {
      for (final entry in answers.entries)
        if (visibleIds.contains(entry.key)) entry.key: entry.value,
    };
  }

  List<SurveyItem> get items => _visibleItemsFor(args, state.answers);
  int get totalPages => items.length;
  int get answeredCount =>
      items.where((item) => state.answers.containsKey(item.id)).length;

  double get progress => totalPages == 0 ? 0 : answeredCount / totalPages;

  int get percent => totalPages == 0 ? 0 : answeredCount * 100 ~/ totalPages;

  static int _firstUnanswered(
    List<SurveyItem> items,
    Map<String, String> answers,
  ) {
    return items.indexWhere((item) => !answers.containsKey(item.id));
  }

  void validateNumber(SurveyItem item, String rawValue) {
    final value = int.tryParse(rawValue.trim());
    if (value == null || value < (item.min ?? 0) || value > (item.max ?? 999)) {
      emit(
        state.copyWith(
          numberError:
              'Enter a whole number from ${item.min ?? 0} to ${item.max ?? 999}.',
        ),
      );
      return;
    }
    emit(state.copyWith(clearNumberError: true));
    answer(item, value.toString());
  }

  bool get canGoBack => !state.busy && !state.completed && state.page > 0;

  bool get canGoForward {
    final currentItems = items;
    if (state.busy ||
        state.completed ||
        state.page < 0 ||
        state.page >= currentItems.length) {
      return false;
    }
    return state.answers.containsKey(currentItems[state.page].id);
  }

  void previousPage() {
    if (!canGoBack) return;
    emit(
      state.copyWith(
        page: state.page - 1,
        clearError: true,
        clearNumberError: true,
      ),
    );
  }

  Future<void> nextPage() async {
    final currentItems = items;
    if (!canGoForward) return;
    final nextIndex = state.page + 1;
    if (nextIndex < currentItems.length) {
      emit(
        state.copyWith(
          page: nextIndex,
          clearError: true,
          clearNumberError: true,
        ),
      );
      return;
    }
    final remaining = _firstUnanswered(currentItems, state.answers);
    if (remaining == -1) {
      emit(state.copyWith(busy: true, clearError: true, clearNumberError: true));
      await _complete();
    } else {
      emit(
        state.copyWith(
          page: remaining,
          clearError: true,
          clearNumberError: true,
        ),
      );
    }
  }

  Future<void> answer(SurveyItem item, String value) async {
    final currentItems = items;
    if (state.busy ||
        state.completed ||
        state.page < 0 ||
        state.page >= currentItems.length ||
        currentItems[state.page].id != item.id) {
      return;
    }
    final answerValue = item.kind == AnswerKind.number
        ? int.tryParse(value)
        : item.options.indexOf(value);
    if (answerValue == null ||
        (item.kind == AnswerKind.choice && answerValue < 0) ||
        (item.kind == AnswerKind.number &&
            (answerValue < (item.min ?? 0) ||
                answerValue > (item.max ?? 999)))) {
      return;
    }

    emit(state.copyWith(busy: true, clearError: true, clearNumberError: true));
    final updatedAnswers = Map<String, String>.of(state.answers)
      ..[item.id] = value;
    final nextVisible = _visibleItemsFor(args, updatedAnswers);
    final prunedAnswers = _pruneHiddenAnswers(args, updatedAnswers);
    final apiAnswers = <String, int>{};
    for (final question in nextVisible) {
      final answer = prunedAnswers[question.id];
      if (answer != null) {
        apiAnswers[question.id] = question.kind == AnswerKind.number
            ? int.parse(answer)
            : question.options.indexOf(answer);
      }
    }

    try {
      await ApiClient.saveSurveyAnswers(args.id, apiAnswers);
      if (isClosed) return;
      final answeredIndex = nextVisible.indexWhere((q) => q.id == item.id);
      final remainingUnanswered = _firstUnanswered(nextVisible, prunedAnswers);
      final int targetPage;
      var shouldComplete = false;
      if (answeredIndex >= 0 && answeredIndex + 1 < nextVisible.length) {
        targetPage = answeredIndex + 1;
      } else if (remainingUnanswered == -1) {
        targetPage = answeredIndex >= 0 ? answeredIndex : state.page;
        shouldComplete = true;
      } else {
        targetPage = remainingUnanswered;
      }
      emit(
        state.copyWith(
          answers: prunedAnswers,
          busy: shouldComplete,
          page: targetPage,
        ),
      );
      if (shouldComplete) await _complete();
    } on ApiException catch (error) {
      if (!isClosed) emit(state.copyWith(busy: false, error: error.message));
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          busy: false,
          error: 'Could not save your answer. Check your connection and try again.',
        ),
      );
    }
  }

  Future<void> finish() async {
    if (state.busy || state.completed || state.page != -1) return;
    emit(state.copyWith(busy: true, clearError: true));
    await _complete();
  }

  Future<void> _complete() async {
    try {
      final score = await ApiClient.completeSurvey(args.id);
      if (!isClosed) {
        emit(state.copyWith(busy: false, completed: true, score: score));
      }
    } on ApiException catch (error) {
      if (!isClosed) emit(state.copyWith(busy: false, error: error.message));
    } catch (_) {
      if (!isClosed) {
        emit(
          state.copyWith(
            busy: false,
            error: 'Could not finish the assessment. Try again.',
          ),
        );
      }
    }
  }

  void clearError() => emit(state.copyWith(clearError: true));
}
