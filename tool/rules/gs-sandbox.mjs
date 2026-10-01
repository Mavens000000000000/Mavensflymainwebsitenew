// Enough of Apps Script to RUN the Gateway, not just read it.
//
// ── WHY ────────────────────────────────────────────────────────────────
//
// Everything we knew about the migration that emptied three real request
// rows we knew from the source: the shape was wrong, and the tests that
// caught it matched on the shape. That is a real check and it holds the
// line, but it cannot answer the question the owner actually asked —
// "run it, then run it again, then break it on purpose and show me the
// sheet is unchanged." Only executing it can answer that, and the only
// place it executes is Google's servers, on a live supplier's rates.
//
// So: a small fake of the handful of Apps Script objects the Gateway
// touches, backed by a plain 2-D array per tab. The Gateway source is
// loaded UNMODIFIED — no test-only branches, no injected seams — so what
// runs here is what runs there.
//
// It is deliberately shallow. Formatting, protection and conditional
// rules are recorded and otherwise ignored: none of them can lose a
// fare. Values, geometry and tab lifecycle are modelled properly,
// because those are what a migration can destroy.
import { readFileSync } from 'node:fs';

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');

/** Chainable do-nothing: every unknown setter returns the object. */
function chainable(obj, names) {
  for (const n of names) if (!obj[n]) obj[n] = () => obj;
  return obj;
}

const COSMETIC = ['setBackground', 'setFontWeight', 'setFontSize',
  'setDataValidation', 'setNumberFormat', 'setHorizontalAlignment',
  'setWrap', 'setNote', 'setFontColor', 'setBorder', 'setFontFamily',
  'setVerticalAlignment', 'setFontStyle', 'setHorizontalAlignments'];

// Every range operation is counted. The migration that emptied a live
// tab did roughly eight API calls per row; counting them is how "it is
// fast now" stops being an impression.
const STATS = { getValues: 0, setValues: 0, getRange: 0, copyTo: 0,
  deleteSheet: 0, insertColumnsAfter: 0, insertRowsAfter: 0 };
export function resetStats() {
  for (const k of Object.keys(STATS)) STATS[k] = 0;
  return STATS;
}

/** Protection objects are chained AND read back (removeEditors(getEditors())). */
function fakeProtection() {
  const p = {
    getEditors: () => [],
    canDomainEdit: () => false,
    getRangeName: () => '',
    getRange: () => null,
    remove: () => {},
  };
  return chainable(p, ['setDescription', 'removeEditors', 'setDomainEdit',
    'setWarningOnly', 'setRangeName', 'addEditor', 'addEditors',
    'setUnprotectedRanges']);
}

class FakeSheet {
  constructor(name, grid, maxRows, maxCols) {
    this.name = name;
    // grid is authoritative; maxRows/maxCols are the SHEET's size, which
    // is a different and larger thing — the distinction that produced
    // "Kolumnerna är utanför marginalerna".
    this.grid = grid || [[]];
    this.maxRows = maxRows || Math.max(this.grid.length, 100);
    this.maxCols = maxCols || Math.max(
      this.grid.reduce((m, r) => Math.max(m, r.length), 0), 26);
    this.hidden = false;
    this.tabColor = '';
    this.backgrounds = new Map();   // "r,c" -> colour
    this.validations = new Map();   // "r,c" -> rule
    this.formulas = new Map();      // "r,c" -> formula text
    this.throwOnSetValues = false;  // the deliberate mid-run failure
  }

  _cell(r, c) {
    while (this.grid.length < r) this.grid.push([]);
    const row = this.grid[r - 1];
    while (row.length < c) row.push('');
    return row;
  }

  getName() { return this.name; }
  // Over-grid (floating) images. Tests may push {row} entries onto
  // sheet.floatingImages to simulate a supplier's stray Ctrl+V.
  getImages() {
    return (this.floatingImages || []).map((f) => ({
      getAnchorCell: () => ({ getRow: () => f.row }),
    }));
  }
  // Stable numeric id, like the real gid. Derived from the name so a
  // test can predict it without extra bookkeeping.
  getSheetId() {
    let h = 0;
    for (const ch of this.name) h = (h * 31 + ch.charCodeAt(0)) & 0x7fffffff;
    return h;
  }
  setName(n) { this.name = n; return this; }
  hideSheet() { this.hidden = true; return this; }
  showSheet() { this.hidden = false; return this; }
  setTabColor(c) { this.tabColor = c; return this; }
  getMaxRows() { return this.maxRows; }
  getMaxColumns() { return this.maxCols; }

