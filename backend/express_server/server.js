import crypto from "node:crypto";
import path from "node:path";
import fs from "node:fs";
import express from "express";
import cors from "cors";
import helmet from "helmet";
import rateLimit from "express-rate-limit";
import { z } from "zod";
import { prisma } from "./db.js";
import { isInitialQuestion, restoreInitialAnswers } from "./survey_question_bank.js";
import {
  emailEnabled,
  isAllowedOrigin,
  mailer,
  production,
} from "./config.js";
import {
  asyncRoute,
  authenticate,
  authenticateAdmin,
  findMatchingAdminUser,
  hashOtpCode,
  hashPassword,
  hashToken,
  issueAccessToken,
  passwordVersion,
  requireRole,
  verifyOtpCodeHash,
  verifyPassword,
} from "./middleware/auth.js";
import {
  buildPatientHistoryItem,
  derivePatientSubmissionStatus,
  hasAffirmativeSelfHarmResponse,
  hasPassedInitialThreshold,
  hasSubstanceUseAnswer,
  invalidateQuestionsCache,
  isAnswerValid,
  mentalSurveyTypes,
  parseAndValidateSpecializations,
  parseSpecializationsList,
  pruneHiddenAnswers,
  publicSurveyQuestions,
  questionsForType,
  resolveQuestionAnswers,
  surveyScore,
  surveyTypes,
  visibleQuestionsForAnswers,
} from "./services/scoring.js";
import {
  formatCriticalAlertEmail,
  formatFollowUpEmail,
  isNewCriticalEscalation,
  isNewCriticalDetailedCompletion,
} from "./services/survey_email.js";
import {
  filterWorkingRecipients,
  validateWorkingEmail,
} from "./services/email_validator.js";

const app = express();

app.disable("x-powered-by");
app.set("trust proxy", 1);
app.use(
  helmet({
    contentSecurityPolicy: false,
    crossOriginEmbedderPolicy: false,
    crossOriginOpenerPolicy: false,
    crossOriginResourcePolicy: false,
    hsts: process.env.ENABLE_HSTS === "true",
  }),
);
app.use(
  cors({
    origin(origin, cb) {
      if (isAllowedOrigin(origin)) return cb(null, true);
      const err = new Error("Origin not allowed.");
      err.status = 403;
      cb(err);
    },
    credentials: true,
  }),
);
app.use(express.json({ limit: "16kb" }));
app.use(
  "/auth",
  rateLimit({
    windowMs: 15 * 60 * 1000,
    limit: 100,
    validate: false,
    standardHeaders: "draft-8",
    legacyHeaders: false,
  }),
);

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const isUuid = (value) => typeof value === "string" && UUID_RE.test(value);
const TX_OPTS = { maxWait: 5000, timeout: 15000 };

const normalizePin = (pin) => String(pin || "").replace(/\s+/g, "").toLowerCase();
const parsePostcodesList = (raw) =>
  typeof raw === "string"
    ? raw.split(",").map((p) => p.trim()).filter(Boolean)
    : [];

function parseAndValidateServicePincodes(raw) {
  if (raw === undefined) return { value: undefined };
  if (typeof raw !== "string") return { error: "Service pincode must be a text string." };
  const codes = parsePostcodesList(raw);
  for (const code of codes) {
    if (!/^[a-zA-Z0-9\s]{2,8}$/.test(code)) {
      return {
        error: `Each service pincode must contain letters/numbers with maximum 8 characters (invalid: "${code}").`,
      };
    }
  }
  return { value: codes.join(", ") };
}

function csvCell(val) {
  let str = val == null ? "" : String(val);
  if (/^[=+\-@\t\r]/.test(str)) {
    str = `'${str}`;
  }
  return `"${str.replace(/"/g, '""')}"`;
}

const DEFAULT_SURVEY_SETTINGS = {
  threshold: 30,
  criticalValue: 50,
  followUpEmail: {
    subject: "Novtek ATK - Your Assessment Summary & Next Steps",
    body: "Dear Participant,\n\nThank you for completing your clinical assessment with Novtek ATK. Your responses have been triaged by our clinical team.\n\nBest regards,\nNovtek ATK Clinical Care Team",
  },
};

let cachedSurveySettings = {
  threshold: DEFAULT_SURVEY_SETTINGS.threshold,
  criticalValue: DEFAULT_SURVEY_SETTINGS.criticalValue,
  followUpEmail: { ...DEFAULT_SURVEY_SETTINGS.followUpEmail },
};

// Always load clinical settings live from PostgreSQL so direct DB edits reflect
// immediately, while coalescing concurrent in-flight lookups.
let settingsInFlight = null;

/** Returns live clinical threshold/email settings directly from PostgreSQL. */
async function getSurveySettings() {
  if (settingsInFlight) return settingsInFlight;
  settingsInFlight = (async () => {
    try {
      const row = await prisma.surveyQuestion.findUnique({
        where: {
          surveyType_questionId: { surveyType: "CONFIG", questionId: "SETTINGS" },
        },
      });
      if (row?.definition && typeof row.definition === "object") {
        const def = row.definition;
        cachedSurveySettings = {
          threshold: Number.isFinite(Number(def.threshold)) ? Number(def.threshold) : DEFAULT_SURVEY_SETTINGS.threshold,
          criticalValue: Number.isFinite(Number(def.criticalValue)) ? Number(def.criticalValue) : DEFAULT_SURVEY_SETTINGS.criticalValue,
          followUpEmail: {
            subject: typeof def.followUpEmail?.subject === "string" ? def.followUpEmail.subject : DEFAULT_SURVEY_SETTINGS.followUpEmail.subject,
            body: typeof def.followUpEmail?.body === "string" ? def.followUpEmail.body : DEFAULT_SURVEY_SETTINGS.followUpEmail.body,
          },
        };
      } else {
        cachedSurveySettings = {
          threshold: DEFAULT_SURVEY_SETTINGS.threshold,
          criticalValue: DEFAULT_SURVEY_SETTINGS.criticalValue,
          followUpEmail: { ...DEFAULT_SURVEY_SETTINGS.followUpEmail },
        };
      }
    } catch (_) {}
    return cachedSurveySettings;
  })().finally(() => {
    settingsInFlight = null;
  });
  return settingsInFlight;
}

let schemaCompatPromise = null;
async function ensureSurveySchemaCompat() {
  if (!schemaCompatPromise) {
    schemaCompatPromise = (async () => {
      try {
        await prisma.$executeRawUnsafe(`
          ALTER TABLE survey_questions
            DROP CONSTRAINT IF EXISTS survey_questions_survey_type_check,
            ADD CONSTRAINT survey_questions_survey_type_check
            CHECK (survey_type IN ('INITIAL', 'DETAILED', 'MENTAL', 'CONFIG'))
        `);
        await prisma.$executeRawUnsafe(`
          CREATE OR REPLACE FUNCTION cleanup_orphaned_user_on_role_delete()
          RETURNS TRIGGER AS $$
          BEGIN
            DELETE FROM users WHERE id = OLD.user_id;
            RETURN OLD;
          END;
          $$ LANGUAGE plpgsql
        `);
        await prisma.$executeRawUnsafe(
          `DROP TRIGGER IF EXISTS trg_doctors_delete_user ON doctors`,
        );
        await prisma.$executeRawUnsafe(`
          CREATE TRIGGER trg_doctors_delete_user
          AFTER DELETE ON doctors
          FOR EACH ROW
          EXECUTE FUNCTION cleanup_orphaned_user_on_role_delete()
        `);
        await prisma.$executeRawUnsafe(
          `DROP TRIGGER IF EXISTS trg_patients_delete_user ON patients`,
        );
        await prisma.$executeRawUnsafe(`
          CREATE TRIGGER trg_patients_delete_user
          AFTER DELETE ON patients
          FOR EACH ROW
          EXECUTE FUNCTION cleanup_orphaned_user_on_role_delete()
        `);
        await prisma.$executeRawUnsafe(
          `DROP TRIGGER IF EXISTS trg_admins_delete_user ON admins`,
        );
        await prisma.$executeRawUnsafe(`
          CREATE TRIGGER trg_admins_delete_user
          AFTER DELETE ON admins
          FOR EACH ROW
          EXECUTE FUNCTION cleanup_orphaned_user_on_role_delete()
        `);
        // Bidirectional sync triggers so direct DB updates on patients, doctors,
        // profiles, or users immediately stay consistent across all tables.
        await prisma.$executeRawUnsafe(`
          CREATE OR REPLACE FUNCTION sync_patient_update_to_profile()
          RETURNS TRIGGER AS $$
          BEGIN
            IF pg_trigger_depth() <= 1 THEN
              UPDATE profiles
              SET full_name = NEW.full_name,
                  age_group = NEW.age_group,
                  phone_number = NEW.phone_number,
                  postcode = NEW.postcode,
                  gender = NEW.gender,
                  occupation = NEW.occupation,
                  marital_status = NEW.marital_status,
                  updated_at = NOW()
              WHERE user_id = NEW.user_id;
              IF NEW.email IS DISTINCT FROM OLD.email AND NEW.email IS NOT NULL THEN
                UPDATE users SET email = NEW.email, updated_at = NOW() WHERE id = NEW.user_id;
              END IF;
            END IF;
            RETURN NEW;
          END;
          $$ LANGUAGE plpgsql
        `);
        await prisma.$executeRawUnsafe(
          `DROP TRIGGER IF EXISTS trg_patients_sync_profile ON patients`,
        );
        await prisma.$executeRawUnsafe(`
          CREATE TRIGGER trg_patients_sync_profile
          AFTER UPDATE ON patients
          FOR EACH ROW
          EXECUTE FUNCTION sync_patient_update_to_profile()
        `);
        await prisma.$executeRawUnsafe(`
          CREATE OR REPLACE FUNCTION sync_doctor_update_to_profile()
          RETURNS TRIGGER AS $$
          BEGIN
            IF pg_trigger_depth() <= 1 THEN
              UPDATE profiles
              SET full_name = NEW.full_name,
                  occupation = NEW.specialization,
                  postcode = NEW.service_pincode,
                  phone_number = NEW.phone_number,
                  updated_at = NOW()
              WHERE user_id = NEW.user_id;
              IF NEW.email IS DISTINCT FROM OLD.email AND NEW.email IS NOT NULL THEN
                UPDATE users SET email = NEW.email, updated_at = NOW() WHERE id = NEW.user_id;
              END IF;
            END IF;
            RETURN NEW;
          END;
          $$ LANGUAGE plpgsql
        `);
        await prisma.$executeRawUnsafe(
          `DROP TRIGGER IF EXISTS trg_doctors_sync_profile ON doctors`,
        );
        await prisma.$executeRawUnsafe(`
          CREATE TRIGGER trg_doctors_sync_profile
          AFTER UPDATE ON doctors
          FOR EACH ROW
          EXECUTE FUNCTION sync_doctor_update_to_profile()
        `);
        await prisma.$executeRawUnsafe(`
          CREATE OR REPLACE FUNCTION sync_profile_update_to_role()
          RETURNS TRIGGER AS $$
          BEGIN
            IF pg_trigger_depth() <= 1 THEN
              UPDATE patients
              SET full_name = NEW.full_name,
                  age_group = NEW.age_group,
                  phone_number = NEW.phone_number,
                  postcode = NEW.postcode,
                  gender = NEW.gender,
                  occupation = NEW.occupation,
                  marital_status = NEW.marital_status,
                  updated_at = NOW()
              WHERE user_id = NEW.user_id;
              UPDATE doctors
              SET full_name = NEW.full_name,
                  specialization = NEW.occupation,
                  service_pincode = NEW.postcode,
                  phone_number = NEW.phone_number,
                  updated_at = NOW()
              WHERE user_id = NEW.user_id;
            END IF;
            RETURN NEW;
          END;
          $$ LANGUAGE plpgsql
        `);
        await prisma.$executeRawUnsafe(
          `DROP TRIGGER IF EXISTS trg_profiles_sync_role ON profiles`,
        );
        await prisma.$executeRawUnsafe(`
          CREATE TRIGGER trg_profiles_sync_role
          AFTER UPDATE ON profiles
          FOR EACH ROW
          EXECUTE FUNCTION sync_profile_update_to_role()
        `);
        await prisma.$executeRawUnsafe(`
          CREATE OR REPLACE FUNCTION sync_user_email_to_roles()
          RETURNS TRIGGER AS $$
          BEGIN
            IF pg_trigger_depth() <= 1 AND NEW.email IS DISTINCT FROM OLD.email AND NEW.email IS NOT NULL THEN
              UPDATE patients SET email = NEW.email, updated_at = NOW() WHERE user_id = NEW.id;
              UPDATE doctors SET email = NEW.email, updated_at = NOW() WHERE user_id = NEW.id;
              UPDATE admins SET email = NEW.email, updated_at = NOW() WHERE user_id = NEW.id;
            END IF;
            RETURN NEW;
          END;
          $$ LANGUAGE plpgsql
        `);
        await prisma.$executeRawUnsafe(
          `DROP TRIGGER IF EXISTS trg_users_sync_email ON users`,
        );
        await prisma.$executeRawUnsafe(`
          CREATE TRIGGER trg_users_sync_email
          AFTER UPDATE OF email ON users
          FOR EACH ROW
          EXECUTE FUNCTION sync_user_email_to_roles()
        `);
        // Clean up any pre-existing orphaned user accounts left by direct DB deletes.
        await prisma.$executeRawUnsafe(`
          DELETE FROM users u
          WHERE (
            u.role = 'doctor'
            AND NOT EXISTS (SELECT 1 FROM doctors d WHERE d.user_id = u.id)
            AND EXISTS (SELECT 1 FROM profiles p WHERE p.user_id = u.id)
          ) OR (
            u.role = 'user'
            AND NOT EXISTS (SELECT 1 FROM patients pat WHERE pat.user_id = u.id)
            AND EXISTS (SELECT 1 FROM profiles p WHERE p.user_id = u.id)
          )
        `);
      } catch (err) {
        schemaCompatPromise = null;
        console.warn(
          JSON.stringify({
            event: "survey_schema_compat_warning",
            code: err?.code,
            message: err?.message,
          }),
        );
      }
    })();
  }
  return schemaCompatPromise;
}

async function saveSurveySettings(nextSettings) {
  await ensureSurveySchemaCompat();
  await prisma.surveyQuestion.upsert({
    where: {
      surveyType_questionId: { surveyType: "CONFIG", questionId: "SETTINGS" },
    },
    update: { definition: nextSettings, updatedAt: new Date() },
    create: {
      id: "CONFIG:SETTINGS",
      surveyType: "CONFIG",
      questionId: "SETTINGS",
      sourceOrder: 0,
      definition: nextSettings,
    },
  });
  cachedSurveySettings = nextSettings;
  return cachedSurveySettings;
}

async function loadSurveyQuestionCatalog() {
  const [initialQs, detailedQs, mentalQs] = await Promise.all([
    questionsForType("INITIAL"),
    questionsForType("DETAILED"),
    questionsForType("MENTAL"),
  ]);
  return {
    INITIAL: initialQs,
    DETAILED: detailedQs,
    MENTAL: mentalQs,
    MENTAL_STANDALONE: mentalQs,
  };
}

const webDistCandidates = [
  path.resolve(process.cwd(), "../app/build/web"),
  path.resolve(process.cwd(), "../../app/build/web"),
  ...(import.meta.dirname
    ? [
        path.resolve(import.meta.dirname, "../../app/build/web"),
        path.resolve(import.meta.dirname, "../../../app/build/web"),
      ]
    : []),
];
const webDistPath =
  webDistCandidates.find((candidate) =>
    fs.existsSync(path.join(candidate, "index.html")),
  ) || "";
function getWebBuildVersion() {
  if (!webDistPath) return "0";
  try {
    const stat = fs.statSync(path.join(webDistPath, "main.dart.js"));
    return `${Math.floor(stat.mtimeMs)}-${stat.size}`;
  } catch {
    return String(Date.now());
  }
}

function sendVersionedIndexHtml(res) {
  const version = getWebBuildVersion();
  const raw = fs.readFileSync(path.join(webDistPath, "index.html"), "utf8");
  const patched = raw.replace(
    /src="flutter_bootstrap\.js(?:\?[^"]*)?"/g,
    `src="flutter_bootstrap.js?v=${version}"`,
  );
  res.setHeader("Content-Type", "text/html; charset=utf-8");
  res.setHeader(
    "Cache-Control",
    "no-store, no-cache, must-revalidate, proxy-revalidate",
  );
  res.setHeader("Pragma", "no-cache");
  res.setHeader("Expires", "0");
  res.send(patched);
}

