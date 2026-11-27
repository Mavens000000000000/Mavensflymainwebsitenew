// "MavensFLY — Drive storage adapter", server-side tests.
//
// functions/drive-storage.js against a FAKE Drive transport (stubbed
// fetch) — NO real Drive/GCP calls, no real credentials. The
// service-account key is generated in-test (throwaway RSA keypair);
// its private half never leaves this process and is never printed.
//
// Covers:
//  1. JWT: RS256 header/claims (iss/scope/aud/1h), signature verifies
//     against the test public key.
//  2. Upload success: {pdfUrl, fileId} from the Drive response;
//     multipart body carries metadata (name/parents/mimeType) + the
//     exact PDF bytes; Bearer auth header present.
//  3. Folder placement + fileName defaulting to <number>.pdf.
//  4. webViewLink absent -> constructed Drive view URL.
//  5. Token caching: two puts, one token exchange.
//  6. Upload HTTP error -> DriveStorageError, no credential material
//     in the message.
//  7. Token endpoint error -> DriveStorageError, no credential
//     material in the message.
//  8. Empty bytes refused before any fetch.
//  9. driveStorageFromEnv: null unconfigured; builds from B64 env;
//     null on garbage config.
// 10. Engine integration: native quotationPdfStore with the Drive
//     adapter lands pdfUrl/driveFileId on the doc; a Drive failure
//     -> pdf_store_failed and the saved quotation stands untouched.

import { createRequire } from 'node:module';
import crypto from 'node:crypto';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const { createDriveStorage, driveStorageFromEnv, DriveStorageError, DRIVE_SCOPE } =
  require('../../functions/drive-storage.js');
const { runNativeQuotationAction } =
  require('../../functions/quotation-native.js');

let pass = 0;
let fail = 0;
function check(name, cond, extra = '') {
  if (cond) {
    pass++;
    console.log(`  ok — ${name}`);
  } else {
    fail++;
    console.log(`  FAIL — ${name} ${extra}`);
  }
}

// Throwaway service account: a fresh RSA keypair per run.
const { publicKey, privateKey } = crypto.generateKeyPairSync('rsa', {
  modulusLength: 2048,
});
const SA = {
  client_email: 'drive-test@example-project.iam.gserviceaccount.com',
  private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
};
const FOLDER = 'TEST-FOLDER-ID';
const PDF_BYTES = Buffer.from('%PDF-1.4\n%drive-storage-test\n', 'utf8');
const NOW_MS = Date.parse('2026-11-28T00:00:00Z');

const b64urlDecode = (s) => Buffer.from(
  s.replace(/-/g, '+').replace(/_/g, '/'), 'base64');

/**
 * Fake Drive transport. Records every call; answers the token
 * endpoint and the upload endpoint per `behaviour`.
 */
function fakeDrive(behaviour = {}) {
  const calls = [];
  const b = {
    tokenStatus: 200,
    uploadStatus: 200,
    uploadBody: { id: 'DRIVE-FILE-1', webViewLink: 'https://drive.google.com/file/d/DRIVE-FILE-1/view?usp=drivesdk' },
    ...behaviour,
  };
  async function fetchImpl(url, init = {}) {
    calls.push({ url, init });
    if (String(url).includes('oauth2.googleapis.com/token')) {
      return {
        ok: b.tokenStatus >= 200 && b.tokenStatus < 300,
        status: b.tokenStatus,
        text: async () => JSON.stringify(b.tokenStatus === 200
          ? { access_token: 'test-access-token', expires_in: 3600, token_type: 'Bearer' }
          : { error: 'invalid_grant' }),
      };
    }
    if (String(url).includes('upload/drive/v3/files')) {
      return {
        ok: b.uploadStatus >= 200 && b.uploadStatus < 300,
        status: b.uploadStatus,
        text: async () => JSON.stringify(b.uploadStatus === 200
          ? b.uploadBody
          : { error: { code: b.uploadStatus, message: 'insufficient permissions' } }),
      };
    }
    return { ok: false, status: 404, text: async () => '{}' };
  }
  return { fetchImpl, calls };
}

