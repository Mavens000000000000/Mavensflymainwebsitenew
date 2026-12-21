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
 * settings/driveBackup remembers the last good copy, why the last try
 * failed, how large a copy is and what the copies of the day have read:
 * times, figures and a word, no customer data.
 */
const fs = require("node:fs");
const os = require("node:os");
const { setTimeout: sleep } = require("node:timers/promises");
const { packBackup, copyTo, hasRoom, tempFolder, clearLeftovers, NESTED } =
  require("./backup-file.js");
const { DriveError, retryable } = require("./document-vault.js");
const { countCollections } = require("./live-facts.js");
const { backupDir, listBackups, pruneBackups } = require("./safeguards.js");

const FOLDER = "MavensFLY backups (private)";
const STATE = "settings/driveBackup";
/** Parts of 8 MB: Drive wants a multiple of 256 KB. */
const PART = 8 * 1024 * 1024;
const HOUR = 60 * 60 * 1000;
/**
 * One reading a night. The night's tries run from 2:20 to 6:20, so six
 * hours cover them all, and a copy made by hand during the day or the
 * evening never takes the place of the next night's.
 */
const EVERY_MS = 6 * HOUR;
/** Two servers run side by side while a new version starts. */
const BUSY_MS = 30 * 60 * 1000;
/** Two nights without a copy are said out loud, even if nothing failed. */
const LATE_MS = 48 * HOUR;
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

/**
 * The most that all copies of one day read together, by night and by hand:
 * 35,000 of the 50,000. A download is never refused, but it counts. What
 * is left is half as much again as the work is meant to read in a day
 * (tool/rules/readvolume.test.mjs). The day is Google's: it begins at
 * midnight in California, which is noon or 1 pm in Lahore. A copy made in
 * the afternoon and the one of the night after it are paid from the same
 * day.
 */
const dayRecords = () => 1.4 * maxRecords();
const googleDay = (t) => new Intl.DateTimeFormat("en-CA",
  { timeZone: "America/Los_Angeles" }).format(t);
const spent = (d, now) => (d.readDay === googleDay(now) ? d.readSum || 0 : 0);

/**
 * Adds `n` records to what the copies of the day have read. A copy does it
 * before it reads: a server that goes down meanwhile has read them all the
 * same. Answers the day and its sum; or null, and writes nothing, when the
 * sum would be more than `most`.
 */
async function spend(db, n, { now = new Date(), most = Infinity,
  note = {} } = {}) {
  const ref = db.doc(STATE);
  return db.runTransaction(async (tx) => {
    const d = (await tx.get(ref)).data() || {};
    const day = { readDay: googleDay(now), readSum: spent(d, now) + n };
    if (day.readSum > most) return null;
    tx.set(ref, { ...day, ...note }, { merge: true });
    return day;
  });
}

/**
 * What the CEO reads for each fault: what happened, and the next step.
 * SEEN: a look at the Drive shows it, and shows when it is put right.
 */
const SEEN = {
  notConnected: "Google Drive is not connected. Connect it in Documents.",
  auth: "The Google Drive sign-in has expired. Connect it again in Documents.",
  otherAccount: "Google Drive is connected to an account that is not the " +
    "company's. Connect the company account in Documents.",
  unknownAccount: "Google did not say whose Drive this is. Connect the " +
    "company account again in Documents.",
  full: "The company Google Drive is full. Free some space in it.",
  space: "The company Google Drive has too little space left for a copy. " +
    "Free some space in it.",
};
/** A look at the folder shows these. */
const SHARED = {
  shared: `The folder “${FOLDER}” in Google Drive is shared with other ` +
    "people. Stop sharing it.",
  sharedLate: `The folder “${FOLDER}” in Google Drive was shared while a ` +
    "copy was going into it, so other people can open that copy. Stop " +
    "sharing the folder.",
};
/** Another copy is the way out: `words` adds when it can be made. */
const RETRY = {
  quota: "The company Google Drive did not take the copy: it is full. Free " +
    "some space in it.",
  different: "The copy in Google Drive is not the same as the file that " +
    "was sent.",
  busy: "Google Drive was too busy.",
  network: "Google Drive could not be reached.",
  exhausted: "The database has answered all it may for one day.",
  day: "The database was already read for a copy in the last 24 hours, and " +
    "reading it again now could stop the console for everybody.",
  wasShared: `The folder “${FOLDER}” in Google Drive was shared with other ` +
    "people when the last copy was due. Stop sharing it.",
  half: "The last try stopped half-way.",
  late: "No copy was made since then.",
  never: "",
  ready: "Google Drive is ready now.",
};
/** Nothing the CEO can put right. */
const TELL = {
  refused: "Google Drive refused the copy. Tell the developer.",
  disk: "The server's disk had too little space left for a copy. Tell the " +
    "developer.",
  file: "The server could not write the file. Tell the developer.",
  gone: "The copies are no longer in the folder on the server. Tell the " +
    "developer.",
  other: "The copy could not be made. Tell the developer.",
};
const BUTTON = "“Back up now” under Invoices & Receipts › Month-end.";
const PRESS = `Press ${BUTTON}`;
/** The same step once Google's next day has begun, by the clock in Lahore. */
function later(now) {
  const date = new Date(+now + 5 * HOUR).toISOString().slice(0, 10);
  const begun = googleDay(new Date(`${date}T08:00:00Z`)) === googleDay(now);
  return `${begun ? "Tomorrow after" : "After"} 1 pm, press ${BUTTON}`;
}
/** The step at this moment: a press that would be refused is not asked for. */
const step = (d, now) => (spent(d, now) + (d.counted || 0) > dayRecords()
  ? later(now) : PRESS);