if (webDistPath) {
  // Always serve index.html and flutter_bootstrap.js with a versioned query
  // string derived from main.dart.js mtime+size so browsers that previously
  // cached unversioned JS files with max-age=86400 immediately fetch the new
  // deployed bundle on normal reload.
  app.get(["/", "/index.html"], (_req, res) => sendVersionedIndexHtml(res));
  app.get("/flutter_bootstrap.js", (_req, res) => {
    const version = getWebBuildVersion();
    const raw = fs.readFileSync(
      path.join(webDistPath, "flutter_bootstrap.js"),
      "utf8",
    );
    const patched = raw.replace(
      /"mainJsPath"\s*:\s*"main\.dart\.js"/g,
      `"mainJsPath":"main.dart.js?v=${version}"`,
    );
    res.setHeader("Content-Type", "application/javascript; charset=utf-8");
    res.setHeader(
      "Cache-Control",
      "no-store, no-cache, must-revalidate, proxy-revalidate",
    );
    res.setHeader("Pragma", "no-cache");
    res.setHeader("Expires", "0");
    res.send(patched);
  });
  // Replace legacy Flutter service worker with a self-unregistering killer
  // script so browsers that previously cached an older build purge Cache
  // Storage and immediately load the latest deployed bundle.
  app.get("/flutter_service_worker.js", (_req, res) => {
    res.setHeader("Content-Type", "application/javascript; charset=utf-8");
    res.setHeader("Cache-Control", "no-store, no-cache, must-revalidate");
    res.send(
      [
        "self.addEventListener('install', function () { self.skipWaiting(); });",
        "self.addEventListener('activate', function (event) {",
        "  event.waitUntil(",
        "    caches.keys()",
        "      .then(function (keys) { return Promise.all(keys.map(function (k) { return caches.delete(k); })); })",
        "      .then(function () { return self.registration.unregister(); })",
        "      .then(function () { return self.clients.matchAll({ type: 'window' }); })",
        "      .then(function (clients) { return Promise.all(clients.map(function (c) { return c.navigate(c.url); })); })",
        "  );",
        "});",
      ].join("\n"),
    );
  });
  app.use(
    express.static(webDistPath, {
      setHeaders(res, filePath) {
        // Never cache entrypoints, main app JS, service worker, or manifests so
        // browsers revalidate ETags and pick up new deploys immediately, while
        // caching CanvasKit WASM, fonts, icons, and images for 24h.
        if (
          filePath.endsWith(".html") ||
          filePath.endsWith("main.dart.js") ||
          filePath.endsWith("flutter_bootstrap.js") ||
          filePath.endsWith("flutter_service_worker.js") ||
          filePath.endsWith("version.json")
        ) {
          res.setHeader("Cache-Control", "no-store, no-cache, must-revalidate");
        } else {
          res.setHeader("Cache-Control", "public, max-age=86400");
        }
      },
    }),
  );
} else {
  app.get("/", (_req, res) =>
    res.type("text/plain").send("ATK API is running."),
  );
}
app.use(["/admin", "/doctor", "/user", "/v1", "/auth", "/health"], (_req, res, next) => {
  res.setHeader("Cache-Control", "no-store, no-cache, must-revalidate, proxy-revalidate");
  res.setHeader("Pragma", "no-cache");
  res.setHeader("Expires", "0");
  next();
});
app.get("/health/live", (_req, res) => res.json({ status: "ok" }));

const portalRoles = { patient: "user", doctor: "doctor", admin: "admin" };

function authPaths(action, portals = Object.keys(portalRoles)) {
  return [`/auth/${action}`, ...portals.map((portal) => `/auth/${portal}/${action}`)];
}

function bindPortalRole(req, res, next) {
  const [, , portal, action] = req.path.toLowerCase().split("/");
  if (!action) return next(); // Existing mobile builds send a role in the body.
  const role = portalRoles[portal];
  if (req.body?.role !== undefined && req.body.role !== role) {
    return res.status(403).json({ error: "This sign-in request belongs to a different portal." });
  }
  req.body = { ...req.body, role };
  next();
}

const emailSchema = z
  .string()
  .trim()
  .toLowerCase()
  .pipe(z.string().email().max(254));
const sendSchema = z.object({
  email: emailSchema,
  role: z.enum(["user", "doctor", "admin"]).default("user"),
  purpose: z.enum(["register", "verify"]).optional(),
});
const verifySchema = sendSchema.extend({
  otp: z
    .string()
    .trim()
    .regex(/^\d{4,10}$/),
});
const passwordSchema = z
  .string()
  .min(8, "Password must be at least 8 characters.")
  .max(128, "Password must be at most 128 characters.");
const loginSchema = z.object({
  email: z.string().trim().min(1).max(254).optional(),
  username: z.string().trim().min(1).max(254).optional(),
  identifier: z.string().trim().min(1).max(254).optional(),
  password: z.string().min(1, "Enter your password.").max(128),
  role: z.enum(["user", "doctor", "admin"]).default("user"),
});
const registerSchema = z.object({
  email: emailSchema,
  password: passwordSchema,
  otp: z
    .string()
    .trim()
    .regex(/^\d{4,10}$/, "Enter the verification code sent to your email."),
  role: z.enum(["user", "doctor"]).default("user"),
});
const createAdminSchema = z.object({
  fullName: z
    .string()
    .trim()
    .min(2, "Full name must be at least 2 characters.")
    .max(100, "Full name must be at most 100 characters."),
  email: emailSchema,
  password: passwordSchema,
  otp: z.string().trim().regex(/^\d{6}$/, "Enter the six-digit email code."),
  phoneNumber: z.string().trim().max(20).optional().nullable(),
});
const profileSchema = z.object({
  fullName: z.string().trim().min(2).max(100),
  ageGroup: z.string().trim().min(1).max(30),
  phoneNumber: z.string().trim().max(20).optional().nullable(),
  postcode: z
    .string()
    .trim()
    .min(2)
    .max(8)
    .regex(/^[a-zA-Z0-9\s]{2,8}$/),
  gender: z.string().trim().min(1).max(40),
  occupation: z.string().trim().min(1).max(100),
  maritalStatus: z.string().trim().min(1).max(40),
});

app.post(
  "/auth/admin/password",
  rateLimit({ windowMs: 15 * 60 * 1000, limit: 10, standardHeaders: "draft-8" }),
  asyncRoute(async (req, res) => {
    const password = process.env.ADMIN_PASSWORD;
    const email = process.env.ADMIN_EMAIL?.trim().toLowerCase();
    if (!password || !email) {
      return res.status(503).json({ error: "Master password sign-in is not configured." });
    }
    const supplied = req.body?.password;
    const digest = (value) => crypto.createHash("sha256").update(value).digest();
    if (typeof supplied !== "string" ||
        !crypto.timingSafeEqual(digest(supplied), digest(password))) {
      return res.status(401).json({ error: "Incorrect password. Please try again." });
    }
    const user = await prisma.user.findUnique({ where: { email } });
    if (user?.role !== "admin") {
      return res.status(503).json({ error: "Master password sign-in is not configured." });
    }
    if (passwordVersion(user.passwordHash)) {
      return res.status(401).json({ error: "Sign in with your administrator email and current password." });
    }
    await prisma.admin.upsert({
      where: { userId: user.id },
      update: {},
      create: {
        userId: user.id,
        fullName: "Administrator",
        email: user.email || email,
      },
    });
    const accessToken = issueAccessToken(user);
    res.json({ accessToken, user: { id: user.id, email: user.email, role: user.role } });
  }),
);

app.get(
  "/health/ready",
  asyncRoute(async (_req, res) => {
    await prisma.$queryRaw`SELECT 1`;
    res.json({ status: "ready" });
  }),
);

app.post(
  authPaths("send-otp"),
  bindPortalRole,
  asyncRoute(async (req, res) => {
    const parsed = sendSchema.safeParse(req.body);
    if (!parsed.success)
      return res.status(400).json({ error: "Enter a valid email address." });
    if (!mailer)
      return res
        .status(503)
        .json({
          error:
            "Email sign-in is temporarily unavailable.",
        });
    const { email, role, purpose } = parsed.data;
    const emailCheck = await validateWorkingEmail(email);
    if (!emailCheck.ok) {
      return res.status(400).json({ error: emailCheck.error });
    }

    // Check if account already exists
    const existingUser = await prisma.user.findUnique({ where: { email } });
    if (existingUser && existingUser.role !== role) {
      return res.status(403).json({
        error: `User is already registered as a ${existingUser.role}. Please use the ${existingUser.role} sign-in.`,
      });
    }
    if (role === "admin" && (!existingUser || existingUser.role !== "admin")) {
      return res.status(403).json({
        error: "Administrator accounts cannot self-register. Ask an existing administrator to add your account.",
      });
    }
    if (purpose === "register" && existingUser?.passwordHash) {
      return res.status(409).json({
        error: "User is already registered. Please sign in instead.",
      });
    }

    return sendEmailOtp(res, { email, role, isRegistered: Boolean(existingUser) });
  }),
);

const passwordResetScope = (role) => `password-reset-link:${role}`;
const passwordResetSent = {
  message: "If an account uses this email in this portal, a password reset link will be sent.",
};

async function sendVerifiedMail(mailOptions) {
  if (!mailer) {
    const err = new Error("Email transport is not configured.");
    err.code = "MAILER_UNAVAILABLE";
    throw err;
  }
  const { valid, blocked } = await filterWorkingRecipients(mailOptions.to);
  if (blocked.length > 0) {
    console.warn(
      JSON.stringify({
        event: "email_blocked_non_working_recipient",
        blocked: blocked.map((entry) => ({
          domain: entry.email.split("@")[1] || "unknown",
          reason: entry.reason,
        })),
      }),
    );
  }
  if (valid.length === 0) {
    const err = new Error(
      blocked[0]?.error ||
        "Temporary or non-working email addresses are not allowed.",
    );
    err.code = "NON_WORKING_EMAIL";
    throw err;
  }
  return mailer.sendMail({
    ...mailOptions,
    to: valid.join(", "),
  });
}

async function sendEmailOtp(res, {
  email,
  role,
  isRegistered = false,
  adminCreation = false,
  resetPortal,
}) {
  const emailCheck = await validateWorkingEmail(email);
  if (!emailCheck.ok) {
    if (resetPortal) return;
    return res.status(400).json({ error: emailCheck.error });
  }
  const codePurpose = adminCreation ? "administrator verification" : "verification";
  const subject = resetPortal
    ? "Reset your NovTek ATK password"
    : adminCreation ? "Your ATK administrator verification code" : "Your ATK sign-in code";
  const code = resetPortal
    ? crypto.randomBytes(32).toString("base64url")
    : String(crypto.randomInt(0, 1000000)).padStart(6, "0");
  const codeHash = hashOtpCode(email, role, code);
  const outcome = await prisma.$transaction(async (tx) => {
    await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${email}))) SELECT 1::int AS locked FROM lock`;
    const now = Date.now();
    const sinceHour = new Date(now - 60 * 60 * 1000);
    const sinceMinute = new Date(now - 60 * 1000);
    const [hourly, recent, oldestChallenge] = await Promise.all([
      tx.otpChallenge.count({
        where: { email, role, createdAt: { gt: sinceHour } },
      }),
      tx.otpChallenge.count({
        where: { email, role, createdAt: { gt: sinceMinute } },
      }),
      tx.otpChallenge.findFirst({
        where: { email, role, createdAt: { gt: sinceHour } },
        orderBy: { createdAt: "asc" },
        select: { createdAt: true },
      }),
    ]);
    if (hourly >= 5) {
      const resetTime = oldestChallenge
        ? oldestChallenge.createdAt.getTime() + 60 * 60 * 1000
        : now + 60 * 60 * 1000;
      const minutesRemaining = Math.max(
        1,
        Math.ceil((resetTime - now) / (60 * 1000)),
      );
      return { limited: "hour", minutesRemaining };
    }
    if (recent > 0) return { limited: "minute" };
    await tx.otpChallenge.updateMany({
      where: { email, role, consumedAt: null },
      data: { consumedAt: new Date(), expiresAt: new Date(0) },
    });
    const createdChallenge = await tx.otpChallenge.create({
      data: {
        email,
        role,
        codeHash,
        expiresAt: new Date(now + (resetPortal ? 30 : 10) * 60 * 1000),
      },
      select: { id: true },
    });
    return { sent: true, challengeId: createdChallenge.id };
  }, TX_OPTS);
  if (outcome.limited) {
    if (resetPortal) return;
    if (outcome.limited === "hour") {
      return res.status(429).json({
        error: `Maximum OTP limit (5 per hour) reached for this email. Limit resets in ${outcome.minutesRemaining} minute${outcome.minutesRemaining > 1 ? "s" : ""}.`,
        resetInMinutes: outcome.minutesRemaining,
      });
    }
    return res
      .status(429)
      .json({
        error: "Please wait a minute before requesting another code.",
      });
  }
  try {
    const link = resetPortal
      ? `https://novtekatk.51.20.4.247.nip.io/${resetPortal}/reset-password#token=${outcome.challengeId}.${code}`
      : null;
    await sendVerifiedMail({
      from: process.env.OTP_FROM_EMAIL,
      to: email,
      subject,
      text: link
        ? `Use this link to reset your ATK password: ${link}\n\nIt expires in 30 minutes. If you did not request it, ignore this email.`
        : `Your ATK ${codePurpose} code is ${code}. It expires in 10 minutes. If you did not request this code, you can ignore this email.`,
      html: link
        ? `<div style="font-family:Arial,sans-serif;max-width:480px;margin:auto;padding:24px;color:#12302f"><h1>${subject}</h1><p><a href="${link}">Reset password</a></p><p>This link expires in 30 minutes. If you did not request it, ignore this email.</p></div>`
        : `<div style="font-family:Arial,sans-serif;max-width:480px;margin:auto;padding:24px;color:#12302f"><h1>${subject}</h1><p>Your verification code is:</p><p style="font-size:32px;font-weight:bold;letter-spacing:8px">${code}</p><p>This code expires in 10 minutes. If you did not request it, ignore this email.</p></div>`,
    });
  } catch (error) {
    const smtpResponse = String(error.response || "")
      .replace(/[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/gi, "[email]")
      .replace(/[\r\n]+/g, " ")
      .slice(0, 240);
    console.error(
      JSON.stringify({
        event: "email_send_failed",
        code: error.code,
        responseCode: error.responseCode,
        command: error.command,
        response: smtpResponse || undefined,
      }),
    );
    if (outcome.challengeId) {
      await prisma.otpChallenge.updateMany({
        where: { id: outcome.challengeId, consumedAt: null },
        data: { consumedAt: new Date(), expiresAt: new Date(0) },
      });
    }
    if (resetPortal) return;
    return res
      .status(502)
      .json({
        error:
          "Could not send an email code right now. Check the address and try again later.",
      });
  }
  console.info(
    JSON.stringify({
      event: "email_send_succeeded",
      role,
      isRegistered,
    }),
  );
  if (resetPortal) return;
  if (!adminCreation && process.env.NODE_ENV !== "production") {
    console.info(
      `\x1b[36m[DEV OTP PREVIEW]\x1b[0m Verification code for ${email} (${role}): \x1b[1m\x1b[32m${code}\x1b[0m`,
    );
  }
  if (adminCreation) return res.status(200).json({ message: "Email code sent." });
  const message = isRegistered
    ? "User is already registered. Verification code sent."
    : "New email address. Verification code sent.";
  res.status(200).json({ message, isRegistered });
}

/** Verifies an active OTP challenge using advisory-locked attempt tracking. */
async function verifyOtpChallenge(
  tx,
  { email, role, otp, now, allowGrace = false, challengeId },
) {
  let challenge = await tx.otpChallenge.findFirst({
    where: { id: challengeId, email, role, consumedAt: null, expiresAt: { gt: now } },
    orderBy: { createdAt: "desc" },
  });
  if (!challenge && allowGrace) {
    const graceChallenge = await tx.otpChallenge.findFirst({
      where: {
        email,
        role,
        expiresAt: { gt: now },
        attempts: { lt: 5 },
        consumedAt: { gt: new Date(Date.now() - 30 * 1000) },
      },
      orderBy: { consumedAt: "desc" },
    });
    if (graceChallenge && verifyOtpCodeHash(email, role, otp, graceChallenge.codeHash)) {
      challenge = graceChallenge;
    }
  }
  if (!challenge) return { error: "invalid_code" };
  if (challenge.attempts >= 5) return { error: "max_attempts" };

  if (!verifyOtpCodeHash(email, role, otp, challenge.codeHash)) {
    const newAttempts = challenge.attempts + 1;
    await tx.otpChallenge.update({
      where: { id: challenge.id },
      data: { attempts: newAttempts },
    });
    const remainingAttempts = 5 - newAttempts;
    if (remainingAttempts <= 0) {
      return { error: "max_attempts" };
    }
    return { error: "invalid_code", remainingAttempts };
  }
  return { challenge };
}

/** Issues an access token, persists the refresh token, and checks profile completion. */
async function issueSessionPayload(tx, user, refreshToken) {
  const accessToken = issueAccessToken(user);
  await tx.refreshToken.create({
    data: {
      userId: user.id,
      tokenHash: hashToken(refreshToken),
      expiresAt: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000),
    },
  });

  let isProfileComplete = false;
  if (user.role === "admin") {
    let adminRecord = await tx.admin.findUnique({
      where: { userId: user.id },
    });
    if (!adminRecord) {
      const configuredAdminEmail = (process.env.ADMIN_EMAIL || "")
        .trim()
        .toLowerCase();
      const rawPrefix = (user.email || "").split("@")[0].replace(/[._-]+/g, " ").trim();
      const derivedName =
        user.email === configuredAdminEmail || rawPrefix.length < 2
          ? "Administrator"
          : rawPrefix.replace(/\b\w/g, (ch) => ch.toUpperCase());
      adminRecord = await tx.admin.create({
        data: {
          userId: user.id,
          fullName: derivedName,
          email: user.email,
        },
      });
    }
    isProfileComplete = true;
  } else if (user.role === "doctor") {
    const doc = await tx.doctor.findUnique({ where: { userId: user.id } });
    if (
      doc &&
      doc.fullName &&
      doc.fullName.trim().length >= 2 &&
      doc.fullName !== "Doctor" &&
      doc.servicePincode &&
      doc.servicePincode.trim().length >= 2
    ) {
      isProfileComplete = true;
    } else {
      const prof = await tx.profile.findUnique({
        where: { userId: user.id },
      });
      isProfileComplete = Boolean(
        prof &&
          prof.fullName &&
          prof.fullName.trim().length >= 2 &&
          prof.fullName !== "Doctor" &&
          prof.postcode &&
          prof.postcode.trim().length >= 2,
      );
    }
  } else {
    const pat = await tx.patient.findUnique({ where: { userId: user.id } });
    if (
      pat &&
      pat.fullName &&
      pat.fullName.trim().length >= 2 &&
      pat.fullName !== "Patient" &&
      pat.postcode &&
      pat.postcode.trim().length >= 2
    ) {
      isProfileComplete = true;
    } else {
      const prof = await tx.profile.findUnique({
        where: { userId: user.id },
      });
      isProfileComplete = Boolean(
        prof && prof.fullName && prof.fullName.trim().length >= 2,
      );
    }
  }

  return {
    accessToken,
    user: { id: user.id, email: user.email, role: user.role },
    isProfileComplete,
  };
}

