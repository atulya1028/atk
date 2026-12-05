import { prisma } from "../db.js";
import { isInitialQuestion } from "../survey_question_bank.js";

export const surveyTypes = ["INITIAL", "DETAILED", "MENTAL", "MENTAL_STANDALONE"];
export const mentalSurveyTypes = ["MENTAL", "MENTAL_STANDALONE"];

export const detailedSurveyQuestions = [
  "How often do you use more than you planned to?",
  "How often have you tried to cut down without success?",
  "How often does it affect your work or studies?",
  "How often does it cause problems with family or friends?",
  "How often do you feel unable to stop even when you want to?",
].map((text, id) => ({
  id,
  text,
  options: ["Never", "Sometimes", "Often", "Almost always"].map(
    (label, index) => ({ label, score: index * 5 }),
  ),
}));

const SELF_HARM_QUESTION_PATTERN =
/\bself[\s_-]?harm\b|\bsuicid\w*\b|\bbetter off dead\b|\b(?:hurt|harm)(?:ing)? (?:yourself|myself)\b/i;
const AFFIRMATIVE_SELF_HARM_ANSWERS = new Set([
"yes",
"y",
"true",
"affirmative",
"sometimes",
"often",
"always",
"daily",
"several days",
"more than half the days",
"nearly every day",
"most days",
]);

const isSelfHarmQuestion = (question) =>
SELF_HARM_QUESTION_PATTERN.test(
  `${question?.id ?? ""} ${question?.slug ?? ""} ${question?.text ?? ""}`,
);

export const ensureSelfHarmScreeningQuestions = (questions) => {
if (!questions.length || questions.some(isSelfHarmQuestion)) return questions;

const options = [
  { label: "No", score: 0 },
  { label: "Yes", score: 0 },
];
return [
  ...questions,
  {
    id: "safety_self_harm_thoughts",
    text: "In the past 2 weeks, have you had thoughts that you would be better off dead or of hurting yourself?",
    kind: "choice",
    options,
    section: "Safety Screening",
    sectionSlug: "safety_screening",
    sectionOrder: 11,
    logic: "Always show",
  },
  {
    id: "safety_suicidality_intent",
    text: "Do you currently have any intent or plan to harm yourself?",
    kind: "choice",
    options,
    section: "Safety Screening",
    sectionSlug: "safety_screening",
    sectionOrder: 11,
    logic: "Self-harm thoughts = Yes",
  },
];
};

export const hasAffirmativeSelfHarmResponse = (questions, answers = {}) =>
questions.some((question) => {
  if (!isSelfHarmQuestion(question)) return false;
  const answer = getSelectedOptionLabel(
    question,
    answers[question.id] ?? answers[String(question.id)],
  );
  return AFFIRMATIVE_SELF_HARM_ANSWERS.has(answer);
});

// Read question definitions live from PostgreSQL on every request so direct DB
// inserts, edits, and deletes reflect immediately, while still deduplicating
// simultaneous in-flight queries per survey type.
const _questionInFlight = new Map();

/** Kept for caller compatibility; questions are always read live from PostgreSQL. */
export const invalidateQuestionsCache = (type) => {
  if (type) {
    _questionInFlight.delete(type);
  } else {
    _questionInFlight.clear();
  }
};

/** Loads ordered survey questions live from PostgreSQL for the requested [type]. */
export const questionsForType = async (type) => {
  if (type === "DETAILED") return detailedSurveyQuestions;
  // Standalone and unlocked mental surveys share the same MENTAL catalog.
  const cacheKey = type === "MENTAL_STANDALONE" ? "MENTAL" : type;
  const existing = _questionInFlight.get(cacheKey);
  if (existing) return existing;

  const loader = (async () => {
    const rows = await prisma.surveyQuestion.findMany({
      where: { surveyType: cacheKey },
      orderBy: [{ sourceOrder: "asc" }, { questionId: "asc" }],
    });
    const questionIds = new Set();
    const prompts = new Set();
    const list = rows
      .map((row) => row.definition)
      .filter((question) => {
        if (
          type === "INITIAL" &&
          !isInitialQuestion(question.id, question.sectionSlug)
        ) {
          return false;
        }
        const id = String(question.id);
        const prompt = question.text
          .normalize("NFKC")
          .toLowerCase()
          .replace(/[^\p{L}\p{N}]+/gu, " ")
          .trim();
        if (questionIds.has(id) || prompts.has(prompt)) return false;
        questionIds.add(id);
        prompts.add(prompt);
        return true;
      });
    return type === "INITIAL" ? ensureSelfHarmScreeningQuestions(list) : list;
  })().finally(() => {
    _questionInFlight.delete(cacheKey);
  });

  _questionInFlight.set(cacheKey, loader);
  return loader;
};

