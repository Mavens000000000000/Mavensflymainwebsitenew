"use strict";

/**
 * Facts about the live system, written once to the server log after a
 * start: can the document Drive be used, is a backup folder set, and how
 * many records each collection holds. They answer, without a login,
 * what an automatic backup has to be built for.
 *
 * Yes-or-no answers and counts only. No name, address, number or amount
 * is read, and nothing in the database is changed. Records are counted
 * with count() queries, which cost one read per thousand records, so
 * the free daily quota does not notice.
 */

/** How many records each collection holds; -1 where it would not say. */
async function countCollections(db) {
  const names = (await db.listCollections()).map((c) => c.id).sort();
  const counts = {};
  let total = 0;
  for (const name of names) {
    try {
      // eslint-disable-next-line no-await-in-loop
      const snap = await db.collection(name).count().get();
      counts[name] = Number(snap.data().count) || 0;
      total += counts[name];
    } catch {
      counts[name] = -1;
    }
  }
  return { collections: names.length, total, counts };
}

/**
 * `driveState()` answers { configured, connected, state } for the
 * document Drive; `quotationDrive` says whether the quotation PDFs have
 * a Drive of their own; `backupFolder` whether BACKUP_DIR is set.
 */
async function liveFacts(db, { driveState = async () => null,
  quotationDrive = false, backupFolder = false } = {}) {
  let drive = null;
  try {
    const d = await driveState();
    drive = d && { configured: !!d.configured, connected: !!d.connected,
      state: String(d.state || "") };
  } catch (e) {
    drive = { configured: null, connected: null, state: "error" };
  }
  return { documentDrive: drive, quotationDrive: !!quotationDrive,
    backupFolder: !!backupFolder, records: await countCollections(db) };
}

module.exports = { liveFacts, countCollections };
