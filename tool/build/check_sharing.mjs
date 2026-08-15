#!/usr/bin/env node
/**
 * No string this system shows a human may TELL them to publish a sheet.
 *
 * ── WHY ────────────────────────────────────────────────────────────────
 *
 * The vendor edit dialog's helper text read:
 *
 *     Share the sheet as "Anyone with link can view"
 *
 * Following it published a Google Sheet full of supplier rates to the
 * open internet. That is the whole security model inverted by one line
 * of helper copy: gateway-managed vendor sheets are Restricted, each
 * vendor gets per-email Editor access, and quotes come back through the
 * server-side pull. Nothing needs to be public, ever.
 *
 * The copy was removed once and came back, because it is the obvious
 * thing to write when you are thinking about "how does the app read this
 * sheet?" rather than "who else can read this sheet?". So it is a build
 * failure now.
 *
 * ── WHY A NEGATION IS ALLOWED ──────────────────────────────────────────
 *
 * The replacement copy has to name the setting in order to warn about
 * it — "Never set it to 'Anyone with the link'" is the sentence that
 * prevents the mistake, and a checker that banned the words outright
 * would ban the warning along with the instruction. So the rule is not
 * "never say this phrase"; it is "never say it as ADVICE". A negation
 * within the preceding stretch of the same string makes it a warning.
 *
 * ── WHY ONLY STRING LITERALS ───────────────────────────────────────────
 *
 * Comments explaining why the phrase is forbidden are the institutional
 * memory that stops it being re-added on purpose — flagging them would
 * pressure someone into deleting the explanation. Only what can reach a
 * screen is checked, so comments are stripped first.
 */

import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import { stripComments } from './check_indexes.mjs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
// Everything that can produce text a human reads: the app, the API, the
// shared logic, and the Apps Script that writes the vendor's own sheet.
const SOURCES = ['lib', 'server', 'functions', 'tool/sheets'];
const SKIP_DIRS = new Set(['node_modules', '.git', 'build', '.dart_tool']);
const EXTS = ['.dart', '.js', '.gs', '.mjs'];

/** The phrase, in the spellings that have actually appeared. */
const BANNED = /anyone\s+with\s+(?:the\s+)?link/i;
/** A negation anywhere in the ~90 characters before it makes it a warning. */
const NEGATED = /\b(never|not|don't|do not|no longer|avoid|without)\b/i;
const LOOKBACK = 90;

function walk(dir, out = []) {
  let entries;
  try { entries = readdirSync(dir); } catch { return out; }
  for (const name of entries) {
    if (SKIP_DIRS.has(name)) continue;
    const p = join(dir, name);
    const st = statSync(p);
    if (st.isDirectory()) walk(p, out);
    else if (EXTS.some((e) => name.endsWith(e))) out.push(p);
  }
  return out;
}

/**
 * Join adjacent string literals before matching.
 *
 * Dart concatenates neighbouring literals implicitly, and the formatter
 * wraps long copy — so the banned sentence routinely exists in the
 * source as
 *
 *     'Share the sheet as anyone with '
 *     'the link can view'
 *
 * with a quote, a newline and an indent sitting in the middle of the
 * phrase. A checker that only matched the unbroken string would be
 * defeated by `dart format`, which is not a threat model so much as a
 * Tuesday. The same collapse covers JS `'a' + 'b'`.
 */
function joinLiterals(code) {
  return code
    .replace(/['"]\s*\+?\s*['"]/g, '')
    // Escape sequences are whitespace in the RENDERED string, and they
    // must be whitespace here too. `'…pull.\n\nNever make…'` leaves the
    // literal characters backslash-n hard against the N, so "nNever"
    // has no word boundary and `\bnever\b` misses the negation that
    // makes the sentence a warning. This cost one false positive on a
    // paragraph that was already correct.
    .replace(/\\[nrt]/g, ' ');
}

/** Every offending occurrence in one source string. */
export function findSharingAdvice(src) {
  const code = joinLiterals(stripComments(src));
  const hits = [];
  const re = new RegExp(BANNED.source, 'gi');
  let m;
  while ((m = re.exec(code))) {
    const before = code.slice(Math.max(0, m.index - LOOKBACK), m.index);
    if (NEGATED.test(before)) continue;
    hits.push({
      line: code.slice(0, m.index).split('\n').length,
      text: code.slice(Math.max(0, m.index - 60), m.index + 40)
        .replace(/\s+/g, ' ').trim(),
    });
  }
  return hits;
}

const invokedDirectly = process.argv[1] &&
  process.argv[1].endsWith('check_sharing.mjs');
if (invokedDirectly) {
  const files = SOURCES.flatMap((d) => walk(join(ROOT, d)));
  const failures = [];
  for (const f of files) {
    for (const hit of findSharingAdvice(readFileSync(f, 'utf8'))) {
      failures.push({ file: relative(ROOT, f), ...hit });
    }
  }

  if (failures.length) {
    console.error('sharing: FAIL — copy that tells a human to publish a ' +
      'sheet:\n');
    for (const f of failures) {
      console.error(`  ${f.file}:${f.line}\n    …${f.text}…`);
    }
    console.error('\nGateway-managed vendor sheets are RESTRICTED. Each ' +
      'vendor gets per-email\nEditor access and quotes come back through ' +
      'the server pull — nothing needs\nto be public. Following this ' +
      'advice once published supplier rates to the\nopen internet.\n\n' +
      'To WARN about the setting, phrase it as a negation ' +
      '("Never set it to …").');
    process.exit(1);
  }

  console.log(`sharing: ok — ${files.length} files, no copy advises ` +
    'publishing a sheet');
}
