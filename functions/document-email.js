/**
 * Sending a document to a customer or an agent by email.
 *
 * One button in the console ("Send email") on an invoice, a receipt, a
 * statement, a quotation or a booking voucher ends here: the staff
 * member's browser renders the same PDF it prints, and this module
 * checks the request and writes the covering email around it.
 *
 * Everything here is pure (no database, no network) so the rig can
 * read every word a customer will receive.
 */

/**
 * kind -> label, the permissions of which one may send it, and its
 * wording. A statement follows the option that opens the statement
 * itself (functions/access.js): whoever may take it out may send it.
 */
const DOC_KINDS = {
  invoice: {
    label: "Invoice",
    permissions: ["invoices.print", "invoices.create", "invoices.edit"],
    line: "Please find your invoice attached.",
  },
  receipt: {
    label: "Payment receipt",
    permissions: ["invoices.print", "invoices.create", "invoices.edit"],
    line: "Thank you for your payment. Your receipt is attached.",
  },
  // A courteous nudge about an unpaid invoice; the invoice PDF rides
  // along. `number` is the invoice number.
  paymentReminder: {
    label: "Payment reminder",
    permissions: ["invoices.print", "invoices.create", "invoices.edit"],
    line: "This is a friendly reminder that the attached invoice is " +
      "awaiting payment.",
  },
  customerStatement: {
    label: "Statement of account",
    permissions: ["statements.customer"],
    line: "Please find your statement of account attached.",
  },
  agentStatement: {
    label: "Agent statement",
    permissions: ["statements.agent"],
    line: "Please find your agency statement of account attached.",
  },
  // The statement a selling desk reads through the API: invoices,
  // receipts, refunds and the balance, with no cost in it.
  accountStatement: {
    label: "Statement of account",
    permissions: ["statements.agent", "statements.customer"],
    line: "Please find your statement of account attached.",
  },
  // What we owe a supplier, in his own words: his bills, our payments.
  vendorStatement: {
    label: "Vendor statement",
    permissions: ["statements.vendor"],
    line: "Please find the statement of your account with us attached.",
  },
  quotation: {
    label: "Quotation",
    permissions: ["quotations.view", "quotations.manage"],
    line: "Please find your quotation attached.",
  },
  // The Umrah voucher of a booking: pilgrims, hotels, transport and
  // flights. `number` is the booking number. No price is on it.
  umrahVoucher: {
    label: "Umrah voucher",
    permissions: ["vouchers.issue", "bookings.view"],
    line: "Please find your Umrah voucher attached. Keep it with you " +
      "when you travel.",
  },
  bookingVoucher: {
    label: "Booking voucher",
    permissions: ["vouchers.issue", "bookings.view"],
    line: "Please find your booking voucher attached. Keep it with you " +
      "when you travel.",
  },
};

const MAILBOXES = ["company", "gmail"];
const MAX_PDF_BYTES = 8 * 1024 * 1024;
const MAX_CC = 5;

