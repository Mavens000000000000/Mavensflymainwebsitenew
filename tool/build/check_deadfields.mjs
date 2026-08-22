#!/usr/bin/env node
// A stored field that nothing reads must SAY it is not read.
//
// ── WHAT THIS CATCHES ──────────────────────────────────────────────────
//
// Five defects on one branch had the same shape: a field written to
// Firestore, serialised, round-tripped, given a docstring — and read by
// nothing. Four of them were harmless data; the fifth was
// `invoiceStatus`, whose docstring said "the panel must not chase a
// balance on a document that no longer stands" while the panel did
// exactly that, because nothing consulted the field.
//
// The dangerous version is not the unread field. It is the COMMENT
// beside it describing behaviour that was never built — and then being
// read, later, as a description of what the system does:
//
//   `groupId`        "deadlines set on the group cascade to its
//                    members". Nothing cascades anything.
//   `supplierId`     implied a vendor link; the editor captures a name.
//   `invoiceStatus`  claimed a rule the code did not apply.
//
// ── THE RULE ───────────────────────────────────────────────────────────
//
// For the Booking CRM models: a field that appears in `toMap()` and is
// referenced NOWHERE outside its own file must carry an explicit
// acknowledgement in its doc comment — the exact phrase
// `READ BY NOTHING`. That is deliberately ugly to type. It is a
// sentence the author has to mean, and it is greppable by the next
// person deciding whether to build on the field.
//
// Fix a failure one of two ways, and both are better than the status
// quo: USE the field, or admit in writing that nothing does.
//
// ── WHAT IT DELIBERATELY DOES NOT DO ───────────────────────────────────
//
// It cannot tell whether a comment is TRUE — no checker can. It only
// forces the narrow, mechanical half of the question to be answered out
// loud, which is where all five of these started.
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join } from 'node:path';

// Scoped to the models this branch introduced. Widening it to every
// model in the project would be a different change, made with the
// owner's time rather than smuggled in behind this one.
const MODELS = [
  'lib/data/models/booking_crm.dart',
  'lib/data/models/booking_spec.dart',
  'lib/features/admin/booking_documents.dart',
  'lib/features/admin/booking_providers.dart',
];

// Where a use would show up. Everything under lib/, plus the mirror,
// because a field read only by the Google Sheets projection is read.
const CONSUMERS = [
  'lib/', 'functions/', 'server/',
];

function filesUnder(dir, out = []) {
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) filesUnder(p, out);
    else if (/\.(dart|js|mjs)$/.test(name)) out.push(p);
  }
  return out;
}

const haystack = new Map();
for (const root of CONSUMERS) {
  for (const f of filesUnder(root)) haystack.set(f, readFileSync(f, 'utf8'));
}

const ACK = 'READ BY NOTHING';

/**
 * Lines that merely CARRY a field rather than reading it: the
 * constructor parameter, the map key, the parse, the copyWith. A field
 * that appears only on lines like these has been stored and never
 * consulted, which is the whole question.
 */
function isPlumbing(line, name) {
  const t = line.trim();
  return (
    // this.name = '' / this.name,
    new RegExp(`^this\\.${name}\\b`).test(t) ||
    // 'name': name,   'name': name.toUtc()...
    new RegExp(`^'${name}':`).test(t) ||
    // name: m['name'] ...  /  name: name ?? this.name,  /  name: name,
    new RegExp(`^${name}:`).test(t) ||
    // String? name,  (a copyWith parameter)
    new RegExp(`^[A-Za-z_][\\w<>?,\\s]*\\s${name},$`).test(t) ||
    // A doc comment or a plain comment mentioning it.
    t.startsWith('///') || t.startsWith('//')
  );
}
const problems = [];
let checked = 0;

for (const model of MODELS) {
  const src = readFileSync(model, 'utf8');
  const lines = src.split('\n');

  // Field names this model SERIALISES — the ones that reach Firestore
  // and therefore look, to a reader, like part of the contract.
  const stored = new Set();
  for (const m of src.matchAll(/'([A-Za-z][A-Za-z0-9]*)':\s*[A-Za-z_]/g)) {
    stored.add(m[1]);
  }

  for (let i = 0; i < lines.length; i++) {
    const decl = lines[i].match(
      /^\s{2}final\s+[\w<>?,\s]+\s+([A-Za-z][A-Za-z0-9]*);\s*$/);
    if (!decl) continue;
    const name = decl[1];
    if (!stored.has(name)) continue;
    checked++;

    // Read anywhere OUTSIDE this file?
    let used = false;
    for (const [f, text] of haystack) {
      if (f.endsWith(model)) continue;
      if (new RegExp(`\\.${name}\\b`).test(text)) { used = true; break; }
    }
    // …or inside it, by something that is not plumbing. A field the
    // model itself sorts on, or derives an answer from, is READ — the
    // first draft of this check called `uploadedAt` dead because
    // `docSlots` sorts by it two hundred lines below the declaration.
    // A guard that cries wolf is a guard somebody switches off.
    if (!used) {
      for (let j = 0; j < lines.length; j++) {
        if (j === i) continue;
        const line = lines[j];
        if (!new RegExp(`\\b${name}\\b`).test(line)) continue;
        if (isPlumbing(line, name)) continue;
        used = true;
        break;
      }
    }
    if (used) continue;

    // The doc comment immediately above the declaration.
    let doc = '';
    for (let j = i - 1; j >= 0 && /^\s*(\/\/\/|\/\/)/.test(lines[j]); j--) {
      doc = `${lines[j]}\n${doc}`;
    }
    if (doc.includes(ACK)) continue;
    problems.push({ model, line: i + 1, name });
  }
}

if (problems.length) {
  console.error('\ndead-field check FAILED — stored, read by nothing, and '
    + 'not admitting it:\n');
  for (const p of problems) {
    console.error(`  ${p.model}:${p.line}  ${p.name}`);
  }
  console.error(`\nEither USE the field, or write "${ACK}" into its doc `
    + 'comment along with why it is kept. A comment that describes an\n'
    + 'intention reads, later, as a description of the system.');
  process.exit(1);
}

console.log(`dead-field check: ${checked} stored field(s) across `
  + `${MODELS.length} models`);
console.log('  every one is either read somewhere or says it is not');