/** The sentence for one of these. */
function words(kind, { again = PRESS, counted = 0 } = {}) {
  if (kind === "many") {
    return `There are ${counted.toLocaleString("en")} records, more than ` +
      `the ${maxRecords().toLocaleString("en")} an automatic copy may read. ` +
      "Use “Download full backup” in Settings: it always works.";
  }
  if (kind in RETRY) return `${RETRY[kind]} ${again}`.trim();
  return SEEN[kind] || SHARED[kind] || TELL[kind] || TELL.other;
}

/** What sort of fault an error is; "" for none. */
function kindOf(e) {
  if (!e) return "";
  if (e instanceof DriveError) return e.kind;
  if (/RESOURCE_EXHAUSTED|Quota exceeded/i.test(String(e))) return "exhausted";
  if (["ENOSPC", "EDQUOT"].includes(e.code)) return "disk";
  return e.syscall ? "file" : "other";
}
const no = (kind) => new DriveError(kind, kind);

/** What a press of the button answers when the run itself broke off. */
const brokenOff = (e, now = new Date()) =>
  words(kindOf(e), { again: later(now) });

/**
 * What keeps a copy of `need` bytes out of the Drive, going by what
 * driveState() answers (server/documents.js); "" when nothing does.
 */
function driveProblem(s, need = 0) {
  if (!s.connected) return "notConnected";
  if (s.shared) return "shared";
  // The other states have the names of their faults.
  const kind = { connected: "", expired: "auth", unreachable: "network" }[
    s.state] ?? s.state;
  return kind || (s.free != null && s.free < need ? "space" : "");
}

/**
 * The id of the private folder, made again if it was thrown away; throws
 * when the Drive or the folder may not be given a copy.
 */
