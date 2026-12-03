/// A resolved question/answer pair from a patient assessment record.
class PatientQuestionAnswer {
  const PatientQuestionAnswer({
    required this.questionId,
    required this.question,
    required this.answer,
    this.section = '',
  });

  final String questionId;
  final String question;
  final String answer;
  final String section;

  factory PatientQuestionAnswer.fromJson(Map<String, dynamic> json) {
    return PatientQuestionAnswer(
      questionId: (json['questionId'] ?? '').toString(),
      question: (json['question'] ?? 'Question').toString(),
      answer: (json['answer'] ?? '').toString(),
      section: (json['section'] ?? '').toString(),
    );
  }
}

/// A single patient assessment entry returned in `history` / `recentHistory`.
class PatientHistoryItem {
  const PatientHistoryItem({
    required this.id,
    required this.type,
    required this.title,
    required this.status,
    required this.score,
    required this.answeredCount,
    this.createdAt,
    this.updatedAt,
    this.completedAt,
    this.questionAnswers = const [],
  });

  final String id;
  final String type;
  final String title;

  /// Always one of `Completed`, `In progress`, or `Pending`.
  final String status;
  final int score;
  final int answeredCount;
  final String? createdAt;
  final String? updatedAt;
  final String? completedAt;
  final List<PatientQuestionAnswer> questionAnswers;

  factory PatientHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawStatus = (json['status'] ?? '').toString().trim().toLowerCase();
    final answeredCount = (json['answeredCount'] as num?)?.toInt() ?? 0;
    final completedAt = json['completedAt']?.toString();
    final String normalizedStatus;
    if (rawStatus == 'completed' || (completedAt != null && completedAt.isNotEmpty)) {
      normalizedStatus = 'Completed';
    } else if (rawStatus == 'in progress' ||
        rawStatus == 'in_progress' ||
        (rawStatus != 'pending' && answeredCount > 0)) {
      normalizedStatus = 'In progress';
    } else {
      normalizedStatus = 'Pending';
    }

    final qaList = (json['questionAnswers'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .map((e) => PatientQuestionAnswer.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    return PatientHistoryItem(
      id: (json['id'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      title: (json['title'] ?? json['type'] ?? 'Assessment').toString(),
      status: normalizedStatus,
      score: (json['score'] as num?)?.toInt() ?? 0,
      answeredCount: answeredCount > 0 ? answeredCount : qaList.length,
      createdAt: json['createdAt']?.toString(),
      updatedAt: json['updatedAt']?.toString(),
      completedAt: completedAt,
      questionAnswers: qaList,
    );
  }
}

/// Parsed per-assessment completion status, score summary, and recent history from `/v1/surveys/status`.
class SurveyProgressSummary {
  const SurveyProgressSummary({
    this.initialDone = false,
    this.initialInProgress = false,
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
    this.completedSurveysCount = 0,
    this.recentHistory,
    this.history = const [],
  });

  final bool initialDone;
  final bool initialInProgress;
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
  final int completedSurveysCount;
  final PatientHistoryItem? recentHistory;
  final List<PatientHistoryItem> history;

  /// True once the Initial assessment is completed with at least [unlockScore].
  bool get passedInitialThreshold =>
      initialDone && (initialScore ?? 0) >= unlockScore;

  factory SurveyProgressSummary.fromStatusJson(Map<String, dynamic> data) {
    final initial = data['initial'] as Map<String, dynamic>?;
    final mental = data['mental'] as Map<String, dynamic>?;
    final detailed = data['detailed'] as Map<String, dynamic>?;
    final detailedLatest = detailed?['latest'] as Map<String, dynamic>?;
    final stats = data['stats'] as Map<String, dynamic>?;
    final unlockScore = (data['unlockScore'] as num?)?.toInt() ?? 30;
    final initialDone =
        initial?['hasCompleted'] == true || initial?['status'] == 'COMPLETED';
    final initialScore = (initial?['score'] as num?)?.toInt();
    final thresholdUnlocked =
        initialDone && (initialScore ?? 0) >= unlockScore;

    final historyList = (data['history'] as List<dynamic>? ?? const [])
        .whereType<Map>()
        .take(10)
        .map((e) => PatientHistoryItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final recentRaw = data['recentHistory'];
    final recent = recentRaw is Map
        ? PatientHistoryItem.fromJson(Map<String, dynamic>.from(recentRaw))
        : (historyList.isNotEmpty ? historyList.first : null);

    final completedCount =
        (stats?['completedSurveys'] as num?)?.toInt() ??
        historyList.where((h) => h.status == 'Completed').length;

    return SurveyProgressSummary(
      initialDone: initialDone,
      initialInProgress: initial?['status'] == 'IN_PROGRESS',
      initialScore: initialScore,
      mentalDone:
          mental?['hasCompleted'] == true || mental?['status'] == 'COMPLETED',
      mentalInProgress: mental?['status'] == 'IN_PROGRESS',
      mentalUnlocked:
          (data['mentalUnlocked'] as bool?) ??
          (mental?['unlocked'] as bool?) ??
          thresholdUnlocked,
      mentalScore: (mental?['score'] as num?)?.toInt(),
      detailedDone:
          detailedLatest?['hasCompleted'] == true ||
          detailedLatest?['status'] == 'COMPLETED',
      detailedInProgress: detailedLatest?['status'] == 'IN_PROGRESS',
      detailedUnlocked:
          (detailed?['unlocked'] as bool?) ?? thresholdUnlocked,
      detailedScore: (detailedLatest?['score'] as num?)?.toInt(),
      unlockScore: unlockScore,
      completedSurveysCount: completedCount,
      recentHistory: recent,
      history: historyList,
    );
  }
}
