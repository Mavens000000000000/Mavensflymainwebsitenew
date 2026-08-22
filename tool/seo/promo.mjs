// Prerendered campaign pages — the fix for a promo link that opens slow.
//
// ── WHAT A VISITOR ACTUALLY SAW ────────────────────────────────────────
//
// An ad click lands on /promo/saudi-promo-tickets. That route had no
// prerendered file, so nginx's SPA fallback served the HOMEPAGE shell:
// the visitor stared at "Umrah Packages, Tours & Visa Assistance" — the
// wrong headline — for however long ~2.5 MB of engine took to download
// on their connection. On a mid phone in Pakistan that is many seconds
// of looking at a page that does not mention the promotion they tapped.
//
// The campaign lives in Firestore (the CMS edits it), so the build-time
// manifest in routes.mjs cannot know its content. But the build CAN ask:
// `marketingPages/{slug}` allows anonymous single-doc `get` by design —
// the renderer fetches it the same way — so this module fetches each
// campaign at build time and emits a real page for it: the campaign's
// own headline, fare range and booking window are on screen from the
// FIRST byte, with a working WhatsApp link, while Flutter boots behind.
//
// ── WHY THERE IS A SNAPSHOT FILE ───────────────────────────────────────
//
// A build must not fail, and must not silently regress to the wrong
// headline, because Firestore blinked during `docker build`. So the last
// known doc is committed as promo-snapshot.json: the live fetch wins
// whenever it succeeds, the snapshot answers when it does not, and only
// when BOTH are missing does the route fall back to today's behaviour
// (no file, SPA fallback) — loudly, on the build log.
//
// The snapshot is refreshed by hand whenever this tooling is touched; it
// is a parachute, not a cache, and a stale fare on it only ever shows
// for the seconds before the app hydrates with the live document.
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

// The REST reader promo and posts share. Extracted when the news
// prerenderer needed the same decode-fetch-retry loop; two copies is how
// one of them ends up without the timeout.
import { decodeFields, fetchDoc as fetchRest } from './firestore-rest.mjs';
import { MAX_DESC, MAX_TITLE, clamp, unique } from './seo-text.mjs';

const here = dirname(fileURLToPath(import.meta.url));

const fetchDoc = (slug) => fetchRest('marketingPages', slug);

/// Seed slugs, ALWAYS attempted. `list` on marketingPages is
/// deliberately closed to anonymous callers (drafts and stats are the
/// marketing team's business), so a build cannot enumerate campaigns —
/// instead the campaign EDITOR maintains marketingPages/_index, a
/// public slugs-only pointer doc (`get` is open on the collection and
/// slugs are already public: they are the ad URLs). Every slug found
/// there is prerendered too, so a future campaign gets its instant
/// first paint the moment it is saved — no code change, no deploy of
/// this list. The seeds stay as a belt for pages that predate _index.
export const PROMO_SLUGS = ['saudi-promo-tickets'];

/** All campaign slugs: the public _index doc merged with the seeds.
 *  Only slug-shaped ids are accepted — the index is world-writable by
 *  marketing staff, not by the public, but a typo must not become a
 *  path traversal into the output directory. */
async function allSlugs(get = fetchDoc) {
  const slugs = new Set(PROMO_SLUGS);
  const idx = await get('_index');
  if (idx.doc) {
    const m = decodeFields(idx.doc.fields ?? {});
    for (const s of Array.isArray(m.slugs) ? m.slugs : []) {
      if (/^[a-z0-9][a-z0-9-]{1,80}$/.test(String(s))) slugs.add(String(s));
    }
  } else if (!idx.missing) {
    console.error(
      `promo: could not read marketingPages/_index (${idx.error}) — ` +
      'prerendering the seed slugs only');
  }
  return [...slugs];
}

const esc = (s) =>
  String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');

/// Mirrors CampaignConfig.textContradictsFare in
/// lib/data/models/marketing_page.dart — the D2 rule.
///
/// The fare once lived in two homes (structured fareFrom/fareTo and a
/// free-text fareNote), they drifted, and a live page advertised
/// 135,000–145,000 while the campaign's own numbers said 115–140. The
/// app already refuses to render a note whose money-shaped numbers
/// disagree with the saved pair; the first version of THIS emitter
/// pasted the note verbatim and reintroduced the exact bug onto the
/// prerendered page. Same rule now, both renderers.
///
/// Money-shaped = comma-grouped or five digits and up — a bare
/// four-digit number is usually a year ("Saudi Promo 2026").
const moneyIn = (text) =>
  (String(text ?? '').match(/\d{1,3}(?:,\d{3})+|\d{5,}/g) ?? [])
    .map((n) => n.replaceAll(',', ''));

function noteContradictsFare(note, from, to) {
  const found = moneyIn(note);
  if (!found.length) return false;
  const expected = new Set([...moneyIn(from), ...moneyIn(to)]);
  if (!expected.size) return false;
  return found.some((n) => !expected.has(n));
}

