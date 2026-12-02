/// Parsed per-assessment completion status and score summary from `/v1/surveys/status`.
class SurveyProgressSummary {
  const SurveyProgressSummary({
    this.initialDone = false,
    this.initialInProgress = false,
    this.initialScore,
    this.mentalDone = false,
    this.mentalInProgress = false,
    this.mentalScore,
    this.detailedDone = false,
    this.detailedInProgress = false,
    this.detailedUnlocked = false,
    this.detailedScore,
    this.unlockScore = 30,
  });

  final bool initialDone;
  final bool initialInProgress;
  final int? initialScore;
  final bool mentalDone;
  final bool mentalInProgress;
  final int? mentalScore;
  final bool detailedDone;
  final bool detailedInProgress;
  final bool detailedUnlocked;
  final int? detailedScore;
  final int unlockScore;

  factory SurveyProgressSummary.fromStatusJson(Map<String, dynamic> data) {
    final initial = data['initial'] as Map<String, dynamic>?;
    final mental = data['mental'] as Map<String, dynamic>?;
    final detailed = data['detailed'] as Map<String, dynamic>?;
    final detailedLatest = detailed?['latest'] as Map<String, dynamic>?;
    return SurveyProgressSummary(
      initialDone:
          initial?['hasCompleted'] == true || initial?['status'] == 'COMPLETED',
      initialInProgress: initial?['status'] == 'IN_PROGRESS',
      initialScore: (initial?['score'] as num?)?.toInt(),
      mentalDone:
          mental?['hasCompleted'] == true || mental?['status'] == 'COMPLETED',
      mentalInProgress: mental?['status'] == 'IN_PROGRESS',
      mentalScore: (mental?['score'] as num?)?.toInt(),
      detailedDone:
          detailedLatest?['hasCompleted'] == true ||
          detailedLatest?['status'] == 'COMPLETED',
      detailedInProgress: detailedLatest?['status'] == 'IN_PROGRESS',
      detailedUnlocked: detailed?['unlocked'] as bool? ?? false,
      detailedScore: (detailedLatest?['score'] as num?)?.toInt(),
      unlockScore: (data['unlockScore'] as num?)?.toInt() ?? 30,
    );
  }
}
