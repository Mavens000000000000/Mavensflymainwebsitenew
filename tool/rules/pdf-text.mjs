/**
 * The words actually printed on a PDF page.
 *
 * WHY THIS EXISTS: a rig that asserts `bytes.includes('240000')` is
 * asserting nothing. pdfkit Flate-compresses every content stream, so
 * NO text drawn on a page appears in the raw buffer — only the
 * uncompressed metadata (`/Title`) and structural keywords do. A
 * "the document contains no price" check written against the buffer
 * passes on a document covered in prices.
 *
 * So: inflate every stream, and read back the strings the text-showing
 * operators are given. pdfkit writes standard-14 fonts in WinAnsi, so
 * the bytes inside `( )` are the characters themselves.
 *
 * Deliberately not a PDF parser. It does one thing — recover the drawn
 * strings — and is used only by rigs.
 */
import zlib from 'node:zlib';

/** Every `stream ... endstream` payload, inflated where it can be. */
function streams(buf) {
  const out = [];
  const marker = Buffer.from('stream');
  const end = Buffer.from('endstream');
  let i = 0;
  for (;;) {
    const s = buf.indexOf(marker, i);
    if (s === -1) break;
    // Skip the "endstream" keyword itself, which also contains "stream".
    if (s >= 3 && buf.subarray(s - 3, s + 6).toString() === 'endstream') {
      i = s + 6;
      continue;
    }
    let p = s + marker.length;
    if (buf[p] === 0x0d) p++;
    if (buf[p] === 0x0a) p++;
    const e = buf.indexOf(end, p);
    if (e === -1) break;
    const payload = buf.subarray(p, e);
    try {
      out.push(zlib.inflateSync(payload));
    } catch {
      out.push(payload); // uncompressed, or an image we cannot read
    }
    i = e + end.length;
  }
  return out;
}

/**
 * Unescapes one PDF literal string body: `\(`, `\)`, `\\`, `\n`, and
 * three-digit octal escapes.
 */
function unescapePdf(s) {
  return s
    .replace(/\\([nrtbf])/g, (_, c) =>
      ({ n: '\n', r: '\r', t: '\t', b: '\b', f: '\f' }[c]))
    .replace(/\\([0-7]{1,3})/g, (_, o) => String.fromCharCode(parseInt(o, 8)))
    .replace(/\\(.)/g, '$1');
}

/**
 * Every string handed to a text-showing operator, joined by spaces.
 *
 * pdfkit writes HEX strings (`<484f>`), not literal ones, so both forms
 * are read. Kerned runs (`TJ` arrays) arrive as several fragments of one
 * word — "HOTEL VOUCHER" is `<484f> <54454c20> <56> <4f5543484552>` —
 * which is why callers assert on short tokens and, for absence, on the
 * squashed form below.
 *
 * The standard-14 fonts pdfkit uses here are WinAnsi-encoded, so a hex
 * byte is the character itself.
 */
export function pdfText(bytes) {
  const parts = [];
  for (const s of streams(Buffer.from(bytes))) {
    const text = s.toString('latin1');
    // Only inside a BT…ET text object, so binary noise from an image
    // stream cannot be mistaken for drawn text.
    for (const block of text.split('BT').slice(1)) {
      const body = block.split('ET')[0];
      for (const m of body.matchAll(/\((?:\\.|[^\\)])*\)|<[0-9A-Fa-f\s]*>/g)) {
        const tok = m[0];
        if (tok[0] === '(') {
          parts.push(unescapePdf(tok.slice(1, -1)));
        } else {
          const hex = tok.slice(1, -1).replace(/\s+/g, '');
          if (hex.length < 2) continue;
          parts.push(Buffer.from(
            hex.length % 2 ? `${hex}0` : hex, 'hex').toString('latin1'));
        }
      }
    }
  }
  return parts.join(' ');
}

/**
 * The same text with every space removed, for asserting that a number
 * is absent: pdfkit's kerning splits "240,000" across several `TJ`
 * fragments, so a naive `includes('240000')` on the spaced form would
 * report absent something plainly on the page.
 */
export function pdfTextSquashed(bytes) {
  return pdfText(bytes).replace(/\s+/g, '');
}
