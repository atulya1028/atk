import test from "node:test";
import assert from "node:assert/strict";

process.env.DATABASE_URL ??= "postgresql://user:pass@localhost:5432/atk_test";
process.env.JWT_SECRET ??= "0123456789abcdef0123456789abcdef";

const { restoreInitialAnswers } = await import("../survey_question_bank.js");
const {
  formatFollowUpEmail,
  formatCriticalAlertEmail,
  isNewCriticalEscalation,
  isNewCriticalDetailedCompletion,
} = await import("../services/survey_email.js");
const {
  calculateOptionScore,
  ensureSelfHarmScreeningQuestions,
  hasAffirmativeSelfHarmResponse,
  hasPassedInitialThreshold,
  parseAndValidateSpecializations,
  parseSpecializationsList,
  resolveQuestionAnswers,
  surveyScore,
  visibleQuestionsForAnswers,
} = await import("../services/scoring.js");

test("critical follow-up email is limited to newly completed detailed surveys at threshold", () => {
  const isCritical = (overrides = {}) =>
    isNewCriticalDetailedCompletion({
      newlyCompleted: true,
      surveyType: "DETAILED",
      score: 50,
      criticalValue: 50,
      ...overrides,
    });

  assert.equal(isCritical(), true);
  assert.equal(isCritical({ score: 49 }), false);
  assert.equal(isCritical({ surveyType: "INITIAL" }), false);
  assert.equal(isCritical({ newlyCompleted: false }), false);
});

test("self-harm screening questions are added only when the catalog lacks them", () => {
  const baseline = [{ id: "1", text: "Age", options: [] }];
  const questions = ensureSelfHarmScreeningQuestions(baseline);

  assert.equal(questions.length, 3);
  assert.equal(questions[1].options[1].score, 0);
  assert.deepEqual(ensureSelfHarmScreeningQuestions(questions), questions);
  assert.equal(ensureSelfHarmScreeningQuestions([]).length, 0);
});

test("self-harm affirmative answers are detected and the follow-up is conditional", () => {
  const questions = ensureSelfHarmScreeningQuestions([
    { id: "1", text: "Age", options: [] },
  ]);
  const firstQuestion = questions[1];
  const followUpQuestion = questions[2];

  assert.deepEqual(
    visibleQuestionsForAnswers(questions, { [firstQuestion.id]: 0 }).map(
      (question) => question.id,
    ),
    ["1", firstQuestion.id],
  );
  assert.equal(
    hasAffirmativeSelfHarmResponse(questions, { [firstQuestion.id]: 0 }),
    false,
  );
  assert.equal(
    hasAffirmativeSelfHarmResponse(questions, {
      [firstQuestion.id]: 1,
      [followUpQuestion.id]: 1,
    }),
    true,
  );
  assert.equal(
    surveyScore("INITIAL", { [firstQuestion.id]: 1 }, [firstQuestion]),
    0,
  );
});

test("critical clinician alert is limited to new threshold or self-harm cases", () => {
  const shouldAlert = (overrides = {}) =>
    isNewCriticalEscalation({
      newlyCompleted: true,
      score: 49,
      criticalValue: 50,
      selfHarmRisk: false,
      ...overrides,
    });

  assert.equal(shouldAlert(), false);
  assert.equal(shouldAlert({ score: 50 }), true);
  assert.equal(shouldAlert({ selfHarmRisk: true }), true);
  assert.equal(shouldAlert({ newlyCompleted: false, selfHarmRisk: true }), false);
  assert.match(
    formatCriticalAlertEmail({
      submissionId: "submission-1",
      surveyType: "INITIAL",
      score: 0,
      criticalValue: 50,
      selfHarmRisk: true,
      completedAt: "2026-12-05T00:00:00.000Z",
      patientName: "Participant",
      patientEmail: "patient@example.test",
    }).text,
    /Affirmative self-harm response/,
  );
});

