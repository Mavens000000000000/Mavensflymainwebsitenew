// The brochure library of the Service Catalogue: who may upload, and
// what an upload must look like.
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const bl = require('../../functions/brochure-library.js');

let pass = 0, fail = 0;
const check = (name, cond) => {
  if (cond) { pass++; console.log(`  ok    ${name}`); }
  else { fail++; console.log(`  FAIL  ${name}`); }
};
const staff = (department, role = 'staff', enabled = true) =>
  ({ staff: { department, role, enabled } });

console.log('── who may add or remove a brochure ──');
check('the CEO', bl.canUpload({ owner: true }));
check('an Admin (Manager)', bl.canUpload(staff('sales', 'systemAdmin')));
check('the Operations Department', bl.canUpload(staff('operations')));
check('the Accounts & Finance manager', bl.canUpload(staff('accounts', 'deptAdmin')));
check('not Accounts staff', !bl.canUpload(staff('accounts')));
check('not Sales', !bl.canUpload(staff('sales')));
check('not a Sales department admin', !bl.canUpload(staff('sales', 'deptAdmin')));
check('every Operations desk: hotels', bl.canUpload(staff('hotels')));
check('every Operations desk: umrah', bl.canUpload(staff('umrah')));
check('every Operations desk: ticketing', bl.canUpload(staff('ticketing')));
check('not a suspended Operations login', !bl.canUpload(staff('operations', 'staff', false)));
check('not nobody', !bl.canUpload({}));

console.log('── what an upload must look like ──');
const good = { title: 'Umrah 2027', fileName: 'umrah.pdf', mime: 'application/pdf',
  size: 3_000_000, chars: 4_000_000, category: 'Umrah' };
const v = bl.validateStart(good);
check('a 3 MB PDF is accepted', v.ok && v.record.parts === Math.ceil(4_000_000 / bl.PART_CHARS));
check('it starts incomplete', v.ok && v.record.complete === false);
check('a title is required', !bl.validateStart({ ...good, title: ' ' }).ok);
check('a Word file is refused', !bl.validateStart({ ...good, mime: 'application/msword' }).ok);
check('over 10 MB is refused', !bl.validateStart({ ...good, size: bl.MAX_BYTES + 1 }).ok);
check('an unknown category files under Other', bl.validateStart({ ...good, category: 'x' }).record.category === 'Other');
check('a path in the file name is flattened', bl.validateStart({ ...good, fileName: '../a/b.pdf' }).record.name === '.._a_b.pdf');

const doc = { parts: 2, complete: false };
check('a part in range is taken', bl.validatePart(doc, { n: 0, data: 'QUJD' }).ok);
check('the last part says so', bl.validatePart(doc, { n: 1, data: 'QUJD' }).last === true);
check('a part out of range is refused', !bl.validatePart(doc, { n: 2, data: 'QUJD' }).ok);
check('a part that is not base64 is refused', !bl.validatePart(doc, { n: 0, data: '<script>' }).ok);
check('an oversized part is refused', !bl.validatePart(doc, { n: 0, data: 'A'.repeat(bl.PART_CHARS + 1) }).ok);
check('a finished file takes no more parts', !bl.validatePart({ parts: 2, complete: true }, { n: 0, data: 'QUJD' }).ok);

console.log(`\nbrochurelibrary: ${pass} passed, ${fail} failed`);
process.exit(fail === 0 ? 0 : 1);
