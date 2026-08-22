// Publishing a second campaign must not break the deploy.
//
// check_meta hard-fails the entire build on a duplicate <title> or a
// duplicate meta description. The admin's Duplicate action copies a
// campaign's `seo` map VERBATIM — so duplicate, publish, and every
// deploy after that fails, with the cause in a CI log nobody on the
// marketing side reads. The news prerenderer has had this defence
// since news posts shipped; campaigns had none.
//
// Same rule as check_meta enforces, asserted here against the values
// the prerenderer actually emits.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { promoRoutes } from '../seo/promo.mjs';

const MAX_TITLE = 60;   // check_meta's own limits, restated on purpose:
const MAX_DESC = 158;   // a test that imports the value under test
                        // cannot catch that value being wrong.

/** A marketingPages document as the REST reader hands it over. */
function doc(fields) {
  const enc = (v) => {
    if (typeof v === 'string') return { stringValue: v };
    if (typeof v === 'boolean') return { booleanValue: v };
    if (typeof v === 'number') return { integerValue: String(v) };
    if (Array.isArray(v)) {
      return { arrayValue: { values: v.map(enc) } };
    }
    return { mapValue: { fields: Object.fromEntries(
      Object.entries(v).map(([k, x]) => [k, enc(x)])) } };
  };
  return { fields: Object.fromEntries(
    Object.entries(fields).map(([k, v]) => [k, enc(v)])) };
}

/** A fake reader over {slug: doc}. `_index` is synthesised. */
function reader(pages) {
  return async (slug) => {
    if (slug === '_index') {
      return { doc: doc({ slugs: Object.keys(pages) }) };
    }
    if (!pages[slug]) return { missing: true };
    return { doc: pages[slug] };
  };
}

const published = (over = {}) => doc({
  status: 'published',
  internalName: 'Umrah Deals',
  campaign: { heroTitle: 'Umrah Deals', heroSubtitle: 'Fly this winter.' },
  seo: { noindex: true },
  ...over,
});

test('two campaigns cloned from one produce two DISTINCT heads', async () => {
  // The exact Duplicate scenario: same internalName, same campaign
  // block, same seo map, different slug.
  const routes = await promoRoutes({
    get: reader({
      'umrah-deals': published(),
      'umrah-deals-2': published(),
    }),
  });
  const ours = routes.filter((r) => r.path !== '/promo/saudi-promo-tickets');
  assert.equal(ours.length, 2);
  assert.notEqual(ours[0].title, ours[1].title);
  assert.notEqual(ours[0].desc, ours[1].desc);
});

test('the disambiguator is the slug, not a bare counter', async () => {
  const routes = await promoRoutes({
    get: reader({
      'umrah-deals': published(),
      'ramadan-2027': published(),
    }),
  });
  const second = routes.find((r) => r.path === '/promo/ramadan-2027');
  assert.ok(second.title.includes('ramadan-2027'),
    `expected the slug in "${second.title}"`);
});

test('a campaign colliding with a STATIC page is disambiguated too',
  async () => {
    const routes = await promoRoutes({
      takenTitles: ['Umrah Deals | MavensFly'],
      takenDescs: ['Fly this winter.'],
      get: reader({ 'umrah-deals': published() }),
    });
    const r = routes.find((x) => x.path === '/promo/umrah-deals');
    assert.notEqual(r.title, 'Umrah Deals | MavensFly');
    assert.notEqual(r.desc, 'Fly this winter.');
  });

test('nothing it emits can fail check_meta on length', async () => {
  const long = 'Umrah packages from Lahore Karachi Islamabad and every '
    + 'other city in Pakistan with visa hotels and transport included';
  const routes = await promoRoutes({
    get: reader({
      'a-very-long-one': published({
        campaign: { heroTitle: long, heroSubtitle: long.repeat(4) },
      }),
      'a-very-long-two': published({
        campaign: { heroTitle: long, heroSubtitle: long.repeat(4) },
      }),
    }),
  });
  for (const r of routes) {
    assert.ok(r.title.length <= MAX_TITLE,
      `${r.path} title ${r.title.length}: ${r.title}`);
    assert.ok(r.desc.length <= MAX_DESC,
      `${r.path} desc ${r.desc.length}`);
  }
  const titles = routes.map((r) => r.title);
  assert.equal(new Set(titles).size, titles.length,
    'clamping two long titles to the same 60 chars must not create '
    + 'the duplicate it was meant to avoid');
});

test('a draft campaign is not prerendered at all', async () => {
  const routes = await promoRoutes({
    get: reader({ 'not-yet': published({ status: 'draft' }) }),
  });
  assert.equal(routes.filter((r) => r.path === '/promo/not-yet').length, 0);
});

test('the CMS owns the robots decision, both ways', async () => {
  const routes = await promoRoutes({
    get: reader({
      'hidden': published({ seo: { noindex: true } }),
      'listed': published({ seo: { noindex: false } }),
    }),
  });
  assert.equal(routes.find((r) => r.path === '/promo/hidden').noindex, true);
  assert.equal(routes.find((r) => r.path === '/promo/listed').noindex, false);
});

test('the fixture reaches the code — a vacuous pass would prove nothing',
  async () => {
    const routes = await promoRoutes({
      get: reader({ 'umrah-deals': published() }),
    });
    assert.ok(routes.some((r) => r.path === '/promo/umrah-deals'),
      'the fake reader was never consulted');
  });
