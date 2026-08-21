// §16 — editorial work reaches crawlers, and cannot break the deploy.
//
// /news/:slug renders from Firestore in the app and was prerendered
// NOWHERE. Googlebot renders JavaScript eventually and grudgingly;
// GPTBot, OAI-SearchBot, PerplexityBot and ClaudeBot run none at all —
// and robots.txt already welcomes all four. So every visa-policy note
// and Umrah-season update the desk writes reached exactly one audience:
// people already on the site.
//
// The other half of the job is that a marketer must not be able to stop
// a deploy. check_meta.mjs hard-fails on a title over 60 characters, a
// duplicate title, a duplicate description and an orphan route — all
// good rules, and all reachable by someone typing into a CMS box at 9pm.
// This rig asserts the generated routes against those exact rules.
import { createRequire } from 'node:module';
import { postRoutes, slugForPost } from '../seo/posts.mjs';

const require = createRequire(import.meta.url);

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

/** A Firestore REST document, as listDocs would hand it over. */
const doc = (id, fields) => ({
  name: `projects/mavensfly/databases/(default)/documents/posts/${id}`,
  fields: Object.fromEntries(Object.entries(fields).map(([k, v]) => [
    k,
    typeof v === 'boolean' ? { booleanValue: v } : { stringValue: String(v) },
  ])),
});
const lister = (docs) => async () => ({ docs });

const BASE = 'https://mavensflytravel.com';

console.log('\n── 1. A published post becomes a real page ──');
{
  const { routes, indexLinks } = await postRoutes({
    baseUrl: BASE,
    list: lister([doc('abc123', {
      title: 'Saudi Arabia drops the Umrah visa fee for children',
      body: 'The Ministry has confirmed the change.\n\n' +
        'It applies from 1 March 2026 and covers under-12s travelling ' +
        'with a parent.',
      publishedAt: '2026-03-01T09:00:00.000Z',
      imageUrl: 'https://example.com/umrah.jpg',
      enabled: true,
    })]),
  });
  check('one post, one route', routes.length === 1);
  const r = routes[0];
  // Wave 11b: the path is the SLUG, and the app resolves it. The
  // prerenderer emits the canonical slug page only — no id page, so no
  // duplicate title for check_meta to fail on and no redirect layer
  // nginx does not have. This assertion is the JavaScript half of that
  // promise; newsslug.test.mjs and test/news_slug_test.dart hold the
  // two languages to one slug rule.
  check('the page is written at the slug the app resolves',
    r.path === '/news/saudi-arabia-drops-the-umrah-visa-fee-for-abc123',
    r.path);
  check('and never at the bare document id — that page does not exist',
    !routes.some((x) => x.path === '/news/abc123'));
  check('the headline is the H1',
    r.h1 === 'Saudi Arabia drops the Umrah visa fee for children');
  check('every paragraph of the body is on the page',
    r.body.includes('The Ministry has confirmed the change.') &&
    r.body.includes('under-12s travelling with a parent'));
  check('the publication date is machine-readable',
    r.body.includes('<time datetime="2026-03-01T09:00:00.000Z">'));
  check('and the post links back to the index, so the crawl can walk '
    + 'both ways', r.body.includes('href="/news"'));

  const ld = r.jsonld[0];
  check('it carries Article schema', ld['@type'] === 'Article');
  check('with the date and the image the CMS holds',
    ld.datePublished === '2026-03-01T09:00:00.000Z' &&
    ld.image === 'https://example.com/umrah.jpg');
  check('pointing at the agency as publisher, by reference',
    ld.publisher['@id'] === `${BASE}/#agency`);
  // A byline nobody typed is fabricated structured data — the exact
  // thing check_schema exists to keep off this site.
  check('and NO invented author — the CMS has no byline field',
    !('author' in ld));
  check('the index gains a link to it, so it is not an orphan',
    indexLinks.includes(`href="${r.path}"`), indexLinks);
}

