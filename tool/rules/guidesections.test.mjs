// Guide sections reach crawlers — Dart/Node parity guard.
//
// ── WHY THIS EXISTS ──────────────────────────────────────────────────────
//
// The full text of every guide lives in Dart
// (lib/data/content/guides_data.dart — GuideSection heading + body) while
// the prerender is Node (tool/seo/routes.mjs). The prerender cannot read
// Dart, so the sections are mirrored into routes.mjs as a `sections`
// array on each guide entry and rendered as H2 + paragraph. A mirror
// that nobody checks drifts: four guide TITLES already disagree between
// the two files (see §3 below), and a drifted section would publish the
// app's words on one side and stale words to crawlers on the other.
//
// So this file parses the Dart source and compares it against what the
// prerender actually emits for /guides/* — headings, bodies, the money
// link and the Article schema — rather than assuming the two agree.
// Same technique as newsslug.test.mjs: two languages describing one
// decision, compared rather than assumed.
//
// Run: node tool/rules/guidesections.test.mjs
import { readFileSync } from 'node:fs';
import { routes } from '../seo/routes.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

// The same escape routes.mjs applies to body text.
const esc = (s) => String(s ?? '')
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
  .replace(/"/g, '&quot;');

// ── Parse the Dart source ────────────────────────────────────────────────
// Dart single-quoted literals, \' the only escape in this file, adjacent
// literals concatenate ('foo ' 'bar' == 'foo bar').
function scanString(src, i) {
  let out = '';
  i++; // opening '
  while (true) {
    const c = src[i];
    if (c === '\\') { out += "'"; i += 2; }
    else if (c === "'") return [out, i + 1];
    else { out += c; i++; }
  }
}
function scanConcat(src, i) {
  let [val, j] = scanString(src, i);
  for (;;) {
    while (j < src.length && ' \t\r\n'.includes(src[j])) j++;
    if (src[j] === "'") { const [more, k] = scanString(src, j); val += more; j = k; }
    else return [val, j];
  }
}

const dart = readFileSync(
  new URL('../../lib/data/content/guides_data.dart', import.meta.url), 'utf8');
const guides = [];
{
  const reGuide = /Guide\(\s*slug:\s*'/g;
  let m;
  while ((m = reGuide.exec(dart)) !== null) {
    const [slug, i1] = scanString(dart, m.index + m[0].length - 1);
    const iTitle = dart.indexOf('title:', i1);
    const [title, i2] = scanConcat(dart, dart.indexOf("'", iTitle));
    const iSec = dart.indexOf('sections: [', i2);
    const sections = [];
    let p = iSec + 'sections: ['.length;
    for (;;) {
      const g = /GuideSection\(\s*'/.exec(dart.slice(p));
      const close = dart.indexOf('],', p);
      if (!g || (close !== -1 && p + g.index > close)) break;
      const [h, p2] = scanConcat(dart, p + g.index + g[0].length - 1);
      const c = dart.indexOf("'", dart.indexOf(',', p2));
      const [b, p3] = scanConcat(dart, c);
      sections.push([h, b]);
      p = p3;
    }
    guides.push({ slug, title, sections });
  }
}

console.log('\n── 1. The Dart source parses to the guides we expect ──');
check('26 guides in guides_data.dart', guides.length === 26, String(guides.length));
const totalSections = guides.reduce((n, g) => n + g.sections.length, 0);
check('100 GuideSections in total', totalSections === 100, String(totalSections));
check('every guide has 3+ sections',
  guides.every((g) => g.sections.length >= 3),
  guides.filter((g) => g.sections.length < 3).map((g) => g.slug).join(', '));

console.log('\n── 2. Every section reaches the prerendered page ──');
const byPath = new Map(routes.map((r) => [r.path, r]));
let missing = 0;
for (const g of guides) {
  const r = byPath.get(`/guides/${g.slug}`);
  if (!r) { check(`route /guides/${g.slug} exists`, false); missing++; continue; }
  for (const [h, b] of g.sections) {
    if (!r.body.includes(`<h2>${esc(h)}</h2><p>${esc(b)}</p>`)) {
      check(`/guides/${g.slug} renders section "${h}"`, false);
      missing++;
    }
  }
  // Summary stays the intro paragraph; the read-more + money links stay.
  if (!r.body.includes('<p>Read more guides in our <a href="/guides">guide library</a>')) {
    check(`/guides/${g.slug} keeps the read-more line`, false); missing++;
  }
}
check('all 100 sections render as H2 + paragraph, verbatim', missing === 0,
  `${missing} missing`);
check('money links kept verbatim (12 guides, exact anchor)',
  Object.entries({
    'ihram-guide': ['/umrah-packages', 'Umrah packages from Pakistan'],
    'nusuk-app-guide': ['/umrah-packages', 'book a Rawdah visit through Nusuk'],
    'rawdah-permit': ['/umrah-packages', 'book a Rawdah visit through Nusuk'],
    'umrah-packing-checklist': ['/umrah-packages', 'What should I pack for Umrah?'],
    'ziyarat-makkah': ['/umrah-packages', 'Is Ziyarat included in every package?'],
    'ziyarat-madinah': ['/umrah-packages', 'Is Ziyarat included in every package?'],
    'money-and-payments-in-saudi': ['/umrah-packages', 'Umrah packages from Pakistan'],
    'staying-connected-in-saudi': ['/umrah-packages', 'Umrah packages from Pakistan'],
    'how-to-perform-umrah': ['/umrah-packages', 'Umrah packages from Pakistan'],
    'umrah-in-ramadan': ['/umrah-packages', 'Ramadan Umrah packages'],
    'umrah-with-family': ['/umrah-packages', 'family Umrah packages'],
    'umrah-visa-requirements-pakistan': ['/umrah-visa-assistance', 'Umrah visa assistance'],
  }).every(([s, [href, anchor]]) =>
    byPath.get(`/guides/${s}`)?.body.includes(`<a href="${href}">${anchor}</a>`)));

console.log('\n── 3. Titles: the known drift, recorded not hidden ──');
 // Four guides carry a different title in Dart than in the prerender.
 // The prerender title is what crawlers see and is deliberately NOT
 // changed by this fix; the drift is asserted here so the next edit to
 // either file cannot silently widen it to a fifth.
const KNOWN_TITLE_DRIFT = {
  'umrah-with-family': 'Umrah with Family & Children',
  'best-time-for-umrah': 'Best Time for Umrah: Season by Season',
  'halal-travel-tips': 'Halal Travel: Eating & Praying Abroad',
  'travel-insurance-why': 'Travel Insurance: What It Covers & Why It Matters',
};
const drift = guides.filter((g) => byPath.get(`/guides/${g.slug}`)?.h1 !== g.title);
check('title drift is exactly the 4 known guides, no more',
  drift.length === 4 &&
  drift.every((g) => KNOWN_TITLE_DRIFT[g.slug] === g.title),
  drift.map((g) => g.slug).join(', '));

console.log('\n── 4. Article schema ──');
for (const g of guides.slice(0, 3)) {
  const r = byPath.get(`/guides/${g.slug}`);
  const art = r.jsonld.find((j) => j['@type'] === 'Article');
  check(`/guides/${g.slug} datePublished stays 2026-07-04`,
    art?.datePublished === '2026-07-04', String(art?.datePublished));
  check(`/guides/${g.slug} dateModified present`,
    typeof art?.dateModified === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(art.dateModified),
    String(art?.dateModified));
}
check('all 26 guides carry datePublished 2026-07-04 (unchanged)',
  guides.every((g) => byPath.get(`/guides/${g.slug}`)?.jsonld
    .find((j) => j['@type'] === 'Article')?.datePublished === '2026-07-04'));

console.log('\n── 5. Visa price block ──');
{
  const v = byPath.get('/umrah-visa-assistance');
  const fee = 'Included in our Umrah packages; standalone visa PKR 32,000 (14 days) / PKR 38,000 (30 days) / PKR 55,000 (90 days) incl. MavensFly service fee (indicative — confirmed before filing)';
  check('visa page renders the live tiered fee verbatim', v.body.includes(esc(fee)));
  check('fee block sits before Requirements',
    v.body.indexOf('Standalone Umrah visa processing') < v.body.indexOf('<h2>Requirements</h2>') &&
    v.body.indexOf('Standalone Umrah visa processing') > 0);
  check('included-in-every-package line present',
    v.body.includes('Yes — every MavensFly Umrah package includes visa processing.'));
  check('payment is bank transfer or office cash only',
    v.body.includes('Pay by bank transfer with receipt upload (verified within hours) or cash at our Lahore office.'));
  check('no online card payment wording anywhere on the page',
    !v.body.includes('online card payment') && !v.body.includes('online payment'));
  check('no 4th FAQ added (validity date does not exist)',
    (v.body.match(/How much does a standalone Umrah visa cost/g) || []).length === 0);
  // Corrected 17 Nov 2026: this check used to assert the old polio-only
  // wording ("(as applicable)", no ACWY). Since 16 Nov the page states both
  // jabs (Saudi MOH Umrah 1447H: ACWY for every traveller, polio for
  // travellers from Pakistan), so the check asserts the corrected sentence
  // and that the old phrase is gone.
  check('both jabs stated as the visa page states them: ACWY required, polio required for Pakistanis',
    v.body.includes('Meningococcal ACWY vaccination is required at least ten days before arrival, and travellers from Pakistan must also show a polio vaccination certificate') &&
    !v.body.includes('Polio vaccination certificate (as applicable)'));
}

console.log(`\nguidesections: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
