# The MavensFLY Sheet Gateway — one script, every vendor

Per-vendor Apps Scripts are gone. ONE Web App
(`tool/sheets/mavensfly-gateway.gs`), deployed once by
`mavensflytravelandtours@gmail.com`, serves the whole company: the
backend addresses each vendor's sheet by `sheetId`, and because the
script executes as the owner account it can write to every sheet in the
MavensFLY Drive with no per-vendor deployment, consent screen, or token
paste.

| Before | After |
|---|---|
| Paste script + deploy per vendor (~5 min, error-prone) | Zero per-vendor script work |
| Rotating the token = edit N scripts | One click — Gateway + Firestore rotate in the SAME action |
| N OAuth consent flows | One, already done |
| TEMPLATE deployable by mistake | TEMPLATE is a file id the Gateway refuses to write |
| Onboarding = a technical task | Onboarding = the "Create sheet" button |

## Deploying it (owner, once, ~3 minutes)

1. Open script.new signed in as **mavensflytravelandtours@gmail.com**.
2. Paste `tool/sheets/mavensfly-gateway.gs`.
3. Project Settings → Script Properties → add:
   - `SHARED_TOKEN` = the token shown in Procurement Desk → Settings →
     Vendor pipeline (currently the `MF-…` value).
   - (optional) `TEMPLATE_ID` = the file id of a master template sheet.
4. Deploy → New deployment → **Web app** → Execute as: **Me** → Who has
   access: **Anyone** → Deploy. Authorise when asked.
5. Copy the `/exec` URL into Procurement Desk → Settings → Vendor
   pipeline → **Sheet Gateway URL**, and Save. (The Vendor pipeline
   panel is behind the desk's Settings button, not the rail's *Google
   Sheets* section.)

The `MavensFLY Procurement/Vendors` Drive folder is created
automatically on first use; only sheets inside it (or explicitly
allow-listed) are writable — anything else gets `forbidden_sheet`.

## The sheet model (§1 of the brief)

One sheet per vendor; one tab per service they supply (`Hotels`,
`Air Tickets`, `Transport`, `Umrah`, `Hajj`, `Visas`, `Tours`,
`Group Tickets`), plus a read-only `START HERE` tab. Four blocks per
tab, headers matched by NAME at both ends
(`functions/sheet-model.js` = source of truth; the .gs carries a copy):

- **REQUEST** (grey, locked): Request ID · Sent On · Reply By · Service ·
  Campaign · Last updated, then the service-specific columns — real
  values, never a field dump. `Campaign` sits beside `Service` because a
  request from a landing page is still an air ticket; `Last updated` is
  stamped only when an existing row is refreshed in place.
- **YOUR QUOTE** (pale yellow, identical on every tab): Available ·
  Adult rate · Child rate · Infant rate · Currency · Rate basis ·
  **Total quoted** (locked — the Gateway computes it on the
  per-passenger tabs, and it is what the desk compares on and applies
  margin to) · Valid until · Inclusions · Exclusions · Notes ·
  Attachment link · **Submitted** checkbox. Three rates rather than one
  because adults, children and infants are priced differently, and one
  cell for three prices made every supplier pick a different
  convention.
- **THE BOOKING** (vendor-editable): Booking ref · Booking document ·
  Booking notes · **Booking submitted** — where the supplier files the
  reservation reference and the confirmation document once asked to
  hold.
- **SYSTEM** (locked, hidden): Status · Pulled at · Row hash · Booking
  pulled at · Rate model.

`Request ID` is the idempotency key: an existing id is UPDATED in
place, never appended — even when the row was written by hand.
Conditional formatting: green once Submitted, amber near Reply By, red
past it.

## Operating it (all in the admin, no code)

- **Vendor dialog**: Create sheet · Sync tabs · Re-share · Revoke
  access · Migrate to Gateway (legacy `/exec` vendors — allow-lists
  their existing sheet, after which the old per-sheet script is unused).
  Plus Tier (Preferred/Standard/Backup) and "Include in auto fan-out".
- **Vendor pipeline dialog**: master ON/OFF kill switch, auto fan-out
  toggle, pull frequency (2/5/15/30/60 min, default 5), max vendors per
  request (default 5), quote expiry, Gateway URL, token + one-click
  rotate.
- **Services registry**: per-service enable, margin %, reply-by SLA,
  currency, required intake fields (blank required field HOLDS the
  request and names the gap on the desk), vendor-facing blurb.

## Fan-out states the desk shows (no more silent holes)

| State | Meaning | Fix |
|---|---|---|
| SENT_TO_VENDORS | ≥1 sheet accepted the row (2xx + ok:true) | — |
| DELIVERY FAILED | vendors matched, every delivery failed (HTTP status + body recorded) | fix endpoint/token, press Send |
| NO VENDOR MATCHED | fan-out ran, zero vendors supply this service | tick a vendor's service, press Send |
| HELD | pipeline off / awaiting manual send / missing required fields (named) | flip the switch, press Send, or fill the field |

Backup-tier vendors are reserved at fan-out and reached automatically
only when the reply-by SLA passes with no quote (hourly escalation,
once per request).

## Tests

`node tool/rules/gateway.test.mjs` runs the brief's acceptance tests
(the rig prints its own pass/fail count; `.github/workflows/deploy.yml`
runs it with every other rig under `tool/rules`, against the Firestore
emulator) against a mirror of the Gateway that shares
`functions/sheet-model.js` with production — services × real values,
PII-freedom, idempotent re-send, `forbidden_sheet`, NO VENDOR MATCHED,
kill switch, atomic rotate, revoke, cap/tier/escalation, the
end-to-end vendor created with admin buttons only, the booking document
coming back through the same sheet, payment then the issued ticket, and
an attachment pasted after the pull.
