// Why AI extraction said EXTRACT FAILED, executed and fixed.
//
// The Gateway files a supplier's in-cell screenshot and stores the
// Drive VIEWER url (file/d/<id>/view). Both extractors fetched that
// url directly and received an HTML page where they expected a ticket —
// so the desk showed "EXTRACT FAILED · no flight details yet" for
// quotes whose screenshot was sitting right there in the sheet. And a
// screenshot pasted FLOATING over the grid (plain Ctrl+V) has no
// readable bytes at all, which used to surface as a mystery
// "no attachment".
import { createRequire } from 'node:module';
import { readFileSync } from 'node:fs';
import { loadGateway } from './gs-sandbox.mjs';

const require = createRequire(import.meta.url);
const { driveDirectUrl, sniffMediaType, FLOATING_IMAGE_MARKER,
  HTML_NOTE, FLOATING_NOTE } = require('../../functions/drive-url.js');
const { extractTicket } = require('../../functions/ticket-extract.js');
const { extractDocument } = require('../../functions/document-extract.js');

const ROOT = new URL('../..', import.meta.url).pathname.replace(/\/$/, '');
const read = (p) => readFileSync(`${ROOT}/${p}`, 'utf8');

let pass = 0, fail = 0;
const check = (name, cond, detail = '') => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}${detail ? ` — ${detail}` : ''}`); }
};

const PNG = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
const JPG = Buffer.from([0xff, 0xd8, 0xff, 0xe0]);
const PDF = Buffer.from('%PDF-1.7 x');
const HTML = Buffer.from('<!DOCTYPE html><html>sign in</html>');

console.log('\n1. Drive viewer links become direct-content fetches');

{
  const id = 'A'.repeat(28);
  check('file/d/<id>/view normalises',
    driveDirectUrl(`https://drive.google.com/file/d/${id}/view?usp=sharing`)
      === `https://drive.google.com/uc?export=download&id=${id}`);
  check('open?id=<id> normalises',
    driveDirectUrl(`https://drive.google.com/open?id=${id}`)
      .endsWith(`id=${id}`));
  check('a non-Drive url passes through untouched',
    driveDirectUrl('https://example.com/x.png')
      === 'https://example.com/x.png');
  check('empty stays empty', driveDirectUrl('') === '');
}

console.log('\n2. the BYTES decide the media type, not the header');

{
  check('%PDF wins over a lying header',
    sniffMediaType(PDF, 'text/html') === 'application/pdf');
  check('PNG magic wins', sniffMediaType(PNG, 'application/octet-stream')
    === 'image/png');
  check('JPEG magic wins', sniffMediaType(JPG, 'text/plain')
    === 'image/jpeg');
  check('an HTML permission wall is named as text/html',
    sniffMediaType(HTML, 'image/png') === 'text/html',
    'a viewer page must never be sent to the model as an image');
  check('unknown bytes fall back to the header',
    sniffMediaType(Buffer.from([1, 2, 3, 4]), 'image/tiff')
      === 'image/tiff');
}

console.log('\n3. extractTicket: the failing cases now explain themselves');

