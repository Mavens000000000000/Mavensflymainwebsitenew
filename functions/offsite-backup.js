"use strict";

/**
 * The nightly copy of the database in the company Google Drive, away
 * from the server and away from Firebase.
 *
 * One packed file (backup-file.js) a night, in a folder of its own at the
 * top of the Drive. The file holds every passport number and every
 * amount, so the folder is private to the company account, and no copy is
 * put in it while it is shared with anybody. Nothing in the Drive is ever
 * deleted here, old copies included.
 *
 * settings/driveBackup remembers the last good copy and why the last try
 * failed: times, counts and a plain sentence, no customer data.
 */
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { packBackup } = require("./backup-file.js");
const { DriveError, driveMessage, retryable } = require("./document-vault.js");
const { countCollections } = require("./live-facts.js");

const FOLDER = "MavensFLY backups (private)";
const STATE = "settings/driveBackup";
/** Parts of 8 MB: Drive wants a multiple of 256 KB. */
const PART = 8 * 1024 * 1024;
/** One good copy a night; a try that failed is made again an hour later. */
const EVERY_MS = 20 * 60 * 60 * 1000;
/** Two servers run side by side while a new version starts. */
const BUSY_MS = 30 * 60 * 1000;

/**
 * The most records a nightly copy reads. A copy reads every record once,
 * and the free Firebase plan answers 50,000 reads a day before it stops
 * the whole business until the next day: the working day comes first.
 */
const maxRecords = () => Number(process.env.BACKUP_MAX_RECORDS) || 25000;

const words = (e) => (e instanceof DriveError
  ? (e.plain || driveMessage(e)) : "The copy could not be made.");

const refused = (plain) => Object.assign(new DriveError("refused", plain),
  { plain });

/** The id of the private folder. Made again if it was thrown away. */
async function privateFolder(drive) {
  let id = await drive.folder([], { root: FOLDER });
  let there = await drive.stat(id);
  if (!there) {
    id = await drive.folder([], { root: FOLDER, fresh: true });
    there = await drive.stat(id);
  }
  if (!there || there.shared) {
    throw refused(`The folder “${FOLDER}” in Google Drive is shared with ` +
      "other people. Stop sharing it and the nightly copy starts again.");
  }
  return id;
}

/** Sends the file in parts, picking up where Drive stopped listening. */
async function send(drive, folderId, made, { wait }) {
  const session = await drive.open({ name: made.name, mime: "application/gzip",
    size: made.bytes, folderId });
  const file = await fs.promises.open(made.file, "r");
  try {
    let at = 0;
    let misses = 0;
    for (;;) {
      try {
        const buf = Buffer.alloc(Math.min(PART, made.bytes - at));
        await file.read(buf, 0, buf.length, at);
        const r = await drive.send(session, buf, at, made.bytes);
        if (r.done) return r.fileId;
        at = r.received;
        misses = 0;
      } catch (e) {
        misses += 1;
        if (!retryable(e) || misses > 5) throw e;
        await wait(misses * misses * 2000);
        const r = await drive.progress(session, made.bytes)
          .catch(() => null);
        if (r && r.done) return r.fileId;
        if (r) at = r.received;
      }
    }
  } finally {
    await file.close();
  }
}

/**
 * Makes one copy and reads back what Drive holds of it. Answers
 * { name, records, bytes, at }; throws when there is no good copy.
 */
async function copyToDrive(db, drive, { by = "nightly", now = new Date(),
  wait = (ms) => new Promise((r) => { setTimeout(r, ms); }) } = {}) {
  const dir = await fs.promises.mkdtemp(path.join(os.tmpdir(), "mfly-backup-"));
  try {
    const folderId = await privateFolder(drive);
    const made = await packBackup(db, dir, { by, now });
    const id = await send(drive, folderId, made, { wait });
    const there = await drive.stat(id);
    if (!there || there.md5 !== made.md5 || there.bytes !== made.bytes) {
      throw refused("The copy in Google Drive is not the same as the file " +
        "that was sent. It will be made again.");
    }
    return { name: made.name, records: made.records, bytes: made.bytes,
      at: made.at };
  } finally {
    await fs.promises.rm(dir, { recursive: true, force: true });
  }
}

/** How the nightly copy stands, for the CEO's screen. */
async function driveBackupState(db, driveState) {
  const d = (await db.doc(STATE).get()).data() || {};
  const s = await driveState();
  return { connected: s.connected === true && s.state !== "expired",
    folder: FOLDER, at: d.at || "", name: d.name || "",
    records: d.records || 0, bytes: d.bytes || 0,
    error: s.connected ? d.error || "" : "" };
}

/**
 * One try. `force` is the CEO's “Back up now”; without it a night that
 * already has its copy is left alone. Answers { ok, skipped?, error? }.
 */
async function runDriveBackup(db, { drive, driveState, by = "nightly",
  force = false, now = new Date(), wait } = {}) {
  const ref = db.doc(STATE);
  const at = now.toISOString();
  const start = await db.runTransaction(async (tx) => {
    const d = (await tx.get(ref)).data() || {};
    if (!force && d.at && now - Date.parse(d.at) < EVERY_MS) return "done";
    if (d.busySince && now - Date.parse(d.busySince) < BUSY_MS) return "busy";
    tx.set(ref, { busySince: at, triedAt: at }, { merge: true });
    return "go";
  });
  if (start !== "go") {
    return { ok: false, skipped: start, error: start === "busy"
      ? "A copy is being made right now." : "" };
  }
  const finish = (fields) => ref.set({ ...fields, busySince: "" },
    { merge: true });
  try {
    const s = await driveState();
    if (!s.connected) throw new DriveError("notConnected", "not connected");
    if (!force) {
      const { total } = await countCollections(db);
      if (total > maxRecords()) {
        throw refused(`There are ${total.toLocaleString("en")} records, more ` +
          "than the nightly copy may read on the current Firebase plan.");
      }
    }
    const made = await copyToDrive(db, drive, { by, now, wait });
    await finish({ ...made, error: "" });
    await db.collection("activity").doc().set({ user: by,
      action: "Backup copied to Google Drive",
      detail: `${made.records} records, ${made.name}`,
      at: made.at, module: "settings" });
    return { ok: true, ...made };
  } catch (e) {
    await finish({ error: words(e) });
    if (!(e instanceof DriveError)) throw e;
    return { ok: false, error: words(e) };
  }
}

module.exports = { runDriveBackup, driveBackupState, copyToDrive, FOLDER,
  STATE };
