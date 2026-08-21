// Per-route title and description overrides that actually reach the page.
//
// ── WHAT THIS REPLACES ─────────────────────────────────────────────────
//
// The console had an SEO tab. It wrote `settings/seo` and said
// "Saved — live now." The provider's only two readers in the entire
// repository were its own definition and the form prefilling itself, so
// every title typed into it for the life of the project went nowhere.
// Wave 6 deleted it rather than leave a control that lies.
//
// Deleting it left a real gap: the manifest in routes.mjs is the only
// place a title can be changed, and changing it is a code edit and a
// deploy. Someone who notices that /umrah-packages is ranking for the
// wrong phrase should be able to fix the title without one.
//
// So: a `seoOverrides` collection, one document per route path, read at
// build time by the same public REST reader the campaign and news
// prerenderers use. This is a real override — the value lands in the
// <title>, the meta description, og: and twitter: — because the whole
// point is that the previous one did not.
//
// ── WHY AN OVERRIDE MUST NOT BE ABLE TO BREAK THE BUILD ────────────────
//
// check_meta.mjs hard-fails the deploy on a title over 60 characters, a
// duplicate title and a duplicate description. Those are good rules and
// every one of them is reachable by a person typing into a CMS box.
// posts.mjs already learned this lesson for blog posts; the same
// contract applies here, and more sharply, because an override lands on
// a page that is already ranking:
//
//   too long          clamped at a word boundary
//   collides          IGNORED — the manifest value stands
//   blank / spaces    ignored, which is how an override is removed
//   unknown path      ignored (a route that no longer exists)
//   Firestore down    no overrides, said out loud, and the build ships
//
// A collision is dropped rather than disambiguated, which is the
// opposite of what posts.mjs does with a duplicate post title. The
// reason is that a post is new content that has to exist somewhere,
// while an override is a REPLACEMENT for a value that already works: if
// it would collide, the safe answer is to keep what is already there and
// say so, not to invent "Umrah Packages (2)" on a page that ranks.
import { decodeFields, idOf, listDocs } from './firestore-rest.mjs';

/// Google renders roughly 60 characters of a title.
const TITLE_MAX = 60;

/// A document id cannot contain '/', so a path is stored with '/'
/// replaced by '_'. '/' itself is the id 'home'.
export function pathOfId(id) {
  const s = String(id ?? '').trim();
  if (!s) return '';
  if (s === 'home' || s === '_') return '/';
  return '/' + s.replace(/^_+/, '').split('_').filter(Boolean).join('/');
}

export function idOfPath(path) {
  const s = String(path ?? '').trim();
  if (!s || s === '/') return 'home';
  return s.replace(/^\/+/, '').replace(/\//g, '_');
}

/// Clamp at a word boundary — a title cut mid-word reads as broken
/// rather than as concise.
export function clampTitle(s, max = TITLE_MAX) {
  const t = String(s ?? '').replace(/\s+/g, ' ').trim();
  if (t.length <= max) return t;
  const cut = t.slice(0, max);
  const sp = cut.lastIndexOf(' ');
  return (sp > max * 0.6 ? cut.slice(0, sp) : cut).trim();
}

/**
 * Apply overrides to an assembled route list.
 *
 * Pure, so it can be tested without a network: `overrides` is the
 * decoded collection, `routes` the manifest entries.
 *
 * Returns `{ routes, applied, skipped }` — `skipped` carries a reason
 * per rejected override so the build log says why, rather than an
 * operator wondering whether their edit took.
 */
export function applyOverrides(routes, overrides) {
  const byPath = new Map();
  for (const o of overrides ?? []) {
    const path = pathOfId(o.id);
    if (path) byPath.set(path, o);
  }

  const applied = [];
  const skipped = [];

  // Titles and descriptions in play, so a collision can be seen. Built
  // from the routes NOT being overridden plus each override as it is
  // accepted — an override may of course reuse the value it replaces.
  const out = routes.map((r) => ({ ...r }));
  const takenTitle = new Map();
  const takenDesc = new Map();
  for (const r of out) {
    takenTitle.set(r.title, r.path);
    takenDesc.set(r.desc, r.path);
  }

  for (const r of out) {
    const o = byPath.get(r.path);
    if (!o) continue;
    if (o.enabled === false) {
      skipped.push({ path: r.path, why: 'disabled' });
      continue;
    }

    const wantTitle = clampTitle(o.title);
    const wantDesc = String(o.desc ?? '').replace(/\s+/g, ' ').trim();
    let changed = false;

    if (wantTitle && wantTitle !== r.title) {
      const owner = takenTitle.get(wantTitle);
      if (owner && owner !== r.path) {
        skipped.push({
          path: r.path,
          why: `title collides with ${owner}`,
        });
      } else {
        takenTitle.delete(r.title);
        takenTitle.set(wantTitle, r.path);
        r.title = wantTitle;
        changed = true;
      }
    }

    if (wantDesc && wantDesc !== r.desc) {
      const owner = takenDesc.get(wantDesc);
      if (owner && owner !== r.path) {
        skipped.push({
          path: r.path,
          why: `description collides with ${owner}`,
        });
      } else {
        takenDesc.delete(r.desc);
        takenDesc.set(wantDesc, r.path);
        r.desc = wantDesc;
        changed = true;
      }
    }

    if (changed) applied.push(r.path);
  }

  // An override naming a path that is not in the manifest is not an
  // error — a route can be retired — but it should not be silent
  // either, or a typo in the path looks exactly like an edit that did
  // not take.
  const known = new Set(out.map((r) => r.path));
  for (const [path] of byPath) {
    if (!known.has(path)) skipped.push({ path, why: 'no such route' });
  }

  return { routes: out, applied, skipped };
}

/**
 * Read the overrides collection. Never throws: a build must ship even
 * when Firestore is unreachable, and it must say so rather than
 * silently rendering the manifest as though nothing was configured.
 */
export async function fetchOverrides(list = listDocs) {
  const warn = (why) => {
    console.warn(
      `seo: could not read seoOverrides (${why}) — rendering the `
      + 'manifest titles. Any override configured in the console is NOT '
      + 'in this build.');
    return [];
  };
  try {
    // listDocs REPORTS failure by return value rather than throwing —
    // `{ error }` on a bad response, `{ docs }` otherwise. Treating it
    // as an array is how the first draft of this turned a reachable
    // Firestore into a TypeError; the catch below caught it and the
    // build shipped, which is the design working, but the overrides
    // were silently absent.
    const res = await list('seoOverrides', { pageSize: 200 });
    if (!res || res.error) return warn(String(res?.error ?? 'no response'));
    return (res.docs ?? [])
      .map((d) => ({ id: idOf(d), ...decodeFields(d.fields) }));
  } catch (e) {
    return warn(String(e).split('\n')[0]);
  }
}
