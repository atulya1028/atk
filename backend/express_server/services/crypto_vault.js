import crypto from "node:crypto";

const ENC_PREFIX = "enc:v1:";
const JSON_ENVELOPE_FLAG = "__enc";
const JSON_ENVELOPE_VERSION = "v1";
const IV_BYTES = 12;
const KEY_BYTES = 32;

const RELATION_MODEL_MAP = {
  user: "User",
  profile: "Profile",
  patient: "Patient",
  doctor: "Doctor",
  admin: "Admin",
  surveys: "SurveySubmission",
  wellbeingCheckIns: "WellbeingCheckIn",
};

/**
 * Only authentication credential fields are encrypted/decrypted in the database:
 * - User.passwordHash (salted scrypt hash wrapped in AES-256-GCM)
 * - OtpChallenge.codeHash (salted HMAC OTP hash wrapped in AES-256-GCM)
 * All profile, clinical, and survey rows remain readable plaintext in PostgreSQL.
 */
export const MODEL_CRYPTO_CONFIG = {
  User: {
    strings: ["passwordHash"],
    jsons: [],
  },
  OtpChallenge: {
    strings: ["codeHash"],
    jsons: [],
  },
};

const LEGACY_REVEAL_CONFIG = {
  Profile: {
    strings: [
      "fullName",
      "ageGroup",
      "phoneNumber",
      "postcode",
      "gender",
      "occupation",
      "maritalStatus",
    ],
  },
  Patient: {
    strings: [
      "fullName",
      "ageGroup",
      "phoneNumber",
      "postcode",
      "gender",
      "occupation",
      "maritalStatus",
    ],
  },
  Doctor: {
    strings: ["fullName", "specialization", "phoneNumber", "servicePincode"],
  },
  Admin: {
    strings: ["fullName", "phoneNumber"],
  },
};

function parseKeyMaterial(raw) {
  if (!raw || typeof raw !== "string") return null;
  const trimmed = raw.trim();
  if (!trimmed) return null;
  if (/^[0-9a-f]{64}$/i.test(trimmed)) {
    return Buffer.from(trimmed, "hex");
  }
  const b64 = Buffer.from(trimmed, "base64");
  if (b64.length === KEY_BYTES && b64.toString("base64").replace(/=+$/, "") === trimmed.replace(/=+$/, "")) {
    return b64;
  }
  return crypto
    .createHmac("sha256", "atk-data-encryption-key-v1")
    .update(trimmed)
    .digest();
}

function getKeys() {
  const primary =
    parseKeyMaterial(process.env.DATA_ENCRYPTION_KEY) ||
    parseKeyMaterial(process.env.JWT_SECRET) ||
    parseKeyMaterial("atk-local-dev-encryption-fallback");

  const candidates = [primary];
  const prev = parseKeyMaterial(process.env.DATA_ENCRYPTION_KEY_PREV);
  if (prev && !prev.equals(primary)) {
    candidates.push(prev);
  }
  const jwtFallback = parseKeyMaterial(process.env.JWT_SECRET);
  if (jwtFallback && !candidates.some((k) => k.equals(jwtFallback))) {
    candidates.push(jwtFallback);
  }
  return { primary, candidates };
}

export function isEncryptedString(value) {
  return typeof value === "string" && value.startsWith(ENC_PREFIX);
}

export function isEncryptedJsonEnvelope(value) {
  return (
    value !== null &&
    typeof value === "object" &&
    !Array.isArray(value) &&
    value[JSON_ENVELOPE_FLAG] === JSON_ENVELOPE_VERSION &&
    typeof value.d === "string" &&
    isEncryptedString(value.d)
  );
}

