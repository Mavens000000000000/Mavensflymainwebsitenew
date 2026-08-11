/**
 * The advert and the product must be the same thing.
 *
 * Packages are declared twice, and they have to be: `sample_data.dart` is
 * what the Flutter app renders on the package page, and `routes.mjs`
 * builds the prerendered HTML — the title, the meta description and the
 * JSON-LD — that Google indexes. One is Dart, one is JavaScript, and
 * nothing has ever compared them.
 *
 * ── WHAT THAT COST ─────────────────────────────────────────────────────
 *
 * Two of the ten had drifted, and not by rounding:
 *
 *   baku-tour           advertised PKR 185,000 for 6 days with daily
 *                       breakfast. The page sells 5 days at PKR 240,000
 *                       with meals excluded. A customer arriving from
 *                       Google found the price 30% higher than the result
 *                       they clicked.
 *
 *   4-countries-tour    advertised as a "4 Countries EUROPE Tour", 12
 *                       days, PKR 565,000. The package is Sri Lanka,
 *                       Thailand, Indonesia and Malaysia — 9 nights, PKR
 *                       475,000. Google was indexing a Europe tour the
 *                       agency does not sell, on one of the highest-intent
 *                       searches there is, to an audience who would then
 *                       be shown Southeast Asia.
 *
 * Neither is a bug a human review catches: the two files are never open
 * at the same time, and each is internally consistent.
 *
 *   node tool/build/check_package_consistency.mjs
 *
 * Exits non-zero on any disagreement.
 */
import { readFileSync } from 'node:fs';

const DART = 'lib/data/sample_data.dart';
const SEO = 'tool/seo/routes.mjs';

/** Packages as the app renders them. */
function fromDart(src) {
  const out = new Map();
  // Each entry opens with `id: '…'` and carries title/pricePkr/nights
  // before the next one starts.
  const blocks = src.split(/\n\s*id:\s*'/).slice(1);
  for (const block of blocks) {
    const id = block.slice(0, block.indexOf("'"));
    const title = /title:\s*'((?:[^'\\]|\\.)*)'/.exec(block);
    const price = /pricePkr:\s*(\d+)/.exec(block);
    const nights = /nights:\s*(\d+)/.exec(block);
    if (!price || !nights) continue;
    out.set(id, {
      title: title ? title[1].replace(/\\'/g, "'") : '',
      price: Number(price[1]),
      nights: Number(nights[1]),
    });
  }
  return out;
}

/** Packages as Google is told about them. */
function fromSeo(src) {
  const out = new Map();
  const re =
    /id:\s*'([^']+)',\s*title:\s*'((?:[^'\\]|\\.)*)',\s*days:\s*(\d+),\s*nights:\s*(\d+),\s*price:\s*(\d+)/g;
  let m;
  while ((m = re.exec(src))) {
    out.set(m[1], {
      title: m[2].replace(/\\'/g, "'"),
      days: Number(m[3]),
      nights: Number(m[4]),
      price: Number(m[5]),
    });
  }
  return out;
}

const app = fromDart(readFileSync(DART, 'utf8'));
const seo = fromSeo(readFileSync(SEO, 'utf8'));

const problems = [];
const notes = [];
if (seo.size === 0) {
  // A parser that silently matches nothing would pass forever. Louder to
  // fail here than to report "0 packages, all consistent".
  problems.push(`parsed no packages out of ${SEO} — the format changed`);
}
if (app.size === 0) {
  problems.push(`parsed no packages out of ${DART} — the format changed`);
}

for (const [id, s] of seo) {
  const a = app.get(id);
  if (!a) {
    // NOT fatal, and the distinction matters. `sample_data.dart` is a
    // FALLBACK — packagesProvider serves it only while the live
    // `packages` collection is empty — so the real catalogue lives in
    // Firestore, which nothing here can read. A package prerendered for
    // Google and absent from Firestore lands the visitor on an empty
    // page, but this script cannot tell that from a package the team
    // added in the admin and never added to the seed.
    notes.push(
      `${id}: prerendered for Google, not in ${DART} — check it exists ` +
        `in the live packages collection`
    );
    continue;
  }
  if (a.price !== s.price) {
    problems.push(
      `${id}: price — app says PKR ${a.price.toLocaleString()}, ` +
        `Google is told PKR ${s.price.toLocaleString()}`
    );
  }
  if (a.nights !== s.nights) {
    problems.push(
      `${id}: nights — app says ${a.nights}, Google is told ${s.nights}`
    );
  }
  // Every entry in the SEO file follows days = nights + 1. A stray value
  // makes the title say a different holiday length than the page.
  if (s.days !== s.nights + 1) {
    problems.push(`${id}: ${SEO} says ${s.days} days for ${s.nights} nights`);
  }
  // Titles are allowed to differ in wording — the SEO one carries extra
  // keywords — but not in SUBJECT. "4 Countries Europe Tour" against
  // "4 Countries Tour" is how a Southeast Asia holiday was advertised as
  // a European one. So: the app's title must appear in the SEO title.
  if (!s.title.toLowerCase().includes(a.title.toLowerCase())) {
    problems.push(
      `${id}: title — app calls it "${a.title}", Google is told ` +
        `"${s.title}"`
    );
  }
}

if (notes.length) {
  console.warn('Worth a look (not failures):\n');
  for (const n of notes) console.warn(`  · ${n}`);
  console.warn('');
}

if (problems.length) {
  console.error('Package data disagrees between the app and the SEO layer:\n');
  for (const p of problems) console.error(`  ✗ ${p}`);
  console.error(
    `\nThe page a customer lands on is the product. Fix ${SEO} (and the ` +
      `matching entry in lib/core/seo/page_titles.dart) to match ` +
      `${DART}, unless the app data is the stale one.`
  );
  process.exit(1);
}

console.log(
  `✓ ${seo.size} packages checked, ${seo.size - notes.length} matched ` +
    `against ${DART}, no disagreements`
);