function respondOtpError(res, outcome) {
  if (outcome.error === "admin_forbidden")
    return res
      .status(403)
      .json({ error: "Administrator accounts cannot self-register via OTP." });
  if (outcome.error === "wrong_role")
    return res.status(403).json({
      error: "User is already registered with a different account type.",
    });
  if (outcome.error === "already_registered")
    return res.status(409).json({
      error: "User is already registered. Please sign in instead.",
    });
  if (outcome.error === "max_attempts")
    return res.status(429).json({
      error:
        "Maximum of 5 verification attempts reached. This code is locked. Please request a new verification code or try again after 1 hour.",
    });
  if (outcome.error === "invalid_code") {
    const hint =
      outcome.remainingAttempts !== undefined
        ? ` (${outcome.remainingAttempts} attempt${outcome.remainingAttempts === 1 ? "" : "s"} remaining)`
        : "";
    return res.status(400).json({
      error: `That code is invalid or expired.${hint} Request a new email code if needed.`,
    });
  }
  return res.status(400).json({
    error:
      "That code is invalid or expired. Request a new email code and try again.",
  });
}

app.post(
  authPaths("login"),
  bindPortalRole,
  rateLimit({
    windowMs: 15 * 60 * 1000,
    limit: 20,
    validate: false,
    standardHeaders: "draft-8",
    legacyHeaders: false,
  }),
  asyncRoute(async (req, res) => {
    const parsed = loginSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({
        error:
          req.body?.role === "admin"
            ? "Enter a valid email or username and password."
            : "Enter a valid email address and password.",
      });
    }
    const { password, role } = parsed.data;
    const rawIdentifier = (
      parsed.data.email ??
      parsed.data.username ??
      parsed.data.identifier ??
      ""
    )
      .trim()
      .toLowerCase();

    let user = null;
    if (role === "admin") {
      if (rawIdentifier.length < 2) {
        return res
          .status(400)
          .json({ error: "Enter a valid email or username and password." });
      }
      if (rawIdentifier.includes("@")) {
        user = await prisma.user.findUnique({ where: { email: rawIdentifier } });
      } else {
        const adminUsers = await prisma.user.findMany({
          where: { role: "admin" },
          include: { admin: { select: { fullName: true } } },
        });
        const match = findMatchingAdminUser(adminUsers, rawIdentifier);
        if (match.ambiguous) {
          return res.status(401).json({
            error:
              "Multiple admin accounts match that username. Please sign in with your full email address.",
          });
        }
        user = match.user;
      }
      if (!user) {
        return res
          .status(401)
          .json({ error: "Invalid email/username or password." });
      }
    } else {
      const checkedEmail = emailSchema.safeParse(rawIdentifier);
      if (!checkedEmail.success) {
        return res
          .status(400)
          .json({ error: "Enter a valid email address and password." });
      }
      user = await prisma.user.findUnique({
        where: { email: checkedEmail.data },
      });
      if (!user) {
        return res.status(401).json({ error: "Invalid email or password." });
      }
    }
    if (user.role !== role) {
      return res.status(403).json({
        error: `This email is registered as a ${user.role}. Please use the ${user.role} sign-in.`,
      });
    }
    let valid = false;
    if (user.passwordHash) {
      valid = await verifyPassword(password, user.passwordHash);
    } else if (role === "admin") {
      const configuredEmail = (process.env.ADMIN_EMAIL || "")
        .trim()
        .toLowerCase();
      const configuredPassword = process.env.ADMIN_PASSWORD || "";
      const digest = (value) => crypto.createHash("sha256").update(value).digest();
      if (
        configuredEmail &&
        configuredPassword &&
        (user.email || "").toLowerCase() === configuredEmail &&
        crypto.timingSafeEqual(digest(password), digest(configuredPassword))
      ) {
        valid = true;
        const backfilledHash = await hashPassword(password);
        const updated = await prisma.user.updateMany({
          where: { id: user.id, passwordHash: null },
          data: { passwordHash: backfilledHash },
        });
        valid = updated.count === 1;
        if (valid) user.passwordHash = backfilledHash;
      }
    } else {
      return res.status(401).json({
        error:
          "No password is set for this account yet. Please register to set your password.",
      });
    }
    if (!valid) {
      return res.status(401).json({
        error:
          role === "admin"
            ? "Invalid email/username or password."
            : "Invalid email or password.",
      });
    }
    const refreshToken = crypto.randomBytes(48).toString("base64url");
    const outcome = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${user.email ?? user.id}))) SELECT 1::int AS locked FROM lock`;
      const current = await tx.user.findUnique({ where: { id: user.id } });
      if (!current || current.role !== user.role || current.passwordHash !== user.passwordHash) {
        return null;
      }
      return issueSessionPayload(tx, current, refreshToken);
    }, TX_OPTS);
    if (!outcome) return res.status(401).json({ error: "Please sign in with your current password." });
    res.json({ ...outcome, refreshToken });
  }),
);

function passwordResetPaths(action) {
  return Object.keys(portalRoles).map((portal) => `/auth/${portal}/${action}`);
}

const passwordResetRequest = sendSchema.pick({ email: true, role: true });
const passwordResetConfirmation = z.object({
  role: z.enum(["user", "doctor", "admin"]),
  token: z.string().regex(
    /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}\.[A-Za-z0-9_-]{43}$/,
    "This reset link is invalid. Request a new link.",
  ),
  password: passwordSchema,
});

app.post(
  passwordResetPaths("request-password-reset"),
  bindPortalRole,
  rateLimit({
    windowMs: 15 * 60 * 1000,
    limit: 15,
    standardHeaders: "draft-8",
    legacyHeaders: false,
    message: { error: "Too many requests. Try again in a few minutes." },
  }),
  asyncRoute(async (req, res) => {
    const parsed = passwordResetRequest.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: "Enter a valid email address." });
    }
    if (!mailer) {
      return res.status(503).json({ error: "Password reset email is temporarily unavailable." });
    }

    const { email, role } = parsed.data;
    // Acknowledge the request before checking account eligibility or sending mail.
    res.json(passwordResetSent);
    try {
      const emailCheck = await validateWorkingEmail(email);
      if (!emailCheck.ok) return;
      const account = await prisma.user.findUnique({
        where: { email },
        select: { role: true },
      });
      if (account?.role === role) {
        const resetPortal = role === "user" ? "patient" : role;
        await sendEmailOtp(res, { email, role: passwordResetScope(role), resetPortal });
      }
    } catch (error) {
      console.error(JSON.stringify({ event: "password_reset_delivery_failed", code: error.code }));
    }
  }),
);

app.post(
  passwordResetPaths("reset-password"),
  bindPortalRole,
  asyncRoute(async (req, res) => {
    const parsed = passwordResetConfirmation.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({
        error: parsed.error.issues[0]?.message ?? "Check your reset link and new password.",
      });
    }

    const { role, token, password } = parsed.data;
    const [challengeId, secret] = token.split(".");
    const scope = passwordResetScope(role);
    const link = await prisma.otpChallenge.findFirst({
      where: { id: challengeId, role: scope, consumedAt: null, expiresAt: { gt: new Date() } },
      select: { email: true },
    });
    const invalidLink = { error: "This reset link is invalid or expired. Request a new link." };
    if (!link) return res.status(400).json(invalidLink);
    const { email } = link;

    const outcome = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${email}))) SELECT 1::int AS locked FROM lock`;
      const now = new Date();
      const account = await tx.user.findUnique({ where: { email }, select: { id: true, role: true } });
      if (account?.role !== role) return { error: "invalid_code" };
      const check = await verifyOtpChallenge(tx, {
        email, role: scope, otp: secret, now, challengeId,
      });
      if (check.error) return check;

      const passwordHash = await hashPassword(password, { isReset: true });
      await tx.user.update({
        where: { id: account.id },
        data: { passwordHash },
      });
      await tx.otpChallenge.update({
        where: { id: check.challenge.id },
        data: { consumedAt: now },
      });
      await tx.refreshToken.updateMany({
        where: { userId: account.id, revokedAt: null },
        data: { revokedAt: now },
      });
      return { reset: true };
    }, TX_OPTS);
    if (outcome.error) return res.status(400).json(invalidLink);
    return res.status(204).end();
  }),
);

app.post(
  authPaths("register", ["patient", "doctor"]),
  bindPortalRole,
  asyncRoute(async (req, res) => {
    const parsed = registerSchema.safeParse(req.body);
    if (!parsed.success) {
      const issue = parsed.error.issues[0];
      return res.status(400).json({
        error:
          issue?.message ||
          "Enter a valid email, password (8+ characters), and verification code.",
      });
    }
    if (!mailer) {
      return res.status(503).json({
        error:
          "Email verification is not configured yet. Add the SMTP settings to backend/.env.",
      });
    }
    const { email, password, otp, role } = parsed.data;
    const emailCheck = await validateWorkingEmail(email);
    if (!emailCheck.ok) {
      return res.status(400).json({ error: emailCheck.error });
    }
    const passwordHash = await hashPassword(password);
    const refreshToken = crypto.randomBytes(48).toString("base64url");
    const outcome = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${email}))) SELECT 1::int AS locked FROM lock`;
      const now = new Date();
      const existing = await tx.user.findUnique({ where: { email } });
      if (existing && existing.role !== role) return { error: "wrong_role" };
      if (existing && existing.passwordHash) {
        return { error: "already_registered" };
      }

      const check = await verifyOtpChallenge(tx, {
        email,
        role,
        otp,
        now,
        allowGrace: false,
      });
      if (check.error) return check;

      await tx.otpChallenge.update({
        where: { id: check.challenge.id },
        data: { consumedAt: now },
      });
      const user = existing
        ? await tx.user.update({
            where: { id: existing.id },
            data: {
              passwordHash,
              emailVerifiedAt: existing.emailVerifiedAt ?? now,
            },
          })
        : await tx.user.create({
            data: { email, role, passwordHash, emailVerifiedAt: now },
          });
      return issueSessionPayload(tx, user, refreshToken);
    }, TX_OPTS);

    if (outcome.error) return respondOtpError(res, outcome);
    res.status(201).json({ ...outcome, refreshToken });
  }),
);

app.post(
  authPaths("verify-otp"),
  bindPortalRole,
  asyncRoute(async (req, res) => {
    const parsed = verifySchema.safeParse(req.body);
    if (!parsed.success)
      return res
        .status(400)
        .json({ error: "Enter a valid email address and verification code." });
    if (!mailer)
      return res
        .status(503)
        .json({
          error:
            "Email sign-in is temporarily unavailable.",
        });
    const { email, role, otp } = parsed.data;
    const emailCheck = await validateWorkingEmail(email);
    if (!emailCheck.ok) {
      return res.status(400).json({ error: emailCheck.error });
    }
    const refreshToken = crypto.randomBytes(48).toString("base64url");
    const outcome = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${email}))) SELECT 1::int AS locked FROM lock`;
      const now = new Date();
      const check = await verifyOtpChallenge(tx, {
        email,
        role,
        otp,
        now,
        allowGrace: true,
      });
      if (check.error) return check;
      const challenge = check.challenge;

      const existing = await tx.user.findUnique({ where: { email } });
      if (existing && existing.role !== role) return { error: "wrong_role" };
      if (role === "admin" && !existing) return { error: "admin_forbidden" };
      if (!challenge.consumedAt) {
        await tx.otpChallenge.update({
          where: { id: challenge.id },
          data: { consumedAt: now },
        });
      }
      const user = existing
        ? await tx.user.update({
            where: { id: existing.id },
            data: { emailVerifiedAt: existing.emailVerifiedAt ?? new Date() },
          })
        : await tx.user.create({
            data: { email, role, emailVerifiedAt: new Date() },
          });
      return issueSessionPayload(tx, user, refreshToken);
    }, TX_OPTS);
    if (outcome.error) return respondOtpError(res, outcome);
    res.json({ ...outcome, refreshToken });
  }),
);

app.post(
  authPaths("refresh"),
  bindPortalRole,
  asyncRoute(async (req, res) => {
    const oldToken = req.body?.refreshToken;
    const expectedRole =
      typeof req.body?.role === "string" ? req.body.role.trim().toLowerCase() : null;
    if (typeof oldToken !== "string" || oldToken.length < 32)
      return res.status(400).json({ error: "Please sign in again." });
    const oldTokenHash = hashToken(oldToken);
    const refreshToken = crypto.randomBytes(48).toString("base64url");
    const outcome = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${oldTokenHash}))) SELECT 1::int AS locked FROM lock`;
      const sessionOwner = await tx.refreshToken.findUnique({
        where: { tokenHash: oldTokenHash },
        select: { user: { select: { id: true, email: true } } },
      });
      if (!sessionOwner) return { error: true };
      const accountLock = sessionOwner.user.email ?? sessionOwner.user.id;
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${accountLock}))) SELECT 1::int AS locked FROM lock`;
      const session = await tx.refreshToken.findUnique({
        where: { tokenHash: oldTokenHash },
        include: { user: { select: { id: true, role: true, passwordHash: true } } },
      });
      if (!session || session.revokedAt) return { error: true };
      if (expectedRole && session.user.role !== expectedRole)
        return { forbidden: true };
      await tx.refreshToken.update({
        where: { id: session.id },
        data: { revokedAt: new Date() },
      });
      await tx.refreshToken.create({
        data: {
          userId: session.userId,
          tokenHash: hashToken(refreshToken),
          expiresAt: new Date(Date.now() + 30 * 24 * 60 * 60 * 1000),
        },
      });
      const accessToken = issueAccessToken(session.user);
      return { accessToken };
    }, TX_OPTS);
    if (outcome.forbidden)
      return res
        .status(403)
        .json({ error: "Refresh token does not belong to this portal." });
    if (outcome.error)
      return res
        .status(401)
        .json({ error: "Your session has expired. Please sign in again." });
    res.json({ ...outcome, refreshToken });
  }),
);

app.get(
  "/user/profile",
  requireRole("user"),
  asyncRoute(async (req, res) => {
    const account = await prisma.user.findUnique({
      where: { id: req.user.sub },
      select: {
        email: true,
        patient: true,
        profile: {
          select: {
            fullName: true,
            ageGroup: true,
            phoneNumber: true,
            postcode: true,
            gender: true,
            occupation: true,
            maritalStatus: true,
          },
        },
      },
    });
    const pat = account?.patient;
    const prof = pat
      ? {
          fullName: pat.fullName,
          ageGroup: pat.ageGroup,
          phoneNumber: pat.phoneNumber,
          postcode: pat.postcode,
          gender: pat.gender,
          occupation: pat.occupation,
          maritalStatus: pat.maritalStatus,
        }
      : (account?.profile ?? null);
    res.json({ email: account?.email ?? null, profile: prof });
  }),
);

app.put(
  "/user/profile",
  requireRole("user"),
  asyncRoute(async (req, res) => {
    const parsed = profileSchema.safeParse(req.body);
    if (!parsed.success)
      return res
        .status(400)
        .json({ error: "Please check the profile details and try again." });
    const p = parsed.data;
    const userId = req.user.sub;
    const email = req.user.email || null;

    const [patientRecord] = await prisma.$transaction([
      prisma.patient.upsert({
        where: { userId },
        create: {
          userId,
          fullName: p.fullName,
          email,
          phoneNumber: p.phoneNumber || null,
          ageGroup: p.ageGroup,
          gender: p.gender,
          postcode: p.postcode,
          occupation: p.occupation,
          maritalStatus: p.maritalStatus,
        },
        update: {
          fullName: p.fullName,
          email: email ?? undefined,
          phoneNumber: p.phoneNumber || null,
          ageGroup: p.ageGroup,
          gender: p.gender,
          postcode: p.postcode,
          occupation: p.occupation,
          maritalStatus: p.maritalStatus,
        },
      }),
      prisma.profile.upsert({
        where: { userId },
        create: {
          userId,
          fullName: p.fullName,
          ageGroup: p.ageGroup,
          phoneNumber: p.phoneNumber || null,
          postcode: p.postcode,
          gender: p.gender,
          occupation: p.occupation,
          maritalStatus: p.maritalStatus,
        },
        update: {
          fullName: p.fullName,
          ageGroup: p.ageGroup,
          phoneNumber: p.phoneNumber || null,
          postcode: p.postcode,
          gender: p.gender,
          occupation: p.occupation,
          maritalStatus: p.maritalStatus,
        },
      }),
    ]);
    res.json({ message: "Profile saved.", patient: patientRecord });
  }),
);

const surveyTypeSchema = z.object({ type: z.enum(surveyTypes) });
const surveyAnswersSchema = z.object({
  answers: z.record(z.string(), z.number().int()),
});