const tokenCalls = (d) => d.calls.filter((c) => String(c.url).includes('/token'));
const uploadCalls = (d) => d.calls.filter((c) => String(c.url).includes('upload/drive'));

// ── 1+2. JWT + upload success ─────────────────────────────────────────
console.log('── 1. JWT shape + signature; 2. upload success ──');
{
  const drive = fakeDrive();
  const storage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: drive.fetchImpl, now: () => NOW_MS,
  });
  const out = await storage.put({
    number: 'MFLY-UMR-2026-0352', theme: 'premium',
    fileName: 'MFLY-UMR-2026-0352.pdf', bytes: PDF_BYTES,
  });
  check('pdfUrl from webViewLink',
    out.pdfUrl === 'https://drive.google.com/file/d/DRIVE-FILE-1/view?usp=drivesdk', out.pdfUrl);
  check('fileId from Drive id', out.fileId === 'DRIVE-FILE-1', out.fileId);

  const tok = tokenCalls(drive);
  check('exactly one token exchange', tok.length === 1, String(tok.length));
  const form = new URLSearchParams(String(tok[0].init.body));
  check('grant type is jwt-bearer',
    form.get('grant_type') === 'urn:ietf:params:oauth:grant-type:jwt-bearer');
  const [h, c, sig] = String(form.get('assertion')).split('.');
  const header = JSON.parse(b64urlDecode(h).toString('utf8'));
  const claims = JSON.parse(b64urlDecode(c).toString('utf8'));
  check('JWT header RS256', header.alg === 'RS256' && header.typ === 'JWT');
  check('JWT iss is the service account', claims.iss === SA.client_email);
  check('JWT scope is Drive', claims.scope === DRIVE_SCOPE);
  check('JWT aud is the token endpoint', claims.aud === 'https://oauth2.googleapis.com/token');
  check('JWT lifetime 1h', claims.exp - claims.iat === 3600, `${claims.iat}->${claims.exp}`);
  const verifier = crypto.createVerify('RSA-SHA256');
  verifier.update(`${h}.${c}`);
  check('JWT signature verifies', verifier.verify(publicKey, b64urlDecode(sig)));

  const up = uploadCalls(drive);
  check('exactly one upload', up.length === 1, String(up.length));
  check('upload uses multipart', String(up[0].url).includes('uploadType=multipart'));
  check('Bearer auth sent', up[0].init.headers.Authorization === 'Bearer test-access-token');
  check('multipart content type',
    String(up[0].init.headers['Content-Type']).startsWith('multipart/related; boundary='));
  const bodyText = up[0].init.body.toString('latin1');
  check('metadata name', bodyText.includes('"name":"MFLY-UMR-2026-0352.pdf"'));
  check('metadata parents = folder', bodyText.includes(`"parents":["${FOLDER}"]`));
  check('metadata mimeType pdf', bodyText.includes('"mimeType":"application/pdf"'));
  check('PDF bytes in body', up[0].init.body.includes(PDF_BYTES));
}

// ── 3. fileName defaulting ────────────────────────────────────────────
console.log('── 3. fileName defaults to <number>.pdf ──');
{
  const drive = fakeDrive();
  const storage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: drive.fetchImpl, now: () => NOW_MS,
  });
  await storage.put({ number: 'MFLY-UMR-2026-0353', theme: 'simple', bytes: PDF_BYTES });
  const bodyText = uploadCalls(drive)[0].init.body.toString('latin1');
  check('default name used', bodyText.includes('"name":"MFLY-UMR-2026-0353.pdf"'));
}

// ── 4. webViewLink fallback ───────────────────────────────────────────
console.log('── 4. no webViewLink -> constructed view URL ──');
{
  const drive = fakeDrive({ uploadBody: { id: 'DRIVE-FILE-9' } });
  const storage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: drive.fetchImpl, now: () => NOW_MS,
  });
  const out = await storage.put({ number: 'N1', fileName: 'N1.pdf', bytes: PDF_BYTES });
  check('constructed view URL',
    out.pdfUrl === 'https://drive.google.com/file/d/DRIVE-FILE-9/view', out.pdfUrl);
}