test("follow-up email format supports plain text and HTML templates", () => {
  assert.deepEqual(
    formatFollowUpEmail({ subject: "  Care follow-up  ", body: "Line 1\nLine 2" }),
    {
      subject: "Care follow-up",
      text: "Line 1\nLine 2",
      html: "<div style=\"white-space: pre-wrap\">Line 1\nLine 2</div>",
    },
  );
  assert.deepEqual(
    formatFollowUpEmail({
      subject: "HTML",
      body: "<p>Thank you &amp; take care.</p>",
    }),
    {
      subject: "HTML",
      text: "Thank you & take care.",
      html: "<p>Thank you &amp; take care.</p>",
    },
  );
});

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
  process.env.APP_ORIGINS = "https://novtekatk.51.20.4.247.nip.io";
  delete process.env.ADMIN_EMAIL;
  delete process.env.ADMIN_PASSWORD;

  const { isAllowedOrigin } = await import("../config.js?prodcheck=1");
  assert.equal(isAllowedOrigin("https://novtekatk.51.20.4.247.nip.io"), true);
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

test("password resets change the signed session version while legacy accounts remain compatible", async () => {
  const { default: jwt } = await import("jsonwebtoken");
  const { hashPassword, issueAccessToken, passwordVersion, verifyPassword } =
    await import("../middleware/auth.js");
  const user = { id: "user-1", role: "user", passwordHash: await hashPassword("PreviousPassword!") };
  const oldToken = jwt.decode(issueAccessToken(user));
  assert.equal(oldToken.passwordVersion, undefined);
  assert.equal(passwordVersion(user.passwordHash), undefined);

  user.passwordHash = await hashPassword("UpdatedPassword!", { isReset: true });
  const nextVersion = passwordVersion(user.passwordHash);
  assert.equal(await verifyPassword("UpdatedPassword!", user.passwordHash), true);
  assert.equal(await verifyPassword("PreviousPassword!", user.passwordHash), false);
  assert.notEqual(oldToken.passwordVersion, nextVersion);
  assert.equal(jwt.decode(issueAccessToken(user)).passwordVersion, nextVersion);

  user.passwordHash = await hashPassword("UpdatedPassword!", { isReset: true });
  assert.notEqual(passwordVersion(user.passwordHash), nextVersion);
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

test("Auth-only encryption protects User.passwordHash and salted OtpChallenge.codeHash while revealing non-auth DB records", async () => {
  process.env.DATA_ENCRYPTION_KEY =
    "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef";
  const {
    decryptModelResult,
    decryptString,
    encryptOperationArgs,
    encryptString,
    isEncryptedJsonEnvelope,
    isEncryptedString,
  } = await import("../services/crypto_vault.js");
  const {
    hashOtpCode,
    hashPassword,
    verifyOtpCodeHash,
    verifyPassword,
  } = await import("../middleware/auth.js");

  // Salted scrypt password hash + AES-256-GCM DB envelope
  const pwHash = await hashPassword("StrongPass123!");
  const userWrite = encryptOperationArgs("User", "create", {
    data: { email: "patient@example.com", role: "user", passwordHash: pwHash },
  });
  assert.equal(userWrite.data.email, "patient@example.com");
  assert.ok(isEncryptedString(userWrite.data.passwordHash));
  assert.notEqual(userWrite.data.passwordHash, pwHash);

  const decryptedUser = decryptModelResult("User", userWrite.data);
  assert.equal(decryptedUser.passwordHash, pwHash);
  assert.equal(await verifyPassword("StrongPass123!", decryptedUser.passwordHash), true);

  // Per-OTP salted HMAC + AES-256-GCM DB envelope
  const otp1 = hashOtpCode("patient@example.com", "user", "482910");
  const otp2 = hashOtpCode("patient@example.com", "user", "482910");
  assert.ok(otp1.startsWith("hmac-sha256$"));
  assert.notEqual(otp1, otp2);
  const otpWrite = encryptOperationArgs("OtpChallenge", "create", {
    data: { email: "patient@example.com", role: "user", codeHash: otp1, expiresAt: new Date() },
  });
  assert.ok(isEncryptedString(otpWrite.data.codeHash));
  const decryptedOtp = decryptModelResult("OtpChallenge", otpWrite.data);
  assert.equal(verifyOtpCodeHash("patient@example.com", "user", "482910", decryptedOtp.codeHash), true);
  assert.equal(verifyOtpCodeHash("patient@example.com", "user", "000000", decryptedOtp.codeHash), false);

  // Tampered ciphertext is rejected
  const c1 = encryptString("secret-token");
  const parts = c1.split(":");
  const tampered = `enc:v1:${parts[2]}:${parts[3]}:${parts[4].slice(0, -2)}AA`;
  assert.throws(() => decryptString(tampered));

  // Non-auth records (Patient, SurveySubmission) stay readable plaintext in DB
  const patWrite = encryptOperationArgs("Patient", "upsert", {
    where: { userId: "u1" },
    create: {
      userId: "u1",
      email: "patient@example.com",
      fullName: "Asha Rao",
      postcode: "302017",
      phoneNumber: "9876543210",
    },
    update: { fullName: "Asha Rao" },
  });
  assert.equal(patWrite.create.fullName, "Asha Rao");
  assert.equal(patWrite.create.postcode, "302017");
  assert.equal(isEncryptedString(patWrite.create.fullName), false);

  const subWrite = encryptOperationArgs("SurveySubmission", "create", {
    data: { userId: "u1", type: "INITIAL", answers: { 36: 1 }, score: 12 },
  });
  assert.deepEqual(subWrite.data.answers, { 36: 1 });
  assert.equal(isEncryptedJsonEnvelope(subWrite.data.answers), false);
});

test("derivePatientSubmissionStatus and buildPatientHistoryItem format Completed, In progress, Pending and Q&A", async () => {
  const {
    buildPatientHistoryItem,
    derivePatientSubmissionStatus,
  } = await import("../services/scoring.js");

  const now = new Date("2026-12-03T10:00:00Z");
  const questions = [
    {
      id: "q1",
      kind: "choice",
      text: "Experiencing stress?",
      section: "Wellbeing",
      options: [{ label: "Never", score: 0 }, { label: "Often", score: 12 }],
    },
  ];

  assert.equal(derivePatientSubmissionStatus({ completedAt: null, answers: {} }), "Pending");
  assert.equal(derivePatientSubmissionStatus({ completedAt: null, answers: { _triage: {} } }), "Pending");
  assert.equal(derivePatientSubmissionStatus({ completedAt: null, answers: { q1: 1 } }), "In progress");
  assert.equal(derivePatientSubmissionStatus({ completedAt: now, answers: { q1: 1 } }), "Completed");

  const completedItem = buildPatientHistoryItem(
    {
      id: "sub-1",
      type: "INITIAL",
      score: 36,
      answers: { q1: 1 },
      createdAt: now,
      updatedAt: now,
      completedAt: now,
    },
    questions,
  );
  assert.equal(completedItem.status, "Completed");
  assert.equal(completedItem.score, 36);
  assert.equal(completedItem.title, "Initial Assessment");
  assert.equal(completedItem.answeredCount, 1);
  assert.equal(completedItem.questionAnswers[0].question, "Experiencing stress?");
  assert.equal(completedItem.questionAnswers[0].answer, "Often");

  const draftItem = buildPatientHistoryItem(
    {
      id: "sub-2",
      type: "MENTAL_STANDALONE",
      score: null,
      answers: { q1: 1 },
      createdAt: now,
      updatedAt: now,
      completedAt: null,
    },
    questions,
  );
  assert.equal(draftItem.status, "In progress");
  assert.equal(draftItem.score, 12);
  assert.equal(draftItem.title, "Mental Health Assessment");
});

test("findMatchingAdminUser resolves exact email, username prefix, and fullName while rejecting ambiguity", async () => {
  const { findMatchingAdminUser } = await import("../middleware/auth.js");
  const admins = [
    { id: "a1", email: "admin@novtek.com", admin: { fullName: "Administrator" } },
    { id: "a2", email: "priya@novtek.com", admin: { fullName: "Priya Sharma" } },
    { id: "a3", email: "alex@novtek.com", admin: { fullName: "Alex One" } },
    { id: "a4", email: "alex@clinic.org", admin: { fullName: "Alex Two" } },
  ];

  assert.equal(findMatchingAdminUser(admins, "admin@novtek.com").user?.id, "a1");
  assert.equal(findMatchingAdminUser(admins, "ADMIN").user?.id, "a1");
  assert.equal(findMatchingAdminUser(admins, "administrator").user?.id, "a1");
  assert.equal(findMatchingAdminUser(admins, "priya").user?.id, "a2");
  assert.equal(findMatchingAdminUser(admins, "Priya Sharma").user?.id, "a2");
  assert.equal(findMatchingAdminUser(admins, "priya_sharma").user?.id, "a2");
  assert.equal(findMatchingAdminUser(admins, "alex").user, null);
  assert.equal(findMatchingAdminUser(admins, "alex").ambiguous, true);
  assert.equal(findMatchingAdminUser(admins, "alex@clinic.org").user?.id, "a4");
  assert.equal(findMatchingAdminUser(admins, "unknown@novtek.com").user, null);
  assert.equal(findMatchingAdminUser(admins, "nobody").user, null);
});

test("working-email validator blocks temporary/disposable/dead emails and allows real working mailboxes", async () => {
  const {
    checkEmailSync,
    filterWorkingRecipients,
    validateWorkingEmail,
  } = await import("../services/email_validator.js");

  for (const tempEmail of [
    "kolah56538@bankours.com",
    "vetija5535@dcodesign.com",
    "fehehi4061@epaiy.com",
    "xafaciy290@aluminico.com",
    "user@mailinator.com",
    "user@sub.mailinator.com",
    "user@yopmail.com",
    "user@guerrillamail.com",
    "user@10minutemail.com",
    "user@temp-mail.org",
    "user@example.com",
    "user@fake.invalid",
  ]) {
    const verdict = checkEmailSync(tempEmail);
    assert.equal(verdict.ok, false, `Expected ${tempEmail} to be rejected`);
  }

  for (const goodEmail of [
    "atulyaagrawaljaipur@gmail.com",
    "atulyaagrawal28@yahoo.com",
    "doctor@outlook.com",
    "care@zohomail.in",
  ]) {
    const verdict = await validateWorkingEmail(goodEmail);
    assert.equal(verdict.ok, true, `Expected ${goodEmail} to be allowed`);
  }

  const ipBlocked = await validateWorkingEmail("fresh@brandnew-temp-domain.xyz", {
    resolver: {
      resolveMx: async () => [{ exchange: "mail.brandnew-temp-domain.xyz", priority: 10 }],
      resolve4: async () => ["159.203.157.224"],
    },
  });
  assert.equal(ipBlocked.ok, false);
  assert.equal(ipBlocked.reason, "disposable_mx_ip");

  const mxHostBlocked = await validateWorkingEmail("fresh@custom-burner.org", {
    resolver: {
      resolveMx: async () => [{ exchange: "mx1.temp-mail.org", priority: 10 }],
      resolve4: async () => ["198.51.100.10"],
    },
  });
  assert.equal(mxHostBlocked.ok, false);
  assert.equal(mxHostBlocked.reason, "disposable_mx_host");

  const deadDomain = await validateWorkingEmail("user@nonexistent-typo-domain.org", {
    resolver: {
      resolveMx: async () => {
        const err = new Error("ENOTFOUND");
        err.code = "ENOTFOUND";
        throw err;
      },
      resolve4: async () => [],
    },
  });
  assert.equal(deadDomain.ok, false);
  assert.equal(deadDomain.reason, "dns_lookup_failed");

  const loopbackMx = await validateWorkingEmail("user@bogus-mx.org", {
    resolver: {
      resolveMx: async () => [{ exchange: "mail.bogus-mx.org", priority: 10 }],
      resolve4: async () => ["127.0.0.1"],
    },
  });
  assert.equal(loopbackMx.ok, false);
  assert.equal(loopbackMx.reason, "private_mx_ip");

  const corpDomain = await validateWorkingEmail("dr.sharma@hospital-care.org", {
    resolver: {
      resolveMx: async () => [{ exchange: "aspmx.l.google.com", priority: 1 }],
      resolve4: async () => ["142.250.153.26"],
    },
  });
  assert.equal(corpDomain.ok, true);

  const filtered = await filterWorkingRecipients(
    "kolah56538@bankours.com, atulyaagrawaljaipur@gmail.com, bad@yopmail.com, atulyaagrawal28@yahoo.com",
  );
  assert.deepEqual(filtered.valid, [
    "atulyaagrawaljaipur@gmail.com",
    "atulyaagrawal28@yahoo.com",
  ]);
  assert.equal(filtered.blocked.length, 2);
});