  getLastRow() {
    let last = 0;
    for (let r = 0; r < this.grid.length; r++) {
      if (this.grid[r].some((v) => v !== '' && v !== null && v !== undefined)) {
        last = r + 1;
      }
    }
    return last;
  }

  getLastColumn() {
    let last = 0;
    for (const row of this.grid) {
      for (let c = 0; c < row.length; c++) {
        if (row[c] !== '' && row[c] !== null && row[c] !== undefined) {
          last = Math.max(last, c + 1);
        }
      }
    }
    return last;
  }

  insertColumnsAfter(after, howMany) {
    STATS.insertColumnsAfter++;
    this.maxCols += howMany;
    return this;
  }

  insertRowsAfter(after, howMany) {
    STATS.insertRowsAfter++;
    this.maxRows += howMany;
    return this;
  }

  deleteRows(from, howMany) {
    this.grid.splice(from - 1, howMany);
    this.maxRows -= howMany;
    return this;
  }

  getRange(row, col, numRows, numCols) {
    const sheet = this;
    STATS.getRange++;
    const nR = numRows === undefined ? 1 : numRows;
    const nC = numCols === undefined ? 1 : numCols;
    // Apps Script refuses a range outside the sheet's own grid. This is
    // the check that made a 33-column sheet throw in Swedish.
    if (row + nR - 1 > sheet.maxRows || col + nC - 1 > sheet.maxCols) {
      throw new Error(
        `Those columns are out of bounds (sheet "${sheet.name}" is ` +
        `${sheet.maxRows}x${sheet.maxCols}, asked for ` +
        `${row + nR - 1}x${col + nC - 1})`);
    }
    const range = {
      getValues() {
        STATS.getValues++;
        const out = [];
        for (let r = row; r < row + nR; r++) {
          const line = [];
          for (let c = col; c < col + nC; c++) {
            const gr = sheet.grid[r - 1] || [];
            const v = gr[c - 1];
            line.push(v === undefined ? '' : v);
          }
          out.push(line);
        }
        return out;
      },
      getValue() { return range.getValues()[0][0]; },
      // What the OPERATOR sees — formatted strings. The fake has no
      // number formats, so this is getValues() stringified; the point
      // is that readLeadsSheet_ can call the same API the real Apps
      // Script offers.
      getDisplayValues() {
        return range.getValues().map((r) =>
          r.map((v) => (v === undefined || v === null ? '' : String(v))));
      },
      getA1Notation() {
        const a1 = (c) => {
          let out = '';
          for (let n = c; n > 0; n = Math.floor((n - 1) / 26)) {
            out = String.fromCharCode(65 + ((n - 1) % 26)) + out;
          }
          return out;
        };
        return `${a1(col)}${row}:${a1(col + nC - 1)}${row + nR - 1}`;
      },
      getRow: () => row,
      getColumn: () => col,
      getNumRows: () => nR,
      getNumColumns: () => nC,
      getSheet: () => sheet,
      setValues(vals) {
        STATS.setValues++;
        if (sheet.throwOnSetValues) {
          throw new Error('deliberate failure inside setValues');
        }
        if (vals.length !== nR || vals.some((v) => v.length !== nC)) {
          throw new Error(
            `The number of rows or columns in the data does not match ` +
            `the range (${nR}x${nC})`);
        }
        for (let r = 0; r < nR; r++) {
          const line = sheet._cell(row + r, col + nC - 1);
          for (let c = 0; c < nC; c++) line[col + c - 1] = vals[r][c];
        }
        return range;
      },
      setValue(v) { return range.setValues([[v]]); },
      getBackgrounds() {
        const out = [];
        for (let r = row; r < row + nR; r++) {
          const line = [];
          for (let c = col; c < col + nC; c++) {
            line.push(sheet.backgrounds.get(`${r},${c}`) || '#ffffff');
          }
          out.push(line);
        }
        return out;
      },
      setBackgrounds(vals) {
        for (let r = 0; r < nR; r++) {
          for (let c = 0; c < nC; c++) {
            sheet.backgrounds.set(`${row + r},${col + c}`, vals[r][c]);
          }
        }
        return range;
      },
      getDataValidations() {
        const out = [];
        for (let r = row; r < row + nR; r++) {
          const line = [];
          for (let c = col; c < col + nC; c++) {
            line.push(sheet.validations.get(`${r},${c}`) || null);
          }
          out.push(line);
        }
        return out;
      },
      setDataValidations(vals) {
        for (let r = 0; r < nR; r++) {
          for (let c = 0; c < nC; c++) {
            sheet.validations.set(`${row + r},${col + c}`, vals[r][c]);
          }
        }
        return range;
      },
      getFormulas() {
        const out = [];
        for (let r = row; r < row + nR; r++) {
          const line = [];
          for (let c = col; c < col + nC; c++) {
            line.push(sheet.formulas.get(`${r},${c}`) || '');
          }
          out.push(line);
        }
        return out;
      },
      setFormulas(vals) {
        for (let r = 0; r < nR; r++) {
          for (let c = 0; c < nC; c++) {
            sheet.formulas.set(`${row + r},${col + c}`, vals[r][c]);
          }
        }
        return range;
      },
      setFormula(f) { return range.setFormulas([[f]]); },
      clear() { return range.setValues(
        Array.from({ length: nR }, () => Array(nC).fill(''))); },
      protect() { return fakeProtection(); },
    };
    return chainable(range, COSMETIC);
  }