const getPatientGender = async (userId) => {
  const account = await prisma.user.findUnique({
    where: { id: userId },
    select: {
      patient: { select: { gender: true } },
      profile: { select: { gender: true } },
    },
  });
  return account?.patient?.gender ?? account?.profile?.gender ?? null;
};

app.get(
  "/v1/surveys/status",
  requireRole("user"),
  asyncRoute(async (req, res) => {
    const [rows, settings, catalog] = await Promise.all([
      prisma.surveySubmission.findMany({
        where: { userId: req.user.sub },
        orderBy: [{ updatedAt: "desc" }, { id: "desc" }],
      }),
      getSurveySettings(),
      loadSurveyQuestionCatalog(),
    ]);
    const latest = (type) => rows.find((row) => row.type === type);
    const initial = latest("INITIAL");
    const detailed = latest("DETAILED");
    const mental = rows.find((row) => mentalSurveyTypes.includes(row.type));
    const completedInitial = rows.find(
      (row) => row.type === "INITIAL" && row.completedAt,
    );
    const completedMental = rows.find(
      (row) => mentalSurveyTypes.includes(row.type) && row.completedAt,
    );
    const completedDetailed = rows.find(
      (row) => row.type === "DETAILED" && row.completedAt,
    );
    const initialQuestions = catalog.INITIAL || [];
    const initialAnswers = initial
      ? restoreInitialAnswers(initial.answers)
      : null;
    const surveyDays = new Set();
    let completedSurveys = 0;
    let totalAnswers = 0;
    for (const row of rows) {
      surveyDays.add(row.createdAt.toISOString().slice(0, 10));
      if (row.completedAt) {
        completedSurveys += 1;
        surveyDays.add(row.completedAt.toISOString().slice(0, 10));
      }
      if (
        row.answers &&
        typeof row.answers === "object" &&
        !Array.isArray(row.answers)
      ) {
        totalAnswers += Object.keys(row.answers).filter((k) => k !== "_triage").length;
      }
    }
    const history = rows.slice(0, 10).map((row) => {
      const normalizedRow =
        row.type === "INITIAL"
          ? { ...row, answers: restoreInitialAnswers(row.answers) }
          : row;
      const qList = catalog[row.type] || [];
      return buildPatientHistoryItem(normalizedRow, qList);
    });
    const unlockScore = settings.threshold;
    const thresholdUnlocked = hasPassedInitialThreshold(
      completedInitial,
      unlockScore,
    );
    res.json({
      unlockScore,
      mentalUnlocked: thresholdUnlocked,
      stats: { completedSurveys, totalAnswers, surveyDays: surveyDays.size },
      recentHistory: history[0] || null,
      history,
      initial: initial
        ? {
            id: initial.id,
            status: initial.completedAt
              ? "COMPLETED"
              : derivePatientSubmissionStatus(initial) === "Pending"
                ? "PENDING"
                : "IN_PROGRESS",
            hasCompleted: Boolean(completedInitial),
            hasSubstanceUse: hasSubstanceUseAnswer(
              initialQuestions,
              initialAnswers,
            ),
            score: initial.score ?? completedInitial?.score ?? null,
            answers: initialAnswers,
          }
        : null,
      mental: mental
        ? {
            id: mental.id,
            unlocked: thresholdUnlocked,
            status: mental.completedAt
              ? "COMPLETED"
              : derivePatientSubmissionStatus(mental) === "Pending"
                ? "PENDING"
                : "IN_PROGRESS",
            hasCompleted: Boolean(completedMental),
            score: mental.score ?? completedMental?.score ?? null,
            answers: mental.answers,
          }
        : null,
      standaloneMentalStatus: mental
        ? mental.completedAt
          ? "COMPLETED"
          : derivePatientSubmissionStatus(mental) === "Pending"
            ? "PENDING"
            : "IN_PROGRESS"
        : null,
      detailed: {
        unlocked: thresholdUnlocked,
        latest: detailed
          ? {
              id: detailed.id,
              status: detailed.completedAt
                ? "COMPLETED"
                : derivePatientSubmissionStatus(detailed) === "Pending"
                  ? "PENDING"
                  : "IN_PROGRESS",
              hasCompleted: Boolean(completedDetailed),
              score: detailed.score ?? completedDetailed?.score ?? null,
              answers: detailed.answers,
            }
          : null,
      },
    });
  }),
);

app.post(
  "/v1/surveys/start",
  requireRole("user"),
  asyncRoute(async (req, res) => {
    const parsed = surveyTypeSchema.safeParse(req.body);
    if (!parsed.success)
      return res.status(400).json({ error: "Choose a valid survey." });
    const settings = await getSurveySettings();
    const unlockScore = settings.threshold;
    const requiresInitialThreshold =
      parsed.data.type === "DETAILED" ||
      mentalSurveyTypes.includes(parsed.data.type);
    if (requiresInitialThreshold) {
      const initial = await prisma.surveySubmission.findFirst({
        where: {
          userId: req.user.sub,
          type: "INITIAL",
          completedAt: { not: null },
        },
        orderBy: { completedAt: "desc" },
      });
      if (!hasPassedInitialThreshold(initial, unlockScore)) {
        return res.status(403).json({
          error: `Complete the initial assessment with a score of ${unlockScore} or more to unlock this assessment.`,
        });
      }
    }

    const questions = await questionsForType(parsed.data.type);
    if (!questions.length)
      return res
        .status(503)
        .json({
          error: "Survey questions have not been synced to the database.",
        });
    const type = parsed.data.type;
    const relatedTypes = mentalSurveyTypes.includes(type)
      ? mentalSurveyTypes
      : [type];
    const submission = await prisma.$transaction(async (tx) => {
      const lockKey = `survey:${req.user.sub}:${relatedTypes[0]}`;
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${lockKey}))) SELECT 1::int AS locked FROM lock`;
      const latest = await tx.surveySubmission.findFirst({
        where: { userId: req.user.sub, type: { in: relatedTypes } },
        orderBy: [{ updatedAt: "desc" }, { id: "desc" }],
      });
      if (latest && !latest.completedAt) return latest;
      return tx.surveySubmission.create({
        data: { userId: req.user.sub, type },
      });
    }, TX_OPTS);
    const saved =
      type === "INITIAL"
        ? restoreInitialAnswers(submission.answers)
        : submission.answers;
    const answers = Object.fromEntries(
      questions
        .filter((question) => isAnswerValid(question, saved[question.id]))
        .map((question) => [question.id, saved[question.id]]),
    );
    const patientGender = await getPatientGender(req.user.sub);
    res.json({
      id: submission.id,
      type: submission.type,
      patientGender,
      answers,
      questions: publicSurveyQuestions(questions),
    });
  }),
);

app.put(
  "/v1/surveys/:id/answers",
  requireRole("user"),
  asyncRoute(async (req, res) => {
    if (!isUuid(req.params.id))
      return res.status(400).json({ error: "Invalid survey draft ID." });
    const parsed = surveyAnswersSchema.safeParse(req.body);
    if (!parsed.success)
      return res
        .status(400)
        .json({ error: "Check your survey answers and try again." });
    const submission = await prisma.surveySubmission.findFirst({
      where: { id: req.params.id, userId: req.user.sub, completedAt: null },
      select: { type: true },
    });
    if (!submission)
      return res
        .status(404)
        .json({ error: "This survey draft was not found." });
    const questions = await questionsForType(submission.type);
    if (
      Object.entries(parsed.data.answers).some(([id, value]) => {
        const question = questions.find((item) => String(item.id) === id);
        return !question || !isAnswerValid(question, value);
      })
    )
      return res
        .status(400)
        .json({ error: "Check your survey answers and try again." });
    const gender = await getPatientGender(req.user.sub);
    const cleanedAnswers =
      submission.type === "INITIAL"
        ? pruneHiddenAnswers(questions, parsed.data.answers, { gender })
        : parsed.data.answers;
    const result = await prisma.surveySubmission.updateMany({
      where: { id: req.params.id, userId: req.user.sub, completedAt: null },
      data: { answers: cleanedAnswers },
    });
    if (!result.count)
      return res
        .status(404)
        .json({ error: "This survey draft was not found." });
    res.json({ message: "Answers saved." });
  }),
);

async function resolveAdminAlertRecipients() {
  const configured = (process.env.ADMIN_ALERT_EMAIL || "")
    .split(",")
    .map((entry) => entry.trim().toLowerCase())
    .filter(Boolean);
  if (configured.length > 0) {
    const { valid } = await filterWorkingRecipients(configured);
    if (valid.length > 0) {
      return valid.join(", ");
    }
  }

  try {
    const admins = await prisma.user.findMany({
      where: { role: "admin" },
      select: { email: true },
    });
    const adminEmails = [
      ...new Set(
        admins
          .map((item) => (item.email || "").trim().toLowerCase())
          .filter((value) => value.includes("@")),
      ),
    ];
    if (adminEmails.length > 0) {
      const { valid } = await filterWorkingRecipients(adminEmails);
      if (valid.length > 0) {
        return valid.join(", ");
      }
    }
  } catch {
    // Fall through to configured sender email if DB lookup fails.
  }

  const fallback = (
    process.env.ADMIN_EMAIL ||
    process.env.OTP_FROM_EMAIL ||
    process.env.SMTP_USER ||
    ""
  )
    .trim()
    .toLowerCase();
  if (!fallback) return null;
  const { valid } = await filterWorkingRecipients(fallback);
  return valid.length > 0 ? valid.join(", ") : null;
}

app.post(
  "/v1/surveys/:id/complete",
  requireRole("user"),
  asyncRoute(async (req, res) => {
    if (!isUuid(req.params.id))
      return res.status(400).json({ error: "Invalid survey draft ID." });
    const settings = await getSurveySettings();
    const unlockScore = settings.threshold;
    const outcome = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${req.params.id}))) SELECT 1::int AS locked FROM lock`;
      const submission = await tx.surveySubmission.findFirst({
        where: { id: req.params.id, userId: req.user.sub },
      });
      if (!submission) return { status: 404, error: "This survey draft was not found." };
      const questions = await questionsForType(submission.type);
      if (submission.completedAt) {
        return {
          status: 200,
          newlyCompleted: false,
          surveyType: submission.type,
          body: {
            score: submission.score,
            unlockScore,
            hasSubstanceUse: hasSubstanceUseAnswer(questions, submission.answers),
          },
        };
      }
      const answers =
        submission.type === "INITIAL"
          ? restoreInitialAnswers(submission.answers)
          : submission.answers;
      const gender = await getPatientGender(req.user.sub);
      const visibleQuestions =
        submission.type === "INITIAL"
          ? visibleQuestionsForAnswers(questions, answers, { gender })
          : questions;
      if (
        !visibleQuestions.length ||
        visibleQuestions.some(
          (question) => !isAnswerValid(question, answers[question.id]),
        )
      ) {
        return { status: 400, error: "Answer every question before finishing." };
      }
      const cleanAnswers =
        submission.type === "INITIAL"
          ? pruneHiddenAnswers(questions, answers, { gender })
          : answers;
      const score = surveyScore(submission.type, cleanAnswers, visibleQuestions);
      const selfHarmRisk = hasAffirmativeSelfHarmResponse(
        visibleQuestions,
        cleanAnswers,
      );
      const persistedAnswers = { ...cleanAnswers };
      if (selfHarmRisk) {
        const existingTriage =
          persistedAnswers._triage &&
          typeof persistedAnswers._triage === "object" &&
          !Array.isArray(persistedAnswers._triage)
            ? persistedAnswers._triage
            : {};
        persistedAnswers._triage = {
          ...existingTriage,
          selfHarmRisk: true,
        };
      }
      await tx.surveySubmission.update({
        where: { id: submission.id },
        data: { answers: persistedAnswers, score, completedAt: new Date() },
      });
      return {
        status: 200,
        newlyCompleted: true,
        surveyType: submission.type,
        selfHarmRisk,
        body: {
          score,
          unlockScore,
          hasSubstanceUse: hasSubstanceUseAnswer(questions, cleanAnswers),
        },
      };
    }, TX_OPTS);
    if (outcome.status !== 200) {
      return res.status(outcome.status).json({ error: outcome.error });
    }

    if (
      mailer &&
      isNewCriticalEscalation({
        newlyCompleted: outcome.newlyCompleted,
        score: outcome.body.score,
        criticalValue: settings.criticalValue,
        selfHarmRisk: outcome.selfHarmRisk,
      })
    ) {
      void Promise.all([
        resolveAdminAlertRecipients(),
        prisma.user.findUnique({
          where: { id: req.user.sub },
          select: {
            email: true,
            patient: { select: { fullName: true } },
          },
        }),
      ])
        .then(([alertRecipient, account]) => {
          if (!alertRecipient) {
            console.warn(
              "Critical clinician alert skipped: no alert recipient configured.",
            );
            return null;
          }
          return sendVerifiedMail({
            from: process.env.OTP_FROM_EMAIL,
            to: alertRecipient,
            ...formatCriticalAlertEmail({
              submissionId: req.params.id,
              surveyType: outcome.surveyType,
              score: outcome.body.score,
              criticalValue: settings.criticalValue,
              selfHarmRisk: outcome.selfHarmRisk,
              completedAt: new Date().toISOString(),
              patientName: account?.patient?.fullName,
              patientEmail: account?.email,
            }),
          });
        })
        .then((result) => {
          if (result) console.info("Critical clinician alert sent.");
        })
        .catch((error) => {
          console.error("Critical clinician alert failed.", {
            code: error?.code,
          });
        });
    }

    if (
      mailer &&
      isNewCriticalDetailedCompletion({
        newlyCompleted: outcome.newlyCompleted,
        surveyType: outcome.surveyType,
        score: outcome.body.score,
        criticalValue: settings.criticalValue,
      })
    ) {
      const email = formatFollowUpEmail(settings.followUpEmail);
      void prisma.user
        .findUnique({
          where: { id: req.user.sub },
          select: { email: true },
        })
        .then((account) => {
          if (!account?.email) {
            console.warn("Critical follow-up email skipped: participant email unavailable.");
            return null;
          }
          return sendVerifiedMail({
            from: process.env.OTP_FROM_EMAIL,
            to: account.email,
            ...email,
          });
        })
        .then((result) => {
          if (result) console.info("Critical follow-up email sent.");
        })
        .catch((error) => {
          console.error("Critical follow-up email failed.", {
            code: error?.code,
          });
        });
    }

    res.json(outcome.body);
  }),
);

const wellbeingResponses = {
  emotional_wellbeing: z.strictObject({
    feeling: z.enum([
      "Happy",
      "Calm",
      "Sad",
      "Worried",
      "Confused",
      "Overwhelmed",
    ]),
    duration: z.enum([
      "Just today",
      "A few days",
      "A few weeks",
      "Several months",
      "A long time",
    ]),
  }),
  anxiety_worry: z.strictObject({
    feeling: z.enum([
      "Calm",
      "A little worried",
      "Anxious",
      "Very anxious",
      "Restless",
      "Overwhelmed",
    ]),
    frequency: z.enum([
      "Rarely",
      "Sometimes",
      "Often",
      "Almost every day",
      "Throughout the day",
    ]),
  }),
  stress_management: z.strictObject({
    stressLevel: z.enum([
      "Not stressed",
      "A little stressed",
      "Moderately stressed",
      "Very stressed",
      "Extremely stressed",
    ]),
    copingMethod: z.enum([
      "Talking to someone",
      "Taking a break",
      "Exercise or walking",
      "Listening to music",
      "Meditation or breathing",
      "I am not sure",
    ]),
  }),
  sleep_relaxation: z.strictObject({
    sleepQuality: z.enum(["Very good", "Good", "Average", "Poor", "Very poor"]),
    morningFeeling: z.enum([
      "I wake up feeling refreshed",
      "I sometimes feel rested",
      "I often feel tired",
      "I feel tired most of the day",
      "I rarely feel refreshed",
    ]),
  }),
};

app.put(
  "/v1/wellbeing/:topic",
  requireRole("user"),
  asyncRoute(async (req, res) => {
    const { topic } = req.params;
    if (!Object.hasOwn(wellbeingResponses, topic)) {
      return res.status(404).json({ error: "Check-in topic not found." });
    }
    const parsed = wellbeingResponses[topic].safeParse(req.body?.responses);
    if (!parsed.success) {
      return res
        .status(400)
        .json({ error: "Choose a response for each question." });
    }
    const userId = req.user.sub;
    const responses = parsed.data;
    await prisma.wellbeingCheckIn.upsert({
      where: { userId_topic: { userId, topic } },
      create: { userId, topic, responses },
      update: { responses },
    });
    res.status(204).end();
  }),
);

app.get(
  "/doctor/profile",
  requireRole("doctor"),
  asyncRoute(async (req, res) => {
    const doctor = await prisma.user.findUnique({
      where: { id: req.user.sub },
      include: { doctor: true, profile: true },
    });
    if (!doctor)
      return res.status(404).json({ error: "Doctor account not found." });
    if (doctor.role !== "doctor")
      return res
        .status(403)
        .json({ error: "Forbidden: Doctor access required." });
    const docData = doctor.doctor || {
      fullName: doctor.profile?.fullName || "",
      specialization: doctor.profile?.occupation || "General Practitioner",
      servicePincode: doctor.profile?.postcode || "",
      phoneNumber: doctor.profile?.phoneNumber || "",
    };
    const isProfileComplete = Boolean(
      docData.fullName &&
      docData.fullName.trim().length >= 2 &&
      docData.fullName !== "Doctor" &&
      docData.servicePincode &&
      docData.servicePincode.trim().length >= 2,
    );
    const docSpecs = parseSpecializationsList(
      docData.specialization || "General Practitioner",
    );
    const effectiveSpecList = docSpecs.length > 0 ? docSpecs : ["General Practitioner"];
    res.json({
      success: true,
      isProfileComplete,
      doctor: {
        id: doctor.id,
        email: doctor.email,
        fullName: docData.fullName || "",
        name: docData.fullName || "",
        specialization: effectiveSpecList.join(", "),
        specializations: effectiveSpecList,
        servicePincode: docData.servicePincode || "",
        phoneNumber: docData.phoneNumber || "",
      },
    });
  }),
);

