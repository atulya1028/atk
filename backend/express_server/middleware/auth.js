import crypto from "node:crypto";
import { promisify } from "node:util";
import jwt from "jsonwebtoken";
import { prisma } from "../db.js";

const scryptAsync = promisify(crypto.scrypt);
const SCRYPT_KEYLEN = 64;
const SCRYPT_PARAMS = { N: 16384, r: 8, p: 1 };

export const hashToken = (token) =>
  crypto.createHash("sha256").update(token).digest("hex");

/** Hashes a plaintext password with a per-user random salt via scrypt. */
export async function hashPassword(password) {
  const salt = crypto.randomBytes(16).toString("hex");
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
    select: { id: true, role: true, email: true },
  });
  if (!user) {
    res
      .status(401)
      .json({ error: "Your session is no longer valid. Please sign in again." });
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
