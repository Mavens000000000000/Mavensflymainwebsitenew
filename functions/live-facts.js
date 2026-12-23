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
 * the free daily quota does not notice. The total is the figure the
 * nightly copy compares with its limit (offsite-backup.js).
 */
const { NESTED } = require("./backup-file.js");

/**
 * How many records each collection holds; -1 where it would not say.
 * `nested` names kinds of records kept inside other records: they are
 * counted wherever they hang, as "nested.<kind>". With `strict` a count
 * that fails is an error, not a -1.
 */
async function countCollections(db, { nested = [], strict = false } = {}) {
  const names = (await db.listCollections()).map((c) => c.id).sort();
  const counts = {};
  let total = 0;
  const add = async (key, query, elsewhere = 0) => {
    try {
      const snap = await query.count().get();
      counts[key] = (Number(snap.data().count) || 0) - elsewhere;
      total += counts[key];
    } catch (e) {
      if (strict) throw e;
      counts[key] = -1;
    }
  };
  // eslint-disable-next-line no-await-in-loop
  for (const name of names) await add(name, db.collection(name));
  for (const kind of nested) {
    // A group also holds the top-level collection of that name.
    // eslint-disable-next-line no-await-in-loop
    await add(`nested.${kind}`, db.collectionGroup(kind),
      Math.max(0, counts[kind] || 0));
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
    backupFolder: !!backupFolder,
    records: await countCollections(db, { nested: NESTED }) };
}

module.exports = { liveFacts, countCollections };