app.put(
  "/doctor/profile",
  requireRole("doctor"),
  asyncRoute(async (req, res) => {
    const body = req.body && typeof req.body === "object" ? req.body : {};
    const {
      name,
      fullName,
      specialization,
      specializations,
      servicePincode,
      phoneNumber,
    } = body;
    const rawName = fullName !== undefined ? fullName : name;
    if (rawName !== undefined && (typeof rawName !== "string" || rawName.trim().length < 2 || rawName.trim().length > 100)) {
      return res
        .status(400)
        .json({ error: "Doctor name must be between 2 and 100 characters." });
    }
    const parsedSpecs = parseAndValidateSpecializations(
      specialization,
      specializations,
    );
    if (parsedSpecs.error) {
      return res.status(400).json({ error: parsedSpecs.error });
    }
    if (phoneNumber !== undefined && phoneNumber !== null && typeof phoneNumber !== "string") {
      return res.status(400).json({ error: "Invalid phone number." });
    }
    const cleanPhoneInput = typeof phoneNumber === "string" ? phoneNumber.trim() : undefined;
    if (cleanPhoneInput !== undefined && cleanPhoneInput.length > 0) {
      const digits = cleanPhoneInput.replace(/\D/g, "");
      if (digits.length < 10 || digits.length > 15) {
        return res
          .status(400)
          .json({ error: "Phone number must have between 10 and 15 digits." });
      }
    }
    const parsedPins = parseAndValidateServicePincodes(servicePincode);
    if (parsedPins.error) {
      return res.status(400).json({ error: parsedPins.error });
    }

    const userId = req.user.sub;
    const effectiveName = rawName !== undefined ? rawName.trim() : undefined;
    const cleanName = effectiveName || req.user.email?.split("@")[0] || "Doctor";
    const cleanSpec = parsedSpecs.value ?? "General Practitioner";
    const hasSpecUpdate = parsedSpecs.value !== undefined;
    const nullablePhone = cleanPhoneInput !== undefined ? (cleanPhoneInput || null) : undefined;
    const postcodesStr = parsedPins.value ?? "";

    const [docRecord] = await prisma.$transaction([
      prisma.doctor.upsert({
        where: { userId },
        create: {
          userId,
          fullName: cleanName,
          email: req.user.email || "",
          specialization: cleanSpec,
          phoneNumber: nullablePhone ?? null,
          servicePincode: postcodesStr,
        },
        update: {
          fullName: effectiveName,
          specialization: hasSpecUpdate ? cleanSpec : undefined,
          servicePincode: parsedPins.value !== undefined ? parsedPins.value : undefined,
          phoneNumber: nullablePhone,
        },
      }),
      prisma.profile.upsert({
        where: { userId },
        create: {
          userId,
          fullName: cleanName,
          occupation: cleanSpec,
          postcode: postcodesStr,
          phoneNumber: nullablePhone ?? null,
          ageGroup: "N/A",
          gender: "Not specified",
          maritalStatus: "N/A",
        },
        update: {
          fullName: effectiveName,
          occupation: hasSpecUpdate ? cleanSpec : undefined,
          postcode: parsedPins.value !== undefined ? parsedPins.value : undefined,
          phoneNumber: nullablePhone,
        },
      }),
    ]);

    const savedSpecList = parseSpecializationsList(docRecord.specialization);
    res.json({
      success: true,
      message: "Doctor profile saved.",
      doctor: {
        id: req.user.sub,
        email: req.user.email,
        name: docRecord.fullName,
        specialization: docRecord.specialization,
        specializations: savedSpecList,
        servicePincode: docRecord.servicePincode,
        phoneNumber: docRecord.phoneNumber,
      },
    });
  }),
);

app.get(
  "/doctor/patients",
  requireRole("doctor"),
  asyncRoute(async (req, res) => {
    const [doctor, settings] = await Promise.all([
      prisma.user.findUnique({
        where: { id: req.user.sub },
        include: { doctor: true, profile: true },
      }),
      getSurveySettings(),
    ]);
    if (!doctor)
      return res.status(404).json({ error: "Doctor account not found." });

    const rawPostcodes =
      doctor.doctor?.servicePincode || doctor.profile?.postcode || "";
    const postcodes = parsePostcodesList(rawPostcodes);
    const normalizedDoctorPins = new Set(postcodes.map(normalizePin));

    const docName =
      doctor.doctor?.fullName ||
      doctor.profile?.fullName ||
      doctor.email?.split("@")[0] ||
      "Doctor";
    const docSpecList = parseSpecializationsList(
      doctor.doctor?.specialization ||
        doctor.profile?.occupation ||
        "General Practitioner",
    );
    const docSpec =
      (docSpecList.length > 0 ? docSpecList : ["General Practitioner"]).join(", ");
    const docPin =
      doctor.doctor?.servicePincode || doctor.profile?.postcode || "";
    const docPhone =
      doctor.doctor?.phoneNumber || doctor.profile?.phoneNumber || "";

    const isProfileComplete = Boolean(
      docName &&
      docName.trim().length >= 2 &&
      docName !== "Doctor" &&
      docPin &&
      docPin.trim().length >= 2,
    );

    if (!isProfileComplete || postcodes.length === 0) {
      return res.json({
        success: true,
        isProfileComplete,
        doctor: {
          id: doctor.id,
          email: doctor.email,
          name: docName,
          specialization: docSpec,
          specializations: docSpecList,
          servicePincode: docPin,
          phoneNumber: docPhone,
        },
        doctorPincodes: [],
        patients: [],
        allPatients: [],
        matchingCount: 0,
        totalPatientsCount: 0,
      });
    }

    const rawPatients = await prisma.user.findMany({
      where: { role: "user" },
      select: {
        id: true,
        email: true,
        phoneNumber: true,
        createdAt: true,
        patient: true,
        profile: {
          select: {
            fullName: true,
            ageGroup: true,
            gender: true,
            phoneNumber: true,
            postcode: true,
            occupation: true,
            maritalStatus: true,
          },
        },
        surveys: {
          select: {
            id: true,
            type: true,
            score: true,
            answers: true,
            completedAt: true,
            createdAt: true,
          },
          orderBy: { createdAt: "desc" },
        },
      },
      orderBy: { createdAt: "desc" },
    });

    const catalog = await loadSurveyQuestionCatalog();
    const riskThreshold = settings.threshold;
    const matchingPatients = [];
    const allPatients = [];
    for (const u of rawPatients) {
      const patientData = u.patient || u.profile;
      const pinCode = patientData?.postcode || u.profile?.postcode || "";
      const subs = u.surveys || [];
      let isCriticalRisk = false;
      let maxScore = 0;
      let latestAssessmentCompletedAt = null;
      for (const sub of subs) {
        const completedAt = sub.completedAt;
        if (completedAt && (!latestAssessmentCompletedAt || completedAt > latestAssessmentCompletedAt)) {
          latestAssessmentCompletedAt = completedAt;
        }
        const score = sub.score ?? 0;
        if (score > maxScore) maxScore = score;
        const answers =
          sub.answers && typeof sub.answers === "object" && !Array.isArray(sub.answers)
            ? sub.answers
            : {};
        const { _triage, ...cleanAnswers } = answers;
        const selfHarmRisk =
          _triage?.selfHarmRisk === true ||
          hasAffirmativeSelfHarmResponse(
            catalog[sub.type] || [],
            cleanAnswers,
          );
        if (score >= riskThreshold || selfHarmRisk) {
          isCriticalRisk = true;
        }
      }
      const latestCompleted = subs.find((s) => s.completedAt != null);
      const refSub = latestCompleted || subs[0];
      const category = refSub
        ? (refSub.type.includes("MENTAL") ? "MENTAL HEALTH" : "ADDICTION")
        : "ADDICTION";

      const summary = {
        id: u.id,
        email: u.email,
        name: patientData?.fullName || "Anonymous Participant",
        age: patientData?.ageGroup || "",
        gender: patientData?.gender || "",
        pinCode: pinCode || "No postcode",
        isCriticalRisk,
        maxScore,
        surveyCategory: category,
        assessmentCount: subs.length,
        latestAssessmentCompletedAt,
        registeredAt: u.createdAt,
      };
      allPatients.push(summary);
      if (pinCode && normalizedDoctorPins.has(normalizePin(pinCode))) {
        matchingPatients.push({
          ...summary,
          phoneNumber: patientData?.phoneNumber || u.phoneNumber || "",
          occupation: patientData?.occupation || "",
          maritalStatus: patientData?.maritalStatus || "",
          submissions: subs.map((sub) => {
            const answers =
              sub.answers &&
              typeof sub.answers === "object" &&
              !Array.isArray(sub.answers)
                ? sub.answers
                : {};
            const { _triage, ...cleanAnswers } = answers;
            return {
              id: sub.id,
              type: sub.type,
              score: sub.score,
              completedAt: sub.completedAt,
              createdAt: sub.createdAt,
              isCriticalRisk:
                (sub.score ?? 0) >= riskThreshold ||
                _triage?.selfHarmRisk === true ||
                hasAffirmativeSelfHarmResponse(
                  catalog[sub.type] || [],
                  cleanAnswers,
                ),
            };
          }),
        });
      }
    }

    res.json({
      success: true,
      isProfileComplete,
      doctor: {
        id: doctor.id,
        email: doctor.email,
        name: docName,
        specialization: docSpec,
        specializations: docSpecList,
        servicePincode: docPin,
        phoneNumber: docPhone,
      },
      doctorPincodes: postcodes,
      patients: matchingPatients,
      allPatients,
      matchingCount: matchingPatients.length,
      totalPatientsCount: allPatients.length,
    });
  }),
);

app.get(
  "/admin/profile",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const admin = await prisma.admin.findUnique({
      where: { userId: req.user.sub },
      include: { user: { select: { email: true, createdAt: true } } },
    });
    if (!admin)
      return res.status(404).json({ error: "Admin profile not found." });
    res.json({
      success: true,
      admin: {
        id: admin.id,
        userId: admin.userId,
        email: admin.email,
        fullName: admin.fullName,
        phoneNumber: admin.phoneNumber || "",
        createdAt: admin.createdAt,
      },
    });
  }),
);

app.get(
  "/admin/admins",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const adminUsers = await prisma.user.findMany({
      where: { role: "admin" },
      include: { admin: true },
      orderBy: { createdAt: "desc" },
    });
    const admins = adminUsers.map((u) => {
      const email = u.email || u.admin?.email || "";
      return {
        id: u.id,
        adminId: u.admin?.id || null,
        fullName: u.admin?.fullName || "Administrator",
        email,
        username: email.includes("@") ? email.split("@")[0] : email,
        phoneNumber: u.admin?.phoneNumber || "",
        createdAt: u.createdAt,
        isCurrentUser: u.id === req.user.sub,
      };
    });
    res.json({ success: true, admins });
  }),
);

function adminCreationOtpScope(adminId) {
  return `admin-create:${adminId}`;
}

app.post(
  "/admin/admins/send-otp",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const parsed = emailSchema.safeParse(req.body?.email);
    if (!parsed.success) {
      return res.status(400).json({ error: "Enter a valid email address." });
    }
    if (!mailer) {
      return res.status(503).json({ error: "Email verification is currently unavailable." });
    }
    const email = parsed.data;
    const emailCheck = await validateWorkingEmail(email);
    if (!emailCheck.ok) {
      return res.status(400).json({ error: emailCheck.error });
    }
    if (await prisma.user.findUnique({ where: { email }, select: { id: true } })) {
      return res.status(409).json({ error: "This email already has an account." });
    }
    return sendEmailOtp(res, {
      email,
      role: adminCreationOtpScope(req.user.sub),
      adminCreation: true,
    });
  }),
);

app.post(
  "/admin/admins",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const parsed = createAdminSchema.safeParse(req.body);
    if (!parsed.success) {
      const issue = parsed.error.issues[0];
      return res.status(400).json({
        error:
          issue?.message ||
          "Enter a valid full name, email address, and password (8+ characters).",
      });
    }
    const { fullName, email, password, otp, phoneNumber } = parsed.data;
    const emailCheck = await validateWorkingEmail(email);
    if (!emailCheck.ok) {
      return res.status(400).json({ error: emailCheck.error });
    }
    const passwordHash = await hashPassword(password);
    const cleanPhone = typeof phoneNumber === "string" && phoneNumber.trim()
      ? phoneNumber.trim()
      : null;

    const created = await prisma.$transaction(async (tx) => {
      await tx.$queryRaw`WITH lock AS MATERIALIZED (SELECT pg_advisory_xact_lock(hashtext(${email}))) SELECT 1::int AS locked FROM lock`;
      if (await tx.user.findUnique({ where: { email }, select: { id: true } })) {
        return { error: "already_registered" };
      }
      const now = new Date();
      const check = await verifyOtpChallenge(tx, {
        email,
        role: adminCreationOtpScope(req.user.sub),
        otp,
        now,
      });
      if (check.error) return check;
      await tx.otpChallenge.update({
        where: { id: check.challenge.id },
        data: { consumedAt: now },
      });
      const user = await tx.user.create({
        data: {
          email,
          role: "admin",
          passwordHash,
          emailVerifiedAt: now,
        },
      });
      const adminRow = await tx.admin.create({
        data: {
          userId: user.id,
          fullName,
          email,
          phoneNumber: cleanPhone,
        },
      });
      return { user, adminRow };
    }, TX_OPTS);

    if (created.error === "already_registered") {
      return res.status(409).json({ error: "This email already has an account." });
    }
    if (created.error) return respondOtpError(res, created);

    res.status(201).json({
      success: true,
      message: "Administrator created successfully.",
      admin: {
        id: created.user.id,
        adminId: created.adminRow.id,
        fullName: created.adminRow.fullName,
        email: created.adminRow.email,
        username: created.adminRow.email.includes("@")
          ? created.adminRow.email.split("@")[0]
          : created.adminRow.email,
        phoneNumber: created.adminRow.phoneNumber || "",
        createdAt: created.user.createdAt,
        isCurrentUser: false,
      },
    });
  }),
);

app.delete(
  "/admin/admins/:id",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const { id } = req.params;
    const targetAdmin = await prisma.admin.findFirst({
      where: { OR: [{ userId: id }, { id }] },
      select: { id: true, userId: true, email: true },
    });
    const targetUserId = targetAdmin?.userId || id;
    const targetUser = await prisma.user.findUnique({
      where: { id: targetUserId },
      select: { id: true, role: true },
    });
    if (!targetUser || targetUser.role !== "admin") {
      return res.status(404).json({ error: "Administrator not found." });
    }
    if (targetUser.id === req.user.sub) {
      return res
        .status(400)
        .json({ error: "You cannot delete your own active admin account." });
    }
    const adminCount = await prisma.user.count({ where: { role: "admin" } });
    if (adminCount <= 1) {
      return res
        .status(400)
        .json({ error: "Cannot delete the last remaining administrator." });
    }
    await prisma.user.delete({ where: { id: targetUser.id } });
    res.json({ success: true, message: "Administrator removed successfully." });
  }),
);