/**
 * The title and description this campaign will be PUBLISHED with.
 *
 * Exported because the admin refuses to publish a campaign whose
 * identity collides with another one — check_meta fails the entire
 * deploy on a duplicate title, and Duplicate copies `seo` verbatim, so
 * duplicate-then-publish guarantees it. The admin's copy of this rule
 * lives in MarketingPage.seoTitleEffective / seoDescriptionEffective
 * (lib/data/models/marketing_page.dart).
 *
 * Two implementations of one rule drift. Both are pinned to the same
 * committed fixture — campaign-seo-fixture.json — so changing either
 * side fails that side's own test.
 *
 * @param m a decoded marketingPages document
 */
export function campaignSeoIdentity(m) {
  const c = m.campaign ?? {};
  const seo = m.seo ?? {};
  return {
    title: (seo.title || '').trim() ||
      `${(c.heroTitle || '').trim() || (m.internalName || '').trim() ||
        'MavensFly Promotion'} | MavensFly`,
    desc: (seo.description || '').trim() ||
      (c.heroSubtitle || '').trim() ||
      'A MavensFly Travel & Tours promotional campaign.',
  };
}

function routeFrom(slug, raw, now = new Date()) {
  const m = decodeFields(raw.fields ?? {});
  const c = m.campaign ?? {};
  const seo = m.seo ?? {};
  // Unpublished campaigns get no public page — same rule the renderer
  // applies.
  if ((m.status ?? '') !== 'published') return null;

  // AN EXPIRED CAMPAIGN MUST NOT ADVERTISE ITS FARE.
  //
  // Nothing flips `status` when a visibility window closes — there is
  // no server cron for it — so an ended campaign reads `published` for
  // ever, and this emitter only looked at `status`. The result: the
  // crawlable HTML and the held-breath splash of an ENDED promo still
  // carried its fare and its booking window, for the two seconds
  // before the app painted "this promotion has ended". A price shown
  // to a visitor is a price they will hold you to.
  //
  // The page is still emitted — an ad link that survives its campaign
  // must land somewhere, and the app's ended state is the right
  // landing — but with no fare, no window, no countdown, and noindex
  // forced on. MarketingPage.liveNow applies the same rule in Dart.
  const at = now.getTime();
  const end = Date.parse(m.endAt ?? '');
  const ended = Number.isFinite(end) && at > end;

  const { title, desc } = campaignSeoIdentity(m);
  const fare = !ended && (c.fareFrom || '').trim() && (c.fareTo || '').trim()
    ? `${(c.fareCurrency || 'PKR').trim() || 'PKR'} ${c.fareFrom} – ${c.fareTo}`
    : '';
  const window_ = ended ? '' : (c.bookingWindowText || '').trim();

  // What the held-breath splash shows: the fare and the window are the
  // two facts an ad-clicker came for, so they are on screen before any
  // JavaScript has run at all.
  const bootExtra = [fare && `${esc(c.fareLabel || 'Promotional fares')}: ${esc(fare)}`,
    window_ && esc(window_)]
    .filter(Boolean)
    .map((l) => `<p class="mf-boot-sub">${l}</p>`)
    .join('');

  const faq = ended || !Array.isArray(c.faq) ? [] : c.faq;
  const steps = ended || !Array.isArray(c.howSteps) ? [] : c.howSteps;
  const body = ended ? [
    `<p>${esc((c.endedTitle || '').trim() ||
      'This promotion has ended')}</p>`,
    `<p>${esc((c.endedBody || '').trim() ||
      'The offer on this page is no longer available. Talk to a ' +
      'MavensFly consultant on WhatsApp for current fares and ' +
      'packages.')}</p>`,
  ].join('\n') : [
    c.badgeLine && `<p>${esc(c.badgeLine)}</p>`,
    `<p>${esc(c.heroSubtitle || desc)}</p>`,
    fare && `<p>${esc(c.fareLabel || 'Promotional fares')}: ${esc(fare)}` +
      `${c.fareNote && !noteContradictsFare(c.fareNote, c.fareFrom, c.fareTo)
        ? ` — ${esc(c.fareNote)}` : ''}</p>`,
    window_ && `<p>${esc(window_)}</p>`,
    steps.length &&
      `<ol>${steps.map((s) => {
        const [t, d] = String(s).split('||');
        return `<li><strong>${esc(t?.trim())}</strong>` +
          `${d ? ` — ${esc(d.trim())}` : ''}</li>`;
      }).join('')}</ol>`,
    faq.length &&
      faq.map((f) =>
        `<h2>${esc(f.q)}</h2><p>${esc(f.a)}</p>`).join(''),
    c.fareDisclaimer && `<p><em>${esc(c.fareDisclaimer)}</em></p>`,
  ].filter(Boolean).join('\n');

  return {
    path: `/promo/${slug}`,
    title,
    desc,
    h1: c.heroTitle || m.internalName || 'MavensFly Promotion',
    body,
    bootExtra,
    // The admin's call, not ours: this campaign is marked noindex in
    // the CMS, so the page says so and stays out of the sitemap. An
    // ad landing page is for the people who click the ad.
    //
    // An ENDED campaign is forced noindex regardless: leaving a dead
    // offer in the index earns clicks the business cannot honour.
    noindex: ended || seo.noindex === true,
  };
}

