"use strict";

/**
 * One full copy of the database, as one JSON file. Every backup is
 * written here: the CEO's download, and the nightly copy for the company
 * Google Drive and the server's own folder (offsite-backup.js).
 * tool/backup/restore.mjs reads it back.
 *
 *   {"meta":{at, by, format, leftOut},"data":{
 *   "<collection>":{
 *   "<id>":{...},
 *   "<id>":{...}
 *   },
 *   "nested.<kind>":{
 *   "<full path>":{...}
 *   }
 *   },"counts":{"<collection>": n, "nested.<kind>": n},"oneMoment":true}
 *
 * One record to a line, so a file too large to hold in memory can still
 * be read. `counts` comes at the end, so a file that was cut short does
 * not parse and cannot pass for a whole one. `oneMoment` says whether
 * every record is as it stood at the same moment.
 *
 * Reads only. Records are read a page at a time and written as they
 * come: attachments are kept in the database, and holding all of them in
 * memory at once would take the server down with them.
 */
const crypto = require("node:crypto");
const { once } = require("node:events");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { pipeline } = require("node:stream/promises");
const { setTimeout: sleep } = require("node:timers/promises");
const zlib = require("node:zlib");
const { count } = require("./read-meter.js");

const FORMAT = "mavensfly-backup-1";

/**
 * Records kept inside another record: a booking's timeline, a lead's
 * notes, a hotel request's supplier cost, the bytes of a receipt.
 * Firestore does not list these with the record they belong to, so a
 * copy of the collections alone leaves them out without a word.
 * tool/rules/backup.test.mjs fails when the database rules or the server
 * name a kind that is missing here.
 */
const NESTED = ["blob", "documents", "files", "mySheet", "notes", "parts",
  "private", "timeline", "versions"];

/**
 * Records to a page, for every kind. The website's booking form keeps the
 * bank receipt inside the booking itself, close to 1 MB, so any page can
 * be a page of files: 300 of them are more than the server has memory.
 * Reads are counted by the record, so small pages cost nothing.
 */
const PAGE = 20;

/**
 * Keys and passwords stay out: the file is carried about, and they are
 * typed in again after a restore. All of `secrets` (e-mail, WhatsApp, AI,
 * the Drive sign-in), and these fields of the settings:
 *   sheetToken          opens the Sheet Gateway
 *   googleSheetsApiKey  the Google Sheets key
 *   tpToken             the old live-fares partner; nothing writes it any
 *                       more, but the record may still hold it
 * The two script addresses beside sheetToken stay in: the scripts answer
 * nothing without that token. tool/rules/backup.test.mjs checks both
 * scripts, and that no other key is saved with the settings.
 */
const SECRETS = "secrets";
const KEY_FIELDS = { integrations: ["sheetToken", "googleSheetsApiKey"],
  ticketing: ["tpToken"] };
const LEFT_OUT = [SECRETS, ...Object.entries(KEY_FIELDS).flatMap(
  ([id, fields]) => fields.map((f) => `settings/${id}.${f}`))];

/** What is written of a record. */
function contents(collection, d) {
  const data = d.data() || {};
  if (collection === "settings") {
    for (const f of KEY_FIELDS[d.id] || []) delete data[f];
  }
  return data;
}

/**
 * Reads pages as the database stood at one moment, the time of the first
 * page. An invoice and its ledger entry that are saved together while the
 * copy is being made are then both in it or both missing. Google keeps
 * that moment for an hour. When it does not answer for it, the rest is
 * read as it stands now and `oneMoment()` says so: a copy is worth more
 * than none. No record is read twice for this.
 */
function atOneMoment(db) {
  let moment; // not known before the first page; null when there is none
  return {
    oneMoment: () => !!moment,
    async page(query) {
      // The library repeats an ordinary read when the line drops, but not
      // a read at a given time, and the night has only this one reading.
      for (let miss = 0; moment; miss += 1) {
        try {
          // eslint-disable-next-line no-await-in-loop
          return await db.runTransaction((tx) => tx.get(query),
            { readOnly: true, readTime: moment });
        } catch {
          if (miss === 2) moment = null;
          // eslint-disable-next-line no-await-in-loop
          else await sleep((miss + 1) * 1000);
        }
      }
      const snap = await query.get();
      if (moment === undefined) moment = snap.readTime || null;
      return snap;
    },
  };
}