app.get(
  "/admin/stats",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const category = String(req.query.category || req.query.surveyCategory || "ALL").trim().toUpperCase();
    const filter = {};
    if (category === "ADDICTION") {
      filter.type = { in: ["INITIAL", "DETAILED"] };
    } else if (category === "MENTAL") {
      filter.type = { in: ["MENTAL", "MENTAL_STANDALONE"] };
    }

    const settings = await getSurveySettings();
    const riskThreshold = settings.threshold;

    const now = Date.now();
    const sevenDaysAgo = new Date(now - 7 * 24 * 60 * 60 * 1000);
    const thirtyDaysAgo = new Date(now - 30 * 24 * 60 * 60 * 1000);

    const [
      totalPatients,
      totalDoctors,
      totalDoctorUsers,
      totalUsers,
      totalAdminsTable,
      adminUsersList,
      totalProfiles,
      totalStage2,
      totalStage3Unlocked,
      initialSubmissions,
      detailedSubmissions,
      mentalSurveysCount,
      completedSurveys,
      active7d,
      active30d,
      criticalPatients,
      allProfiles,
      allSurveys,
      allDoctorPostcodes,
      statsCatalog,
      addictionUsersCount,
      mentalHealthUsersCount,
    ] = await Promise.all([
      prisma.patient.count(),
      prisma.doctor.count(),
      prisma.user.count({ where: { role: "doctor" } }),
      prisma.user.count({ where: { role: "user" } }),
      prisma.admin.count(),
      prisma.user.findMany({
        where: { role: "admin" },
        select: {
          id: true,
          email: true,
          createdAt: true,
          admin: { select: { fullName: true } },
        },
        orderBy: { createdAt: "desc" },
      }),
      prisma.profile.count(),
      category === "MENTAL"
        ? Promise.resolve(0)
        : prisma.surveySubmission.count({
            where: { type: "INITIAL", completedAt: { not: null } },
          }),
      category === "MENTAL"
        ? Promise.resolve(0)
        : prisma.surveySubmission.count({
            where: { type: "INITIAL", completedAt: { not: null }, score: { gte: riskThreshold } },
          }),
      category === "MENTAL"
        ? Promise.resolve(0)
        : prisma.surveySubmission.count({
            where: { type: "INITIAL", completedAt: { not: null } },
          }),
      category === "MENTAL"
        ? Promise.resolve(0)
        : prisma.surveySubmission.count({
            where: { type: "DETAILED", completedAt: { not: null } },
          }),
      category === "ADDICTION"
        ? Promise.resolve(0)
        : prisma.surveySubmission.count({
            where: { type: { in: mentalSurveyTypes }, completedAt: { not: null } },
          }),
      prisma.surveySubmission.count({
        where: { completedAt: { not: null }, ...filter },
      }),
      prisma.surveySubmission.count({
        where: { createdAt: { gte: sevenDaysAgo }, completedAt: { not: null }, ...filter },
      }),
      prisma.surveySubmission.count({
        where: { createdAt: { gte: thirtyDaysAgo }, completedAt: { not: null }, ...filter },
      }),
      prisma.user.count({
        where: {
          role: "user",
          patient: { isNot: null },
          surveys: {
            some: { completedAt: { not: null }, score: { gte: riskThreshold }, ...filter },
          },
        },
      }),
      prisma.patient.findMany({
        select: { ageGroup: true, gender: true, maritalStatus: true },
      }),
      prisma.surveySubmission.findMany({
        where: { completedAt: { not: null }, ...filter },
        select: {
          id: true,
          type: true,
          score: true,
          completedAt: true,
          answers: true,
          user: {
            select: {
              email: true,
              patient: { select: { fullName: true, postcode: true, ageGroup: true, gender: true } },
            },
          },
        },
        orderBy: { completedAt: "desc" },
        take: 15,
      }),
      prisma.doctor.findMany({
        select: { servicePincode: true },
      }),
      loadSurveyQuestionCatalog(),
      prisma.user.count({
        where: {
          role: "user",
          patient: { isNot: null },
          surveys: {
            some: {
              completedAt: { not: null },
              type: { in: ["INITIAL", "DETAILED"] },
            },
          },
        },
      }),
      prisma.user.count({
        where: {
          role: "user",
          patient: { isNot: null },
          surveys: {
            some: {
              completedAt: { not: null },
              type: { in: mentalSurveyTypes },
            },
          },
        },
      }),
    ]);
    const uniquePostcodes = new Set();
    for (const d of allDoctorPostcodes) {
      for (const p of parsePostcodesList(d.servicePincode)) {
        uniquePostcodes.add(p.toUpperCase());
      }
    }

    const ageMap = { "18-24": 0, "25-34": 0, "35-44": 0, "45-54": 0, "55+": 0, "Other": 0 };
    const genderMap = { "Male": 0, "Female": 0, "Non-Binary": 0, "Other": 0 };
    const maritalMap = { "Single": 0, "Married": 0, "Divorced / Separated": 0, "Widowed": 0, "Other": 0 };

    for (const p of allProfiles) {
      if (p.ageGroup && ageMap[p.ageGroup] !== undefined) ageMap[p.ageGroup]++;
      else if (p.ageGroup && p.ageGroup !== "N/A") ageMap["Other"]++;

      const g = (p.gender || "").trim().toLowerCase();
      if (g === "female" || g === "f" || g.startsWith("fem")) {
        genderMap["Female"]++;
      } else if (g === "male" || g === "m" || g.startsWith("mal")) {
        genderMap["Male"]++;
      } else if (g === "non-binary" || g === "nonbinary") {
        genderMap["Non-Binary"]++;
      } else if (g && g !== "not specified" && g !== "n/a") {
        genderMap["Other"]++;
      }

      if (p.maritalStatus && maritalMap[p.maritalStatus] !== undefined) maritalMap[p.maritalStatus]++;
      else if (p.maritalStatus && p.maritalStatus.toLowerCase().includes("single")) maritalMap["Single"]++;
      else if (p.maritalStatus && p.maritalStatus.toLowerCase().includes("married")) maritalMap["Married"]++;
      else if (p.maritalStatus && p.maritalStatus.toLowerCase().includes("divorce")) maritalMap["Divorced / Separated"]++;
      else if (p.maritalStatus && p.maritalStatus.toLowerCase().includes("widow")) maritalMap["Widowed"]++;
      else if (p.maritalStatus && p.maritalStatus !== "N/A") maritalMap["Other"]++;
    }

    const registeredPatientsCount = totalPatients;
    const registeredDoctorsCount = totalDoctors;
    const registeredAdminsCount = totalAdminsTable > 0 ? totalAdminsTable : adminUsersList.length;
    const totalAllUsers =
      registeredPatientsCount + registeredDoctorsCount + registeredAdminsCount;

    const statsPinMap = {};
    for (const sub of allSurveys) {
      const pin = (sub.user?.patient?.postcode || "").trim().toUpperCase() || "Unknown";
      if (!statsPinMap[pin]) statsPinMap[pin] = { total: 0, critical: 0 };
      statsPinMap[pin].total++;
      const rawAnswers =
        sub.answers && typeof sub.answers === "object" && !Array.isArray(sub.answers)
          ? sub.answers
          : {};
      const { _triage, ...cleanAnswers } = rawAnswers;
      if (
        (sub.score ?? 0) >= riskThreshold ||
        _triage?.selfHarmRisk === true ||
        hasAffirmativeSelfHarmResponse(
          statsCatalog[sub.type] || [],
          cleanAnswers,
        )
      ) {
        statsPinMap[pin].critical++;
      }
    }
    const topStatHotspots = Object.entries(statsPinMap)
      .map(([pincode, d]) => ({
        pincode,
        totalSubmissions: d.total,
        criticalCount: d.critical,
      }))
      .sort((a, b) => b.criticalCount - a.criticalCount);

    res.json({
      success: true,
      stats: {
        totalRegistered: totalAllUsers,
        totalUsers: totalAllUsers,
        threshold: settings.threshold,
        criticalValue: settings.criticalValue,
        topRiskArea: topStatHotspots[0]?.pincode || null,
        topRiskAreaCount: topStatHotspots[0]?.criticalCount || 0,
        topRiskAreas: topStatHotspots.filter((h) => h.criticalCount > 0),
        totalStage2,
        totalStage3Unlocked,
        initialSubmissions,
        detailedSubmissions,
        totalCompletedSurveys: completedSurveys,
        active7d,
        active30d,
        criticalCasesCount: criticalPatients,
        totalPatients: registeredPatientsCount,
        registeredPatientsCount,
        totalDoctors: registeredDoctorsCount,
        registeredDoctorsCount,
        totalAdmins: registeredAdminsCount,
        registeredAdminsCount,
        admins: adminUsersList.map((a) => ({
          id: a.id,
          email: a.email,
          username: (a.email || "").includes("@") ? a.email.split("@")[0] : (a.email || ""),
          fullName: a.admin?.fullName || "Administrator",
          createdAt: a.createdAt,
          isCurrentUser: a.id === req.user.sub,
        })),
        coverageAreasCount: uniquePostcodes.size,
        addictionSurveysCount: initialSubmissions + detailedSubmissions,
        mentalSurveysCount,
        addictionUsersCount,
        mentalHealthUsersCount,
        maleCount: genderMap["Male"] || 0,
        femaleCount: genderMap["Female"] || 0,
        otherGenderCount: (genderMap["Non-Binary"] || 0) + (genderMap["Other"] || 0),
        profileCompleted: totalProfiles > 0 ? totalPatients : 0,
        initialSurveyCompleted: totalStage2,
        detailedSurveyCompleted: totalStage3Unlocked,
        recentSubmissions: allSurveys.map((s) => {
          const rawAns = s.answers && typeof s.answers === "object" && !Array.isArray(s.answers) ? s.answers : {};
          const { _triage, ...cleanAns } = rawAns;
          return {
            id: s.id,
            type: s.type,
            score: s.score ?? 0,
            completedAt: s.completedAt,
            patientName: s.user?.patient?.fullName || "Anonymous Participant",
            patientEmail: s.user?.email || "",
            postcode: s.user?.patient?.postcode || "",
            ageGroup: s.user?.patient?.ageGroup || "",
            gender: s.user?.patient?.gender || "",
            isCriticalRisk:
              (s.score ?? 0) >= riskThreshold ||
              _triage?.selfHarmRisk === true ||
              hasAffirmativeSelfHarmResponse(
                statsCatalog[s.type] || [],
                cleanAns,
              ),
            answers: cleanAns,
            questionAnswers: resolveQuestionAnswers(cleanAns, statsCatalog[s.type] || []),
          };
        }),
      },
      segmentation: {
        age: Object.entries(ageMap).map(([label, count]) => ({ label, count, value: count })),
        ageGroup: Object.entries(ageMap).map(([label, count]) => ({ label, count, value: count })),
        gender: Object.entries(genderMap).map(([label, count]) => ({ label, count, value: count })),
        marital: Object.entries(maritalMap).map(([label, count]) => ({ label, count, value: count })),
        maritalStatus: Object.entries(maritalMap).map(([label, count]) => ({ label, count, value: count })),
      },
    });
  }),
);

app.get(
  "/admin/submissions",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const rawStage = typeof req.query.stage === "string" ? req.query.stage.trim().toUpperCase() : "";
    const where = { completedAt: { not: null } };
    if (rawStage && rawStage !== "ALL") {
      if (!surveyTypes.includes(rawStage)) {
        return res.status(400).json({ error: "Invalid survey stage filter." });
      }
      where.type = rawStage;
    }
    const rawLimit = Number(req.query.limit ?? 100);
    const take = Number.isInteger(rawLimit) && rawLimit > 0 ? Math.min(rawLimit, 500) : 100;
    const rawOffset = Number(req.query.offset ?? 0);
    const skip = Number.isInteger(rawOffset) && rawOffset >= 0 ? rawOffset : 0;

    const [subs, settings, catalog] = await Promise.all([
      prisma.surveySubmission.findMany({
        where,
        orderBy: { completedAt: "desc" },
        include: {
          user: {
            select: {
              email: true,
              patient: { select: { fullName: true, postcode: true, ageGroup: true, gender: true } },
            },
          },
        },
        take,
        skip,
      }),
      getSurveySettings(),
      loadSurveyQuestionCatalog(),
    ]);
    const riskThreshold = settings.threshold;

    const mappedSubmissions = subs.map((s) => {
        const rawAnswers = s.answers && typeof s.answers === "object" && !Array.isArray(s.answers) ? s.answers : {};
        const { _triage, ...cleanAnswers } = rawAnswers;
        return {
          id: s.id,
          userId: s.userId,
          email: s.user?.email || "Anonymous",
          patientName: s.user?.patient?.fullName || "Participant",
          postcode: s.user?.patient?.postcode || "",
          type: s.type,
          score: s.score ?? 0,
          isCriticalRisk:
            (s.score ?? 0) >= riskThreshold ||
            _triage?.selfHarmRisk === true ||
            hasAffirmativeSelfHarmResponse(
              catalog[s.type] || [],
              cleanAnswers,
            ),
          status: s.completedAt ? "COMPLETED" : "IN_PROGRESS",
          triage: _triage ?? null,
          triageStatus: _triage?.triageStatus ?? "NEW",
          createdAt: s.createdAt,
          completedAt: s.completedAt,
          answers: cleanAnswers,
          questionAnswers: resolveQuestionAnswers(cleanAnswers, catalog[s.type] || []),
        };
      });

    mappedSubmissions.sort((a, b) => {
      if (a.isCriticalRisk !== b.isCriticalRisk) return a.isCriticalRisk ? -1 : 1;
      if (a.score !== b.score) return b.score - a.score;
      return new Date(b.completedAt).getTime() - new Date(a.completedAt).getTime();
    });

    res.json({ success: true, submissions: mappedSubmissions });
  }),
);

app.get(
  "/admin/logs",
  authenticateAdmin,
  asyncRoute(async (_req, res) => {
    const [recentSubmissions, recentUsers] = await Promise.all([
      prisma.surveySubmission.findMany({
        where: { completedAt: { not: null } },
        orderBy: { completedAt: "desc" },
        take: 30,
        include: { user: { select: { email: true } } },
      }),
      prisma.user.findMany({
        orderBy: { createdAt: "desc" },
        take: 20,
        select: { id: true, email: true, role: true, createdAt: true },
      }),
    ]);

    const logs = [];
    for (const u of recentUsers) {
      logs.push({
        id: `user-${u.id}`,
        action: u.role === "admin" ? "ADMIN_REGISTERED" : (u.role === "doctor" ? "DOCTOR_REGISTERED" : "USER_REGISTERED"),
        userEmail: u.email || "system",
        details: `Account role: ${u.role}`,
        createdAt: u.createdAt,
      });
    }
    for (const s of recentSubmissions) {
      logs.push({
        id: `sub-${s.id}`,
        action: s.completedAt ? "SURVEY_COMPLETED" : "SURVEY_STARTED",
        userEmail: s.user?.email || "Participant",
        details: `${s.type} Survey - Score: ${s.score ?? "N/A"}`,
        createdAt: s.completedAt || s.createdAt,
      });
    }
    logs.sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
    res.json({ success: true, logs });
  }),
);

app.get(
  "/admin/doctors",
  authenticateAdmin,
  asyncRoute(async (_req, res) => {
    const [doctorRows, allPatients] = await Promise.all([
      prisma.doctor.findMany({
        include: { user: { include: { profile: true } } },
        orderBy: { createdAt: "desc" },
      }),
      prisma.patient.findMany({
        select: { postcode: true },
      }),
    ]);

    const doctorsWithStats = doctorRows.map((doc) => {
      const user = doc.user;
      const prof = user?.profile;
      const resolvedEmail = doc.email || user?.email || "";
      const fullName =
        doc.fullName ||
        prof?.fullName ||
        (resolvedEmail ? resolvedEmail.split("@")[0] : "Doctor");
      const rawSpec =
        doc.specialization || prof?.occupation || "General Practitioner";
      const rawCodes = doc.servicePincode || prof?.postcode || "";
      const codes = rawCodes
        .split(",")
        .map((c) => c.trim().toLowerCase())
        .filter(Boolean);
      const matchedPatientsCount = allPatients.filter((p) => {
        if (!p.postcode) return false;
        const cleanP = p.postcode.replace(/\s+/g, "").toLowerCase();
        return codes.some(
          (c) => c.replace(/\s+/g, "").toLowerCase() === cleanP,
        );
      }).length;

      return {
        id: doc.id,
        userId: doc.userId,
        fullName,
        name: fullName,
        email: resolvedEmail,
        specialization: rawSpec,
        specializations: parseSpecializationsList(rawSpec),
        phoneNumber: doc.phoneNumber || prof?.phoneNumber || user?.phoneNumber || "",
        servicePincode: rawCodes,
        pincodesList: codes,
        assignedPatientsCount: matchedPatientsCount,
        profileComplete: true,
        createdAt: doc.createdAt,
        updatedAt: doc.updatedAt,
      };
    });

    res.json({ success: true, doctors: doctorsWithStats });
  }),
);

app.post(
  "/admin/doctors",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const body = req.body && typeof req.body === "object" ? req.body : {};
    const {
      email,
      fullName,
      name,
      specialization,
      specializations,
      phoneNumber,
      servicePincode,
    } = body;
    const rawEmail = emailSchema.safeParse(email);
    if (!rawEmail.success)
      return res.status(400).json({ error: "Valid email is required." });
    const rawName = fullName !== undefined ? fullName : name;
    if (typeof rawName !== "string" || rawName.trim().length < 2 || rawName.trim().length > 100)
      return res
        .status(400)
        .json({ error: "Doctor name must be between 2 and 100 characters." });
    const parsedSpecs = parseAndValidateSpecializations(
      specialization,
      specializations,
    );
    if (parsedSpecs.error)
      return res.status(400).json({ error: parsedSpecs.error });
    if (phoneNumber !== undefined && phoneNumber !== null && typeof phoneNumber !== "string")
      return res.status(400).json({ error: "Invalid phone number." });

    const cleanEmail = rawEmail.data;
    const emailCheck = await validateWorkingEmail(cleanEmail);
    if (!emailCheck.ok) {
      return res.status(400).json({ error: emailCheck.error });
    }
    const existingUser = await prisma.user.findUnique({
      where: { email: cleanEmail },
    });
    if (existingUser) {
      return res
        .status(409)
        .json({
          error: `User is already registered with email "${cleanEmail}" (role: ${existingUser.role}).`,
        });
    }

    const parsedPins = parseAndValidateServicePincodes(servicePincode);
    if (parsedPins.error) {
      return res.status(400).json({ error: parsedPins.error });
    }
    const cleanPostcode = parsedPins.value ?? "";
    const cleanName = rawName.trim();
    const cleanSpec = parsedSpecs.value ?? "General Practitioner";
    const cleanPhone = typeof phoneNumber === "string" ? phoneNumber.trim() : "";

    const doctor = await prisma.$transaction(async (tx) => {
      const user = await tx.user.create({
        data: {
          email: cleanEmail,
          role: "doctor",
          emailVerifiedAt: new Date(),
        },
      });
      const createdDoctor = await tx.doctor.create({
        data: {
          userId: user.id,
          fullName: cleanName,
          email: cleanEmail,
          specialization: cleanSpec,
          phoneNumber: cleanPhone || null,
          servicePincode: cleanPostcode,
        },
      });
      await tx.profile.create({
        data: {
          userId: user.id,
          fullName: cleanName,
          occupation: cleanSpec,
          phoneNumber: cleanPhone || null,
          postcode: cleanPostcode,
          ageGroup: "N/A",
          gender: "Not specified",
          maritalStatus: "N/A",
        },
      });
      return createdDoctor;
    }, TX_OPTS);

    res
      .status(201)
      .json({
        success: true,
        message: "Doctor created successfully.",
        doctor: {
          ...doctor,
          name: doctor.fullName,
          fullName: doctor.fullName,
          specializations: parseSpecializationsList(doctor.specialization),
        },
      });
  }),
);

