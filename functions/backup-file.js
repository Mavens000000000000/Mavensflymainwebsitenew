"use strict";

/**
 * One full copy of the database, as one JSON file. Every backup is
 * written here: the CEO's download, the nightly copy on the server
 * (safeguards.js) and the copy kept in the company Google Drive
 * (offsite-backup.js). tool/backup/restore.mjs reads it back.
 *
 *   {"meta":{at, by, format, leftOut},"data":{
 *   "<collection>":{
 *   "<id>":{...},
 *   "<id>":{...}
 *   },
 *   "nested.<kind>":{
 *   "<full path>":{...}
 *   }
 *   },"counts":{"<collection>": n, "nested.<kind>": n}}
 *
 * One record to a line, so a file too large to hold in memory can still
 * be read. `counts` comes last, so a file that was cut short does not
 * parse and cannot pass for a whole one.
 *
 * Reads only. Records are read a page at a time and written as they
 * come: attachments are kept in the database, and holding all of them in
 * memory at once would take the server down with them.
 */
const crypto = require("node:crypto");
const { once } = require("node:events");
const fs = require("node:fs");
const path = require("node:path");
const { pipeline } = require("node:stream/promises");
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

/** Kinds whose records hold a file, up to 1 MB each: small pages. */
const HEAVY = new Set(["blob", "files", "parts"]);

/**
 * Keys and passwords (e-mail, WhatsApp, the Drive sign-in) stay out: the
 * file is carried about, and they are typed in again after a restore.
 */
const LEFT_OUT = ["secrets"];

/** Every record of a query, a page at a time, in the order of its id. */
async function* pages(query, size) {
  // eslint-disable-next-line global-require
  const { FieldPath } = require("firebase-admin/firestore");
  const byId = query.orderBy(FieldPath.documentId()).limit(size);
  let docs = [];
  do {
    // eslint-disable-next-line no-await-in-loop
    docs = count("backup", await (docs.length
      ? byId.startAfter(docs[docs.length - 1]) : byId).get()).docs;
    if (docs.length) yield docs;
  } while (docs.length === size);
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
 * the reader is slower than the database. Answers { records, counts }.
 */
async function writeBackup(db, write, { at = new Date().toISOString(),
  by = "nightly" } = {}) {
  const counts = {};
  let records = 0;
  const section = async (name, query, size, keyOf) => {
    let n = 0;
    await write(`${Object.keys(counts).length ? ",\n" : ""}${
      JSON.stringify(name)}:{\n`);
    for await (const docs of pages(query, size)) {
      for (const d of docs) {
        const key = keyOf(d);
        if (key == null) continue;
        // eslint-disable-next-line no-await-in-loop
        await write(`${n ? ",\n" : ""}${JSON.stringify(key)}:${
          JSON.stringify(d.data() || {}, plain)}`);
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
    .filter((n) => !LEFT_OUT.includes(n)).sort();
  for (const n of names) {
    // eslint-disable-next-line no-await-in-loop
    await section(n, db.collection(n), 300, (d) => d.id);
  }
  for (const n of NESTED) {
    // A group also holds the top-level collection of that name, which is
    // already in the file.
    // eslint-disable-next-line no-await-in-loop
    await section(`nested.${n}`, db.collectionGroup(n),
      HEAVY.has(n) ? 20 : 300,
      (d) => (d.ref.path.split("/").length > 2 ? d.ref.path : null));
  }
  await write(`\n},"counts":${JSON.stringify(counts)}}`);
  return { records, counts };
}

/**
 * The same file, packed, in folder `dir`. It carries its name only once
 * it is whole; until then it ends in .part.
 */
async function packBackup(db, dir, { by = "nightly", now = new Date() } = {}) {
  await fs.promises.mkdir(dir, { recursive: true, mode: 0o700 });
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
    await fs.promises.rm(part, { force: true });
    throw e;
  }
}

module.exports = { writeBackup, packBackup, FORMAT, NESTED, LEFT_OUT };
