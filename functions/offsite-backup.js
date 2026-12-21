"use strict";

/**
 * The nightly copy of the database: in the company Google Drive, away from
 * the server and away from Firebase, and in the server's own folder when
 * it has one (BACKUP_DIR). One packed file (backup-file.js) for both,
 * because every record of it is a paid read: the database is read once a
 * night, whatever goes wrong afterwards.
 *
 * In the Drive the file goes into a folder of its own at the top. It holds
 * every passport number and every amount, so no copy is put there while
 * the folder is shared with anybody or while the Drive is not the
 * company's. Nothing in the Drive is ever deleted here, old copies
 * included.
 *
 * settings/driveBackup remembers the last good copy and why the last try
 * failed: times, counts and a plain sentence, no customer data.
 */
const fs = require("node:fs");
const { setTimeout: sleep } = require("node:timers/promises");
const { packBackup, tempFolder, clearLeftovers, NESTED } =
  require("./backup-file.js");
const { DriveError, retryable } = require("./document-vault.js");
const { countCollections } = require("./live-facts.js");
const { backupDir, listBackups, pruneBackups } = require("./safeguards.js");

const FOLDER = "MavensFLY backups (private)";
const STATE = "settings/driveBackup";
/** Parts of 8 MB: Drive wants a multiple of 256 KB. */
const PART = 8 * 1024 * 1024;
/**
 * One reading a night. The night's tries run from 2:20 to 6:20, so six
 * hours cover them all, and a copy made by hand during the day or the
 * evening never takes the place of the next night's.
 */
const EVERY_MS = 6 * 60 * 60 * 1000;
/** Two servers run side by side while a new version starts. */
const BUSY_MS = 30 * 60 * 1000;
/** Two nights without a copy are said out loud, even if nothing failed. */
const LATE_MS = 48 * 60 * 60 * 1000;
/** A new copy is a little larger than the last one. */
const SPARE = 1.2;
/** The month-end window shows this too, and does not wait for Google. */
const LOOK_MS = 10 * 1000;

/**
 * The most records an automatic copy reads, the ones kept inside other
 * records counted too. A copy reads every record once, and the free
 * Firebase plan answers 50,000 reads a day before it stops the whole
 * business until the next day: the working day comes first.
 * BACKUP_MAX_RECORDS sets another figure (docs/COOLIFY_MIGRATION.md).
 */
const MAX_RECORDS = 25000;
const maxRecords = () => Number(process.env.BACKUP_MAX_RECORDS) || MAX_RECORDS;

/** What the CEO reads: what happened, and the one next step. */
const AGAIN = "Press “Back up now” under Invoices & Receipts › Month-end.";
const SAY = {
  notConnected: "Google Drive is not connected. Connect it in Documents.",
  auth: "The Google Drive sign-in has expired. Connect it again in Documents.",
  otherAccount: "Google Drive is connected to an account that is not the " +
    "company's. Connect the company account in Documents.",
  unknownAccount: "Google did not say whose Drive this is. Connect the " +
    "company account again in Documents.",
  quota: "The company Google Drive is full. Free some space in it.",
  space: "The company Google Drive has too little space left for a copy. " +
    "Free some space in it.",
  shared: `The folder “${FOLDER}” in Google Drive is shared with other ` +
    "people. Stop sharing it.",
  sharedLate: `The folder “${FOLDER}” in Google Drive was shared while a ` +
    "copy was going into it, so other people can open that copy. Stop " +
    "sharing the folder.",
  different: "The copy in Google Drive is not the same as the file that " +
    `was sent. ${AGAIN}`,
  busy: `Google Drive was too busy. ${AGAIN}`,
  network: `Google Drive could not be reached. ${AGAIN}`,
  refused: "Google Drive refused the copy. Tell the developer.",
};
const no = (kind, plain = SAY[kind]) =>
  Object.assign(new DriveError(kind, plain), { plain });

/** Any failure in a sentence the CEO can act on. */
function words(e) {
  if (e instanceof DriveError) return e.plain || SAY[e.kind] || SAY.network;
  if (/RESOURCE_EXHAUSTED|Quota exceeded/i.test(String(e))) {
    return "The database has answered all it may today. Try again after 1 pm.";
  }
  return e && e.syscall
    ? "The server could not write the file. Tell the developer."
    : "The copy could not be made. Tell the developer.";
}

/**
 * What keeps a copy of `need` bytes out of the Drive, going by what
 * driveState() answers (server/documents.js); null when nothing does.
 * `cause` marks a fault of this kind: once it is put right, asking again
 * shows that too.
 */
function driveProblem(s, need = 0) {
  const cause = !s.connected ? "notConnected"
    : { expired: "auth", full: "quota", unreachable: "network",
      otherAccount: "otherAccount", unknownAccount: "unknownAccount" }[s.state]
      || (s.free != null && s.free < need ? "space" : "");
  return cause ? Object.assign(no(cause), { cause }) : null;
}