/**
 * Every record of a query, a page at a time, in the order of its id. Only
 * the last record of a page is kept while the next one is fetched.
 */
async function* pages(reader, query) {
  // eslint-disable-next-line global-require
  const { FieldPath } = require("firebase-admin/firestore");
  const byId = query.orderBy(FieldPath.documentId()).limit(PAGE);
  let last = null;
  let full = true;
  while (full) {
    // eslint-disable-next-line no-await-in-loop
    const { docs } = count("backup", await reader.page(
      last ? byId.startAfter(last) : byId));
    last = docs[docs.length - 1];
    full = docs.length === PAGE;
    if (docs.length) yield docs;
  }
}

/**
 * Values JSON has no word for, written so that a restore can tell them
 * from ordinary text. A time writes itself: {_seconds, _nanoseconds}.
 */
function plain(key, value) {
  const raw = this[key];
  if (raw instanceof Uint8Array) {
    return { _bytes: Buffer.from(raw).toString("base64") };
  }
  if (raw && typeof raw === "object" && typeof raw.path === "string" &&
      typeof raw.onSnapshot === "function") return { _ref: raw.path };
  if (typeof raw === "number" && !Number.isFinite(raw)) {
    return { _number: String(raw) };
  }
  return value;
}

/**
 * Writes the file through `write(text)`, which may answer a promise when
 * the reader is slower than the database. `onPage(n)` hears of every page
 * as it is read, so that a copy somebody stops half-way is counted too.
 * Answers { records, counts, oneMoment }.
 */
async function writeBackup(db, write, { at = new Date().toISOString(),
  by = "nightly", onPage = () => {} } = {}) {
  const reader = atOneMoment(db);
  const counts = {};
  let records = 0;
  const section = async (name, query, keyOf) => {
    let n = 0;
    await write(`${Object.keys(counts).length ? ",\n" : ""}${
      JSON.stringify(name)}:{\n`);
    for await (const docs of pages(reader, query)) {
      onPage(docs.length);
      for (const d of docs) {
        const key = keyOf(d);
        if (key == null) continue;
        // eslint-disable-next-line no-await-in-loop
        await write(`${n ? ",\n" : ""}${JSON.stringify(key)}:${
          JSON.stringify(contents(name, d), plain)}`);
        n += 1;
      }
    }
    await write(n ? "\n}" : "}");
    counts[name] = n;
    records += n;
  };

  await write(`{"meta":${JSON.stringify({ at, by, format: FORMAT,
    leftOut: LEFT_OUT })},"data":{\n`);
  const names = (await db.listCollections()).map((c) => c.id)
    .filter((n) => n !== SECRETS).sort();
  for (const n of names) {
    // eslint-disable-next-line no-await-in-loop
    await section(n, db.collection(n), (d) => d.id);
  }
  for (const n of NESTED) {
    // A group also holds the top-level collection of that name, which is
    // already in the file.
    // eslint-disable-next-line no-await-in-loop
    await section(`nested.${n}`, db.collectionGroup(n),
      (d) => (d.ref.path.split("/").length > 2 ? d.ref.path : null));
  }
  const oneMoment = reader.oneMoment();
  await write(`\n},"counts":${JSON.stringify(counts)},"oneMoment":${
    oneMoment}}`);
  return { records, counts, oneMoment };
}

/** The names this feature gives its files and its temporary folders. */
const NAME = /^mavensfly-backup-\d{4}-\d{2}-\d{2}T\d{4}\.json\.gz$/;
const HALF = /^mavensfly-backup-\d{4}-\d{2}-\d{2}T\d{4}\.json\.gz\.part$/;
const TEMP = /^mfly-backup-[A-Za-z0-9]{6}$/;

/** A folder of its own for a file on its way out, closed to other users. */
const tempFolder = () =>
  fs.promises.mkdtemp(path.join(os.tmpdir(), "mfly-backup-"));