{
  const fakeAi = { ok: true, status: 200, json: async () => ({
    content: [{ type: 'text', text: JSON.stringify({
      airline: 'Saudia', flightNumber: 'SV737',
      fromAirport: 'LHE', toAirport: 'JED', departDate: '2026-09-30',
    }) }],
  }) };

  // (a) a VIEWER link whose fetch answers image bytes at the uc endpoint
  const fetched = [];
  const viewer = 'https://drive.google.com/file/d/' + 'B'.repeat(28) + '/view';
  const r1 = await extractTicket({
    imageUrl: viewer, apiKey: 'k',
    fetchImpl: async (url) => {
      fetched.push(String(url));
      if (String(url).includes('api.anthropic.com')) return fakeAi;
      return { ok: true, status: 200,
        headers: { get: () => 'text/html' }, // Drive lies; bytes decide
        arrayBuffer: async () => PNG };
    },
  });
  check('the fetch goes to the DIRECT-content endpoint, not the viewer',
    fetched[0].includes('uc?export=download&id='), fetched[0]);
  check('image bytes behind a lying header still extract',
    r1.status === 'done' && r1.fields.airline === 'Saudia'
      && r1.fields.flightNumber === 'SV737',
    `${r1.status}: ${r1.note}`);

  // (b) the fetch really answers HTML (private file / permission wall)
  const r2 = await extractTicket({
    imageUrl: viewer, apiKey: 'k',
    fetchImpl: async () => ({ ok: true, status: 200,
      headers: { get: () => 'image/png' },
      arrayBuffer: async () => HTML }),
  });
  check('an HTML answer names the sharing fix, not a mystery',
    r2.status === 'needs_review' && r2.note === HTML_NOTE, r2.note);

  // (c) the Gateway's floating-image marker
  const r3 = await extractTicket({ imageUrl: FLOATING_IMAGE_MARKER,
    apiKey: 'k', fetchImpl: async () => { throw new Error('no fetch'); } });
  check('a floating screenshot fails WITH the supplier instruction',
    r3.status === 'failed' && r3.note === FLOATING_NOTE, r3.note);
}

console.log('\n4. extractDocument: same rules for booking documents');

{
  const fetched = [];
  const r = await extractDocument({
    url: 'https://drive.google.com/open?id=' + 'C'.repeat(28),
    serviceKey: 'hotel', apiKey: 'k',
    fetchImpl: async (url) => {
      fetched.push(String(url));
      if (String(url).includes('api.anthropic.com')) {
        return { ok: true, status: 200, json: async () => ({
          content: [{ type: 'text', text: JSON.stringify({
            hotelName: 'Swissotel', checkIn: '2026-09-20',
            checkOut: '2026-09-27', confirmationNumber: 'H1',
          }) }] }) };
      }
      return { ok: true, status: 200,
        headers: { get: () => 'application/octet-stream' },
        arrayBuffer: async () => PDF };
    },
  });
  check('the document fetch is normalised too',
    fetched[0].includes('uc?export=download&id='));
  check('octet-stream PDF bytes are read as a PDF',
    r.status === 'done' && r.mediaType === 'application/pdf',
    `${r.status} ${r.mediaType} ${r.note}`);

  const r2 = await extractDocument({
    url: 'https://x.example/doc', serviceKey: 'hotel', apiKey: 'k',
    fetchImpl: async () => ({ ok: true, status: 200,
      headers: { get: () => 'application/pdf' },
      arrayBuffer: async () => HTML }),
  });
  check('an HTML wall on a document names the sharing fix',
    r2.note === HTML_NOTE, r2.note);
  const r3 = await extractDocument({ url: FLOATING_IMAGE_MARKER,
    serviceKey: 'flight', apiKey: 'k' });
  check('the floating marker is understood here too',
    r3.status === 'failed' && r3.note === FLOATING_NOTE);
}

console.log('\n5. the Gateway detects a floating screenshot on the row');

{
  const headers = ['Request ID', 'Submitted', 'Pulled at',
    'Attachment link'];
  const rig = loadGateway({ drive: { V1: { 'Air Tickets': [
    headers,
    ['MF-REQ-1', true, '', ''],
    ['MF-REQ-2', true, '', ''],
  ] } } });
  // A stray Ctrl+V anchored on the first data row only.
  rig.ss('V1').getSheetByName('Air Tickets').floatingImages =
    [{ row: 2 }];
  const out = (() => {
    try { return rigReadQuotes(rig, 'V1'); } catch (e) { return String(e); }
  })();
  check('the anchored row reports the floating-image marker',
    Array.isArray(out) &&
      out.find((q) => q['Request ID'] === 'MF-REQ-1')
        ?.['Attachment link'] === 'floating-image',
    JSON.stringify(out).slice(0, 200));
  check('the clean row stays empty — no false positive on the neighbour',
    Array.isArray(out) &&
      out.find((q) => q['Request ID'] === 'MF-REQ-2')
        ?.['Attachment link'] !== 'floating-image');
}