export function encryptString(value) {
  if (value === null || value === undefined) return value;
  if (typeof value !== "string") return value;
  if (isEncryptedString(value)) return value;

  const { primary } = getKeys();
  const iv = crypto.randomBytes(IV_BYTES);
  const cipher = crypto.createCipheriv("aes-256-gcm", primary, iv);
  const ciphertext = Buffer.concat([cipher.update(value, "utf8"), cipher.final()]);
  const tag = cipher.getAuthTag();
  return `${ENC_PREFIX}${iv.toString("base64url")}:${tag.toString("base64url")}:${ciphertext.toString("base64url")}`;
}

export function decryptString(value) {
  if (!isEncryptedString(value)) return value;

  const rest = value.slice(ENC_PREFIX.length);
  const parts = rest.split(":");
  if (parts.length !== 3) return value;

  const [ivB64, tagB64, ctB64] = parts;
  const iv = Buffer.from(ivB64, "base64url");
  const tag = Buffer.from(tagB64, "base64url");
  const ciphertext = Buffer.from(ctB64, "base64url");
  if (iv.length !== IV_BYTES || tag.length !== 16) return value;

  const { candidates } = getKeys();
  for (const key of candidates) {
    try {
      const decipher = crypto.createDecipheriv("aes-256-gcm", key, iv);
      decipher.setAuthTag(tag);
      const plaintext = Buffer.concat([
        decipher.update(ciphertext),
        decipher.final(),
      ]);
      return plaintext.toString("utf8");
    } catch {
      // Try next candidate key if rotating
    }
  }
  throw new Error("Failed to decrypt protected field with configured encryption key.");
}

function isPlainJsonValue(value) {
  if (value === null || value === undefined) return false;
  if (Array.isArray(value)) return true;
  if (typeof value === "object") {
    return Object.getPrototypeOf(value) === Object.prototype;
  }
  return typeof value === "string" || typeof value === "number" || typeof value === "boolean";
}

export function encryptJson(value) {
  if (value === null || value === undefined) return value;
  if (isEncryptedJsonEnvelope(value)) return value;
  if (!isPlainJsonValue(value)) return value;
  return {
    [JSON_ENVELOPE_FLAG]: JSON_ENVELOPE_VERSION,
    d: encryptString(JSON.stringify(value)),
  };
}

export function decryptJson(value) {
  if (!isEncryptedJsonEnvelope(value)) return value;
  const jsonText = decryptString(value.d);
  return JSON.parse(jsonText);
}

function encryptStringFieldInput(fieldValue) {
  if (typeof fieldValue === "string") return encryptString(fieldValue);
  if (
    fieldValue &&
    typeof fieldValue === "object" &&
    Object.getPrototypeOf(fieldValue) === Object.prototype &&
    typeof fieldValue.set === "string"
  ) {
    return { ...fieldValue, set: encryptString(fieldValue.set) };
  }
  return fieldValue;
}

function encryptJsonFieldInput(fieldValue) {
  if (isPlainJsonValue(fieldValue)) return encryptJson(fieldValue);
  if (
    fieldValue &&
    typeof fieldValue === "object" &&
    Object.getPrototypeOf(fieldValue) === Object.prototype &&
    "set" in fieldValue &&
    isPlainJsonValue(fieldValue.set)
  ) {
    return { ...fieldValue, set: encryptJson(fieldValue.set) };
  }
  return fieldValue;
}

