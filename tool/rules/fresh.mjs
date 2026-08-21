/**
 * A rig starts with an empty database, whoever ran before it.
 *
 * ── WHY THIS EXISTS ────────────────────────────────────────────────────
 *
 * The Firestore emulator scopes data by projectId, and three suites
 * shared `mavensfly-server-test`. Run alone, each passes. Run as
 * `node --test *.test.mjs`, the last of them inherits everything the
 * first two wrote — and `server.test.mjs`, which asserts on counts,
 * markers and once-only sweeps, is exquisitely sensitive to that.
 *
 * It failed as the 31st suite of a batch three separate times, and three
 * separate times the diagnosis was the same: restart the JVM, run it
 * alone, watch it pass 100/100. That is a rig demanding a judgement call
 * from whoever reads its output, which is precisely what a rig is for
 * removing.
 *
 * Two guarantees, cheap:
 *
 *   1. Each suite owns its OWN project, so two suites cannot collide
 *      even if the clear below fails or is forgotten.
 *   2. Each suite CLEARS that project before it starts, so a re-run
 *      inside one long-lived emulator is as clean as a fresh JVM —
 *      which is the property that was previously bought by killing and
 *      restarting the emulator by hand.
 *
 * Safe under `--test-concurrency=1`, which is how these are run and why:
 * the suites bind ports and drive real listeners. Two of them clearing
 * concurrently would still be isolated by (1), but the clear is not
 * something to race deliberately.
 */

/** The emulator's own admin endpoint. Not part of the Firestore API. */
function emulatorRoot() {
  const host = process.env.FIRESTORE_EMULATOR_HOST;
  if (!host) return null;
  return host.startsWith('http') ? host : `http://${host}`;
}

/**
 * Deletes every document in [projectId]. Returns true when the database
 * is known-empty, false when there was no emulator to ask.
 *
 * Throws if the emulator is reachable and refuses — a rig that silently
 * continued on dirty data is the failure this file exists to end.
 */
export async function clearEmulator(projectId) {
  const root = emulatorRoot();
  if (!root) return false;
  const url =
    `${root}/emulator/v1/projects/${projectId}/databases/(default)/documents`;
  const res = await fetch(url, { method: 'DELETE' });
  if (!res.ok) {
    throw new Error(
      `could not clear ${projectId} (HTTP ${res.status}) — a rig must ` +
      'not run against another suite\'s leftovers');
  }
  return true;
}

/**
 * The project id a suite should use: its own filename, so two suites can
 * never share a namespace by accident and the emulator's own logs say
 * which rig wrote what.
 *
 *   projectFor(import.meta.url)  ->  'mavensfly-server-test'
 */
export function projectFor(metaUrl) {
  const name = String(metaUrl).split('/').pop()
    .replace(/\.test\.mjs$/, '')
    .replace(/[^a-z0-9]/gi, '')
    .toLowerCase();
  return `mavensfly-${name || 'rig'}-test`;
}
