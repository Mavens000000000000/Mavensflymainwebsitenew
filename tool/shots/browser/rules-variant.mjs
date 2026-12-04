/**
 * The one test-only rules change of the browser camera, loaded into the
 * Firestore EMULATOR only, for one frame, and then taken out again.
 *
 * Why: under the real rules /staff/{email} is readable only by isStaff()
 * (firestore.rules:1007-1008), and isStaff() needs that very document to
 * exist, be enabled and belong to a verified email (:43-48). A verified
 * account with no staff document is therefore refused, the console's
 * staff stream errors after five retries, and staff see "Could not check
 * your access" (admin_dashboard.dart:394-430), never "Awaiting access"
 * (:432-468, G01-S11). The variant adds ONE rule, a self-get of one's own
 * staff document, so the missing document reads as missing:
 *
 *     match /staff/{email} {
 *       allow get: if request.auth != null && request.auth.token.email == email;
 *     }
 *
 * Firestore ORs every matching statement, so nothing else changes.
 *
 * Nothing is written to the repository: the variant is built in memory
 * from firestore.rules and sent to the emulator's rules endpoint. The
 * endpoint's shape is from memory (browser-route.md section 8):
 *
 *     PUT http://127.0.0.1:8080/emulator/v1/projects/<project>:securityRules
 *     {"rules": {"files": [{"name": "firestore.rules", "content": "…"}]}}
 *
 * so every load is PROVED with a probe rather than trusted: the no-access
 * user reads its own staff document and must get 403 under the real rules
 * and 404 (allowed, absent) under the variant.
 */
import fs from 'node:fs';
import path from 'node:path';
import { localFetch } from './guard.mjs';
import { readDocAs } from './seed.mjs';

const ANCHOR = 'match /databases/{database}/documents {';

export const VARIANT_BLOCK = [
  '',
  '    // ── SHOTS ONLY: emulator-only variant (tool/shots/browser/rules-variant.mjs) ──',
  '    // Lets a signed-in user GET their own staff document, so a verified',
  '    // account with no staff document reaches "Awaiting access". Never in',
  '    // the repository, never deployed; restored right after its one frame.',
  '    match /staff/{email} {',
  '      allow get: if request.auth != null && request.auth.token.email == email;',
  '    }',
  '',
].join('\n');

/** The repository's rules, read fresh each run. */
export function readRealRules(repoRoot = process.cwd()) {
  return fs.readFileSync(path.join(repoRoot, 'firestore.rules'), 'utf8');
}

/** The real rules plus the one block, inserted right after the documents match. */
export function buildVariant(realRules) {
  const i = realRules.indexOf(ANCHOR);
  if (i < 0) throw new Error(`rules-variant: anchor "${ANCHOR}" not found in firestore.rules`);
  if (realRules.indexOf(ANCHOR, i + 1) >= 0) {
    throw new Error('rules-variant: the anchor appears twice; refusing to guess');
  }
  const at = i + ANCHOR.length;
  const out = realRules.slice(0, at) + VARIANT_BLOCK + realRules.slice(at);
  if (out.length - realRules.length !== VARIANT_BLOCK.length) throw new Error('rules-variant: insertion check failed');
  return out;
}

/** Loads [content] into the Firestore emulator. Returns {status, body}. Logs both. */
export async function putEmulatorRules(content, { project = 'mavensfly', log = console.log } = {}) {
  const url = `http://127.0.0.1:8080/emulator/v1/projects/${project}:securityRules`;
  const res = await localFetch(url, {
    method: 'PUT',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ rules: { files: [{ name: 'firestore.rules', content }] } }),
  });
  const body = (await res.text()).replace(/\s+/g, ' ');
  log(`  [rest] PUT rules (${content.length} chars) -> ${res.status} ${body.slice(0, 300)}`);
  return { status: res.status, ok: res.ok, body };
}

/**
 * Proof of which rules are live in the emulator, from the no-access user's
 * point of view: 'real' (403), 'variant' (404) or 'unknown'.
 */
export async function probeRules({ noaccessEmail, idToken }) {
  const status = await readDocAs(`staff/${noaccessEmail}`, idToken);
  return { status, rules: status === 403 ? 'real' : status === 404 ? 'variant' : 'unknown' };
}

/**
 * Runs [fn] with the variant loaded and ALWAYS restores the real rules,
 * proving both transitions. Returns { result, record }.
 */
export async function withRulesVariant({ realRules, noaccessEmail, idToken, log = console.log }, fn) {
  const record = { before: null, load: null, during: null, restore: null, after: null, restored: false };
  record.before = await probeRules({ noaccessEmail, idToken });
  const variant = buildVariant(realRules);
  record.load = await putEmulatorRules(variant, { log });
  // Rules apply within a moment; probe a few times before giving up.
  for (let i = 0; i < 6; i++) {
    record.during = await probeRules({ noaccessEmail, idToken });
    if (record.during.rules === 'variant') break;
    await new Promise((r) => setTimeout(r, 500));
  }
  let result;
  let error = null;
  try {
    if (record.during.rules !== 'variant') {
      throw new Error(`rules-variant: not in effect after the PUT (probe ${record.during.status}); ` +
        'the endpoint shape needs correcting');
    }
    result = await fn();
  } catch (e) {
    error = e;
  } finally {
    record.restore = await putEmulatorRules(realRules, { log });
    for (let i = 0; i < 6; i++) {
      record.after = await probeRules({ noaccessEmail, idToken });
      if (record.after.rules === 'real') break;
      await new Promise((r) => setTimeout(r, 500));
    }
    record.restored = record.after?.rules === 'real';
    log(`  rules: before=${record.before.rules} during=${record.during?.rules} after=${record.after?.rules}`);
  }
  if (error) { error.rulesRecord = record; throw error; }
  return { result, record };
}