function encryptNestedRelationInput(relationModel, nestedInput) {
  if (!nestedInput || typeof nestedInput !== "object") return nestedInput;
  const out = { ...nestedInput };
  for (const opKey of ["create", "update"]) {
    if (out[opKey] !== undefined) {
      out[opKey] = Array.isArray(out[opKey])
        ? out[opKey].map((item) => encryptModelWriteData(relationModel, item))
        : encryptModelWriteData(relationModel, out[opKey]);
    }
  }
  if (out.createMany?.data !== undefined) {
    out.createMany = {
      ...out.createMany,
      data: Array.isArray(out.createMany.data)
        ? out.createMany.data.map((item) => encryptModelWriteData(relationModel, item))
        : encryptModelWriteData(relationModel, out.createMany.data),
    };
  }
  if (out.updateMany) {
    out.updateMany = Array.isArray(out.updateMany)
      ? out.updateMany.map((item) => ({
          ...item,
          data: encryptModelWriteData(relationModel, item.data),
        }))
      : {
          ...out.updateMany,
          data: encryptModelWriteData(relationModel, out.updateMany.data),
        };
  }
  if (out.upsert) {
    const applyUpsert = (u) => ({
      ...u,
      create: encryptModelWriteData(relationModel, u.create),
      update: encryptModelWriteData(relationModel, u.update),
    });
    out.upsert = Array.isArray(out.upsert)
      ? out.upsert.map(applyUpsert)
      : applyUpsert(out.upsert);
  }
  if (out.connectOrCreate) {
    const applyCoc = (c) => ({
      ...c,
      create: encryptModelWriteData(relationModel, c.create),
    });
    out.connectOrCreate = Array.isArray(out.connectOrCreate)
      ? out.connectOrCreate.map(applyCoc)
      : applyCoc(out.connectOrCreate);
  }
  return out;
}

export function encryptModelWriteData(model, data) {
  if (!data || typeof data !== "object") return data;
  if (Array.isArray(data)) {
    return data.map((item) => encryptModelWriteData(model, item));
  }

  const out = { ...data };
  const config = MODEL_CRYPTO_CONFIG[model];
  if (config) {
    for (const field of config.strings) {
      if (field in out) {
        out[field] = encryptStringFieldInput(out[field]);
      }
    }
    for (const field of config.jsons) {
      if (field in out) {
        out[field] = encryptJsonFieldInput(out[field]);
      }
    }
  }

  for (const [relProp, relModel] of Object.entries(RELATION_MODEL_MAP)) {
    if (relProp in out && out[relProp] && typeof out[relProp] === "object") {
      out[relProp] = encryptNestedRelationInput(relModel, out[relProp]);
    }
  }
  return out;
}

export function encryptOperationArgs(model, operation, args) {
  if (!args || typeof args !== "object") return args;
  const next = { ...args };
  if (
    operation === "create" ||
    operation === "createMany" ||
    operation === "createManyAndReturn" ||
    operation === "update" ||
    operation === "updateMany" ||
    operation === "updateManyAndReturn"
  ) {
    if (next.data !== undefined) {
      next.data = encryptModelWriteData(model, next.data);
    }
  } else if (operation === "upsert") {
    if (next.create !== undefined) {
      next.create = encryptModelWriteData(model, next.create);
    }
    if (next.update !== undefined) {
      next.update = encryptModelWriteData(model, next.update);
    }
  }
  return next;
}

export function decryptModelResult(model, result) {
  if (result === null || result === undefined) return result;
  if (Array.isArray(result)) {
    return result.map((item) => decryptModelResult(model, item));
  }
  if (typeof result !== "object" || result instanceof Date || Buffer.isBuffer(result)) {
    return result;
  }

  const out = { ...result };
  const config = MODEL_CRYPTO_CONFIG[model];
  if (config) {
    for (const field of config.strings) {
      if (typeof out[field] === "string") {
        out[field] = decryptString(out[field]);
      }
    }
    for (const field of config.jsons) {
      if (field in out && out[field] !== null && out[field] !== undefined) {
        out[field] = decryptJson(out[field]);
      }
    }
  }

  for (const [relProp, relModel] of Object.entries(RELATION_MODEL_MAP)) {
    if (relProp in out && out[relProp] !== null && out[relProp] !== undefined) {
      out[relProp] = decryptModelResult(relModel, out[relProp]);
    }
  }
  return out;
}

export function attachPrismaCryptoExtension(client) {
  return client.$extends({
    name: "atk-field-encryption",
    query: {
      $allModels: {
        async $allOperations({ model, operation, args, query }) {
          const protectedArgs = encryptOperationArgs(model, operation, args);
          const result = await query(protectedArgs);
          return decryptModelResult(model, result);
        },
      },
    },
  });
}