function validEmail(raw) {
  const s = String(raw || "").trim();
  if (s.length > 254 || /[\s,;<>"]/.test(s)) return "";
  return /^[^@]+@[^@]+\.[^@]+$/.test(s) ? s : "";
}

const clean = (v, max) => String(v == null ? "" : v)
  .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g, "")
  .trim().slice(0, max);

/** One header line: no line breaks, so nothing can add a header. */
const oneLine = (v, max) => clean(v, max).replace(/[\r\n]+/g, " ");

function safeFilename(raw, fallback) {
  const base = oneLine(raw, 120).replace(/[^A-Za-z0-9._ -]/g, "_")
    .replace(/^\.+/, "");
  const name = base || fallback;
  return /\.pdf$/i.test(name) ? name : `${name}.pdf`;
}

/**
 * Checks a send request. Returns {ok: true, value} or {ok: false,
 * error} with words a staff member can act on.
 */
function validateSendRequest(body) {
  const b = body && typeof body === "object" ? body : {};
  const kind = String(b.kind || "");
  if (!Object.prototype.hasOwnProperty.call(DOC_KINDS, kind)) {
    return { ok: false, error: "Unknown document type." };
  }
  const number = oneLine(b.number, 80);
  if (!number) return { ok: false, error: "The document has no number." };
  const to = validEmail(b.to);
  if (!to) return { ok: false, error: "Enter a valid email address." };
  const ccRaw = Array.isArray(b.cc) ? b.cc : [];
  if (ccRaw.length > MAX_CC) {
    return { ok: false, error: `No more than ${MAX_CC} copies (Cc).` };
  }
  const cc = [];
  for (const c of ccRaw) {
    const v = validEmail(c);
    if (!v) return { ok: false, error: "A copy (Cc) address is not valid." };
    cc.push(v);
  }
  const mailbox = String(b.mailbox || "company");
  if (!MAILBOXES.includes(mailbox)) {
    return { ok: false, error: "Unknown mailbox." };
  }
  const att = b.attachment && typeof b.attachment === "object"
    ? b.attachment : null;
  if (!att || typeof att.base64 !== "string" || !att.base64) {
    return { ok: false, error: "The document PDF is missing." };
  }
  if (att.base64.length > Math.ceil(MAX_PDF_BYTES / 3) * 4 + 4 ||
      !/^[A-Za-z0-9+/]+={0,2}$/.test(att.base64)) {
    return { ok: false, error: "The document PDF is too large or damaged." };
  }
  const content = Buffer.from(att.base64, "base64");
  if (content.length > MAX_PDF_BYTES ||
      content.subarray(0, 5).toString("latin1") !== "%PDF-") {
    return { ok: false, error: "The document PDF is too large or damaged." };
  }
  return {
    ok: true,
    value: {
      kind, number, to, cc, mailbox,
      customerName: oneLine(b.customerName, 120),
      subject: oneLine(b.subject, 150),
      message: clean(b.message, 4000),
      amountText: oneLine(b.amountText, 60),
      dueText: oneLine(b.dueText, 60),
      periodText: oneLine(b.periodText, 80),
      attachment: {
        filename: safeFilename(att.filename, `${number}.pdf`),
        content,
        contentType: "application/pdf",
      },
    },
  };
}

const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
}[c]));

/** The subject a send starts with; staff may change it. */
function defaultSubject(kind, number, company = "MavensFly Travel & Tours") {
  const k = DOC_KINDS[kind];
  return `${k ? k.label : "Document"} ${number} from ${company}`;
}

/** What an open balance is called: on a vendor's statement we owe him. */
const dueLabel = (kind) => (kind === "vendorStatement"
  ? "Balance payable to you" : "Balance due");

/** The message a send starts with; staff may change it. */
function defaultMessage(kind, { customerName = "", amountText = "",
  dueText = "", periodText = "" } = {}) {
  const k = DOC_KINDS[kind] || { line: "Please find your document attached." };
  const lines = [`Dear ${customerName || "Customer"},`, "", k.line];
  if (periodText) lines.push(`Period: ${periodText}.`);
  if (amountText) {
    lines.push(kind === "receipt" ? `Amount received: ${amountText}.`
      : kind === "invoice" || kind === "paymentReminder"
        ? `Invoice total: ${amountText}.`
        : `Amount: ${amountText}.`);
  }
  if (dueText) lines.push(`${dueLabel(kind)}: ${dueText}.`);
  if (kind === "paymentReminder") {
    lines.push("", "If you have already paid, please disregard this " +
      "reminder, with our thanks.");
  }
  lines.push("", "If you have any question, reply to this email and our " +
    "team will help you.");
  return lines.join("\n");
}

/**
 * The email around the PDF. `v` is a validated request; `sender` is
 * {name, email} of the staff member; `company` is {name, phone, website}.
 * Returns {subject, text, html}.
 */