// ── 5. Token caching ──────────────────────────────────────────────────
console.log('── 5. access token cached across puts ──');
{
  const drive = fakeDrive();
  const storage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: drive.fetchImpl, now: () => NOW_MS,
  });
  await storage.put({ number: 'N1', fileName: 'N1.pdf', bytes: PDF_BYTES });
  await storage.put({ number: 'N2', fileName: 'N2.pdf', bytes: PDF_BYTES });
  check('one token exchange for two puts', tokenCalls(drive).length === 1,
    String(tokenCalls(drive).length));
  check('two uploads', uploadCalls(drive).length === 2, String(uploadCalls(drive).length));
}

// ── 6. Upload error ───────────────────────────────────────────────────
console.log('── 6. upload HTTP error -> honest DriveStorageError ──');
{
  const drive = fakeDrive({ uploadStatus: 403 });
  const storage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: drive.fetchImpl, now: () => NOW_MS,
  });
  let err = null;
  try {
    await storage.put({ number: 'N1', fileName: 'N1.pdf', bytes: PDF_BYTES });
  } catch (e) { err = e; }
  check('throws DriveStorageError', err instanceof DriveStorageError, String(err));
  check('message carries the HTTP status', err && err.message.includes('403'), err && err.message);
  check('message carries no credential material',
    err && !err.message.includes('PRIVATE KEY') && !err.message.includes('test-access-token'),
    err && err.message);
}

// ── 7. Token error ────────────────────────────────────────────────────
console.log('── 7. token endpoint error -> honest DriveStorageError ──');
{
  const drive = fakeDrive({ tokenStatus: 400 });
  const storage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: drive.fetchImpl, now: () => NOW_MS,
  });
  let err = null;
  try {
    await storage.put({ number: 'N1', fileName: 'N1.pdf', bytes: PDF_BYTES });
  } catch (e) { err = e; }
  check('throws DriveStorageError', err instanceof DriveStorageError, String(err));
  check('no upload attempted after sign-in failure', uploadCalls(drive).length === 0);
  check('message carries no credential material',
    err && !err.message.includes('PRIVATE KEY') && !err.message.includes('assertion'),
    err && err.message);
}

// ── 8. Empty bytes refused ────────────────────────────────────────────
console.log('── 8. empty bytes refused before any fetch ──');
{
  const drive = fakeDrive();
  const storage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: drive.fetchImpl, now: () => NOW_MS,
  });
  let err = null;
  try {
    await storage.put({ number: 'N1', fileName: 'N1.pdf', bytes: Buffer.alloc(0) });
  } catch (e) { err = e; }
  check('throws on empty bytes', err instanceof DriveStorageError, String(err));
  check('no fetch at all', drive.calls.length === 0, String(drive.calls.length));
}

// ── 9. driveStorageFromEnv ────────────────────────────────────────────
console.log('── 9. driveStorageFromEnv: null unconfigured, builds from env ──');
{
  check('empty env -> null', driveStorageFromEnv({}) === null);
  check('folder only -> null',
    driveStorageFromEnv({ DRIVE_PDF_FOLDER_ID: FOLDER }) === null);
  check('garbage JSON -> null', driveStorageFromEnv({
    DRIVE_PDF_FOLDER_ID: FOLDER, DRIVE_SERVICE_ACCOUNT_JSON: 'not json',
  }) === null);
  const fromB64 = driveStorageFromEnv({
    DRIVE_PDF_FOLDER_ID: FOLDER,
    DRIVE_SERVICE_ACCOUNT_JSON_B64: Buffer.from(JSON.stringify(SA), 'utf8').toString('base64'),
  }, { fetchImpl: fakeDrive().fetchImpl, now: () => NOW_MS });
  check('B64 env builds an adapter', !!fromB64 && typeof fromB64.put === 'function');
  const fromJson = driveStorageFromEnv({
    DRIVE_PDF_FOLDER_ID: FOLDER,
    DRIVE_SERVICE_ACCOUNT_JSON: JSON.stringify(SA),
  }, { fetchImpl: fakeDrive().fetchImpl, now: () => NOW_MS });
  check('JSON env builds an adapter', !!fromJson && typeof fromJson.put === 'function');
  let err = null;
  try { createDriveStorage({ serviceAccount: SA }); } catch (e) { err = e; }
  check('missing folder id refused at construction',
    err instanceof DriveStorageError, String(err));
}