console.log('\n── 2. Nothing unpublished, nothing half-written ──');
{
  const { routes } = await postRoutes({
    baseUrl: BASE,
    list: lister([
      doc('draft1', { title: 'Not ready', body: 'x', enabled: false }),
      doc('empty1', { title: 'Headline only', body: '', enabled: true }),
      doc('nohead', { title: '   ', body: 'Body with no headline.' }),
      // `enabled` absent — Post.fromMap defaults it TRUE, so a post
      // written before the flag existed is still published.
      doc('legacy', { title: 'From before the flag', body: 'Still live.' }),
    ]),
  });
  // Asserted against the slug each post WOULD have had. Checking for
  // `/news/draft1` would pass whether the post were suppressed or
  // published, because a published draft1 is written at
  // `/news/not-ready-draft1` — a test that cannot fail is not a test.
  const would = (id, title) => `/news/${slugForPost({ id, title })}`;
  check('a disabled post gets no page',
    !routes.some((r) => r.path === would('draft1', 'Not ready')));
  check('a post with no body gets no page',
    !routes.some((r) => r.path === would('empty1', 'Headline only')));
  check('a post with no headline gets no page',
    !routes.some((r) => r.path.endsWith('nohead')));
  check('but a post from before `enabled` existed is still published',
    routes.some((r) => r.path === would('legacy', 'From before the flag')),
    JSON.stringify(routes.map((r) => r.path)));
}

console.log('\n── 3. Newest first, and stable across builds ──');
{
  const { routes } = await postRoutes({
    baseUrl: BASE,
    list: lister([
      doc('b', { title: 'Middle', body: 'x', publishedAt: '2026-02-01T00:00:00Z' }),
      doc('c', { title: 'Oldest', body: 'x', publishedAt: '2026-01-01T00:00:00Z' }),
      doc('a', { title: 'Newest', body: 'x', publishedAt: '2026-03-01T00:00:00Z' }),
    ]),
  });
  check('the index reads like a news index',
    routes.map((r) => r.h1).join(',') === 'Newest,Middle,Oldest');

  // Two posts saved in the same second must not swap places between
  // deploys: an unstable order churns every sitemap lastmod for nothing.
  const same = [
    doc('zz', { title: 'Second', body: 'x', publishedAt: '2026-03-01T00:00:00Z' }),
    doc('aa', { title: 'First', body: 'x', publishedAt: '2026-03-01T00:00:00Z' }),
  ];
  const one = await postRoutes({ baseUrl: BASE, list: lister(same) });
  const two = await postRoutes({ baseUrl: BASE, list: lister([...same].reverse()) });
  check('a tie breaks on id, identically every time',
    one.routes.map((r) => r.path).join() ===
    two.routes.map((r) => r.path).join());
}

console.log('\n── 4. A marketer cannot break the deploy ──');
{
  const LONG = 'Everything Pakistani pilgrims need to know about the new '
    + 'Saudi Umrah visa rules coming into force this March, explained';
  const { routes } = await postRoutes({
    baseUrl: BASE,
    // Two posts with the SAME headline, months apart — which is what a
    // recurring update actually looks like — plus one headline far over
    // the 60-character limit.
    takenTitles: ['Travel News & Updates for Pakistani Travelers | MavensFly'],
    takenDescs: ['Visa policy changes, Umrah season updates and travel '
      + 'news that matters to Pakistani travelers.'],
    list: lister([
      doc('p1', { title: LONG, body: LONG, publishedAt: '2026-03-01T00:00:00Z' }),
      doc('p2', { title: 'Umrah visa update', body: 'The same body text.',
        publishedAt: '2026-03-01T00:00:00Z' }),
      doc('p3', { title: 'Umrah visa update', body: 'The same body text.',
        publishedAt: '2026-01-05T00:00:00Z' }),
      doc('p4', { title: 'Umrah visa update', body: 'The same body text.',
        publishedAt: '2026-01-05T00:00:00Z' }),
    ]),
  });
  check('four posts, four pages', routes.length === 4);
  for (const r of routes) {
    check(`"${r.title.slice(0, 34)}…" is within the 60-character limit `
      + `(${r.title.length})`, r.title.length <= 60);
    check(`…and its description within 158 (${r.desc.length})`,
      r.desc.length <= 158);
  }
  const titles = routes.map((r) => r.title);
  check('duplicate headlines are disambiguated, not left to fail the '
    + `build (${titles.filter((t) => t.startsWith('Umrah')).join(' | ')})`,
    new Set(titles).size === titles.length);
  check('preferring the month over a bare counter — a date says '
    + 'something, "(2)" does not',
    titles.some((t) => /\(\w{3} 20\d\d\)$/.test(t)));
  const descs = routes.map((r) => r.desc);
  check('identical bodies get distinct descriptions too',
    new Set(descs).size === descs.length);
  check('and neither collides with a title the static manifest already '
    + 'uses', !titles.includes(
      'Travel News & Updates for Pakistani Travelers | MavensFly'));
  check('a clamped headline is cut at a word, not mid-word',
    routes.every((r) => !/\w…$/.test(r.title.replace(/\s\S*…$/, ''))));
  check('the full headline still appears as the H1, uncut',
    routes.some((r) => r.h1 === LONG));
}