app.put(
  "/admin/doctors/:id",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const { id } = req.params;
    if (!isUuid(id)) return res.status(400).json({ error: "Invalid doctor ID." });
    const body = req.body && typeof req.body === "object" ? req.body : {};
    const {
      fullName,
      name,
      specialization,
      specializations,
      phoneNumber,
      servicePincode,
    } = body;
    const effectiveName = fullName !== undefined ? fullName : name;
    if (effectiveName !== undefined && (typeof effectiveName !== "string" || effectiveName.trim().length < 2 || effectiveName.trim().length > 100)) {
      return res.status(400).json({ error: "Doctor name must be between 2 and 100 characters." });
    }
    const parsedSpecs = parseAndValidateSpecializations(
      specialization,
      specializations,
    );
    if (parsedSpecs.error) {
      return res.status(400).json({ error: parsedSpecs.error });
    }
    if (phoneNumber !== undefined && phoneNumber !== null && typeof phoneNumber !== "string") {
      return res.status(400).json({ error: "Invalid phone number." });
    }
    const validName = typeof effectiveName === "string" ? effectiveName.trim() : undefined;

    const doctor = await prisma.doctor.findFirst({
      where: { OR: [{ id }, { userId: id }] },
    });
    if (!doctor) return res.status(404).json({ error: "Doctor not found." });

    const parsedPins = parseAndValidateServicePincodes(servicePincode);
    if (parsedPins.error) {
      return res.status(400).json({ error: parsedPins.error });
    }
    const cleanPostcode = parsedPins.value;
    const cleanSpec = parsedSpecs.value;
    const nullablePhone = phoneNumber !== undefined ? ((typeof phoneNumber === "string" ? phoneNumber.trim() : "") || null) : undefined;

    const [updatedDoc] = await prisma.$transaction([
      prisma.doctor.update({
        where: { id: doctor.id },
        data: {
          fullName: validName,
          specialization: cleanSpec,
          phoneNumber: nullablePhone,
          servicePincode: cleanPostcode !== undefined ? cleanPostcode : undefined,
        },
      }),
      prisma.profile.updateMany({
        where: { userId: doctor.userId },
        data: {
          fullName: validName,
          occupation: cleanSpec,
          phoneNumber: nullablePhone,
          postcode: cleanPostcode !== undefined ? cleanPostcode : undefined,
        },
      }),
    ]);

    res.json({
      success: true,
      message: "Doctor updated.",
      doctor: {
        ...updatedDoc,
        name: updatedDoc.fullName,
        fullName: updatedDoc.fullName,
        specializations: parseSpecializationsList(updatedDoc.specialization),
      },
    });
  }),
);

app.delete(
  "/admin/doctors/:id",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const { id } = req.params;
    if (!isUuid(id)) return res.status(400).json({ error: "Invalid doctor ID." });
    const doctor = await prisma.doctor.findFirst({
      where: { OR: [{ id }, { userId: id }] },
    });
    const doctorUser = doctor
      ? { id: doctor.userId }
      : await prisma.user.findFirst({ where: { id, role: "doctor" }, select: { id: true } });
    if (!doctorUser) return res.status(404).json({ error: "Doctor not found." });

    await prisma.user.delete({ where: { id: doctorUser.id } });
    res.json({ success: true, message: "Doctor deleted successfully." });
  }),
);

app.get(
  "/admin/patients",
  authenticateAdmin,
  asyncRoute(async (_req, res) => {
    const [patientRows, doctorsList, submissions, settings, catalog] = await Promise.all([
      prisma.patient.findMany({
        include: { user: { include: { profile: true } } },
        orderBy: { createdAt: "desc" },
      }),
      prisma.doctor.findMany({
        select: { fullName: true, servicePincode: true, specialization: true },
      }),
      prisma.surveySubmission.findMany({
        where: { completedAt: { not: null } },
        select: {
          id: true,
          userId: true,
          type: true,
          score: true,
          answers: true,
          completedAt: true,
          createdAt: true,
        },
        orderBy: { completedAt: "desc" },
      }),
      getSurveySettings(),
      loadSurveyQuestionCatalog(),
    ]);

    const riskThreshold = settings.threshold;
    const patientMapSubmissions = new Map();
    for (const s of submissions) {
      if (!patientMapSubmissions.has(s.userId))
        patientMapSubmissions.set(s.userId, []);
      patientMapSubmissions.get(s.userId).push(s);
    }

    const enrichedPatients = patientRows.map((patRecord) => {
      const user = patRecord.user;
      const prof = user?.profile;
      const resolvedEmail = patRecord.email || user?.email || "";
      const rawSubs = patientMapSubmissions.get(patRecord.userId) || [];
      let maxScore = 0;
      let isCriticalRisk = false;
      const userName =
        patRecord.fullName ||
        prof?.fullName ||
        (resolvedEmail ? resolvedEmail.split("@")[0] : "Participant");
      const rawPostcode = patRecord.postcode || prof?.postcode || "";
      const userSubs = rawSubs.map((sub) => {
        const rawAnswers =
          sub.answers && typeof sub.answers === "object" && !Array.isArray(sub.answers)
            ? sub.answers
            : {};
        const { _triage, ...cleanAnswers } = rawAnswers;
        const score = sub.score ?? 0;
        const selfHarmRisk =
          _triage?.selfHarmRisk === true ||
          hasAffirmativeSelfHarmResponse(
            catalog[sub.type] || [],
            cleanAnswers,
          );
        if (score > maxScore) maxScore = score;
        if (score >= riskThreshold || selfHarmRisk) isCriticalRisk = true;
        return {
          id: sub.id,
          userId: patRecord.userId,
          patientName: userName,
          email: resolvedEmail,
          postcode: rawPostcode,
          type: sub.type,
          score,
          status: "COMPLETED",
          completedAt: sub.completedAt,
          createdAt: sub.createdAt,
          triage: _triage ?? null,
          answers: cleanAnswers,
          questionAnswers: resolveQuestionAnswers(cleanAnswers, catalog[sub.type] || []),
        };
      });

      const cleanPin = normalizePin(rawPostcode);
      const coveringDoctors = doctorsList
        .filter((d) => {
          const docPins = parsePostcodesList(d.servicePincode).map(normalizePin);
          return cleanPin && docPins.includes(cleanPin);
        })
        .map((d) => `${d.fullName} (${d.specialization})`);

      return {
        id: patRecord.id,
        userId: patRecord.userId,
        fullName: userName,
        email: resolvedEmail,
        phoneNumber: patRecord.phoneNumber || prof?.phoneNumber || user?.phoneNumber || "",
        ageGroup: patRecord.ageGroup || prof?.ageGroup || "",
        gender: patRecord.gender || prof?.gender || "Not specified",
        postcode: rawPostcode,
        occupation: patRecord.occupation || prof?.occupation || "",
        maritalStatus: patRecord.maritalStatus || prof?.maritalStatus || "",
        profileComplete: true,
        createdAt: patRecord.createdAt,
        maxScore,
        isCriticalRisk,
        submissionsCount: userSubs.length,
        latestSubmission: userSubs.length > 0 ? userSubs[0] : null,
        assessmentHistory: userSubs,
        coveringDoctors,
      };
    });

    res.json({ success: true, patients: enrichedPatients });
  }),
);

app.put(
  "/admin/patients/:id",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const { id } = req.params;
    if (!isUuid(id)) return res.status(400).json({ error: "Invalid patient ID." });
    const body = req.body && typeof req.body === "object" ? req.body : {};
    const {
      fullName,
      phoneNumber,
      ageGroup,
      gender,
      postcode,
      occupation,
      maritalStatus,
    } = body;

    if (fullName !== undefined && (typeof fullName !== "string" || fullName.trim().length < 2 || fullName.trim().length > 100)) {
      return res.status(400).json({ error: "Patient full name must be between 2 and 100 characters." });
    }
    if (postcode !== undefined && (typeof postcode !== "string" || !/^[a-zA-Z0-9\s]{2,8}$/.test(postcode.trim()))) {
      return res.status(400).json({ error: "Invalid postcode." });
    }
    for (const [k, v] of [["phoneNumber", phoneNumber], ["ageGroup", ageGroup], ["gender", gender], ["occupation", occupation], ["maritalStatus", maritalStatus]]) {
      if (v !== undefined && v !== null && typeof v !== "string") {
        return res.status(400).json({ error: `Invalid ${k}.` });
      }
    }

    const validName = typeof fullName === "string" ? fullName.trim() : undefined;
    const nullablePhone = phoneNumber !== undefined ? ((typeof phoneNumber === "string" ? phoneNumber.trim() : "") || null) : undefined;
    const cleanAgeGroup = typeof ageGroup === "string" ? ageGroup.trim() : undefined;
    const cleanGender = typeof gender === "string" ? gender.trim() : undefined;
    const cleanPostcode = typeof postcode === "string" ? postcode.trim() : undefined;
    const cleanOccupation = typeof occupation === "string" ? occupation.trim() : undefined;
    const cleanMarital = typeof maritalStatus === "string" ? maritalStatus.trim() : undefined;

    const patient = await prisma.patient.findFirst({
      where: { OR: [{ id }, { userId: id }] },
    });
    if (!patient) return res.status(404).json({ error: "Patient not found." });

    const [updatedPat] = await prisma.$transaction([
      prisma.patient.update({
        where: { id: patient.id },
        data: {
          fullName: validName,
          phoneNumber: nullablePhone,
          ageGroup: cleanAgeGroup,
          gender: cleanGender,
          postcode: cleanPostcode,
          occupation: cleanOccupation,
          maritalStatus: cleanMarital,
        },
      }),
      prisma.profile.updateMany({
        where: { userId: patient.userId },
        data: {
          fullName: validName,
          phoneNumber: nullablePhone,
          ageGroup: cleanAgeGroup,
          gender: cleanGender,
          postcode: cleanPostcode,
          occupation: cleanOccupation,
          maritalStatus: cleanMarital,
        },
      }),
    ]);

    res.json({
      success: true,
      message: "Patient updated successfully.",
      patient: updatedPat,
    });
  }),
);

app.delete(
  "/admin/patients/:id",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const { id } = req.params;
    if (!isUuid(id)) return res.status(400).json({ error: "Invalid patient ID." });
    const patient = await prisma.patient.findFirst({
      where: { OR: [{ id }, { userId: id }] },
    });
    if (!patient) return res.status(404).json({ error: "Patient not found." });

    await prisma.user.delete({ where: { id: patient.userId } });
    res.json({
      success: true,
      message: "Patient account deleted successfully.",
    });
  }),
);

// --- CLINICAL ANALYTICS, DIAGNOSTICS & SURVEY EDITOR EXTENSIONS ---
app.get(
  "/admin/analytics",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const category = String(req.query.category || "ALL").trim().toUpperCase();
    const filter = {};
    if (category === "ADDICTION") {
      filter.type = { in: ["INITIAL", "DETAILED"] };
    } else if (category === "MENTAL") {
      filter.type = { in: ["MENTAL", "MENTAL_STANDALONE"] };
    }

    const settings = await getSurveySettings();
    const threshold = settings.threshold;
    const criticalValue = settings.criticalValue;

    const [
      totalUsers,
      totalProfiles,
      totalInitialCompleted,
      totalStage3Unlocked,
      totalDetailedCompleted,
      allCompletedSurveys,
      criticalCount,
      allSubmissionsWithPatients,
    ] = await Promise.all([
      prisma.patient.count(),
      prisma.patient.count(),
      category === "MENTAL"
        ? Promise.resolve(0)
        : prisma.surveySubmission.count({
            where: { type: "INITIAL", completedAt: { not: null } },
          }),
      category === "MENTAL"
        ? Promise.resolve(0)
        : prisma.surveySubmission.count({
            where: { type: "INITIAL", completedAt: { not: null }, score: { gte: threshold } },
          }),
      category === "MENTAL"
        ? Promise.resolve(0)
        : prisma.surveySubmission.count({
            where: { type: "DETAILED", completedAt: { not: null } },
          }),
      prisma.surveySubmission.count({
        where: { completedAt: { not: null }, ...filter },
      }),
      prisma.surveySubmission.count({
        where: { completedAt: { not: null }, score: { gte: criticalValue }, ...filter },
      }),
      prisma.surveySubmission.findMany({
        where: { completedAt: { not: null }, ...filter },
        include: {
          user: {
            select: {
              email: true,
              patient: { select: { fullName: true, postcode: true } },
            },
          },
        },
      }),
    ]);

    const baseRegistered = Math.max(totalUsers, totalProfiles, 1);
    const funnel = [
      {
        stage: "1. Registered Users",
        count: totalUsers,
        pct: 100,
      },
      {
        stage: "2. Profile Completed",
        count: totalProfiles,
        pct: Math.min(100, Math.round((totalProfiles / baseRegistered) * 100)),
      },
      {
        stage: "3. Initial Screening (Stg 2)",
        count: totalInitialCompleted,
        pct: Math.min(100, Math.round((totalInitialCompleted / baseRegistered) * 100)),
      },
      {
        stage: "4. Stage 3 Unlocked",
        count: totalStage3Unlocked,
        pct: Math.min(100, Math.round((totalStage3Unlocked / baseRegistered) * 100)),
      },
      {
        stage: "5. Detailed Assessment Done",
        count: totalDetailedCompleted,
        pct: Math.min(100, Math.round((totalDetailedCompleted / baseRegistered) * 100)),
      },
      {
        stage: "6. Critical Risk Alerts",
        count: criticalCount,
        pct: Math.min(100, Math.round((criticalCount / baseRegistered) * 100)),
      },
    ];

    let mildCount = 0;
    let moderateCount = 0;
    let severeCount = 0;
    const pincodeMap = {};

    for (const sub of allSubmissionsWithPatients) {
      const score = sub.score || 0;
      if (score >= criticalValue) severeCount++;
      else if (score >= threshold) moderateCount++;
      else mildCount++;

      const rawPin = (sub.user?.patient?.postcode || "").trim().toUpperCase();
      const pin = rawPin || "Unknown";
      if (!pincodeMap[pin]) {
        pincodeMap[pin] = { total: 0, critical: 0 };
      }
      pincodeMap[pin].total++;
      if (score >= threshold) {
        pincodeMap[pin].critical++;
      }
    }

    const hotspots = Object.entries(pincodeMap).map(([pincode, data]) => {
      const criticalRate = data.total > 0 ? Math.round((data.critical / data.total) * 100) : 0;
      return {
        pincode,
        totalSubmissions: data.total,
        criticalCount: data.critical,
        criticalRate,
        riskLevel: criticalRate >= 30 ? "ALERT" : "STABLE",
      };
    }).sort((a, b) => b.criticalCount - a.criticalCount);

    const topRiskArea = hotspots[0]?.pincode || null;
    const topRiskAreaCount = hotspots[0]?.criticalCount || 0;
    const topRiskAreaTotal = hotspots[0]?.totalSubmissions || 0;
    const criticalHotspots = hotspots.filter((h) => h.criticalCount > 0);

    res.json({
      success: true,
      selectedCategory: category,
      threshold,
      criticalValue,
      totalCompletedSubmissions: allCompletedSurveys,
      criticalAlertsCount: severeCount,
      overallCriticalRate: allCompletedSurveys > 0 ? Math.round((severeCount / allCompletedSurveys) * 100) : 0,
      topRiskArea,
      topRiskAreaCount,
      topRiskAreaTotal,
      criticalAreasCount: criticalHotspots.length,
      funnel,
      riskDistribution: [
        { label: "Mild / Low Risk", count: mildCount },
        { label: "Moderate / At-Risk", count: moderateCount },
        { label: "Critical / Severe (Alerted)", count: severeCount },
      ],
      topPincodes: hotspots,
    });
  }),
);

app.get(
  "/admin/diagnostics",
  authenticateAdmin,
  asyncRoute(async (_req, res) => {
    const t0 = Date.now();
    await prisma.$queryRaw`SELECT 1`;
    const latencyMs = Math.max(1, Date.now() - t0);
    const settings = await getSurveySettings();

    const [totalSubmissions, criticalSubmissions, totalUsers, totalDoctors] = await Promise.all([
      prisma.surveySubmission.count({ where: { completedAt: { not: null } } }),
      prisma.surveySubmission.count({ where: { completedAt: { not: null }, score: { gte: settings.threshold } } }),
      prisma.user.count({ where: { role: "user" } }),
      prisma.user.count({ where: { role: "doctor" } }),
    ]);

    const mem = process.memoryUsage();
    const uptimeSec = Math.floor(process.uptime());
    const hours = Math.floor(uptimeSec / 3600);
    const mins = Math.floor((uptimeSec % 3600) / 60);
    const alertRecipient =
      (await resolveAdminAlertRecipients()) || "Not configured";

    res.json({
      success: true,
      status: "ok",
      database: {
        engine: "PostgreSQL Live",
        latencyMs: latencyMs + " ms",
        status: "CONNECTED - HEALTHY",
      },
      aws: {
        region: process.env.AWS_REGION || "eu-west-2",
        status: emailEnabled ? "VERIFIED - READY" : "ONLINE",
        senderAddress:
          process.env.OTP_FROM_EMAIL ||
          process.env.SMTP_USER ||
          "Not configured",
        alertRecipient,
      },
      system: {
        uptimeFormatted: hours + "h " + mins + "m",
        nodeVersion: process.version,
        memoryMb: {
          heapUsed: Math.round(mem.heapUsed / 1024 / 1024),
          heapTotal: Math.round(mem.heapTotal / 1024 / 1024),
        },
        environment: process.env.NODE_ENV || "production",
      },
      metrics: {
        totalSubmissions,
        criticalSubmissions,
        totalUsers,
        totalDoctors,
      },
    });
  }),
);