function rigReadQuotes(rig, sheetId) {
  // readQuotes_ isn't in the export list; drive it through the sandbox
  // via the exported doPost with the token property set.
  rig.env.PropertiesService.getScriptProperties()
    .setProperty('SHARED_TOKEN', 'T');
  const res = rig.gw.doPost({ postData: { contents: JSON.stringify({
    token: 'T', action: 'readQuotes', sheetId }) } });
  const body = JSON.parse(res.getContent());
  if (body.error) throw new Error(body.error);
  return body.quotes || body.rows || body;
}

console.log('\n6. wiring: extractors, gateway and desk agree on the marker');

{
  const TK = read('functions/ticket-extract.js');
  const DOC = read('functions/document-extract.js');
  const GS = read('tool/sheets/mavensfly-gateway.gs');
  const DESK = read('lib/features/admin/admin_hotel_desk.dart');
  check('both extractors normalise through drive-url',
    /require\("\.\/drive-url"\)/.test(TK) &&
    /require\("\.\/drive-url"\)/.test(DOC));
  check('the gateway writes the same marker string',
    /"floating-image"/.test(GS) && /floatingImageNear_/.test(GS));
  check('the desk explains the floating marker instead of a dead link',
    /'floating-image'/.test(DESK) &&
    /FLOATING over/.test(read('lib/features/admin/admin_hotel_desk.dart')));
  check('the extract note is displayed in full in the ticket dialog',
    /q\.extractNote/.test(DESK));
}

console.log('\n7. the Gateway re-reads attachment cells of PULLED rows');

{
  // "Pulled at" gates readQuotes — a screenshot pasted after the pull
  // used to be invisible forever. readQuoteAttachments answers for the
  // named rows regardless of the stamp.
  const headers = ['Request ID', 'Submitted', 'Pulled at',
    'Attachment link'];
  const rig = loadGateway({ drive: { V1: { 'Air Tickets': [
    headers,
    ['MF-REQ-9', true, '2026-08-19 20:00',
      'https://drive.google.com/file/d/LATE00000000000000000001/view'],
    ['MF-REQ-8', true, '2026-08-19 20:00', ''],
    ['MF-REQ-7', true, '2026-08-19 20:00', 'https://x/ignored.png'],
  ] } } });
  rig.ss('V1').getSheetByName('Air Tickets').floatingImages =
    [{ row: 3 }]; // floating over MF-REQ-8's row
  rig.env.PropertiesService.getScriptProperties()
    .setProperty('SHARED_TOKEN', 'T');
  const res = rig.gw.doPost({ postData: { contents: JSON.stringify({
    token: 'T', action: 'readQuoteAttachments', sheetId: 'V1',
    requestIds: ['MF-REQ-9', 'mf-req-8'] }) } });
  const body = JSON.parse(res.getContent());
  const of = (id) => (body.attachments || [])
    .find((a) => a.requestId === id);
  check('a pulled row with a typed link answers despite the stamp',
    body.ok === true &&
      String(of('MF-REQ-9')?.url).includes('LATE00000000'),
    JSON.stringify(body).slice(0, 200));
  check('request ids match case-insensitively',
    of('MF-REQ-8') !== undefined);
  check('an empty cell under a floating screenshot answers the marker',
    of('MF-REQ-8')?.url === 'floating-image');
  check('rows nobody asked about are not returned',
    of('MF-REQ-7') === undefined);
}

console.log('\n8. wiring: the pull backfills through the new action');

{
  check('vendor-pull asks the gateway for late attachments',
    /readQuoteAttachments/.test(read('functions/vendor-pull.js')));
  check('with a declared action policy',
    /readQuoteAttachments: \{/.test(read('functions/request-fanout.js')));
  check('and the gateway dispatches it',
    /case "readQuoteAttachments"/.test(
      read('tool/sheets/mavensfly-gateway.gs')));
  check('filed cell images are reused by name, never duplicated',
    /getFilesByName\(name\)/.test(read('tool/sheets/mavensfly-gateway.gs')));
}

console.log(`\ndriveattach: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