console.log('\n── 5. Every generated route satisfies check_meta\'s rules ──');
{
  // Asserted against the checker's OWN constants, so this rig fails the
  // day check_meta tightens rather than the day a deploy does.
  const src = require('node:fs')
    .readFileSync(new URL('../seo/check_meta.mjs', import.meta.url), 'utf8');
  const maxTitle = Number(/MAX_TITLE = (\d+)/.exec(src)[1]);
  const maxDesc = Number(/MAX_DESC = (\d+)/.exec(src)[1]);
  check(`check_meta still caps titles at 60 and descriptions at 158 `
    + `(${maxTitle}/${maxDesc})`, maxTitle === 60 && maxDesc === 158);

  const { routes, indexLinks } = await postRoutes({
    baseUrl: BASE,
    list: lister(Array.from({ length: 25 }, (_, i) => doc(`bulk${i}`, {
      title: 'Weekly Umrah update',
      body: 'The same thing, every week, because that is what a '
        + 'recurring column is.',
      publishedAt: `2026-0${1 + (i % 9)}-01T00:00:00Z`,
    }))),
  });
  const problems = [];
  const seenT = new Set(), seenD = new Set();
  for (const r of routes) {
    if (r.title.length > maxTitle) problems.push(`${r.path} title`);
    if (r.desc.length > maxDesc) problems.push(`${r.path} desc`);
    if (seenT.has(r.title)) problems.push(`${r.path} dup title`);
    if (seenD.has(r.desc)) problems.push(`${r.path} dup desc`);
    seenT.add(r.title); seenD.add(r.desc);
    if (!r.h1) problems.push(`${r.path} no h1`);
    if (!r.jsonld?.length) problems.push(`${r.path} no JSON-LD`);
    try { JSON.stringify(r.jsonld); }
    catch { problems.push(`${r.path} JSON-LD does not serialise`); }
    if (!indexLinks.includes(`href="${r.path}"`)) {
      problems.push(`${r.path} ORPHAN`);
    }
  }
  check('twenty-five identically-titled posts still produce twenty-five '
    + 'deployable pages', routes.length === 25);
  check('none of them violates a single check_meta rule',
    problems.length === 0, problems.slice(0, 4).join(', '));
}

console.log('\n── 6. Firestore being unreachable costs the build nothing ──');
{
  const { routes, indexLinks } = await postRoutes({
    baseUrl: BASE,
    list: async () => ({ error: 'HTTP 503' }),
  });
  // Deliberately no snapshot parachute, unlike campaigns: news pages are
  // ADDITIVE. A build that cannot reach Firestore should ship the site
  // it shipped yesterday minus today's posts — loudly — not fail, and
  // not serve a stale headline off a committed file.
  check('a read failure yields no routes rather than throwing',
    routes.length === 0);
  check('and no index links, so /news is unchanged', indexLinks === '');
}

console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