function composeDocumentEmail(v, sender = {}, company = {}) {
  const k = DOC_KINDS[v.kind];
  const name = company.name || "MavensFly Travel & Tours";
  const subject = v.subject || defaultSubject(v.kind, v.number, name);
  const body = v.message || defaultMessage(v.kind, v);
  const signature = [
    "Kind regards,",
    sender.name || name,
    name,
    ...(company.phone ? [company.phone] : []),
    ...(company.website ? [company.website] : []),
  ];
  const text = `${body}\n\n${signature.join("\n")}\n\n` +
    `${k.label} ${v.number} is attached to this email as a PDF.`;

  const paragraphs = body.split(/\n{2,}/).map((p) =>
    `<p style="margin:0 0 14px;line-height:1.6">` +
    `${esc(p).replace(/\n/g, "<br>")}</p>`).join("");
  const facts = [
    [k.label, v.number],
    ...(v.periodText ? [["Period", v.periodText]] : []),
    ...(v.amountText ? [[v.kind === "receipt" ? "Amount received"
      : "Amount", v.amountText]] : []),
    ...(v.dueText ? [[dueLabel(v.kind), v.dueText]] : []),
  ].map(([l, val]) =>
    `<tr><td style="padding:6px 0;color:#5b6b82;font-size:13px">${esc(l)}` +
    `</td><td align="right" style="padding:6px 0;color:#10213f;` +
    `font-size:14px;font-weight:600">${esc(val)}</td></tr>`).join("");
  const html = `<!doctype html><html><body style="margin:0;padding:0;` +
    `background:#f3f5fa;font-family:Arial,Helvetica,sans-serif;` +
    `color:#10213f">` +
    `<table role="presentation" width="100%" cellpadding="0" ` +
    `cellspacing="0" style="background:#f3f5fa;padding:24px 12px"><tr>` +
    `<td align="center"><table role="presentation" width="600" ` +
    `cellpadding="0" cellspacing="0" style="max-width:600px;width:100%;` +
    `background:#ffffff;border:1px solid #dfe5ef;border-radius:12px;` +
    `overflow:hidden">` +
    `<tr><td style="background:#10213f;padding:22px 28px">` +
    `<div style="color:#ffffff;font-size:18px;font-weight:700;` +
    `letter-spacing:.2px">${esc(name)}</div>` +
    `<div style="color:#9db8e6;font-size:12px;letter-spacing:1.2px;` +
    `text-transform:uppercase;margin-top:4px">${esc(k.label)}</div>` +
    `</td></tr>` +
    `<tr><td style="padding:26px 28px 8px;font-size:15px">${paragraphs}` +
    `</td></tr>` +
    `<tr><td style="padding:0 28px 8px"><table role="presentation" ` +
    `width="100%" cellpadding="0" cellspacing="0" style="background:` +
    `#f6f8fc;border:1px solid #e3e8f1;border-radius:10px;padding:10px ` +
    `16px">${facts}</table></td></tr>` +
    `<tr><td style="padding:14px 28px 4px;font-size:13px;color:#5b6b82">` +
    `The document is attached to this email as a PDF.</td></tr>` +
    `<tr><td style="padding:18px 28px 26px;font-size:14px;` +
    `line-height:1.6">${signature.map(esc).join("<br>")}</td></tr>` +
    `<tr><td style="background:#f6f8fc;border-top:1px solid #e3e8f1;` +
    `padding:14px 28px;font-size:12px;color:#5b6b82">This email was sent ` +
    `by ${esc(name)}. If it reached you by mistake, please tell us and ` +
    `delete it.</td></tr>` +
    `</table></td></tr></table></body></html>`;
  return { subject, text, html };
}

module.exports = {
  DOC_KINDS, MAILBOXES, MAX_PDF_BYTES, validEmail, validateSendRequest,
  defaultSubject, defaultMessage, composeDocumentEmail,
};
