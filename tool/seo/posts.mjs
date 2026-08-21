// Prerendered news posts — the fix for editorial work no crawler sees.
//
// ── WHAT WAS ACTUALLY HAPPENING ────────────────────────────────────────
//
// /news and /news/:id exist in the app and render from Firestore. The
// build prerendered a one-paragraph /news index and NOT ONE POST. So a
// post published this morning was visible to exactly one audience:
// people already on the site with JavaScript running. Googlebot renders
// JS eventually and grudgingly; GPTBot, OAI-SearchBot, PerplexityBot and
// ClaudeBot — which robots.txt already welcomes — run none at all. The
// sitemap listed /news and zero posts.
//
// Every visa-policy note and Umrah-season update the desk has ever
// written reached no search engine and no AI answer engine. That is the
// single thing gating AI citation: server-rendered HTML. Google is
// explicit that there is no special markup or file for AI Overviews, so
// this — not an llms.txt, not a schema builder — is the work.
//
// ── THE URL IS THE ONE THE APP ALREADY USES ────────────────────────────
//
// /news/{firestore doc id}. Not a pretty slug: the app already links
// there (news_screens.dart), those links are already in the wild, and
// inventing /news/{slug} today means either breaking them or shipping a
// redirect layer nginx does not have. A slug migration is a separate
// change with a redirect in it; this one is purely additive.
//
// ── WHY A PUBLISHED POST MUST NOT BE ABLE TO FAIL THE BUILD ────────────
//
// check_meta.mjs hard-fails on a title over 60 characters, on a
// duplicate title, on a duplicate description and on an orphan route —
// good rules, all of them, and all of them reachable by a marketer
// typing into a CMS box at 9pm. A person writing a blog post must not
// be able to stop a deploy. So titles are clamped, collisions are
// disambiguated by date and then by counter, descriptions are derived
// and de-duplicated the same way, and the /news index is given a link to
// every post so none of them is an orphan.
import { decodeFields, idOf, listDocs } from './firestore-rest.mjs';