/**
 * The same file, packed, in the folder `dir`, which is there already. It
 * carries its name only once it is whole; until then it ends in .part. An
 * error says in `packed` how many bytes there were by then: when the disk
 * was full, that is the least a copy needs.
 */
async function packBackup(db, dir, { by = "nightly", now = new Date() } = {}) {
  const at = now.toISOString();
  const name = `mavensfly-backup-${at.slice(0, 10)}T${
    at.slice(11, 16).replace(":", "")}.json.gz`;
  const part = path.join(dir, `${name}.part`);
  const gz = zlib.createGzip();
  const md5 = crypto.createHash("md5");
  let bytes = 0;
  const saved = pipeline(gz, async function* measure(chunks) {
    for await (const c of chunks) {
      md5.update(c);
      bytes += c.length;
      yield c;
    }
  }, fs.createWriteStream(part, { mode: 0o600 }));
  saved.catch(() => {}); // answered below; a full disk must not go unheard
  try {
    const made = await writeBackup(db, async (text) => {
      if (!gz.write(text)) await Promise.race([once(gz, "drain"), saved]);
    }, { at, by });
    gz.end();
    await saved;
    const file = path.join(dir, name);
    await fs.promises.rename(part, file);
    return { ...made, name, file, bytes, md5: md5.digest("hex"), at };
  } catch (e) {
    gz.destroy();
    await saved.catch(() => {});
    await fs.promises.rm(part, { force: true }).catch(() => {});
    throw Object.assign(e, { packed: bytes });
  }
}

/** Puts a finished file into a second folder, named in the same way. */
async function copyTo({ file, name }, dir) {
  const part = path.join(dir, `${name}.part`);
  try {
    await fs.promises.copyFile(file, part); // with its rights, 600
    await fs.promises.rename(part, path.join(dir, name));
  } catch (e) {
    await fs.promises.rm(part, { force: true }).catch(() => {});
    throw e;
  }
}

/** Is there room for `bytes` on the disk that holds the folder `dir`? */
async function hasRoom(dir, bytes) {
  const disk = await fs.promises.statfs(dir).catch(() => null);
  // A network drive may not say. Then the writing itself will tell.
  return !disk || !disk.blocks || disk.bavail * disk.bsize >= bytes;
}

/**
 * Removes what a copy leaves behind when the server stops half-way (a new
 * version, a crash): its temporary folder, and half-written files in
 * `folder`, the server's own backup folder. They hold passports and
 * nothing else would ever remove them. Only names given above, and only
 * what nobody has written to for `ms`: a copy may be running. A file the
 * system will not let go of is no reason to go without a copy; answers
 * how many there are, for the log.
 */
async function clearLeftovers(folder, ms) {
  let stuck = 0;
  const list = (dir) => fs.promises.readdir(dir).catch(() => []);
  const old = async (file) => {
    const st = await fs.promises.stat(file).catch(() => null);
    return !!st && Date.now() - st.mtimeMs > ms;
  };
  const drop = async (dir, names) => {
    for (const n of names) {
      const file = path.join(dir, n);
      // eslint-disable-next-line no-await-in-loop
      if (!await old(file)) continue;
      // eslint-disable-next-line no-await-in-loop
      await fs.promises.rm(file, { force: true }).catch(() => { stuck += 1; });
    }
  };
  for (const n of await list(os.tmpdir())) {
    if (!TEMP.test(n)) continue;
    const dir = path.join(os.tmpdir(), n);
    // eslint-disable-next-line no-await-in-loop
    if (!await old(dir)) continue;
    // eslint-disable-next-line no-await-in-loop
    await drop(dir, (await list(dir))
      .filter((f) => NAME.test(f) || HALF.test(f)));
    // Refused while anything is left in it.
    // eslint-disable-next-line no-await-in-loop
    await fs.promises.rmdir(dir).catch(() => {});
  }
  if (folder) await drop(folder, (await list(folder)).filter((f) => HALF.test(f)));
  return stuck;
}

module.exports = { writeBackup, packBackup, copyTo, hasRoom, tempFolder,
  clearLeftovers, FORMAT, NESTED, LEFT_OUT, NAME, PAGE };
