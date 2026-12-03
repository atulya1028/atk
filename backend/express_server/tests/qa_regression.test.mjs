import test from "node:test";
import assert from "node:assert/strict";

process.env.DATABASE_URL ??= "postgresql://user:pass@localhost:5432/atk_test";
process.env.JWT_SECRET ??= "0123456789abcdef0123456789abcdef";

const { restoreInitialAnswers } = await import("../survey_question_bank.js");
const {
  calculateOptionScore,
  hasPassedInitialThreshold,
  parseAndValidateSpecializations,
  parseSpecializationsList,
  resolveQuestionAnswers,
  surveyScore,
  visibleQuestionsForAnswers,
} = await import("../services/scoring.js");

test("restoreInitialAnswers migrates retired question IDs to retained IDs", () => {
  const restored = restoreInitialAnswers({
    76: 0,
    82: 1,
    72: 0,
    1: 28,
  });
  assert.equal(restored["64"], 0);
  assert.equal(restored["37"], 1);
  assert.equal(restored["62"], 0);
  assert.equal(restored["1"], 28);
});

test("calculateOptionScore does not penalize age numeric questions", () => {
  const ageQ = {
    id: "1",
    kind: "number",
    text: "How old are you (in completed years)?",
    min: 18,
    max: 110,
    options: [],
  };
  const ageStartQ = {
    id: "59",
    kind: "number",
    text: "At what age did you first start using alcohol or other substances?",
    min: 10,
    max: 90,
    options: [],
  };
  const scaleQ = {
    id: "99",
    kind: "number",
    text: "Severity scale",
    scoreScale: true,
    min: 0,
    max: 10,
    options: [],
  };
  assert.equal(calculateOptionScore(ageQ, 35), 0);
  assert.equal(calculateOptionScore(ageStartQ, 19), 0);
  assert.equal(calculateOptionScore(scaleQ, 7), 7);
  assert.equal(surveyScore("INITIAL", { 1: 35, 59: 19 }, [ageQ, ageStartQ]), 0);
});

test("visibleQuestionsForAnswers hides female-only prompts unless female is known", () => {
  const pregQ = {
    id: "90",
    kind: "choice",
    text: "Are you currently pregnant?",
    logic: "Gender = Female",
    options: [{ label: "Yes" }, { label: "No" }],
  };
  assert.equal(visibleQuestionsForAnswers([pregQ], {}, {}).length, 0);
  assert.equal(visibleQuestionsForAnswers([pregQ], {}, { gender: "Male" }).length, 0);
  assert.equal(visibleQuestionsForAnswers([pregQ], {}, { gender: "Female" }).length, 1);
});

test("production CORS allowlist rejects lookalike and wildcards not in APP_ORIGINS", async () => {
  process.env.NODE_ENV = "production";
  process.env.SMTP_HOST = "smtp.example.com";
  process.env.SMTP_USER = "user";
  process.env.SMTP_PASSWORD = "pass";
  process.env.OTP_FROM_EMAIL = "no-reply@example.com";
  process.env.APP_ORIGINS = "http://novtekatk.51.20.4.247.nip.io";

  const { isAllowedOrigin } = await import("../config.js?prodcheck=1");
  assert.equal(isAllowedOrigin("http://novtekatk.51.20.4.247.nip.io"), true);
  assert.equal(isAllowedOrigin("https://evil-novtek.com"), false);
  assert.equal(isAllowedOrigin("http://attacker.nip.io"), false);
  assert.equal(isAllowedOrigin("http://localhost:3000"), false);
});

test("scrypt password hashing verifies matching password and rejects wrong/malformed values", async () => {
  const { hashPassword, verifyPassword } = await import("../middleware/auth.js");
  const digest = await hashPassword("StrongPass123!");
  assert.ok(digest.startsWith("scrypt$"));
  assert.equal(await verifyPassword("StrongPass123!", digest), true);
  assert.equal(await verifyPassword("WrongPass123!", digest), false);
  assert.equal(await verifyPassword("StrongPass123!", "invalid-hash"), false);
});

test("persistent JWTs without exp and ignoreExpiration verification do not time out", async () => {
  const { default: jwt } = await import("jsonwebtoken");
  const secret = process.env.JWT_SECRET;
  const noExpiryToken = jwt.sign({ sub: "user-1", role: "user" }, secret, {
    issuer: "atk-api",
    audience: "atk-app",
  });
  const pastExpToken = jwt.sign(
    { sub: "user-1", role: "user", exp: 1 },
    secret,
    { issuer: "atk-api", audience: "atk-app" },
  );
  const decodedNoExp = jwt.verify(noExpiryToken, secret, {
    issuer: "atk-api",
    audience: "atk-app",
    ignoreExpiration: true,
  });
  const decodedPastExp = jwt.verify(pastExpToken, secret, {
    issuer: "atk-api",
    audience: "atk-app",
    ignoreExpiration: true,
  });
  assert.equal(decodedNoExp.exp, undefined);
  assert.equal(decodedNoExp.sub, "user-1");
  assert.equal(decodedPastExp.sub, "user-1");
});