  getProtections() { return []; }
  protect() { return fakeProtection(); }
  setFrozenRows() { return this; }
  setFrozenColumns() { return this; }
  setColumnWidth() { return this; }
  hideColumns() { return this; }
  setConditionalFormatRules() { return this; }
  getConditionalFormatRules() { return []; }
  clear() { this.grid = [[]]; return this; }

  copyTo(ss) {
    STATS.copyTo++;
    const copy = new FakeSheet(
      `Copy of ${this.name}`,
      this.grid.map((r) => r.slice()),
      this.maxRows, this.maxCols);
    ss._sheets.push(copy);
    return copy;
  }
}

class FakeSpreadsheet {
  constructor(id, sheets) {
    this.id = id;
    this._sheets = sheets;
    this.tz = 'Asia/Karachi';
    // What a sheet created outside an English locale actually carries,
    // and the reason every date reached suppliers as "17 aug. 2026".
    this.locale = 'nl_NL';
  }
  getId() { return this.id; }
  getUrl() { return `https://docs.google.com/spreadsheets/d/${this.id}`; }
  getName() { return `sheet ${this.id}`; }
  getSpreadsheetLocale() { return this.locale; }
  setSpreadsheetLocale(l) { this.locale = l; return this; }
  getSheets() { return this._sheets.slice(); }
  getSheetByName(n) { return this._sheets.find((s) => s.name === n) || null; }
  insertSheet(n) {
    const s = new FakeSheet(n, [[]], 1000, 26);
    this._sheets.push(s);
    return s;
  }
  deleteSheet(s) {
    STATS.deleteSheet++;
    const i = this._sheets.indexOf(s);
    if (i === -1) throw new Error('sheet not in this spreadsheet');
    this._sheets.splice(i, 1);
  }
  setSpreadsheetTimeZone(tz) { this.tz = tz; return this; }
  getSpreadsheetTimeZone() { return this.tz; }
  setActiveSheet() { return this; }
  moveActiveSheet() { return this; }
  getRangeByName() { return null; }
}

/**
 * Load the real Gateway with a fake Apps Script under it.
 *
 * `drive` maps a spreadsheet id to a plain {tabName: rows} description,
 * where the first row is the header. Returns the Gateway's own functions
 * plus the live spreadsheet objects, so a test can look at the sheet the
 * way a human would after pressing the button.
 */
