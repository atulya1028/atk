import crypto from "node:crypto";
import { promisify } from "node:util";
import jwt from "jsonwebtoken";
import { prisma } from "../db.js";

const scryptAsync = promisify(crypto.scrypt);
const SCRYPT_KEYLEN = 64;
const SCRYPT_PARAMS = { N: 16384, r: 8, p: 1 };

export const hashToken = (token) =>
  crypto.createHash("sha256").update(token).digest("hex");

/** Hashes an OTP code with a per-challenge random 16-byte salt and HMAC-SHA256. */
export function hashOtpCode(email, role, code) {
  const salt = crypto.randomBytes(16).toString("hex");
  const mac = crypto
    .createHmac("sha256", process.env.JWT_SECRET)
    .update(`${salt}:${email}:${role}:${code}`)
    .digest("hex");
  return `hmac-sha256$${salt}$${mac}`;
}

/** Verifies an OTP code against a salted HMAC-SHA256 hash or legacy unsalted HMAC. */
export function verifyOtpCodeHash(email, role, code, storedHash) {
  if (typeof code !== "string" || typeof storedHash !== "string" || !storedHash) {
    return false;
  }
  if (storedHash.startsWith("hmac-sha256$")) {
    const parts = storedHash.split("$");
    if (parts.length !== 3 || !parts[1] || !parts[2]) return false;
    const [, salt, macHex] = parts;
    const expectedHex = crypto
      .createHmac("sha256", process.env.JWT_SECRET)
      .update(`${salt}:${email}:${role}:${code}`)
      .digest("hex");
    const actualBuf = Buffer.from(macHex, "hex");
    const expectedBuf = Buffer.from(expectedHex, "hex");
    return (
      actualBuf.length === expectedBuf.length &&
      crypto.timingSafeEqual(actualBuf, expectedBuf)
    );
  }
  const expectedHex = crypto
    .createHmac("sha256", process.env.JWT_SECRET)
    .update(`${email}:${role}:${code}`)
    .digest("hex");
  const actualBuf = Buffer.from(storedHash, "hex");
  const expectedBuf = Buffer.from(expectedHex, "hex");
  return (
    actualBuf.length === expectedBuf.length &&
    crypto.timingSafeEqual(actualBuf, expectedBuf)
  );
}

/** Hashes a plaintext password with a per-user random salt via scrypt. */
export async function hashPassword(password, { isReset = false } = {}) {
  const randomSalt = crypto.randomBytes(16).toString("hex");
  const salt = isReset ? `reset:${randomSalt}` : randomSalt;
  const derived = await scryptAsync(password, salt, SCRYPT_KEYLEN, SCRYPT_PARAMS);
  return `scrypt$${salt}$${Buffer.from(derived).toString("hex")}`;
}

/** Verifies a plaintext password against a stored scrypt hash using constant-time comparison. */
export async function verifyPassword(password, storedHash) {
  if (typeof password !== "string" || typeof storedHash !== "string") return false;
  const parts = storedHash.split("$");
  if (parts.length !== 3 || parts[0] !== "scrypt") return false;
  const [, salt, hashHex] = parts;
  if (!salt || !hashHex) return false;
  const expected = Buffer.from(hashHex, "hex");
  if (expected.length !== SCRYPT_KEYLEN) return false;
  const derived = Buffer.from(
    await scryptAsync(password, salt, SCRYPT_KEYLEN, SCRYPT_PARAMS),
  );
  return derived.length === expected.length && crypto.timingSafeEqual(derived, expected);
}

// Existing tokens remain valid until this account completes a password reset.
export function passwordVersion(passwordHash) {
  return passwordHash?.startsWith("scrypt$reset:") ? hashToken(passwordHash) : undefined;
}

export function issueAccessToken(user) {
  return jwt.sign(
    { sub: user.id, role: user.role, passwordVersion: passwordVersion(user.passwordHash) },
    process.env.JWT_SECRET,
    { issuer: "atk-api", audience: "atk-app" },
  );
}

/**
 * Matches an admin user by email address or username (email local-part or
 * fullName, case-insensitive). Returns { user } on an unambiguous match,
 * { user: null, ambiguous: true } when multiple accounts share the username,
 * or { user: null } when no account matches.
 */
export function findMatchingAdminUser(adminUsers, rawIdentifier) {
  const clean = String(rawIdentifier || "").trim().toLowerCase();
  if (!clean) return { user: null };

  const exactEmail = adminUsers.find(
    (u) => String(u.email || "").trim().toLowerCase() === clean,
  );
  if (exactEmail) return { user: exactEmail };

  if (clean.includes("@")) return { user: null };

  const compact = clean.replace(/\s+/g, "");
  const matches = adminUsers.filter((u) => {
    const email = String(u.email || "").trim().toLowerCase();
    const localPart = email.includes("@") ? email.split("@")[0] : email;
    const fullName = String(u.admin?.fullName || "").trim().toLowerCase();
    const fullNameCompact = fullName.replace(/\s+/g, "");
    const fullNameUnderscore = fullName.replace(/\s+/g, "_");
    return (
      localPart === clean ||
      (fullName.length > 0 &&
        (fullName === clean ||
          fullNameCompact === compact ||
          fullNameUnderscore === clean))
    );
  });

  if (matches.length === 1) return { user: matches[0] };
  if (matches.length > 1) return { user: null, ambiguous: true };
  return { user: null };
}

export const asyncRoute = (fn) => (req, res, next) =>
  Promise.resolve(fn(req, res, next)).catch(next);

async function verifyAndLoadUser(req, res, requiredRole) {
  const token = req.headers.authorization?.match(/^Bearer (.+)$/)?.[1];
  if (!token) {
    res.status(401).json({
      error: requiredRole === "admin"
        ? "Admin authorization required."
        : "Sign in to continue.",
    });
    return null;
  }
  let payload;
  try {
    payload = jwt.verify(token, process.env.JWT_SECRET, {
      issuer: "atk-api",
      audience: "atk-app",
      ignoreExpiration: true,
    });
  } catch {
    res
      .status(401)
      .json({ error: "Your session has expired. Please sign in again." });
    return null;
  }
  const user = await prisma.user.findUnique({
    where: { id: payload.sub },
    select: { id: true, role: true, email: true, passwordHash: true },
  });
  if (!user) {
    res
      .status(401)
      .json({ error: "Your session is no longer valid. Please sign in again." });
    return null;
  }
  if (payload.passwordVersion !== passwordVersion(user.passwordHash)) {
    res.status(401).json({ error: "Your password has changed. Please sign in again." });
    return null;
  }
  if (requiredRole && user.role !== requiredRole) {
    res.status(403).json({
      error: requiredRole === "admin"
        ? "Access denied: Administrator privileges required."
        : `Forbidden: ${requiredRole} access required.`,
    });
    return null;
  }
  req.user = { ...payload, sub: user.id, role: user.role, email: user.email };
  return req.user;
}

export function authenticate(req, res, next) {
  Promise.resolve(verifyAndLoadUser(req, res, null))
    .then((user) => {
      if (user) next();
    })
    .catch(next);
}

export function requireRole(role) {
  return (req, res, next) => {
    Promise.resolve(verifyAndLoadUser(req, res, role))
      .then((user) => {
        if (user) next();
      })
      .catch(next);
  };
}

export function authenticateAdmin(req, res, next) {
  Promise.resolve(verifyAndLoadUser(req, res, "admin"))
    .then((user) => {
      if (user) next();
    })
    .catch(next);
}
