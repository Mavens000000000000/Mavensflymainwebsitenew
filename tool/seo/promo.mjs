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
async function allSlugs() {
  const slugs = new Set(PROMO_SLUGS);
  const idx = await fetchDoc('_index');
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

// Matches lib/data/firebase/firebase_bootstrap.dart — the same public
// web credentials the browser ships; nothing secret.
const PROJECT_ID = 'mavensfly';
const API_KEY = 'AIzaSyDBk63LvckLdiaBZBEfz5HFKRHdR7dCJ60';

const here = dirname(fileURLToPath(import.meta.url));

/** Firestore REST `fields` JSON → plain object. */
function decodeValue(v) {
  if (v === null || typeof v !== 'object') return v;
  if ('stringValue' in v) return v.stringValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return v.doubleValue;
  if ('timestampValue' in v) return v.timestampValue;
  if ('nullValue' in v) return null;
  if ('arrayValue' in v) {
    return (v.arrayValue.values ?? []).map(decodeValue);
  }
  if ('mapValue' in v) return decodeFields(v.mapValue.fields ?? {});
  return null;
}

function decodeFields(fields) {
  const out = {};
  for (const [k, v] of Object.entries(fields)) out[k] = decodeValue(v);
  return out;
}

async function fetchDoc(slug) {
  const url =
    `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}` +
    `/databases/(default)/documents/marketingPages/${slug}?key=${API_KEY}`;
  let lastErr;
  for (let attempt = 1; attempt <= 3; attempt++) {
    try {
      const controller = new AbortController();
      const timer = setTimeout(() => controller.abort(), 10000);
      const res = await fetch(url, { signal: controller.signal });
      clearTimeout(timer);
      if (res.status === 404) return { missing: true };
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      return { doc: await res.json() };
    } catch (e) {
      lastErr = e;
      await new Promise((r) => setTimeout(r, 500 * attempt));
    }
  }
  return { error: String(lastErr) };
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

function routeFrom(slug, raw) {
  const m = decodeFields(raw.fields ?? {});
  const c = m.campaign ?? {};
  const seo = m.seo ?? {};
  // Unpublished campaigns get no public page — same rule the renderer
  // applies. (A published-but-ended campaign still gets one: the app
  // shows its ended state, and the boot copy showing the title for two
  // seconds first misleads nobody.)
  if ((m.status ?? '') !== 'published') return null;

  const title = (seo.title || '').trim() ||
    `${c.heroTitle || m.internalName || 'MavensFly Promotion'} | MavensFly`;
  const desc = (seo.description || '').trim() ||
    (c.heroSubtitle || '').trim() ||
    'A MavensFly Travel & Tours promotional campaign.';
  const fare = (c.fareFrom || '').trim() && (c.fareTo || '').trim()
    ? `${(c.fareCurrency || 'PKR').trim() || 'PKR'} ${c.fareFrom} – ${c.fareTo}`
    : '';
  const window_ = (c.bookingWindowText || '').trim();

  // What the held-breath splash shows: the fare and the window are the
  // two facts an ad-clicker came for, so they are on screen before any
  // JavaScript has run at all.
  const bootExtra = [fare && `${esc(c.fareLabel || 'Promotional fares')}: ${esc(fare)}`,
    window_ && esc(window_)]
    .filter(Boolean)
    .map((l) => `<p class="mf-boot-sub">${l}</p>`)
    .join('');

  const faq = Array.isArray(c.faq) ? c.faq : [];
  const steps = Array.isArray(c.howSteps) ? c.howSteps : [];
  const body = [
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
    noindex: seo.noindex === true,
  };
}

/**
 * Prerender routes for every published campaign — live doc first,
 * committed snapshot as the parachute, loud skip as the last resort.
 */
export async function promoRoutes() {
  const out = [];
  for (const slug of await allSlugs()) {
    const live = await fetchDoc(slug);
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
    const route = routeFrom(slug, raw);
    if (!route) {
      console.error(`promo: ${slug} is not published — skipped`);
      continue;
    }
    console.log(`promo: prerendering /promo/${slug} from ${source} doc` +
      `${route.noindex ? ' (noindex, kept out of the sitemap)' : ''}`);
    out.push(route);
  }
  return out;
}
