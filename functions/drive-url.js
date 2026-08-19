// Turning "a link a person can open" into "bytes a machine can read".
//
// The Gateway files a supplier's in-cell screenshot in Drive and stores
// file.getUrl() — which is the VIEWER page
// (https://drive.google.com/file/d/<id>/view). Fetching that returns
// HTML, not the image, so both AI extractors received a webpage where
// they expected a ticket and answered EXTRACT FAILED. The same is true
// of any Drive link a vendor pastes by hand.
//
// The direct-content endpoint for a file shared "anyone with link,
// viewer" is uc?export=download — small images and PDFs come back as
// raw bytes with a correct content type. The extractors call
// driveDirectUrl() before fetching and sniffMediaType() after, so a
// server that lies about content-type (or answers octet-stream) still
// yields a readable document.
"use strict";

/** Any recognisable Google Drive file link → its direct-download URL.
 *  Anything else passes through untouched. */
function driveDirectUrl(url) {
  const s = String(url || "");
  const m =
    /drive\.google\.com\/(?:file\/d\/([\w-]{20,})|open\?id=([\w-]{20,})|uc\?(?:[\w=&]*?)id=([\w-]{20,}))/
      .exec(s);
  const id = m && (m[1] || m[2] || m[3]);
  return id ? `https://drive.google.com/uc?export=download&id=${id}` : s;
}

/** What the BYTES say the document is; the header only breaks ties. */
function sniffMediaType(bytes, claimed) {
  const b = bytes || Buffer.alloc(0);
  if (b.length >= 4) {
    if (b[0] === 0x25 && b[1] === 0x50 && b[2] === 0x44 && b[3] === 0x46) {
      return "application/pdf"; // %PDF
    }
    if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) {
      return "image/png";
    }
    if (b[0] === 0xff && b[1] === 0xd8) return "image/jpeg";
    if (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46) return "image/gif";
    if (b.length >= 12 && b[8] === 0x57 && b[9] === 0x45 &&
        b[10] === 0x42 && b[11] === 0x50) return "image/webp";
    if (b[0] === 0x3c || (b[0] === 0xef && b[3] === 0x3c)) {
      return "text/html"; // "<" — a viewer page or a permission wall
    }
  }
  const c = String(claimed || "").split(";")[0].trim();
  return c || "application/octet-stream";
}

/** The Gateway's marker for a screenshot pasted FLOATING over the grid
 *  (Apps Script cannot read those at all). One place, both extractors
 *  and the desk agree on it. */
const FLOATING_IMAGE_MARKER = "floating-image";

/** The one explanation both extractors give for an HTML answer. */
const HTML_NOTE =
  "the link opens a webpage, not the file — usually the Drive file is " +
  "not shared as 'Anyone with the link (Viewer)'. Open the attachment, " +
  "fix its sharing, then press Re-run extraction.";

const FLOATING_NOTE =
  "the supplier pasted the screenshot FLOATING over the sheet, which " +
  "no system can read. Ask them to click the Attachment link cell and " +
  "use Insert > Image > 'Insert image in cell', then sync and re-run.";

module.exports = { driveDirectUrl, sniffMediaType,
  FLOATING_IMAGE_MARKER, HTML_NOTE, FLOATING_NOTE };