/**
 * The id of the private folder, made again if it was thrown away; throws
 * when the Drive or the folder may not be given a copy.
 */
async function openFolder(drive, s, need) {
  const problem = driveProblem(s, need);
  if (problem) throw problem;
  let id = await drive.folder([], { root: FOLDER });
  let there = await drive.stat(id);
  if (!there) {
    id = await drive.folder([], { root: FOLDER, fresh: true });
    there = await drive.stat(id);
  }
  if (!there || there.shared) throw no("shared");
  return id;
}

/**
 * Asks Drive again, a little later each time, while it is only busy or out
 * of reach: the database has been read by now, and is not read again
 * tonight.
 */
async function patient(ask, wait) {
  for (let misses = 1; ; misses += 1) {
    try {
      // eslint-disable-next-line no-await-in-loop
      return await ask();
    } catch (e) {
      if (misses > 5 || !["busy", "network"].includes(e.kind)) throw e;
      // eslint-disable-next-line no-await-in-loop
      await wait(misses * misses * 2000);
    }
  }
}

/** Sends the file in parts, picking up where Drive stopped listening. */
async function send(drive, folderId, made, wait) {
  const session = await patient(() => drive.open({ name: made.name,
    mime: "application/gzip", size: made.bytes, folderId }), wait);
  const file = await fs.promises.open(made.file, "r");
  try {
    let at = 0;
    let furthest = 0;
    let misses = 0;
    for (;;) {
      let lost = null;
      try {
        const buf = Buffer.alloc(Math.min(PART, made.bytes - at));
        await file.read(buf, 0, buf.length, at);
        const r = await drive.send(session, buf, at, made.bytes);
        if (r.done) return r.fileId;
        at = r.received;
      } catch (e) {
        if (!retryable(e)) throw e;
        lost = e;
      }
      const moved = at > furthest;
      if (moved) {
        furthest = at;
        misses = 0;
      }
      if (moved && !lost) continue;
      // An answer that keeps nothing of what was sent is a miss as well:
      // without this the same part went out again and again, for ever.
      misses += 1;
      if (misses > 5) {
        throw lost || new DriveError("busy", "keeps nothing of what is sent");
      }
      await wait(misses * misses * 2000);
      const r = await drive.progress(session, made.bytes)
        .catch(() => null);
      if (r && r.done) return r.fileId;
      if (r) at = r.received;
    }
  } finally {
    await file.close();
  }
}

/**
 * Puts the file in the Drive and reads back what Drive holds of it.
 * Everything is asked once more first: the reading took minutes, and in
 * that time the folder may have been shared or the Drive filled up.
 */
async function putInDrive(drive, driveState, made, wait) {
  const folderId = await patient(async () =>
    openFolder(drive, await driveState(), made.bytes), wait);
  const id = await send(drive, folderId, made, wait);
  const there = await patient(() => drive.stat(id), wait);
  if (!there || there.md5 !== made.md5 || there.bytes !== made.bytes) {
    throw no("different");
  }
  if (there.shared) throw no("sharedLate");
}

/**
 * One try, for the Drive and for the server's own folder. `force` is the
 * CEO's “Back up now”; without it a night that has been read is left
 * alone. Answers { ok, skipped?, error? }; `error` is for the screen,
 * `why` for the log. Throws when the database itself does not answer.
 */