test("hasPassedInitialThreshold unlocks mental/detailed iff INITIAL is completed with score >= 30", () => {
  const now = new Date();
  assert.equal(hasPassedInitialThreshold(null, 30), false);
  assert.equal(hasPassedInitialThreshold({ completedAt: null, score: 45 }, 30), false);
  assert.equal(hasPassedInitialThreshold({ completedAt: now, score: 0 }, 30), false);
  assert.equal(hasPassedInitialThreshold({ completedAt: now, score: 29 }, 30), false);
  assert.equal(hasPassedInitialThreshold({ completedAt: now, score: 30 }, 30), true);
  assert.equal(hasPassedInitialThreshold({ completedAt: now, score: 48 }, 30), true);

  const initScore = surveyScore(
    "INITIAL",
    { q1: 1 },
    [{ id: "q1", kind: "choice", options: [{ label: "No", score: 0 }, { label: "Yes", score: 12 }] }],
  );
  const mentalScore = surveyScore(
    "MENTAL_STANDALONE",
    { m1: 1 },
    [{ id: "m1", kind: "choice", options: [{ label: "Calm", score: 0 }, { label: "Anxious", score: 9 }] }],
  );
  assert.equal(initScore, 12);
  assert.equal(mentalScore, 9);
});

test("parseAndValidateSpecializations handles array and comma-separated multi-choice specialities", () => {
  const fromArray = parseAndValidateSpecializations(undefined, [
    "Psychiatrist",
    "Addiction Specialist",
    "psychiatrist",
  ]);
  assert.deepEqual(fromArray.list, ["Psychiatrist", "Addiction Specialist"]);
  assert.equal(fromArray.value, "Psychiatrist, Addiction Specialist");

  const fromComma = parseSpecializationsList("Neurologist, Counselor, Neurologist");
  assert.deepEqual(fromComma, ["Neurologist", "Counselor"]);

  const invalid = parseAndValidateSpecializations(undefined, ["A"]);
  assert.ok(invalid.error);
});

test("resolveQuestionAnswers maps raw question IDs and indices to readable questions and option labels", () => {
  const questions = [
    {
      id: "1",
      kind: "number",
      text: "How old are you?",
      section: "Demographics",
      options: [],
    },
    {
      id: "36",
      kind: "choice",
      text: "Past substance use?",
      section: "Substance History",
      options: [{ label: "No" }, { label: "Yes" }],
    },
  ];
  const qa = resolveQuestionAnswers(
    { _triage: { triageStatus: "NEW" }, 1: 29, 36: 1 },
    questions,
  );
  assert.equal(qa.length, 2);
  assert.deepEqual(qa[0], {
    questionId: "1",
    question: "How old are you?",
    answer: "29",
    rawAnswer: 29,
    section: "Demographics",
  });
  assert.deepEqual(qa[1], {
    questionId: "36",
    question: "Past substance use?",
    answer: "Yes",
    rawAnswer: 1,
    section: "Substance History",
  });
});

test("AES-256-GCM crypto_vault encrypts and decrypts fields and JSON envelopes with legacy fallback", async () => {
  process.env.DATA_ENCRYPTION_KEY =
    "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
  const {
    decryptJson,
    decryptModelResult,
    decryptString,
    encryptJson,
    encryptOperationArgs,
    encryptString,
    isEncryptedJsonEnvelope,
    isEncryptedString,
  } = await import("../services/crypto_vault.js");

  const c1 = encryptString("Batty J");
  const c2 = encryptString("Batty J");
  assert.ok(isEncryptedString(c1));
  assert.notEqual(c1, c2);
  assert.equal(encryptString(c1), c1);
  assert.equal(decryptString(c1), "Batty J");
  assert.equal(decryptString("legacy plaintext"), "legacy plaintext");

  const payload = { 1: 28, _triage: { triageStatus: "IN_REVIEW", clinicalNotes: "Follow up" } };
  const encJson = encryptJson(payload);
  assert.ok(isEncryptedJsonEnvelope(encJson));
  assert.deepEqual(decryptJson(encJson), payload);
  assert.deepEqual(decryptJson({ legacy: true }), { legacy: true });

  // Verify GCM tag rejects tampered ciphertext
  const parts = c1.split(":");
  const tampered = `enc:v1:${parts[2]}:${parts[3]}:${parts[4].slice(0, -2)}AA`;
  assert.throws(() => decryptString(tampered));

  // Verify model-level write encryption & nested relation read decryption
  const upsertArgs = encryptOperationArgs("Patient", "upsert", {
    where: { userId: "u1" },
    create: {
      userId: "u1",
      email: "user@example.com",
      fullName: "Asha Rao",
      postcode: "302017",
      phoneNumber: "9876543210",
    },
    update: {
      fullName: { set: "Asha Rao Updated" },
    },
  });
  assert.equal(upsertArgs.create.email, "user@example.com");
  assert.ok(isEncryptedString(upsertArgs.create.fullName));
  assert.ok(isEncryptedString(upsertArgs.create.postcode));
  assert.ok(isEncryptedString(upsertArgs.update.fullName.set));

  const subArgs = encryptOperationArgs("SurveySubmission", "create", {
    data: {
      userId: "u1",
      type: "INITIAL",
      answers: { 36: 1 },
      score: 12,
    },
  });
  assert.ok(isEncryptedJsonEnvelope(subArgs.data.answers));

  const decryptedUser = decryptModelResult("User", {
    id: "u1",
    email: "user@example.com",
    patient: {
      fullName: upsertArgs.create.fullName,
      postcode: upsertArgs.create.postcode,
    },
    surveys: [
      {
        id: "s1",
        score: 12,
        answers: subArgs.data.answers,
      },
    ],
  });
  assert.equal(decryptedUser.patient.fullName, "Asha Rao");
  assert.equal(decryptedUser.patient.postcode, "302017");
  assert.deepEqual(decryptedUser.surveys[0].answers, { 36: 1 });
});