export const publicSurveyQuestions = (questions) =>
  questions.map((question) => ({
    id: question.id,
    text: question.text,
    kind: question.kind ?? "choice",
    options: question.options.map(({ label }) => ({ label })),
    ...(question.min == null ? {} : { min: question.min }),
    ...(question.max == null ? {} : { max: question.max }),
    ...(question.section == null ? {} : { section: question.section }),
    ...(question.sectionSlug == null
      ? {}
      : { sectionSlug: question.sectionSlug }),
    ...(question.sectionOrder == null
      ? {}
      : { sectionOrder: question.sectionOrder }),
    ...(question.logic == null ? {} : { logic: question.logic }),
  }));

export const isAnswerValid = (question, value) => {
  if (!Number.isInteger(value)) return false;
  if (question.kind === "number") {
    const min = Number.isInteger(question.min) ? question.min : 0;
    const max = Number.isInteger(question.max) ? question.max : 120;
    return value >= min && value <= max;
  }
  return Array.isArray(question.options) && value >= 0 && value < question.options.length;
};

const LOGIC_RULES = [
  {
    pattern: /self-harm thoughts\s*=\s*yes/i,
    questionId: "safety_self_harm_thoughts",
    expected: "yes",
  },
  {
    pattern: /past substance use\?\s*=\s*yes/i,
    questionId: "36",
    expected: "yes",
  },
  {
    pattern: /recently reduced or stopped drinking\s*=\s*yes/i,
    questionId: "52",
    expected: "yes",
  },
  {
    pattern: /withdrawal symptoms\s*=\s*yes/i,
    questionId: "62",
    expected: "yes",
  },
  {
    pattern: /ever needed medical help\s*=\s*yes/i,
    questionId: "58",
    expected: "yes",
  },
  {
    pattern: /past treatment for substance use\?\s*=\s*yes/i,
    questionId: "37",
    expected: "yes",
  },
];

export const getSelectedOptionLabel = (question, rawAnswer) => {
  if (!question || rawAnswer == null) return "";
  if (typeof rawAnswer === "string") return rawAnswer.trim().toLowerCase();
  if (Number.isInteger(rawAnswer) && question.options?.[rawAnswer]) {
    return String(question.options[rawAnswer].label || "")
      .trim()
      .toLowerCase();
  }
  return "";
};

/**
 * Evaluates a question's `logic` rule against the current answers map and optional patient context.
 */
export const visibleQuestionsForAnswers = (
  questions,
  answers = {},
  context = {},
) => {
  if (!Array.isArray(questions) || !questions.length) return [];
  const byId = new Map(questions.map((q) => [String(q.id), q]));
  const memo = new Map();

  const isVisible = (question, visiting = new Set()) => {
    const qid = String(question.id);
    if (memo.has(qid)) return memo.get(qid);
    if (visiting.has(qid)) return true;

    const logic = String(question.logic || "").trim();
    if (!logic || /^always show$/i.test(logic)) {
      memo.set(qid, true);
      return true;
    }

    visiting.add(qid);
    let visible = true;

    for (const rule of LOGIC_RULES) {
      if (rule.pattern.test(logic)) {
        const dep = byId.get(rule.questionId);
        if (!dep) {
          visible = false;
          break;
        }
        if (!isVisible(dep, visiting)) {
          visible = false;
          break;
        }
        const label = getSelectedOptionLabel(
          dep,
          answers[dep.id] ?? answers[String(dep.id)],
        );
        if (label !== rule.expected) {
          visible = false;
          break;
        }
      }
    }

    if (visible && /gender\s*=\s*female/i.test(logic)) {
      const genderQuestion = byId.get("2");
      if (genderQuestion) {
        const label = getSelectedOptionLabel(
          genderQuestion,
          answers[genderQuestion.id] ?? answers[String(genderQuestion.id)],
        );
        visible = label === "female";
      } else {
        visible = String(context.gender || "").trim().toLowerCase() === "female";
      }
    }

    visiting.delete(qid);
    memo.set(qid, visible);
    return visible;
  };

  return questions.filter((question) => isVisible(question));
};

export const pruneHiddenAnswers = (questions, answers = {}, context = {}) => {
  const visibleIds = new Set(
    visibleQuestionsForAnswers(questions, answers, context).map((q) =>
      String(q.id),
    ),
  );
  const pruned = {};
  for (const [key, value] of Object.entries(answers || {})) {
    if (visibleIds.has(String(key))) {
      pruned[key] = value;
    }
  }
  return pruned;
};

