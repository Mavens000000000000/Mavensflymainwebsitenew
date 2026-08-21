// Reading Firestore from a build, over REST.
//
// The prerenderer runs inside `docker build`, where there is no Firebase
// SDK and no service account — and should not need one: the documents it
// renders are the ones the public web app already reads anonymously.
// This is the same public web API key the browser ships, hitting the
// same REST endpoint, subject to the same security rules. Nothing here
// can read anything a visitor could not.
//
// Extracted from promo.mjs when the news prerenderer needed the same
// three things (decode `fields` JSON, fetch one document, list a
// collection). Two copies of a retry loop is how one of them ends up
// without the timeout.

// Matches lib/data/firebase/firebase_bootstrap.dart.
export const PROJECT_ID = 'mavensfly';
export const API_KEY = 'AIzaSyDBk63LvckLdiaBZBEfz5HFKRHdR7dCJ60';

const BASE_URL =
  `https://firestore.googleapis.com/v1/projects/${PROJECT_ID}` +
  '/databases/(default)/documents';

/** Firestore REST `fields` JSON → plain JS. */
export function decodeValue(v) {
  if (v === null || typeof v !== 'object') return v;
  if ('stringValue' in v) return v.stringValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return v.doubleValue;
  if ('timestampValue' in v) return v.timestampValue;
  if ('nullValue' in v) return null;
  if ('arrayValue' in v) return (v.arrayValue.values ?? []).map(decodeValue);
  if ('mapValue' in v) return decodeFields(v.mapValue.fields ?? {});
  return null;
}

export function decodeFields(fields) {
  const out = {};
  for (const [k, v] of Object.entries(fields ?? {})) out[k] = decodeValue(v);
  return out;
}

/** The document id out of a REST `name` path. */
export function idOf(doc) {
  return String(doc?.name ?? '').split('/').pop() ?? '';
}

async function getJson(url) {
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

/** One document. `{doc}` | `{missing:true}` | `{error}` — never throws. */
export function fetchDoc(collection, id) {
  return getJson(`${BASE_URL}/${collection}/${encodeURIComponent(id)}` +
    `?key=${API_KEY}`);
}

/**
 * Every document in a collection, following pagination.
 *
 * Returns `{docs}` or `{error}`. A collection whose rules close `list`
 * to anonymous callers answers 403, which arrives here as an error —
 * the caller decides whether that is fatal or a reason to fall back.
 */
export async function listDocs(collection, { pageSize = 300,
  maxPages = 20 } = {}) {
  const docs = [];
  let pageToken = '';
  for (let page = 0; page < maxPages; page++) {
    const url = `${BASE_URL}/${collection}?key=${API_KEY}` +
      `&pageSize=${pageSize}` +
      (pageToken ? `&pageToken=${encodeURIComponent(pageToken)}` : '');
    const res = await getJson(url);
    if (res.error) return { error: res.error };
    if (res.missing) break;
    const body = res.doc ?? {};
    docs.push(...(body.documents ?? []));
    pageToken = body.nextPageToken ?? '';
    if (!pageToken) break;
  }
  return { docs };
}