async function openFolder(drive, s, need) {
  const problem = driveProblem(s, need);
  if (problem) throw no(problem);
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
 * The server's own folder, made when it is not there; throws when it may
 * not be given a copy.
 */
async function openOwnFolder(folder, need) {
  await fs.promises.mkdir(folder, { recursive: true, mode: 0o700 });
  await fs.promises.access(folder, fs.constants.W_OK);
  if (!await hasRoom(folder, need)) throw no("disk");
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
 * `why` for the log. Throws when the database itself does not answer, or
 * when the file could not be made.
 */
async function runDriveBackup(db, { drive, driveState, by = "nightly",
  force = false, now = new Date(), wait = sleep } = {}) {
  const ref = db.doc(STATE);
  const at = now.toISOString();
  const within = (t, ms) => Math.abs(now - Date.parse(t || "")) < ms;
  let d = {}; // the state, with what this try finds out
  const start = await db.runTransaction(async (tx) => {
    d = (await tx.get(ref)).data() || {};
    if (!force && within(d.readAt, EVERY_MS)) return "done";
    if (within(d.busySince, BUSY_MS)) return "busy";
    tx.set(ref, { busySince: at, triedAt: at }, { merge: true });
    return "go";
  });
  if (start !== "go") {
    return { ok: false, skipped: start, error: start === "busy"
      ? "A copy is being made right now. Look again in half an hour." : "" };
  }

  const folder = backupDir();
  // Known before anything can fail, so that a fault is noted for each.
  let places = folder ? ["drive", "server"] : ["drive"];
  const lost = {}; // a place that gets no copy, and why
  const open = (place) => places.includes(place) && !lost[place];
  const need = SPARE * (d.size || 0);
  let made = null;
  let temp = "";
  let leftovers = 0; // files that the system does not let go of
  let broken = null;
  /** One place's own part. When it fails, the other place goes on. */
  const part = async (place, work) => {
    if (!open(place)) return;
    try {
      await work();
    } catch (e) {
      lost[place] = e;
    }
  };
  try {
    leftovers = await clearLeftovers(folder, BUSY_MS);
    const s = await driveState();
    if (folder && !s.connected) places = ["server"];
    // Whatever can say no is asked before the database is read.
    await part("drive", () => openFolder(drive, s, need));
    await part("server", () => openOwnFolder(folder, need));
    // What goes to the Drive is made in a temporary folder: the server's own
    // backup folder can then fail without costing the Drive its copy. Only
    // when there is no room for that, the server's folder serves both.
    await part("drive", async () => {
      if (await hasRoom(os.tmpdir(), need)) temp = await tempFolder();
      else if (!open("server")) throw no("disk");
    });
    if (places.some(open)) {
      d.counted = (await countCollections(db,
        { nested: NESTED, strict: true })).total;
      if (d.counted > maxRecords()) throw no("many");
      const day = await spend(db, d.counted, { now, most: dayRecords(),
        note: { readAt: at, counted: d.counted } });
      if (!day) {
        // The copy that has used up the day stands for this night's too. If
        // it failed, or stopped half-way, that stays on the screen.
        await ref.set({ busySince: d.busySince || "", counted: d.counted },
          { merge: true });
        return { ok: false, skipped: "day",
          error: words("day", { again: later(now) }) };
      }
      d = { ...d, ...day };
      made = await packBackup(db, temp || folder, { by, now });
      d.size = made.bytes;
      await part("server", async () => {
        if (temp) await copyTo(made, folder);
        await pruneBackups();
      });
      await part("drive", () => putInDrive(drive, driveState, made, wait));
    }
  } catch (e) {
    if (!(e instanceof DriveError)) broken = e;
    d.size = Math.max(d.size || 0, e.packed || 0);
    for (const p of places) lost[p] = lost[p] || e;
  } finally {
    if (temp) {
      await fs.promises.rm(temp, { recursive: true, force: true })
        .catch(() => { leftovers += 1; }); // the next copy tries again
    }
  }

  const good = made && { name: made.name, records: made.records,
    bytes: made.bytes, at: made.at, oneMoment: made.oneMoment };
  // The size of every file that was made, wherever it could not go: the
  // next try has to know how much room it needs before it reads.
  await ref.set({ busySince: "", counted: d.counted || 0, size: d.size || 0,
    ...(places.includes("drive") && { ...(lost.drive ? {} : good),
      why: kindOf(lost.drive) }),
    ...(places.includes("server") && { ...(lost.server ? {} : { serverAt: at }),
      serverWhy: kindOf(lost.server) }) }, { merge: true });
  if (places.includes("drive") && !lost.drive) {
    await db.collection("activity").doc().set({ user: by,
      action: "Backup copied to Google Drive",
      detail: `${made.records} records, ${made.name}`,
      at: made.at, module: "settings" });
  }
  if (broken) throw broken;

  const without = places.filter((p) => lost[p]);
  const out = { ok: !without.length, ...good,
    ...(leftovers && { leftovers }) };
  if (out.ok) return out;
  const half = without.length < places.length;
  return { ...out, error: `${!half ? "" : lost.drive
    ? "The copy is on the server, but not in Google Drive. "
    : "The copy is in Google Drive, but not on the server. "}${
    words(kindOf(lost[without[0]]), { again: step(d, now),
      counted: d.counted })}`,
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
  const s = await Promise.race([driveState({ folder: FOLDER }),
    sleep(wait, { connected: true, state: "unreachable" })]);
  // Not a number, and so never larger, when there is no such time.
  const older = (t, ms) => now - Date.parse(t || "") > ms;
  const say = (kind) => (kind
    ? words(kind, { again: step(d, now), counted: d.counted }) : "");
  // The server went down in the middle: nobody noted how that try ended.
  const half = older(d.busySince, BUSY_MS);

  const live = driveProblem(s, SPARE * (d.size || 0));
  // Put right since the last try? Only what Google has just shown counts:
  // no answer is not good news.
  const right = !live && (d.why in SEEN
    || (d.why in SHARED && s.shared === false));
  let why = "";
  if (live && live !== "network") why = s.connected || d.at ? live : "";
  else if (half) why = "half";
  else if (right) why = "ready";
  else if (d.why) why = d.why === "shared" ? "wasShared" : d.why;
  else if (older(d.at || s.since, LATE_MS)) why = d.at ? "late" : "never";

  const newest = (here.files[0] || {}).at || "";
  let serverWhy = "";
  if (half && newest.slice(0, 16) < d.busySince.slice(0, 16)) serverWhy = "half";
  else if (d.serverWhy) serverWhy = d.serverWhy;
  else if (d.serverAt && !newest) serverWhy = "gone";
  else if (older(newest, LATE_MS)) serverWhy = "late";
  const serverError = here.configured && (here.error || say(serverWhy));

  return { ...here, ...(serverError ? { error: serverError } : {}), drive: {
    connected: s.connected === true && s.state !== "expired",
    folder: FOLDER, at: d.at || "", name: d.name || "",
    records: d.records || 0, bytes: d.bytes || 0, error: say(why) } };
}

module.exports = { runDriveBackup, backupState, spend, words, brokenOff,
  KINDS: ["many", ...[SEEN, SHARED, RETRY, TELL].flatMap(Object.keys)],
  FOLDER, STATE, MAX_RECORDS };
