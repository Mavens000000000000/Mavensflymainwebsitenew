"use strict";

/**
 * Google Drive storage adapter for the native quotation engine.
 *
 * Implements the `storage` interface `runNativeQuotationAction`
 * expects for `quotationPdfStore`:
 *
 *   storage.put({ number, theme, fileName, bytes }) -> { pdfUrl, fileId }
 *
 * `bytes` is a Buffer (already validated by validatePdfBase64).
 * `pdfUrl` is the Drive webViewLink; `fileId` is the Drive file id.
 *
 * Why this exists: during Phases A-B the native engine stores PDFs
 * through the sheet's `storePdf` (plan §6.4) — a script connection.
 * The end state has ZERO script connection, but the owner wants the
 * PDFs to keep landing in Google Drive. This adapter talks to the
 * Drive REST API v3 directly with a service account: no Apps Script,
 * no sheet, no new npm dependency (service-account JWT signed with
 * node:crypto, uploads via fetch).
 *
 * Credentials come from the environment only — never hardcoded,
 * never logged, never included in error messages:
 *   DRIVE_OAUTH_CLIENT_ID / DRIVE_OAUTH_CLIENT_SECRET /
 *   DRIVE_OAUTH_REFRESH_TOKEN   user OAuth (PREFERRED — uploads are
 *                               owned by the user; service accounts
 *                               have NO Drive storage quota and get
 *                               403 on upload into My Drive folders)
 *   DRIVE_SERVICE_ACCOUNT_JSON_B64  base64 of the service-account
 *                                   key JSON (fallback)
 *   DRIVE_SERVICE_ACCOUNT_JSON      the key JSON as a string
 *   DRIVE_SERVICE_ACCOUNT_PATH      path to a key JSON file
 *   DRIVE_PDF_FOLDER_ID             target Drive folder id
 *
 * `driveStorageFromEnv(env)` returns null when unconfigured, so the
 * caller can fall back (sheet storePdf during the parallel run).
 * Setup steps for the owner: phase-a/SETUP-DRIVE-STORAGE.md.
 */

const crypto = require("node:crypto");
const fs = require("node:fs");

const DRIVE_SCOPE = "https://www.googleapis.com/auth/drive";
const TOKEN_URL = "https://oauth2.googleapis.com/token";
const UPLOAD_URL = "https://www.googleapis.com/upload/drive/v3/files" +
  "?uploadType=multipart&fields=id,webViewLink";

class DriveStorageError extends Error {
  constructor(message) {
    super(message);
    this.code = "drive_storage_failed";
  }
}

const base64url = (buf) => Buffer.from(buf).toString("base64")
  .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");

/** Signed service-account JWT (RS256) for the token exchange. */
function serviceAccountJwt(serviceAccount, nowMs) {
  const iat = Math.floor(nowMs / 1000);
  const header = base64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = base64url(JSON.stringify({
    iss: serviceAccount.client_email,
    scope: DRIVE_SCOPE,
    aud: TOKEN_URL,
    iat,
    exp: iat + 3600,
  }));
  const signer = crypto.createSign("RSA-SHA256");
  signer.update(`${header}.${claims}`);
  const signature = base64url(signer.sign(serviceAccount.private_key));
  return `${header}.${claims}.${signature}`;
}