/**
 * Prerender routes for every published campaign — live doc first,
 * committed snapshot as the parachute, loud skip as the last resort.
 */
export async function promoRoutes({ takenTitles = [], takenDescs = [],
  // Injectable so the rig can prove the whole shape — clamping,
  // de-duplication, the noindex flag, the published-only rule —
  // against fixtures, without reaching the owner's Firestore.
  get = fetchDoc,
  // Injectable so the expiry rule can be tested without waiting.
  now = new Date() } = {}) {
  const out = [];
  // check_meta hard-fails the WHOLE deploy on a duplicate title or
  // description, and the admin's Duplicate action copies a campaign's
  // `seo` map verbatim — so duplicate-then-publish would have broken
  // every deploy until someone edited the copy. Same defence the news
  // prerenderer already has: clamp, then disambiguate. A marketing
  // person publishing a second campaign must not be able to stop a
  // deploy.
  const titles = new Set(takenTitles);
  const descs = new Set(takenDescs);
  // FETCH IN PARALLEL, RESOLVE IN ORDER.
  //
  // Each slug was one sequential REST round trip inside the Docker
  // build, and firestore-rest retries up to three times with a 10s
  // timeout — so ten campaigns on a bad network was, worst case, five
  // minutes of a build doing nothing but waiting. The reads are
  // independent; only the de-duplication below is not, and that runs
  // on the settled results in slug order so the output is identical
  // whichever request finishes first.
  const slugs = await allSlugs(get);
  const fetched = await Promise.all(slugs.map((slug) =>
    get(slug).then((live) => ({ slug, live }),
      (e) => ({ slug, live: { error: String(e) } }))));
  for (const { slug, live } of fetched) {
    let raw = live.doc;
    let source = 'live';
    if (!raw && !live.missing) {
      try {
        const snap = JSON.parse(
          readFileSync(join(here, 'promo-snapshot.json'), 'utf8'));
        // Two snapshot shapes: the original single-doc file (its `name`
        // ends with the slug) and the keyed map ({slug: doc}) that
        // supports any number of campaigns.
        if ((snap.name ?? '').endsWith(`/marketingPages/${slug}`)) {
          raw = snap;
          source = 'snapshot';
        } else if (snap[slug] && snap[slug].fields) {
          raw = snap[slug];
          source = 'snapshot';
        }
      } catch { /* no parachute for this slug */ }
      console.error(
        `promo: LIVE FETCH FAILED for ${slug} (${live.error}) — ` +
        (raw ? 'using committed snapshot' : 'NO snapshot; route skipped'));
    }
    if (live.missing) {
      console.error(`promo: marketingPages/${slug} does not exist — skipped`);
      continue;
    }
    if (!raw) continue;
    const route = routeFrom(slug, raw, now);
    if (!route) {
      console.error(`promo: ${slug} is not published — skipped`);
      continue;
    }
    // The slug is the qualifier: it is the one thing two campaigns can
    // never share, and "Umrah Deals (ramadan-2027)" beats "(2)".
    //
    // Clamping and disambiguating are reported SEPARATELY. A clamp is
    // routine — a long hero title trimmed to what a search result
    // shows. A collision means two campaigns are publishing the same
    // identity, which is a content problem only the marketing team can
    // actually fix, and telling them "your title was trimmed" when the
    // real message is "these two campaigns look identical to Google"
    // is how a warning gets ignored.
    const clampedTitle = clamp(route.title, MAX_TITLE);
    const clampedDesc = clamp(route.desc, MAX_DESC);
    const title = unique(clampedTitle, slug, titles, MAX_TITLE);
    const desc = unique(clampedDesc, slug, descs, MAX_DESC);
    if (clampedTitle !== route.title) {
      console.log(`promo: ${slug} — title trimmed to ${MAX_TITLE} chars`);
    }
    if (clampedDesc !== route.desc) {
      console.log(`promo: ${slug} — description trimmed to ${MAX_DESC}`);
    }
    if (title !== clampedTitle || desc !== clampedDesc) {
      console.error(
        `promo: ${slug} — its ${title !== clampedTitle ? 'title' : ''}` +
        `${title !== clampedTitle && desc !== clampedDesc ? ' and ' : ''}` +
        `${desc !== clampedDesc ? 'description' : ''} is already used by ` +
        'another page, so the slug was appended to keep the deploy ' +
        'valid. Give this campaign its own SEO title and description ' +
        'in the CMS — two pages with one identity compete with each ' +
        'other in search.');
    }
    console.log(`promo: prerendering /promo/${slug} from ${source} doc` +
      `${route.noindex ? ' (noindex, kept out of the sitemap)' : ''}`);
    out.push({ ...route, title, desc });
  }
  return out;
}