export const hasSubstanceUseAnswer = (questions, answers = {}) => {
  const q36 = (questions || []).find((q) => String(q.id) === "36");
  const raw = answers?.["36"] ?? answers?.[36];
  if (raw == null) return null;
  if (q36) {
    const label = getSelectedOptionLabel(q36, raw);
    if (label === "yes") return true;
    if (label === "no") return false;
  }
  return raw === 0 ? true : raw === 1 ? false : null;
};

const SEVERE_YES_KEYWORDS = [
  "harming yourself",
  "ending your life",
  "seizures",
  "delirium tremens",
  "hospital admission",
  "lost control",
  "liver disease",
  "pancreatitis",
  "drive or operate",
  "daily tasks",
];

const CLINICAL_YES_KEYWORDS = [
  "substance",
  "alcohol",
  "withdrawal",
  "cravings",
  "blackouts",
  "morning",
  "treatment",
  "tolerance",
  "tremors",
  "shaking",
  "sweating",
  "nausea",
  "anxiety",
  "palpitations",
  "medical problems",
  "social, occupational",
  "financial",
  "legal",
  "risk-taking",
  "audit",
];

export const calculateOptionScore = (question, selectedIndex) => {
  if (selectedIndex == null || selectedIndex < 0) return 0;
  if (question.kind === "number") {
    if (question.scoreScale === true && typeof selectedIndex === "number") {
      return Math.min(10, Math.max(0, selectedIndex));
    }
    return 0;
  }
  if (!question.options || !question.options[selectedIndex]) {
    return 0;
  }
  const option = question.options[selectedIndex];
  if (typeof option.score === "number") return option.score;
  const label = (option.label || "").trim().toLowerCase();
  const qText = (question.text || "").toLowerCase();

  if (
    label === "suicidal" ||
    label === "impaired" ||
    label === "relapsed" ||
    label === "significant issues" ||
    (label === "yes" && SEVERE_YES_KEYWORDS.some((kw) => qText.includes(kw)))
  ) {
    return 10;
  }

  if (
    label === "abnormal" ||
    label === "poor" ||
    label === "severe" ||
    label === "almost always" ||
    label === "nearly always" ||
    label === "daily" ||
    label === "binge" ||
    (label === "yes" && CLINICAL_YES_KEYWORDS.some((kw) => qText.includes(kw)))
  ) {
    return 5;
  }

  if (
    label === "partial" ||
    label === "partially reliable" ||
    label === "fair" ||
    label === "moderate" ||
    label === "unstable" ||
    label === "unemployed" ||
    label === "often" ||
    label === "weekly" ||
    label === "yes"
  ) {
    return 3;
  }

  if (label === "sometimes" || label === "mild" || label === "occasional") {
    return 2;
  }

  return 0;
};

export const surveyScore = (type, answers, questions) => {
  if (!answers || !questions || !questions.length) return 0;
  let total = 0;
  for (const question of questions) {
    const rawAnswer = answers[question.id] ?? answers[String(question.id)];
    if (rawAnswer !== undefined) {
      total += calculateOptionScore(question, rawAnswer);
    }
  }
  return total;
};

/**
 * Returns true when a completed Initial assessment meets or exceeds the
 * threshold required to unlock Mental and Detailed assessments.
 */
export const hasPassedInitialThreshold = (completedInitial, unlockScore = 30) =>
  Boolean(
    completedInitial &&
      completedInitial.completedAt != null &&
      (completedInitial.score ?? 0) >= unlockScore,
  );

/**
 * Splits a specialization array or comma-separated string into a deduplicated array.
 */
export const parseSpecializationsList = (raw, rawList) => {
  const source = Array.isArray(rawList)
    ? rawList
    : Array.isArray(raw)
      ? raw
      : typeof raw === "string"
        ? raw.split(",")
        : [];
  const seen = new Set();
  const result = [];
  for (const item of source) {
    if (typeof item !== "string") continue;
    const trimmed = item.trim();
    if (!trimmed) continue;
    const key = trimmed.toLowerCase();
    if (!seen.has(key)) {
      seen.add(key);
      result.push(trimmed);
    }
  }
  return result;
};

/**
 * Validates doctor specializations from array and/or comma-separated input.
 */
