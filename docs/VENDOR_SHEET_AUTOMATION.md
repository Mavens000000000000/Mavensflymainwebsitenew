# Vendor Sheet Automation (Google Apps Script)

One script, installed once by the owner, makes the procurement loop
fully automatic:

1. **Distributes** every new request (hotel / transport / flight) into
   every connected vendor's Google Sheet — no copy-paste.
2. **Emails** the customer their request confirmation (Request ID and
   what happens next) from the company Gmail.

The MavensFly portal already pulls vendor quotations back from the
sheets ("Sync all vendor sheets" in the Procurement Desk), so with this
script both directions are automated.

## Prerequisites

- You are signed into the **Google account that owns the `mavensfly`
  Firebase project** (that account already has Firestore access — the
  script needs no API keys).
- Each vendor has shared their quote sheet with you as **Editor**, and
  the sheet URL is saved on the vendor in the Procurement Desk.

## Setup (10 minutes, once)

1. Go to https://script.google.com → **New project**. Name it
   "MavensFly Vendor Distribution".
2. Paste the code below into `Code.gs`.
3. Click the ⚙ Project Settings → check **Show "appsscript.json"** →
   open `appsscript.json` and replace its contents with the manifest
   below.
4. Run `distributeRequests` once from the editor → grant the
   permissions it asks for.
5. Add a trigger: ⏰ Triggers → **Add trigger** →
   `distributeRequests`, time-driven, every 10 minutes.
6. (Optional) Add a second trigger for `emailNewRequestConfirmations`,
   every 10 minutes, to auto-email customers.

## appsscript.json

```json
{
  "timeZone": "Asia/Karachi",
  "runtimeVersion": "V8",
  "exceptionLogging": "STACKDRIVER",
  "oauthScopes": [
    "https://www.googleapis.com/auth/datastore",
    "https://www.googleapis.com/auth/spreadsheets",
    "https://www.googleapis.com/auth/script.external_request",
    "https://www.googleapis.com/auth/gmail.send"
  ]
}
```

## Code.gs

```javascript
const PROJECT = 'mavensfly';
const BASE = 'https://firestore.googleapis.com/v1/projects/' + PROJECT +
    '/databases/(default)/documents';
const HEADERS = ['Request No', 'Service', 'Details', 'Check-in',
    'Check-out', 'Rooms', 'Guests', 'Meal Plan', 'Customer Notes',
    'Available', 'Rate', 'Currency', 'Room Type', 'Vendor Notes',
    'Validity'];

function fs_(path, params) {
  const url = BASE + path + (params || '');
  const res = UrlFetchApp.fetch(url, {
    headers: {Authorization: 'Bearer ' + ScriptApp.getOAuthToken()},
    muteHttpExceptions: true,
  });
  if (res.getResponseCode() >= 300) throw new Error(res.getContentText());
  return JSON.parse(res.getContentText());
}

function val_(f) {
  if (!f) return '';
  return f.stringValue != null ? f.stringValue :
      f.integerValue != null ? Number(f.integerValue) :
      f.booleanValue != null ? f.booleanValue : '';
}

// Every enabled vendor with a sheet, from the portal's vendor registry.
function vendors_() {
  const out = [];
  const data = fs_('/hotelVendors', '?pageSize=300');
  (data.documents || []).forEach(function (d) {
    const f = d.fields || {};
    if (val_(f.enabled) === false) return;
    const sheetId = val_(f.sheetId);
    if (!sheetId) return;
    out.push({
      name: val_(f.name),
      service: val_(f.service) || 'hotel',
      sheetId: sheetId,
      gid: String(val_(f.gid) || ''),
    });
  });
  return out;
}

// Open (pre-completion) requests from the portal.
function requests_() {
  const out = [];
  const data = fs_('/hotelRequests', '?pageSize=300');
  (data.documents || []).forEach(function (d) {
    const f = d.fields || {};
    const status = val_(f.status);
    if (['completed', 'cancelled', 'voucherIssued'].indexOf(status) >= 0)
      return;
    out.push({
      number: val_(f.number),
      service: val_(f.service) || 'hotel',
      details: (val_(f.hotelName) ? val_(f.hotelName) + ' · ' : '') +
          val_(f.city) + ', ' + val_(f.country),
      checkIn: String(val_(f.checkIn)).slice(0, 10),
      checkOut: String(val_(f.checkOut)).slice(0, 10),
      rooms: val_(f.rooms),
      guests: Number(val_(f.adults) || 0) + Number(val_(f.children) || 0),
      mealPlan: val_(f.mealPlan),
      notes: val_(f.notes),
      email: val_(f.email),
      name: val_(f.customerName),
      status: status,
      docPath: d.name,
    });
  });
  return out;
}

// 1) Push every open request into every matching vendor's sheet.
function distributeRequests() {
  const reqs = requests_();
  vendors_().forEach(function (v) {
    try {
      const ss = SpreadsheetApp.openById(v.sheetId);
      const sheet = v.gid
          ? ss.getSheets().filter(function (s) {
              return String(s.getSheetId()) === v.gid;
            })[0] || ss.getSheets()[0]
          : ss.getSheets()[0];
      if (sheet.getLastRow() === 0) sheet.appendRow(HEADERS);
      const existing = {};
      sheet.getRange(1, 1, sheet.getLastRow(), 1).getValues()
          .forEach(function (r) { existing[String(r[0]).trim()] = 1; });
      reqs.forEach(function (r) {
        if (r.service !== v.service) return;   // vendor's desk only
        if (existing[r.number]) return;        // already distributed
        sheet.appendRow([r.number, r.service, r.details, r.checkIn,
            r.checkOut, r.rooms, r.guests, r.mealPlan, r.notes,
            '', '', 'PKR', '', '', '']);
      });
    } catch (e) {
      console.error('Vendor ' + v.name + ': ' + e);
    }
  });
}

// 2) Email customers their confirmation (runs once per request).
function emailNewRequestConfirmations() {
  const props = PropertiesService.getScriptProperties();
  requests_().forEach(function (r) {
    if (!r.email) return;
    if (props.getProperty('mailed_' + r.number)) return;
    GmailApp.sendEmail(r.email,
        'MavensFly — request ' + r.number + ' received',
        'Assalam o Alaikum ' + r.name + ',\n\n' +
        'Your request ' + r.number + ' (' + r.details + ') is with our ' +
        'team. We are collecting offers from our partner network and ' +
        'will send your best confirmed rate shortly.\n\n' +
        'Track anytime: https://mavensfly.web.app/hotels\n' +
        'WhatsApp: +92 325 7359610\n\n' +
        'MavensFly Travel & Tours — Where Devotion Meets Destination');
    props.setProperty('mailed_' + r.number, '1');
  });
}
```

## Notes

- The portal's request form does not collect email yet on all flows;
  the email step simply skips requests without one.
- The script never exposes data to vendors beyond their own sheet, and
  vendors still never see each other's pricing.
- To stop distribution to a vendor, disable them in the Procurement
  Desk — the script reads the same registry.
