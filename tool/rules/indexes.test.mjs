// The composite-index checker's rules.
//
// This rig exists because check_indexes.mjs currently reports ZERO
// findings against the whole codebase, and a checker that finds nothing
// is indistinguishable from a checker that is broken. Every case below
// is a query shape Firestore treats differently, asserted directly — so
// "0 findings" stays a fact about the code rather than a fact about the
// parser.
//
// The rule that matters most is the one the first draft got backwards:
// stacking EQUALITY filters is free. Firestore serves compound equality
// queries from its automatic single-field indexes. Inequalities are
// what cost an index. Getting that wrong in the strict direction
// invents indexes nobody needs; getting it wrong in the lax direction
// ships a cron that throws FAILED_PRECONDITION in production and passes
// every emulator rig, because the emulator builds missing indexes on
// demand.
import { analyseSource, needsComposite, indexFields, filterKind,
  stripComments } from '../build/check_indexes.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** Analyse one snippet and return its single query. */
const q = (src) => analyseSource(src)[0];
const flags = (src) => {
  const found = analyseSource(src);
  return found.length ? needsComposite(found[0]) : false;
};

console.log('\n── 1. Operators are read in both dialects ──');
{
  check('Admin SDK positional ==', filterKind('"a", "==", x') === 'equality');
  check('Admin SDK positional >=', filterKind('"a", ">=", x') === 'range');
  check('Admin SDK positional in is equality-like',
    filterKind('"a", "in", x') === 'equality');
  check('Admin SDK array-contains is its own kind',
    filterKind('"a", "array-contains", x') === 'array');
  check('Flutter named isEqualTo',
    filterKind("'a', isEqualTo: x") === 'equality');
  check('Flutter named isGreaterThanOrEqualTo',
    filterKind("'a', isGreaterThanOrEqualTo: x") === 'range');
  check('Flutter named arrayContains',
    filterKind("'a', arrayContains: x") === 'array');
  // Conservative: an operator this parser cannot read must be assumed
  // to be the expensive kind, or a future dialect silently disarms it.
  check('an unreadable operator is treated as a range',
    filterKind('someArgs') === 'range');
}

console.log('\n── 2. What is free ──');
{
  check('one equality filter, no order',
    !flags(`db.collection("staff").where("enabled", "==", true).get()`));
  check('TWO equality filters — served by single-field indexes',
    !flags(`db.collection("finTxns").where("refNo", "==", r)` +
      `.where("voucher", "==", v).limit(1).get()`));
  check('three equality filters, still free',
    !flags(`db.collection("c").where("a","==",1).where("b","==",2)` +
      `.where("c","==",3).get()`));
  check('an order with no filter',
    !flags(`db.collection("activity").orderBy("at", "desc").limit(80).get()`));
  check('one range filter, no order',
    !flags(`db.collection("quoteFallback").where("dueAt", "<=", now)` +
      `.limit(50).get()`));
  check('a filter and an order on the SAME field',
    !flags(`db.collection("c").where("at", ">=", x).orderBy("at").get()`));
  check('limit and startAfter never change the answer',
    !flags(`db.collection("c").where("a","==",1).limit(5).startAfter(d).get()`));
}

console.log('\n── 3. What costs an index ──');
{
  check('equality filter + order on a DIFFERENT field',
    flags(`db.collection("c").where("enabled","==",true)` +
      `.orderBy("createdAt","desc").get()`));
  check('equality + inequality on different fields',
    flags(`db.collection("c").where("dept","==","umrah")` +
      `.where("at",">=",cutoff).get()`));
  check('two inequality fields',
    flags(`db.collection("c").where("a",">",1).where("b","<",2).get()`));
  check('two orderBy fields',
    flags(`db.collection("c").orderBy("a").orderBy("b").get()`));
  check('range filter ordered by a different field',
    flags(`db.collection("c").where("at",">=",x).orderBy("name").get()`));
  check('array-contains combined with anything',
    flags(`db.collection("c").where("tags","array-contains","x")` +
      `.where("enabled","==",true).get()`));
  check('the same rules apply to Flutter syntax',
    flags(`_db.collection('finTxns').where('dept', isEqualTo: d)` +
      `.orderBy('date', descending: true).get()`));
}

console.log('\n── 4. The declaration it prints is the one Firestore wants ──');
{
  // Equality fields first, then the inequality, then the sort. Firestore
  // rejects any other arrangement, so a message that printed them in
  // source order would be a message that does not work when pasted.
  const parsed = q(`db.collection("c").where("at",">=",x)` +
    `.where("dept","==","umrah").orderBy("at").get()`);
  check('equality fields come before the inequality',
    JSON.stringify(indexFields(parsed)) === JSON.stringify(['dept', 'at']),
    JSON.stringify(indexFields(parsed)));

  const sorted = q(`db.collection("c").where("enabled","==",true)` +
    `.orderBy("createdAt","desc").get()`);
  check('the ordered field comes last',
    JSON.stringify(indexFields(sorted)) ===
      JSON.stringify(['enabled', 'createdAt']));
  check('a field both filtered and ordered is not listed twice',
    JSON.stringify(indexFields(q(
      `db.collection("c").where("at",">=",x).orderBy("at").get()`))) ===
      JSON.stringify(['at']));
}

console.log('\n── 5. It parses code, not prose ──');
{
  // This checker's own header, and several comments in functions/,
  // contain the words .where( and .orderBy(. A checker that flagged
  // commented-out or documented queries would be switched off within a
  // week, which is a worse outcome than not having one.
  check('a line comment is not a query',
    analyseSource(`// db.collection("c").where("a","==",1).orderBy("b")\n`)
      .length === 0);
  check('a block comment is not a query',
    analyseSource(`/* db.collection("c").where("a",">",1).orderBy("b") */`)
      .length === 0);
  check('a Dart doc comment is not a query',
    analyseSource(`/// .collection('c').where('a', isEqualTo: 1).orderBy('b')`)
      .length === 0);
  check('but a real query beside a comment still counts',
    flags(`// explain\ndb.collection("c").where("a","==",1).orderBy("b").get()`));
  check('collection names inside strings survive comment stripping',
    stripComments(`x = "keep/me"; // drop`).includes('keep/me'));
}

console.log('\n── 6. The chain stops where the query does ──');
{
  // .doc() below a collection begins a NEW query; folding its
  // sub-collection's clauses into the parent would invent a composite
  // index that no query issues.
  const found = analyseSource(
    `db.collection("leads").doc(id).collection("notes")` +
    `.orderBy("at","desc").get()`);
  check('a subcollection query is attributed to the SUBcollection',
    found.length === 1 && found[0].collection === 'notes',
    found.map((f) => f.collection).join(','));
  check('and does not inherit a parent filter into a false positive',
    !needsComposite(found[0]));

  const two = analyseSource(
    `a = db.collection("x").where("p","==",1).get();\n` +
    `b = db.collection("y").orderBy("q").get();`);
  check('two separate queries are two findings', two.length === 2);
  check('and neither absorbs the other',
    two[0].orders.length === 0 && two[1].wheres.length === 0);
}

console.log('\n── 7. collectionGroup is scoped differently ──');
{
  const g = q(`db.collectionGroup("notes").where("a","==",1)` +
    `.orderBy("at").get()`);
  check('a collection-group query is marked as one', g.group === true);
  check('and is still judged by the same rules', needsComposite(g));
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