export const parseAndValidateSpecializations = (specialization, specializations) => {
  if (specializations !== undefined && specializations !== null && !Array.isArray(specializations)) {
    return { error: "Specializations must be provided as a list." };
  }
  if (
    specialization !== undefined &&
    specialization !== null &&
    typeof specialization !== "string" &&
    !Array.isArray(specialization)
  ) {
    return { error: "Invalid specialization value." };
  }
  if (specializations === undefined && specialization === undefined) {
    return { list: undefined, value: undefined };
  }
  const source = Array.isArray(specializations)
    ? specializations
    : Array.isArray(specialization)
      ? specialization
      : typeof specialization === "string"
        ? specialization.split(",")
        : [];
  for (const raw of source) {
    if (typeof raw !== "string") {
      return { error: "Each specialization must be text." };
    }
  }
  const list = parseSpecializationsList(specialization, specializations);
  for (const item of list) {
    if (item.length < 2 || item.length > 60) {
      return { error: `Each specialization must be 2 to 60 characters (invalid: "${item}").` };
    }
    if (!/^[a-zA-Z0-9\s&/.\'-]{2,60}$/.test(item)) {
      return { error: `Specialization contains unsupported characters: "${item}".` };
    }
  }
  const effective = list.length > 0 ? list : ["General Practitioner"];
  return { list: effective, value: effective.join(", ") };
};

/**
 * Resolves raw submission answer maps (`{ [questionId]: value }`) into
 * human-readable `{ questionId, question, answer, rawAnswer, section }` entries.
 */
export const resolveQuestionAnswers = (answersObj, questions = []) => {
  if (!answersObj || typeof answersObj !== "object" || Array.isArray(answersObj)) {
    return [];
  }
  const byId = new Map();
  for (const q of questions) {
    if (q && q.id != null) {
      byId.set(String(q.id), q);
    }
  }
  const result = [];
  for (const [key, rawValue] of Object.entries(answersObj)) {
    if (key === "_triage") continue;
    const q = byId.get(String(key));
    const questionText = q?.text || `Question ${key}`;
    let answerText = rawValue == null ? "" : String(rawValue);
    if (
      q &&
      q.kind !== "number" &&
      Array.isArray(q.options) &&
      Number.isInteger(rawValue) &&
      q.options[rawValue] != null
    ) {
      answerText = q.options[rawValue].label ?? answerText;
    }
    result.push({
      questionId: String(key),
      question: questionText,
      answer: answerText,
      rawAnswer: rawValue,
      ...(q?.section ? { section: q.section } : {}),
    });
  }
  return result;
};

/**
 * Derives human-friendly Patient View Progress status strictly from submission state:
 * - "Completed" when completedAt is present
 * - "In progress" when uncompleted but has >= 1 non-triage answer
 * - "Pending" when uncompleted with 0 saved answers
 */
export const derivePatientSubmissionStatus = (submission) => {
  if (!submission) return "Pending";
  if (submission.completedAt != null) return "Completed";
  const ans =
    submission.answers &&
    typeof submission.answers === "object" &&
    !Array.isArray(submission.answers)
      ? submission.answers
      : {};
  const answeredKeys = Object.keys(ans).filter((k) => k !== "_triage");
  return answeredKeys.length > 0 ? "In progress" : "Pending";
};

const SUBMISSION_TITLES = {
  INITIAL: "Initial Assessment",
  MENTAL: "Mental Health Assessment",
  MENTAL_STANDALONE: "Mental Health Assessment",
  DETAILED: "Detailed Assessment",
};

/**
 * Builds a single Patient View Progress history entry with status, score,
 * and resolved question/answer pairs.
 */
export const buildPatientHistoryItem = (submission, questions = []) => {
  const rawAnswers =
    submission.answers &&
    typeof submission.answers === "object" &&
    !Array.isArray(submission.answers)
      ? submission.answers
      : {};
  const cleanAnswers =
    submission.type === "INITIAL"
      ? Object.fromEntries(
          Object.entries(rawAnswers).filter(([k]) => k !== "_triage"),
        )
      : Object.fromEntries(
          Object.entries(rawAnswers).filter(([k]) => k !== "_triage"),
        );
  const questionAnswers = resolveQuestionAnswers(cleanAnswers, questions);
  const status = derivePatientSubmissionStatus(submission);
  const score =
    submission.score != null
      ? submission.score
      : surveyScore(submission.type, cleanAnswers, questions);

  return {
    id: submission.id,
    type: submission.type,
    title: SUBMISSION_TITLES[submission.type] || submission.type,
    status,
    score,
    answeredCount: questionAnswers.length,
    createdAt: submission.createdAt,
    updatedAt: submission.updatedAt,
    completedAt: submission.completedAt,
    questionAnswers,
  };
};