/**
 * Migrates PostgreSQL rows to auth-only encryption:
 * 1) Encrypts User.passwordHash and OtpChallenge.codeHash if still unencrypted.
 * 2) Decrypts any previously encrypted non-auth fields (Profile, Patient, Doctor,
 *    Admin, SurveySubmission, WellbeingCheckIn) so all clinical/directory values
 *    are clearly revealed in pgAdmin 4 / Prisma Studio.
 */
export async function syncAuthOnlyDatabaseEncryption(rawClient) {
  const counts = {
    authEncrypted: { User: 0, OtpChallenge: 0 },
    revealed: {
      Profile: 0,
      Patient: 0,
      Doctor: 0,
      Admin: 0,
      SurveySubmission: 0,
      WellbeingCheckIn: 0,
    },
  };

  for (const row of await rawClient.user.findMany()) {
    if (typeof row.passwordHash === "string" && !isEncryptedString(row.passwordHash)) {
      await rawClient.user.update({
        where: { id: row.id },
        data: { passwordHash: encryptString(row.passwordHash) },
      });
      counts.authEncrypted.User++;
    }
  }

  for (const row of await rawClient.otpChallenge.findMany()) {
    if (typeof row.codeHash === "string" && !isEncryptedString(row.codeHash)) {
      await rawClient.otpChallenge.update({
        where: { id: row.id },
        data: { codeHash: encryptString(row.codeHash) },
      });
      counts.authEncrypted.OtpChallenge++;
    }
  }

  for (const row of await rawClient.profile.findMany()) {
    const patch = {};
    for (const f of LEGACY_REVEAL_CONFIG.Profile.strings) {
      if (isEncryptedString(row[f])) patch[f] = decryptString(row[f]);
    }
    if (Object.keys(patch).length > 0) {
      await rawClient.profile.update({ where: { userId: row.userId }, data: patch });
      counts.revealed.Profile++;
    }
  }

  for (const row of await rawClient.patient.findMany()) {
    const patch = {};
    for (const f of LEGACY_REVEAL_CONFIG.Patient.strings) {
      if (isEncryptedString(row[f])) patch[f] = decryptString(row[f]);
    }
    if (Object.keys(patch).length > 0) {
      await rawClient.patient.update({ where: { id: row.id }, data: patch });
      counts.revealed.Patient++;
    }
  }

  for (const row of await rawClient.doctor.findMany()) {
    const patch = {};
    for (const f of LEGACY_REVEAL_CONFIG.Doctor.strings) {
      if (isEncryptedString(row[f])) patch[f] = decryptString(row[f]);
    }
    if (Object.keys(patch).length > 0) {
      await rawClient.doctor.update({ where: { id: row.id }, data: patch });
      counts.revealed.Doctor++;
    }
  }

  for (const row of await rawClient.admin.findMany()) {
    const patch = {};
    for (const f of LEGACY_REVEAL_CONFIG.Admin.strings) {
      if (isEncryptedString(row[f])) patch[f] = decryptString(row[f]);
    }
    if (Object.keys(patch).length > 0) {
      await rawClient.admin.update({ where: { id: row.id }, data: patch });
      counts.revealed.Admin++;
    }
  }

  for (const row of await rawClient.surveySubmission.findMany()) {
    if (isEncryptedJsonEnvelope(row.answers)) {
      await rawClient.surveySubmission.update({
        where: { id: row.id },
        data: { answers: decryptJson(row.answers) },
      });
      counts.revealed.SurveySubmission++;
    }
  }

  for (const row of await rawClient.wellbeingCheckIn.findMany()) {
    if (isEncryptedJsonEnvelope(row.responses)) {
      await rawClient.wellbeingCheckIn.update({
        where: { userId_topic: { userId: row.userId, topic: row.topic } },
        data: { responses: decryptJson(row.responses) },
      });
      counts.revealed.WellbeingCheckIn++;
    }
  }

  return counts;
}