export function loadGateway({ drive = {}, now = '2026-08-16 08:30:00' } = {}) {
  const files = new Map();
  const spreadsheets = new Map();

  for (const [id, tabs] of Object.entries(drive)) {
    const sheets = Object.entries(tabs).map(([name, rows]) => {
      const grid = rows.map((r) => r.slice());
      const widest = grid.reduce((m, r) => Math.max(m, r.length), 0);
      // Real sheets are wider and taller than their data.
      return new FakeSheet(name, grid, Math.max(grid.length + 20, 100),
        Math.max(widest, 26));
    });
    spreadsheets.set(id, new FakeSpreadsheet(id, sheets));
    files.set(id, {
      id,
      name: `vendor ${id}`,
      sharing: 'PRIVATE',
      permission: 'NONE',
      editors: ['vendor@example.pk'],
      created: new Date('2026-08-01T00:00:00Z'),
    });
  }

  const props = new Map([['SHEET_TOKEN', 'GW-TOKEN-0123456789']]);

  const env = {
    SpreadsheetApp: {
      openById(id) {
        const ss = spreadsheets.get(id);
        if (!ss) throw new Error(`no spreadsheet with id ${id}`);
        return ss;
      },
      create(name) {
        const id = `new-${spreadsheets.size + 1}`;
        const ss = new FakeSpreadsheet(id, [new FakeSheet('Sheet1')]);
        spreadsheets.set(id, ss);
        files.set(id, { id, name, sharing: 'PRIVATE', permission: 'NONE',
          editors: [], created: new Date('2026-08-16T00:00:00Z') });
        return ss;
      },
      newDataValidation() {
        const b = {};
        return chainable(b, ['requireCheckbox', 'requireValueInList',
          'requireFormulaSatisfied', 'whenFormulaSatisfied', 'setAllowInvalid',
          'setHelpText', 'build']);
      },
      newConditionalFormatRule() {
        const b = {};
        return chainable(b, ['whenFormulaSatisfied', 'whenTextEqualTo',
          'whenNumberGreaterThan', 'setBackground', 'setFontColor',
          'setBold', 'setRanges', 'build']);
      },
      flush() {},
      ProtectionType: { SHEET: 'SHEET', RANGE: 'RANGE' },
      BorderStyle: { SOLID: 'SOLID' },
      WrapStrategy: { WRAP: 'WRAP', CLIP: 'CLIP' },
      DataValidationCriteria: { CHECKBOX: 'CHECKBOX' },
    },
    DriveApp: {
      Access: { PRIVATE: 'PRIVATE', ANYONE_WITH_LINK: 'ANYONE_WITH_LINK',
        ANYONE: 'ANYONE' },
      Permission: { NONE: 'NONE', VIEW: 'VIEW', EDIT: 'EDIT' },
      getFileById(id) {
        const f = files.get(id);
        if (!f) throw new Error(`no file ${id}`);
        return {
          getId: () => f.id,
          getName: () => f.name,
          getUrl: () => `https://docs.google.com/spreadsheets/d/${f.id}`,
          getMimeType: () => 'application/vnd.google-apps.spreadsheet',
          getDateCreated: () => f.created,
          getSharingAccess: () => f.sharing,
          getSharingPermission: () => f.permission,
          setSharing: (a, p) => { f.sharing = a; f.permission = p; },
          getEditors: () => f.editors.map((e) => ({ getEmail: () => e })),
          addEditor: (e) => { if (!f.editors.includes(e)) f.editors.push(e); },
          removeEditor: (e) => {
            const i = f.editors.indexOf(e);
            if (i === -1) throw new Error('not an editor');
            f.editors.splice(i, 1);
          },
          getParents: () => {
            let done = !f.parent;
            return {
              hasNext: () => !done,
              next: () => { done = true; return folders.get(f.parent); },
            };
          },
          moveTo: () => {},
        };
      },
      getRootFolder: () => folder('root'),
      getFoldersByName: (n) => folder('root').getFoldersByName(n),
      getFolderById: (id) => {
        const hit = folders.get(id);
        if (!hit) throw new Error(`no folder ${id}`);
        return hit;
      },
    },
    Utilities: {
      formatDate: () => now,
      computeDigest: () => [1, 2, 3],
      base64Encode: (s) => Buffer.from(String(s)).toString('base64'),
      sleep: () => {},
      DigestAlgorithm: { MD5: 'MD5', SHA_256: 'SHA_256' },
      Charset: { UTF_8: 'UTF_8' },
    },
    PropertiesService: {
      getScriptProperties: () => ({
        getProperty: (k) => (props.has(k) ? props.get(k) : null),
        setProperty: (k, v) => props.set(k, v),
        deleteProperty: (k) => props.delete(k),
      }),
    },
    // The rig runs one execution at a time, so the lock is always free;
    // what the rig checks is that every write ASKS for it (see
    // gatewaycontract.test.mjs §6).
    LockService: {
      getScriptLock: () => ({
        tryLock: () => true,
        waitLock: () => {},
        releaseLock: () => {},
        hasLock: () => true,
      }),
    },
    MimeType: { GOOGLE_SHEETS: 'application/vnd.google-apps.spreadsheet' },
    MailApp: {
      sendEmail: () => {},
      getRemainingDailyQuota: () => 100,
    },
    UrlFetchApp: { fetch: () => { throw new Error('no network in the rig'); } },
    ContentService: {
      createTextOutput: (t) => chainable({ getContent: () => t },
        ['setMimeType']),
      MimeType: { JSON: 'JSON' },
    },
    HtmlService: { createHtmlOutput: (h) => ({ getContent: () => h }) },
    Session: { getActiveUser: () => ({ getEmail: () => 'owner@example.com' }) },
    Logger: { log: () => {} },
  };

  // A real folder tree, because the sheet guard walks it: every action
  // refuses a sheet that is not under MavensFLY Procurement/Vendors, and
  // a rig that skipped that would be testing a Gateway with its safety
  // catch removed.
  const folders = new Map();
  function folder(name) {
    const id = `folder-${name}`;
    if (folders.has(id)) return folders.get(id);
    const children = new Map();
    const f = {
      getId: () => id,
      getName: () => name,
      getFiles: () => {
        const list = [...files.values()].filter((x) => x.parent === id);
        let i = 0;
        return {
          hasNext: () => i < list.length,
          next: () => env.DriveApp.getFileById(list[i++].id),
        };
      },
      getFoldersByName: (n) => {
        const hit = children.get(n);
        let done = !hit;
        return {
          hasNext: () => !done,
          next: () => { done = true; return hit; },
        };
      },
      createFolder: (n) => {
        const child = folder(n);
        children.set(n, child);
        return child;
      },
      createFile: () => ({ setName: () => ({ setSharing: () => {},
        getUrl: () => '' }), setSharing: () => {}, getUrl: () => '' }),
      addFile: () => {},
      removeFile: () => {},
    };
    folders.set(id, f);
    return f;
  }
  // The tree the Gateway expects to find, wired the way it wires it.
  const vendorsFolder = folder('root')
    .createFolder('MavensFLY Procurement')
    .createFolder('Vendors');
  for (const f of files.values()) f.parent = vendorsFolder.getId();

  const src = readFileSync(`${ROOT}/tool/sheets/mavensfly-gateway.gs`, 'utf8');
  const names = Object.keys(env);
  // eslint-disable-next-line no-new-func
  const load = new Function(...names, `${src}
    return {
      migrateTab_: migrateTab_, syncVendorTabs_: syncVendorTabs_,
      remapGrid_: remapGrid_, planMigration_: planMigration_,
      headersForTab_: headersForTab_, verifyLayout_: verifyLayout_,
      exposure_: exposure_, makeSheetPrivate_: makeSheetPrivate_,
      auditVendorSheets_: auditVendorSheets_,
      listVendorSheets_: listVendorSheets_, SERVICE_TABS: SERVICE_TABS,
      readLeadsSheet_: typeof readLeadsSheet_ === 'function'
        ? readLeadsSheet_ : null,
      createCentralLeadsSheet_: typeof createCentralLeadsSheet_ === 'function'
        ? createCentralLeadsSheet_ : null,
      setCentralLeadsSheet_: typeof setCentralLeadsSheet_ === 'function'
        ? setCentralLeadsSheet_ : null,
      appendCentralLead_: typeof appendCentralLead_ === 'function'
        ? appendCentralLead_ : null,
      updateCentralLeads_: typeof updateCentralLeads_ === 'function'
        ? updateCentralLeads_ : null,
      createBookingSheet_: typeof createBookingSheet_ === 'function'
        ? createBookingSheet_ : null,
      setBookingSheet_: typeof setBookingSheet_ === 'function'
        ? setBookingSheet_ : null,
      upsertBooking_: typeof upsertBooking_ === 'function'
        ? upsertBooking_ : null,
      refreshBookingSheet_: typeof refreshBookingSheet_ === 'function'
        ? refreshBookingSheet_ : null,
      BOOKING_SHEET_COLUMNS: typeof BOOKING_SHEET_COLUMNS !== 'undefined'
        ? BOOKING_SHEET_COLUMNS : null,
      BOOKING_SERVICE_COLUMNS:
        typeof BOOKING_SERVICE_COLUMNS !== 'undefined'
          ? BOOKING_SERVICE_COLUMNS : null,
      headersForTab_: headersForTab_,
      doPost: doPost,
      ALLOWED: typeof assertAllowedSheet_ === 'function'
        ? assertAllowedSheet_ : null,
    };`);
  const gw = load(...names.map((n) => env[n]));

  return {
    gw,
    env,
    files,
    ss: (id) => spreadsheets.get(id),
    /** A tab as a human would read it: header row plus data rows. */
    read: (id, tab) => {
      const sheet = spreadsheets.get(id).getSheetByName(tab);
      if (!sheet) return null;
      const rows = sheet.getLastRow();
      const cols = sheet.getLastColumn();
      if (!rows || !cols) return [];
      return sheet.getRange(1, 1, rows, cols).getValues();
    },
    tabNames: (id) => spreadsheets.get(id).getSheets().map((s) => s.name),
    stats: STATS,
  };
}