// ── 10. Engine integration ────────────────────────────────────────────
console.log('── 10. native pdfStore with the Drive adapter ──');
function testQuotation() {
  return {
    typeCode: 'UMR', clientType: 'B2C',
    customer: {
      name: 'TEST Customer', contact: '0300-0000000', whatsapp: '',
      email: '', nationality: '', city: 'Lahore',
    },
    trip: {
      adults: 2, children: 1, infants: 0,
      takeOff: '2026-12-01', return: '2026-12-15', preparedBy: 'Tester',
    },
    lines: {
      hotels: [{
        city: 'Makkah', hotel: 'TEST Hotel', stars: '5',
        metersFromHaram: 300, roomType: 'Double', rooms: 1, pax: 3,
        checkIn: '2026-12-01', checkOut: '2026-12-08', rateSar: 100,
        basis: 'Per Room', extraBeds: 0, extraBedRatePerNightSar: 0,
      }],
      visas: [], transport: [], services: [],
    },
    pricing: { roe: 77, discountType: 'None', discountValue: 0 },
    payments: [], status: 'Draft',
  };
}
{
  const NOW = new Date('2026-11-28T00:00:00Z');
  const db = memDb();
  const saved = await runNativeQuotationAction({
    db, action: 'quotationSave', now: NOW,
    params: { quotation: testQuotation(), theme: 'premium' },
  });
  const no = saved.result.quotationNo;
  const pdfB64 = PDF_BYTES.toString('base64');

  const okDrive = fakeDrive();
  const okStorage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: okDrive.fetchImpl, now: () => NOW_MS,
  });
  const out = await runNativeQuotationAction({
    db, action: 'quotationPdfStore', now: NOW, storage: okStorage,
    params: { quotationNo: no, theme: 'premium', pdfBase64: pdfB64, fileName: `${no}.pdf` },
  });
  check('store done', out.status === 'done', JSON.stringify(out));
  check('pdfUrl is the Drive link',
    out.result.pdfUrl === 'https://drive.google.com/file/d/DRIVE-FILE-1/view?usp=drivesdk',
    String(out.result.pdfUrl));
  check('driveFileId is the Drive id', out.result.driveFileId === 'DRIVE-FILE-1');
  check('doc pointer updated',
    db.store.get(`quotations/${no}`).driveFileId === 'DRIVE-FILE-1');

  const badDrive = fakeDrive({ uploadStatus: 500 });
  const badStorage = createDriveStorage({
    serviceAccount: SA, folderId: FOLDER,
    fetchImpl: badDrive.fetchImpl, now: () => NOW_MS,
  });
  const failed = await runNativeQuotationAction({
    db, action: 'quotationPdfStore', now: NOW, storage: badStorage,
    params: { quotationNo: no, theme: 'premium', pdfBase64: pdfB64, fileName: `${no}.pdf` },
  });
  check('Drive failure -> pdf_store_failed',
    failed.status === 'failed' && failed.code === 'pdf_store_failed',
    JSON.stringify(failed));
  const doc = db.store.get(`quotations/${no}`);
  check('saved quotation stands (doc untouched by the failure)',
    !!doc && doc.customer === 'TEST Customer' && doc.driveFileId === 'DRIVE-FILE-1',
    JSON.stringify(doc || {}));
}

console.log(`\ndrivestorage: ${pass} passed, ${fail} failed`);
if (fail) process.exit(1);