async function fetchWithTimeout(fetchImpl, url, init, timeoutMs) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetchImpl(url, { ...init, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Creates the Drive storage adapter.
 *
 * Auth is ONE of:
 *   `oauth` {clientId, clientSecret, refreshToken} — user OAuth
 *     (refresh-token grant). Uploads are owned by the user, whose
 *     Drive quota applies. This is the working route for My Drive
 *     folders: service accounts have no storage quota and Drive
 *     refuses their uploads with 403 "Service Accounts do not have
 *     storage quota" (proven live 2026-12-01).
 *   `serviceAccount` — the parsed key JSON ({client_email,
 *     private_key}); JWT-bearer grant. Kept for Shared Drive use.
 * `folderId` is the Drive folder PDFs land in.
 * `fetchImpl`/`now` are injectable for tests. The access token is
 * cached in memory until shortly before it expires.
 */
function createDriveStorage({ serviceAccount = null, oauth = null, folderId,
  fetchImpl = fetch, now = () => Date.now(),
  tokenTimeoutMs = 30000, uploadTimeoutMs = 120000 } = {}) {
  const hasOauth = !!(oauth && oauth.clientId && oauth.clientSecret &&
    oauth.refreshToken);
  const hasSa = !!(serviceAccount && serviceAccount.client_email &&
    serviceAccount.private_key);
  if (!hasOauth && !hasSa) {
    throw new DriveStorageError(
      "Drive storage is not configured (credentials missing).");
  }
  if (!folderId) {
    throw new DriveStorageError(
      "Drive storage is not configured (folder id missing).");
  }
  let cached = null; // { token, expiresAtMs }

  async function accessToken() {
    const nowMs = now();
    if (cached && cached.expiresAtMs - 300000 > nowMs) return cached.token;
    let body;
    if (hasOauth) {
      body = new URLSearchParams({
        grant_type: "refresh_token",
        client_id: String(oauth.clientId),
        client_secret: String(oauth.clientSecret),
        refresh_token: String(oauth.refreshToken),
      }).toString();
    } else {
      let assertion;
      try {
        assertion = serviceAccountJwt(serviceAccount, nowMs);
      } catch {
        // Never surface key material or signing internals.
        throw new DriveStorageError(
          "Drive sign-in failed (service-account key could not be used).");
      }
      body = new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion,
      }).toString();
    }
    let res;
    try {
      res = await fetchWithTimeout(fetchImpl, TOKEN_URL, {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body,
      }, tokenTimeoutMs);
    } catch {
      throw new DriveStorageError("Drive sign-in failed (no answer).");
    }
    const text = await res.text().catch(() => "");
    let parsed = null;
    try { parsed = JSON.parse(text); } catch { /* not JSON */ }
    if (!res.ok || !parsed || !parsed.access_token) {
      throw new DriveStorageError(
        `Drive sign-in failed (HTTP ${res.status || "?"}).`);
    }
    cached = {
      token: String(parsed.access_token),
      expiresAtMs: nowMs + (Number(parsed.expires_in) || 3600) * 1000,
    };
    return cached.token;
  }

  async function put({ number, fileName, bytes } = {}) {
    if (!bytes || !Buffer.isBuffer(bytes) || bytes.length === 0) {
      throw new DriveStorageError("No PDF bytes to store.");
    }
    const name = String(fileName || "").trim() ||
      `${String(number || "quotation")}.pdf`;
    const token = await accessToken();
    const boundary = `mfly-${crypto.randomBytes(16).toString("hex")}`;
    const metadata = JSON.stringify({
      name,
      parents: [folderId],
      mimeType: "application/pdf",
    });
    const body = Buffer.concat([
      Buffer.from(
        `--${boundary}\r\n` +
        "Content-Type: application/json; charset=UTF-8\r\n\r\n" +
        `${metadata}\r\n` +
        `--${boundary}\r\n` +
        "Content-Type: application/pdf\r\n\r\n", "utf8"),
      bytes,
      Buffer.from(`\r\n--${boundary}--`, "utf8"),
    ]);
    let res;
    try {
      res = await fetchWithTimeout(fetchImpl, UPLOAD_URL, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${token}`,
          "Content-Type": `multipart/related; boundary=${boundary}`,
        },
        body,
      }, uploadTimeoutMs);
    } catch {
      throw new DriveStorageError("Drive upload failed (no answer).");
    }
    const text = await res.text().catch(() => "");
    let parsed = null;
    try { parsed = JSON.parse(text); } catch { /* not JSON */ }
    if (!res.ok || !parsed || !parsed.id) {
      throw new DriveStorageError(
        `Drive upload failed (HTTP ${res.status || "?"}).`);
    }
    const fileId = String(parsed.id);
    const pdfUrl = String(parsed.webViewLink ||
      `https://drive.google.com/file/d/${fileId}/view`);
    return { pdfUrl, fileId };
  }

  return { put };
}

/** Parses the service-account key from env. Null when absent/invalid. */
function serviceAccountFromEnv(env = process.env) {
  try {
    if (env.DRIVE_SERVICE_ACCOUNT_JSON_B64) {
      return JSON.parse(Buffer.from(
        String(env.DRIVE_SERVICE_ACCOUNT_JSON_B64), "base64")
        .toString("utf8"));
    }
    if (env.DRIVE_SERVICE_ACCOUNT_JSON) {
      return JSON.parse(String(env.DRIVE_SERVICE_ACCOUNT_JSON));
    }
    if (env.DRIVE_SERVICE_ACCOUNT_PATH) {
      return JSON.parse(fs.readFileSync(
        String(env.DRIVE_SERVICE_ACCOUNT_PATH), "utf8"));
    }
  } catch { /* invalid config reads as unconfigured */ }
  return null;
}

/** User-OAuth credentials from env. Null unless all three are set. */
function oauthFromEnv(env = process.env) {
  const clientId = String((env && env.DRIVE_OAUTH_CLIENT_ID) || "");
  const clientSecret = String((env && env.DRIVE_OAUTH_CLIENT_SECRET) || "");
  const refreshToken = String((env && env.DRIVE_OAUTH_REFRESH_TOKEN) || "");
  if (!clientId || !clientSecret || !refreshToken) return null;
  return { clientId, clientSecret, refreshToken };
}

/**
 * The adapter from environment config, or null when not configured
 * (the caller then falls back to the sheet's storePdf). User OAuth
 * is preferred over the service account (SA uploads into My Drive
 * folders fail with 403 storage-quota). Extra opts
 * (fetchImpl/now/timeouts) pass through to createDriveStorage.
 */
function driveStorageFromEnv(env = process.env, opts = {}) {
  const oauth = oauthFromEnv(env);
  const serviceAccount = oauth ? null : serviceAccountFromEnv(env);
  const folderId = String((env && env.DRIVE_PDF_FOLDER_ID) || "");
  if ((!oauth && !serviceAccount) || !folderId) return null;
  try {
    return createDriveStorage({ serviceAccount, oauth, folderId, ...opts });
  } catch {
    return null;
  }
}

module.exports = {
  createDriveStorage,
  driveStorageFromEnv,
  serviceAccountFromEnv,
  oauthFromEnv,
  DriveStorageError,
  DRIVE_SCOPE,
};