/// Title → URL words. Must produce the same string as `slugifyTitle` in
/// lib/data/models/cms_models.dart — the prerenderer names the file with
/// this and the app resolves a link with that, and a disagreement is a
/// 404 on a page that exists. tool/rules/newsslug.test.mjs runs the same
/// fixtures through both.
export function slugifyTitle(title) {
  return String(title ?? '')
    .toLowerCase()
    .replace(/['\u2019]/g, '')
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .split('-')
    .filter(Boolean)
    .slice(0, 8)
    .join('-');
}

/// The published path for a post: words, then six characters of the
/// document id.
///
/// The id is in there so the slug is unique BY CONSTRUCTION. A
/// title-only slug needs a collision rule, and that rule has to be
/// identical in Dart and JavaScript — including the ORDER the posts are
/// read in, which the two clients have no reason to agree on. Appending
/// the id removes the rule and the ordering question together.
export function slugForPost(post) {
  const words = slugifyTitle(post?.title);
  const id = String(post?.id ?? '');
  const tail = id.length <= 6 ? id : id.slice(0, 6);
  if (!tail) return words;
  return words ? `${words}-${tail}` : tail;
}

const esc = (s) =>
  String(s ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');

// Mirrors check_meta.mjs. Kept as literals rather than imported because
// check_meta is a CHECK: if it ever tightens, this should fail loudly in
// the same build rather than silently follow.
const MAX_TITLE = 60;
const MAX_DESC = 158;

/** Trims to [max] on a word boundary, with an ellipsis only if cut. */
function clamp(text, max) {
  const t = String(text ?? '').replace(/\s+/g, ' ').trim();
  if (t.length <= max) return t;
  const cut = t.slice(0, max - 1);
  const at = cut.lastIndexOf(' ');
  return (at > max * 0.6 ? cut.slice(0, at) : cut)
    .replace(/[\s,;:.—-]+$/, '') + '…';
}

/** `2026-03-01T…` → `Mar 2026`, for disambiguating two posts that were
 *  given the same headline months apart. */
function monthOf(iso) {
  const d = new Date(iso);
  if (Number.isNaN(d.getTime())) return '';
  return new Intl.DateTimeFormat('en-GB',
    { month: 'short', year: 'numeric', timeZone: 'UTC' }).format(d);
}

/**
 * Makes [want] unique against [taken], preferring the qualifier over a
 * bare counter — "Umrah visa update (Mar 2026)" is a better title than
 * "Umrah visa update (2)", and both beat a failed build.
 */
function unique(want, qualifier, taken, max) {
  if (!taken.has(want)) { taken.add(want); return want; }
  if (qualifier) {
    const withQ = `${clamp(want, max - qualifier.length - 3)} (${qualifier})`;
    if (!taken.has(withQ)) { taken.add(withQ); return withQ; }
  }
  for (let n = 2; n < 200; n++) {
    const suffix = ` (${n})`;
    const withN = `${clamp(want, max - suffix.length)}${suffix}`;
    if (!taken.has(withN)) { taken.add(withN); return withN; }
  }
  taken.add(want);
  return want;
}

/** Body text → paragraphs, the same `\n\n` split the app renders. */
function paragraphs(body) {
  return String(body ?? '')
    .split(/\n\s*\n/)
    .map((p) => p.replace(/\s+/g, ' ').trim())
    .filter(Boolean);
}

/**
 * Every published post as a prerenderable route, plus the list of links
 * the /news index needs so that none of them is an orphan.
 *
 * `posts` is world-readable by rule (firestore.rules), so unlike
 * campaigns this collection can simply be listed — no `_index` pointer
 * document is needed.
 *
 * A failure to read is NOT fatal and has no snapshot parachute: a build
 * that cannot reach Firestore should ship the site it shipped yesterday
 * minus today's posts, loudly, rather than fail or serve a stale
 * headline. The posts are additive; the campaign pages were not.
 */
export async function postRoutes({ takenTitles = [], takenDescs = [],
  baseUrl = 'https://mavensflytravel.com',
  // Injectable so the rig can prove the whole shape — clamping,
  // de-duplication, the index links, the Article schema — against
  // fixtures, without writing anything into the owner's production
  // Firestore to test with.
  list = listDocs } = {}) {
  const res = await list('posts');
  if (res.error) {
    console.error(`posts: could not list posts (${res.error}) — ` +
      'no news pages in this build');
    return { routes: [], indexLinks: '' };
  }
  const items = [];
  for (const doc of res.docs) {
    const m = decodeFields(doc.fields);
    const id = idOf(doc);
    // Matches Post.fromMap: `enabled` defaults TRUE when absent, so a
    // post written before the flag existed is still published.
    if (m.enabled === false) continue;
    const title = String(m.title ?? '').trim();
    const paras = paragraphs(m.body);
    if (!id || !title || !paras.length) {
      console.error(`posts: ${id || '(no id)'} has no title or no body — ` +
        'skipped');
      continue;
    }
    items.push({ id, title, paras,
      imageUrl: String(m.imageUrl ?? '').trim(),
      publishedAt: String(m.publishedAt ?? '').trim() });
  }
  // Newest first, so the index reads like a news index and the ordering
  // is stable across builds (id breaks ties — two posts saved in the
  // same second must not swap places between deploys and churn the
  // sitemap's lastmod).
  items.sort((a, b) => (b.publishedAt || '').localeCompare(a.publishedAt || '') ||
    a.id.localeCompare(b.id));

  const titles = new Set(takenTitles);
  const descs = new Set(takenDescs);
  const routes = [];
  const links = [];
  for (const p of items) {
    const month = monthOf(p.publishedAt);
    const title = unique(clamp(p.title, MAX_TITLE), month, titles, MAX_TITLE);
    // The opening of the post IS the description. A hand-written excerpt
    // field would be better and does not exist; inventing one here would
    // mean an AI-written summary of the owner's own words, which is both
    // worse and exactly the scaled-content pattern to stay away from.
    const desc = unique(clamp(p.paras.join(' '), MAX_DESC), month, descs,
      MAX_DESC);
    // /news/{words}-{id6} rather than /news/{raw firestore id}.
    //
    // ONE HTML page per post, at the slug. The id URL is deliberately
    // NOT prerendered as a second page: two pages carrying the same
    // title is exactly what check_meta hard-fails on, and nginx here
    // has no redirect layer to collapse them with. Old /news/{id} links
    // keep working because the SPA still resolves an id — they fall
    // through to the app exactly as they do today, so nothing that is
    // already in the wild breaks; it simply does not get the
    // prerendered head that the slug URL now has.
    const path = `/news/${slugForPost(p)}`;
    const body = [
      p.publishedAt
        ? `<p><time datetime="${esc(p.publishedAt)}">` +
          `${esc(monthOf(p.publishedAt) || p.publishedAt)}</time></p>`
        : '',
      ...p.paras.map((x) => `<p>${esc(x)}</p>`),
      `<p><a href="/news">All news &amp; updates</a></p>`,
    ].filter(Boolean).join('\n');

    routes.push({
      path,
      title,
      desc,
      h1: p.title,
      body,
      jsonld: [{
        '@context': 'https://schema.org',
        '@type': 'Article',
        headline: clamp(p.title, 110),
        description: desc,
        ...(p.publishedAt ? { datePublished: p.publishedAt } : {}),
        ...(p.imageUrl ? { image: p.imageUrl } : {}),
        mainEntityOfPage: { '@type': 'WebPage', '@id': baseUrl + path },
        // No `author` person: nobody is bylined in the CMS, and a
        // fabricated author is exactly the kind of made-up structured
        // data check_schema exists to keep off this site.
        publisher: { '@id': `${baseUrl}/#agency` },
      }],
    });
    links.push(`<li><a href="${path}">${esc(p.title)}</a>` +
      `${month ? ` — ${esc(month)}` : ''}</li>`);
  }

  console.log(`posts: prerendering ${routes.length} news post(s)` +
    `${items.length !== routes.length ? ` (${items.length} read)` : ''}`);
  return {
    routes,
    indexLinks: links.length ? `<ul>${links.join('')}</ul>` : '',
  };
}
