// An override reaches the page, and a bad one cannot stop a deploy.
//
// The console's old SEO tab wrote settings/seo, said "Saved — live now",
// and was read by nothing. Wave 6 deleted it. This is the replacement,
// and the thing that makes it a replacement rather than a second placebo
// is that the value lands in the rendered <title>.
//
// The other half is that check_meta.mjs hard-fails the build on a title
// over 60 characters and on duplicate titles or descriptions — all of
// them reachable by someone typing into a CMS box at 9pm, now on pages
// that are already ranking. So every rejection path is asserted here,
// not just the happy one.
import { applyOverrides, clampTitle, fetchOverrides, idOfPath, pathOfId }
  from '../seo/overrides.mjs';

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};
const eq = (name, got, want) =>
  check(name, JSON.stringify(got) === JSON.stringify(want),
    `got ${JSON.stringify(got)} want ${JSON.stringify(want)}`);

// ── A path survives the round trip through a document id ───────────────

eq('the home route is a readable id', idOfPath('/'), 'home');
eq('and comes back', pathOfId('home'), '/');
eq('a nested path flattens', idOfPath('/umrah-packages'),
  'umrah-packages');
eq('and comes back', pathOfId('umrah-packages'), '/umrah-packages');
eq('two segments too', idOfPath('/news/abc123'), 'news_abc123');
eq('and back', pathOfId('news_abc123'), '/news/abc123');

// ── The clamp cuts at a word, not mid-word ─────────────────────────────

check('a short title is untouched',
  clampTitle('Umrah Packages from Lahore') ===
    'Umrah Packages from Lahore');
const long = clampTitle(
  'Umrah Packages from Lahore with Visa Hotel and Transport Included '
  + 'for Families');
check('a long one is clamped to 60', long.length <= 60, `${long.length}`);
check('at a word boundary', !long.endsWith('-') && !/\s$/.test(long)
  && long.split(' ').length > 1, long);
check('and does not end mid-word',
  'Umrah Packages from Lahore with Visa Hotel and Transport Included '
    .startsWith(long), long);

// ── Applying them ──────────────────────────────────────────────────────

const routes = [
  { path: '/', title: 'Home', desc: 'Home description' },
  { path: '/umrah-packages', title: 'Umrah Packages',
    desc: 'Umrah description' },
  { path: '/visas', title: 'Visas', desc: 'Visa description' },
];

{
  const r = applyOverrides(routes, [
    { id: 'umrah-packages', title: 'Umrah Packages 2026 from Lahore',
      desc: 'Book Umrah with visa, hotel and transport.' },
  ]);
  const umrah = r.routes.find((x) => x.path === '/umrah-packages');
  check('an override reaches the title',
    umrah.title === 'Umrah Packages 2026 from Lahore');
  check('and the description',
    umrah.desc === 'Book Umrah with visa, hotel and transport.');
  eq('and is reported as applied', r.applied, ['/umrah-packages']);
  check('routes it does not name are untouched',
    r.routes.find((x) => x.path === '/visas').title === 'Visas');
  check('the input is not mutated', routes[1].title === 'Umrah Packages');
}

{
  const r = applyOverrides(routes, [
    { id: 'visas',
      title: 'Visa Services for Pakistan Passport Holders with Fast '
        + 'Processing and Full Document Support' },
  ]);
  const visas = r.routes.find((x) => x.path === '/visas');
  check('an over-long override is clamped, not rejected',
    visas.title.length <= 60 && visas.title !== 'Visas', visas.title);
  check('and check_meta would accept it', visas.title.length <= 60);
}

{
  // The sharp one: an override that would duplicate another route's
  // title is DROPPED, because the value it replaces is already working
  // and already ranking.
  const r = applyOverrides(routes, [
    { id: 'visas', title: 'Umrah Packages' },
  ]);
  check('a colliding title is refused',
    r.routes.find((x) => x.path === '/visas').title === 'Visas');
  check('and the reason is stated',
    r.skipped.some((s) => s.path === '/visas'
      && /collides with \/umrah-packages/.test(s.why)),
    JSON.stringify(r.skipped));
  eq('nothing is reported as applied', r.applied, []);
}

{
  const r = applyOverrides(routes, [
    { id: 'visas', title: 'Umrah description' },
    { id: 'umrah-packages', desc: 'Home description' },
  ]);
  check('a colliding DESCRIPTION is refused too',
    r.routes.find((x) => x.path === '/umrah-packages').desc
      === 'Umrah description');
}

{
  const r = applyOverrides(routes, [
    { id: 'visas', title: '   ', desc: '' },
  ]);
  check('a blank override is ignored — that is how one is removed',
    r.routes.find((x) => x.path === '/visas').title === 'Visas');
  eq('and nothing is applied', r.applied, []);
}

{
  const r = applyOverrides(routes, [
    { id: 'visas', title: 'Visa Services', enabled: false },
  ]);
  check('a disabled override does not apply',
    r.routes.find((x) => x.path === '/visas').title === 'Visas');
  check('and says it was disabled',
    r.skipped.some((s) => s.path === '/visas' && s.why === 'disabled'));
}

{
  const r = applyOverrides(routes, [
    { id: 'packages-that-no-longer-exist', title: 'Ghost' },
  ]);
  eq('an override for an unknown route applies to nothing',
    r.applied, []);
  check('and is named, so a typo does not look like a silent edit',
    r.skipped.some((s) => /no such route/.test(s.why)),
    JSON.stringify(r.skipped));
}

{
  // Re-stating the value a route already has is a no-op, not a
  // self-collision.
  const r = applyOverrides(routes, [
    { id: 'visas', title: 'Visas', desc: 'Visa description' },
  ]);
  eq('an override equal to the current value changes nothing',
    r.applied, []);
  eq('and is not reported as a collision', r.skipped, []);
}

{
  // Two routes may swap titles; neither should be refused for colliding
  // with the value the other is giving up.
  const r = applyOverrides(routes, [
    { id: 'visas', title: 'Umrah Packages' },
    { id: 'umrah-packages', title: 'Visas' },
  ]);
  check('a straight swap: the first is refused, the second allowed, '
    + 'and no two routes end up sharing a title',
    new Set(r.routes.map((x) => x.title)).size === r.routes.length,
    JSON.stringify(r.routes.map((x) => x.title)));
}

{
  const r = applyOverrides(routes, []);
  eq('no overrides is a clean no-op', r.applied, []);
  eq('with nothing skipped', r.skipped, []);
  check('and every route intact',
    r.routes.length === 3 && r.routes[0].title === 'Home');
}

// ── The reader's three shapes ──────────────────────────────────────────
//
// listDocs REPORTS failure by return value rather than throwing:
// `{ error }` on a bad response, `{ docs }` otherwise. The first draft
// of fetchOverrides treated it as a bare array, which turned a perfectly
// reachable Firestore into a TypeError. The catch swallowed it and the
// build shipped — the design working — but every override was silently
// absent, which is the exact failure this whole feature exists to end.
{
  const got = await fetchOverrides(async () => ({ docs: [{
    name: 'projects/p/databases/(default)/documents/seoOverrides/visas',
    fields: { title: { stringValue: 'Visa Services' } },
  }] }));
  eq('a { docs } response decodes to id + fields', got,
    [{ id: 'visas', title: 'Visa Services' }]);
}
{
  const got = await fetchOverrides(async () => ({ error: 'DENIED' }));
  eq('an { error } response yields no overrides', got, []);
}
{
  const got = await fetchOverrides(async () => { throw new Error('x'); });
  eq('and a thrown error does too — the build always ships', got, []);
}

console.log(`\n  ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
