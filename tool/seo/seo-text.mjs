// The two numbers and the two functions that decide whether a page's
// head passes the build.
//
// They were written out four times: check_meta.mjs (the gate),
// prerender.mjs (which clamps descriptions), posts.mjs (which clamps
// AND de-duplicates news titles) and, before this file existed,
// nowhere at all for campaign pages — which is why publishing a second
// campaign broke the deploy.
//
// One home. A limit that moves moves everywhere, and the checker
// cannot end up stricter than the writer.

/// Google renders roughly 155-160 characters of a description and cuts
/// the rest mid-word; a title over ~60 is truncated in the SERP.
export const MAX_TITLE = 60;
export const MAX_DESC = 158;

/// Trims to [max] at a WORD boundary, with an ellipsis. A description
/// cut mid-word reads as broken rather than as truncated.
export function clamp(text, max) {
  const t = String(text ?? '').replace(/\s+/g, ' ').trim();
  if (t.length <= max) return t;
  const cut = t.slice(0, max - 1);
  const at = cut.lastIndexOf(' ');
  // The full stop belongs in that character class: without it a cut
  // landing after a sentence produced "…Baku tours.…".
  return (at > max * 0.6 ? cut.slice(0, at) : cut)
    .replace(/[\s,;:.—-]+$/, '') + '…';
}

/**
 * Makes [want] unique against the [taken] set, preferring [qualifier]
 * over a bare counter — "Umrah visa update (Mar 2026)" is a better
 * title than "Umrah visa update (2)", and both beat a failed build.
 *
 * Mutates [taken]. Returns the string that was claimed.
 */
export function unique(want, qualifier, taken, max) {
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