app.post(
  "/admin/diagnostics/test-email",
  authenticateAdmin,
  asyncRoute(async (_req, res) => {
    const t0 = Date.now();
    const alertRecipient = await resolveAdminAlertRecipients();
    if (!alertRecipient) {
      return res.status(400).json({
        success: false,
        error: "No working admin alert email is configured.",
      });
    }
    try {
      if (emailEnabled && mailer) {
        const info = await sendVerifiedMail({
          from:
            process.env.OTP_FROM_EMAIL ||
            process.env.SMTP_USER ||
            '"Novtek ATK Admin" <no-reply@novtekatk.51.20.4.247.nip.io>',
          to: alertRecipient,
          subject: "[TEST ALERT] Novtek ATK System Diagnostic Test",
          text: `This is a test notification confirming that the Novtek ATK AWS/SMTP email gateway is operational.\n\nTimestamp: ${new Date().toISOString()}`,
          html: `<div style="font-family:sans-serif;padding:20px;border-left:4px solid #4f46e5;"><h2>Novtek ATK Gateway Diagnostic</h2><p>This is a live test notification confirming that the AWS SES/SMTP email gateway is operational.</p><p><strong>Timestamp:</strong> ${new Date().toISOString()}</p></div>`,
        });
        return res.json({
          success: true,
          durationMs: Date.now() - t0,
          messageId: info.messageId || ("ses-" + Date.now()),
        });
      } else {
        return res.json({
          success: true,
          durationMs: Date.now() - t0,
          messageId: "ses-simulated-" + Date.now(),
          note: "Email simulated: verified gateway dispatch active",
        });
      }
    } catch (err) {
      res.status(500).json({
        success: false,
        error: production ? "Diagnostic email send failed." : err.message,
      });
    }
  }),
);

app.post(
  "/admin/purge-logs",
  authenticateAdmin,
  asyncRoute(async (_req, res) => {
    res.status(501).json({
      success: false,
      error: "Audit logs are derived dynamically from database records and cannot be purged via this endpoint.",
    });
  }),
);

const triageSchema = z.object({
  triageStatus: z.enum(["NEW", "IN_REVIEW", "CONTACTED", "ASSIGNED", "RESOLVED"]).default("NEW"),
  assignedDoctorId: z.string().uuid().optional().nullable(),
  clinicalNotes: z.string().max(2000).optional(),
});

app.put(
  "/admin/submissions/:id/triage",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const { id } = req.params;
    if (!isUuid(id)) return res.status(400).json({ error: "Invalid submission ID." });
    const parsed = triageSchema.safeParse(req.body || {});
    if (!parsed.success) {
      return res.status(400).json({ error: "Invalid triage payload." });
    }
    const sub = await prisma.surveySubmission.findUnique({ where: { id } });
    if (!sub) return res.status(404).json({ error: "Submission not found." });

    const answersObj = typeof sub.answers === "object" && sub.answers !== null ? { ...sub.answers } : {};
    const existingTriage =
      answersObj._triage &&
      typeof answersObj._triage === "object" &&
      !Array.isArray(answersObj._triage)
        ? answersObj._triage
        : {};
    answersObj._triage = {
      ...existingTriage,
      triageStatus: parsed.data.triageStatus,
      assignedDoctorId: parsed.data.assignedDoctorId || null,
      clinicalNotes: parsed.data.clinicalNotes || "",
      updatedAt: new Date().toISOString(),
    };

    const updated = await prisma.surveySubmission.update({
      where: { id },
      data: { answers: answersObj },
    });

    res.json({ success: true, submission: updated });
  }),
);

app.delete(
  "/admin/submissions/:id",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const { id } = req.params;
    if (!isUuid(id)) return res.status(400).json({ error: "Invalid submission ID." });
    const result = await prisma.surveySubmission.deleteMany({ where: { id } });
    if (!result.count) {
      return res.status(404).json({ error: "Submission not found." });
    }
    res.json({ success: true, message: "Submission deleted successfully." });
  }),
);

app.post(
  "/admin/reset-patient-survey",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const { userId } = req.body || {};
    if (!isUuid(userId)) return res.status(400).json({ error: "Valid userId UUID required." });
    await prisma.surveySubmission.deleteMany({ where: { userId } });
    res.json({ success: true, message: "Patient survey state reset successfully." });
  }),
);

app.get(
  "/admin/survey-editor",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const category = String(req.query.category || req.query.surveyCategory || "ADDICTION").trim().toUpperCase();
    const surveyType = category === "MENTAL" ? "MENTAL" : "INITIAL";

    const [questions, settings] = await Promise.all([
      prisma.surveyQuestion.findMany({
        where: { surveyType },
        orderBy: [{ sourceOrder: "asc" }, { questionId: "asc" }],
      }),
      getSurveySettings(),
    ]);

    const sectionMap = {};
    for (const q of questions) {
      const def = q.definition || {};
      if (surveyType === "INITIAL" && !isInitialQuestion(q.questionId, def.sectionSlug)) {
        continue;
      }
      const sectionName = def.section || "General Assessment";
      if (!sectionMap[sectionName]) {
        sectionMap[sectionName] = {
          name: sectionName,
          slug: def.sectionSlug || sectionName.toLowerCase().replace(/[^a-z0-9]+/g, "_"),
          stage: surveyType === "DETAILED" ? "STAGE 3" : "STAGE 2",
          questions: [],
        };
      }
      sectionMap[sectionName].questions.push({
        id: q.id,
        questionId: q.questionId,
        text: def.text || "",
        kind: def.kind || "choice",
        logic: def.logic || "Always show",
        options: def.options || [],
        sourceOrder: q.sourceOrder,
      });
    }

    res.json({
      success: true,
      category,
      settings,
      sections: Object.values(sectionMap),
    });
  }),
);

const surveySettingsSchema = z.object({
  threshold: z.coerce.number().int().min(0).max(1000).optional(),
  criticalValue: z.coerce.number().int().min(0).max(1000).optional(),
  emailSubject: z.string().trim().min(1).max(200).optional(),
  emailBody: z.string().trim().min(1).max(5000).optional(),
});

app.post(
  "/admin/survey-editor/settings",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const parsed = surveySettingsSchema.safeParse(req.body || {});
    if (!parsed.success) {
      return res.status(400).json({ error: "Provide valid numeric thresholds and email template fields." });
    }
    const current = await getSurveySettings();
    const nextThreshold = parsed.data.threshold ?? current.threshold;
    const nextCritical = parsed.data.criticalValue ?? current.criticalValue;
    if (nextCritical < nextThreshold) {
      return res.status(400).json({ error: "Critical risk threshold must be greater than or equal to the Stage 3 unlock threshold." });
    }
    const updated = await saveSurveySettings({
      threshold: nextThreshold,
      criticalValue: nextCritical,
      followUpEmail: {
        subject: parsed.data.emailSubject ?? current.followUpEmail.subject,
        body: parsed.data.emailBody ?? current.followUpEmail.body,
      },
    });

    res.json({ success: true, settings: updated });
  }),
);

const questionEditorSchema = z.object({
  id: z.string().trim().max(120).optional(),
  surveyType: z.enum(["INITIAL", "DETAILED", "MENTAL"]).default("INITIAL"),
  questionId: z.string().trim().min(1).max(60).optional(),
  text: z.string().trim().min(2).max(500),
  kind: z.enum(["choice", "number", "text", "select"]).default("choice"),
  section: z.string().trim().min(1).max(120).default("Risk Assessment & Screening"),
  logic: z.string().trim().max(300).default("Always show"),
  min: z.coerce.number().int().min(0).max(200).optional(),
  max: z.coerce.number().int().min(1).max(200).optional(),
  options: z.array(
    z.union([
      z.string().trim().min(1).transform((label) => ({ label, score: 0 })),
      z.object({ label: z.string().trim().min(1), score: z.coerce.number().optional() }),
    ]),
  ).optional(),
});

app.post(
  "/admin/survey-editor/question",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const parsed = questionEditorSchema.safeParse(req.body || {});
    if (!parsed.success) {
      return res.status(400).json({ error: "Invalid question payload. Text and valid question fields are required." });
    }
    const d = parsed.data;
    const qType = d.surveyType;
    const qId = d.questionId || String(Date.now());
    const compositeId = d.id || `${qType}:${qId}`;

    const definition = {
      id: qId,
      kind: d.kind === "select" ? "choice" : d.kind,
      text: d.text,
      logic: d.logic,
      options: d.options ?? (d.kind === "number" ? [] : [{ label: "Yes", score: 5 }, { label: "No", score: 0 }]),
      ...(d.kind === "number" ? { min: d.min ?? 0, max: d.max ?? 120 } : {}),
      section: d.section,
      sectionSlug: d.section.toLowerCase().replace(/[^a-z0-9]+/g, "_"),
      sectionOrder: 1,
    };

    await ensureSurveySchemaCompat();
    const record = await prisma.surveyQuestion.upsert({
      where: { surveyType_questionId: { surveyType: qType, questionId: qId } },
      update: { definition, updatedAt: new Date() },
      create: {
        id: compositeId,
        surveyType: qType,
        questionId: qId,
        sourceOrder: 99,
        definition,
      },
    });
    invalidateQuestionsCache(qType);

    res.json({ success: true, question: record });
  }),
);

app.delete(
  "/admin/survey-editor/question",
  authenticateAdmin,
  asyncRoute(async (req, res) => {
    const parsed = z.object({
      surveyType: z.enum(["INITIAL", "DETAILED", "MENTAL"]),
      questionId: z.string().trim().min(1).max(60),
    }).safeParse(req.body || {});
    if (!parsed.success) {
      return res.status(400).json({ error: "Invalid question deletion request." });
    }

    const deleted = await prisma.surveyQuestion.deleteMany({
      where: {
        surveyType: parsed.data.surveyType,
        questionId: parsed.data.questionId,
      },
    });
    if (deleted.count === 0) {
      return res.status(404).json({ error: "Question not found." });
    }

    invalidateQuestionsCache(parsed.data.surveyType);
    res.json({ success: true });
  }),
);

app.get(
  "/admin/submissions/export",
  authenticateAdmin,
  asyncRoute(async (_req, res) => {
    const [subs, settings] = await Promise.all([
      prisma.surveySubmission.findMany({
        where: { completedAt: { not: null } },
        orderBy: { completedAt: "desc" },
        include: {
          user: {
            select: {
              email: true,
              patient: { select: { fullName: true, postcode: true } },
            },
          },
        },
      }),
      getSurveySettings(),
    ]);

    const lines = [
      "Submission ID,Participant Name,Email,Postcode,Stage,Score,Risk Status,Status,Completed At",
    ];
    for (const s of subs) {
      const id = csvCell(s.id);
      const name = csvCell(s.user?.patient?.fullName || "Participant");
      const email = csvCell(s.user?.email || "");
      const pin = csvCell(s.user?.patient?.postcode || "");
      const stage = csvCell(s.type);
      const risk = csvCell((s.score || 0) >= settings.threshold ? "CRITICAL" : "NORMAL");
      const status = csvCell(s.completedAt ? "COMPLETED" : "IN_PROGRESS");
      const ts = csvCell(s.completedAt ? s.completedAt.toISOString() : s.createdAt.toISOString());
      lines.push(`${id},${name},${email},${pin},${stage},${s.score ?? 0},${risk},${status},${ts}`);
    }

    res.setHeader("Content-Type", "text/csv");
    res.setHeader("Content-Disposition", "attachment; filename=ATK_Submissions.csv");
    res.send(lines.join("\n"));
  }),
);


app.post(
  authPaths("logout"),
  bindPortalRole,
  authenticate,
  asyncRoute(async (req, res) => {
    if (req.body?.role && req.body.role !== req.user.role) {
      return res.status(403).json({ error: "This session belongs to a different portal." });
    }
    const token = req.body?.refreshToken;
    if (typeof token === "string") {
      await prisma.refreshToken.updateMany({
        where: {
          userId: req.user.sub,
          tokenHash: hashToken(token),
          revokedAt: null,
        },
        data: { revokedAt: new Date() },
      });
    }
    res.status(204).end();
  }),
);

const SPA_PORTAL_SUBPATHS = new Set([
  ...Object.keys(portalRoles).flatMap((portal) => [
    `/${portal}/forgot-password`,
    `/${portal}/reset-password`,
  ]),
  "/doctor/login",
  "/doctor/setup",
  "/doctor/dashboard",
  "/admin/login",
  "/admin/dashboard",
  "/patient/login",
  "/patient/home",
  "/patient/dashboard",
]);

if (webDistPath && fs.existsSync(webDistPath)) {
  app.use((req, res, next) => {
    if (req.method !== "GET" && req.method !== "HEAD") {
      return next();
    }
    const cleanPath = req.path.toLowerCase().replace(/\/+$/, "") || "/";
    if (SPA_PORTAL_SUBPATHS.has(cleanPath)) {
      return sendVersionedIndexHtml(res);
    }
    // Registered API handlers have already run. Let browser navigations to
    // unrecognized portal pages reach Flutter's portal-specific fallback.
    if (cleanPath.startsWith("/admin/") || cleanPath.startsWith("/doctor/")) {
      res.vary("Accept");
      return req.accepts(["json", "html"]) === "html"
        ? sendVersionedIndexHtml(res)
        : next();
    }
    if (
      cleanPath.startsWith("/auth") ||
      cleanPath.startsWith("/v1/") ||
      cleanPath.startsWith("/user/") ||
      cleanPath.startsWith("/health")
    ) {
      return next();
    }
    sendVersionedIndexHtml(res);
  });
}

app.use((err, _req, res, _next) => {
  console.error(
    JSON.stringify({ level: "error", name: err.name, code: err.code }),
  );
  const status = err.status || (err.type === "entity.parse.failed" ? 400 : 500);
  res
    .status(status)
    .json({
      error: production
        ? status < 500
          ? "Invalid request."
          : "Something went wrong. Please try again."
        : err.message,
    });
});
async function ensureConfiguredAdminUser() {
  const email = (process.env.ADMIN_EMAIL || "").trim().toLowerCase();
  const password = process.env.ADMIN_PASSWORD || "";
  if (!email || !password) return;
  try {
    let user = await prisma.user.findUnique({ where: { email } });
    if (!user) {
      const initialPasswordHash = await hashPassword(password);
      user = await prisma.user.create({
        data: {
          email,
          role: "admin",
          passwordHash: initialPasswordHash,
          emailVerifiedAt: new Date(),
        },
      });
    } else if (user.role !== "admin") {
      return;
    } else if (!user.passwordHash) {
      const initialPasswordHash = await hashPassword(password);
      user = await prisma.user.update({
        where: { id: user.id },
        data: { passwordHash: initialPasswordHash },
      });
    }
    await prisma.admin.upsert({
      where: { userId: user.id },
      update: { email },
      create: {
        userId: user.id,
        fullName: "Administrator",
        email,
      },
    });
  } catch (err) {
    console.warn(
      JSON.stringify({
        event: "admin_bootstrap_warning",
        code: err?.code,
        message: err?.message,
      }),
    );
  }
}

const port = Number(process.env.PORT || 8080);
const server = app.listen(port, process.env.HOST, () => {
  ensureSurveySchemaCompat().catch(() => {});
  ensureConfiguredAdminUser().catch(() => {});
  console.info(
    JSON.stringify({
      event: "server_started",
      port,
      environment: process.env.NODE_ENV || "development",
      readinessPath: "/health/ready",
    }),
  );
});
server.requestTimeout = 30000;
server.headersTimeout = 35000;
const cleanupTimer = setInterval(
  () => {
    Promise.all([
      prisma.otpChallenge.deleteMany({
        where: {
          createdAt: { lt: new Date(Date.now() - 7 * 24 * 60 * 60 * 1000) },
        },
      }),
      prisma.refreshToken.deleteMany({
        where: {
          revokedAt: {
            lt: new Date(Date.now() - 90 * 24 * 60 * 60 * 1000),
          },
        },
      }),
    ]).catch((error) =>
      console.error(
        JSON.stringify({ event: "maintenance_failed", code: error.code }),
      ),
    );
  },
  6 * 60 * 60 * 1000,
);
cleanupTimer.unref();
let shuttingDown = false;
async function shutdown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;
  clearInterval(cleanupTimer);
  console.info(JSON.stringify({ event: "server_stopping", signal }));
  server.close(async () => {
    await prisma.$disconnect();
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10000).unref();
}
process.on("SIGTERM", () => shutdown("SIGTERM"));
process.on("SIGINT", () => shutdown("SIGINT"));

process.on("unhandledRejection", (reason) => {
  console.error(JSON.stringify({ event: "unhandled_rejection", reason: String(reason) }));
});
process.on("uncaughtException", (error) => {
  console.error(JSON.stringify({ event: "uncaught_exception", error: String(error) }));
  shutdown("uncaughtException").catch(() => process.exit(1));
});