async function runDriveBackup(db, { drive, driveState, by = "nightly",
  force = false, now = new Date(), wait = sleep } = {}) {
  const ref = db.doc(STATE);
  const at = now.toISOString();
  const within = (t, ms) => Math.abs(now - Date.parse(t || "")) < ms;
  let last = {};
  const start = await db.runTransaction(async (tx) => {
    last = (await tx.get(ref)).data() || {};
    if (!force && within(last.readAt, EVERY_MS)) return "done";
    if (within(last.busySince, BUSY_MS)) return "busy";
    tx.set(ref, { busySince: at, triedAt: at }, { merge: true });
    return "go";
  });
  if (start !== "go") {
    return { ok: false, skipped: start, error: start === "busy"
      ? "A copy is being made right now. Look again in half an hour." : "" };
  }

  const folder = backupDir();
  const lost = {}; // a place that gets no copy, and why
  let places = ["drive"];
  let counted = last.counted || 0;
  let made = null;
  let temp = "";
  let broken = null; // the database did not answer
  /** One place's own part. When it fails, the other place goes on. */
  const part = async (place, work) => {
    if (!places.includes(place) || lost[place]) return;
    try {
      await work();
    } catch (e) {
      lost[place] = e;
    }
  };
  try {
    await clearLeftovers(folder, BUSY_MS);
    const s = await driveState();
    if (folder) places = s.connected ? ["drive", "server"] : ["server"];
    // Whatever can say no is asked before the database is read.
    await part("drive", () => openFolder(drive, s, SPARE * (last.bytes || 0)));
    await part("server", async () => {
      await fs.promises.mkdir(folder, { recursive: true, mode: 0o700 });
      await fs.promises.access(folder, fs.constants.W_OK);
    });
    if (places.some((p) => !lost[p])) {
      counted = (await countCollections(db,
        { nested: NESTED, strict: true })).total;
      if (counted > maxRecords()) {
        throw no("many", `There are ${counted.toLocaleString("en")} records, ` +
          `more than the ${maxRecords().toLocaleString("en")} an automatic ` +
          "copy may read. Use “Download full backup” in Settings: it always " +
          "works.");
      }
      const stays = places.includes("server") && !lost.server;
      if (!stays) temp = await tempFolder();
      await ref.set({ readAt: at, counted }, { merge: true });
      made = await packBackup(db, stays ? folder : temp, { by, now });
      await part("drive", () => putInDrive(drive, driveState, made, wait));
      if (stays) await pruneBackups();
    }
  } catch (e) {
    if (!(e instanceof DriveError)) broken = e;
    for (const p of places) lost[p] = lost[p] || e;
  } finally {
    if (temp) await fs.promises.rm(temp, { recursive: true, force: true });
  }

  const say = (p) => (lost[p] ? words(lost[p]) : "");
  const good = made && { name: made.name, records: made.records,
    bytes: made.bytes, at: made.at, oneMoment: made.oneMoment };
  await ref.set({ busySince: "", counted,
    ...(places.includes("drive") && { ...(lost.drive ? {} : good),
      error: say("drive"), cause: (lost.drive || {}).cause || "" }),
    ...(places.includes("server") && { ...(lost.server ? {} : { serverAt: at }),
      serverError: say("server") }) }, { merge: true });
  if (places.includes("drive") && !lost.drive) {
    await db.collection("activity").doc().set({ user: by,
      action: "Backup copied to Google Drive",
      detail: `${made.records} records, ${made.name}`,
      at: made.at, module: "settings" });
  }
  if (broken) throw broken;

  const without = places.filter((p) => lost[p]);
  if (!without.length) return { ok: true, ...good };
  const half = without.length < places.length;
  return { ok: false, ...good, error: `${!half ? "" : lost.drive
    ? "The copy is on the server, but not in Google Drive. "
    : "The copy is in Google Drive, but not on the server. "}${
    say(without[0])}`,
  why: Object.fromEntries(without.map((p) =>
    [p, String(lost[p].message || lost[p]).slice(0, 200)])) };
}

/**
 * How the copies stand, for the CEO's screen. Each place on its own: when
 * its last good copy was made, and in `error` why there is none since,
 * with the next step. A place that was never set up has no error.
 */
async function backupState(db, driveState, now = new Date(), wait = LOOK_MS) {
  const d = (await db.doc(STATE).get()).data() || {};
  const here = await listBackups();
  const s = await Promise.race([driveState(),
    sleep(wait, { connected: true, state: "unreachable" })]);
  // Not a number, and so never larger, when there is no such time.
  const age = (t) => now - Date.parse(t || "");
  // The server went down in the middle: nobody wrote how that try ended.
  const half = age(d.busySince) > BUSY_MS
    ? `The last try stopped half-way. ${AGAIN}` : "";
  const late = (t, copy) => (age(t) > LATE_MS
    ? `${copy ? "No copy was made since then. " : ""}${AGAIN}` : "");

  const live = driveProblem(s, SPARE * (d.bytes || 0));
  let error = "";
  if (live && live.cause !== "network") {
    error = s.connected || d.at ? words(live) : "";
  } else {
    // A fault that has been put right since is not repeated.
    const last = d.cause && d.cause !== "network"
      ? `Google Drive is ready again. ${AGAIN}` : d.error;
    error = half || last || late(d.at || s.since, d.at);
  }

  const newest = (here.files[0] || {}).at || "";
  const serverError = here.configured && (here.error
    || (newest.slice(0, 16) < String(d.busySince || "").slice(0, 16) && half)
    || d.serverError
    || (d.serverAt && !newest
      ? "The copies are no longer in the folder on the server. Tell the " +
        "developer." : "")
    || late(newest, true));

  return { ...here, ...(serverError ? { error: serverError } : {}), drive: {
    connected: s.connected === true && s.state !== "expired",
    folder: FOLDER, at: d.at || "", name: d.name || "",
    records: d.records || 0, bytes: d.bytes || 0, error: error || "" } };
}

module.exports = { runDriveBackup, backupState, words, FOLDER, STATE,
  MAX_RECORDS };
