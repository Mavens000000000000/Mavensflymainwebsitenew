# Firestore rules tests

`firestore.rules` decides who can read a customer's phone number. It had
never been executed by anything.

That mattered when the rules gained a permission check: every existing
staff document predates `perms`, so a check written the obvious way —
`perms[p] == true` — would have signed the entire team out of the portal
the business runs on, at the moment of deploy. This proves it does not.

```sh
cd tool/rules && npm install          # once
cd server && npm install              # once — the PDF rigs need pdfkit
cd /home/user/Mavensflymainwebsitenew
export NODE_PATH=$PWD/server/node_modules   # functions/ resolves its
                                             # lazy requires from here
npx firebase-tools emulators:exec --only firestore \
  --project mavensfly-rules-test "node tool/rules/rules.test.mjs"
```

`NODE_PATH` is not optional: `functions/doc-theme.js` lazy-requires
pdfkit, and functions/ has no node_modules of its own. It used to resolve
from a copy of pdfkit committed at the repo root by accident, which meant
the rigs tested a frozen pdfkit rather than the one the server ships.
That copy is gone; without NODE_PATH the voucher, quotation and server
rigs fail with `Cannot find module 'pdfkit'` — loudly, which is the
point.

Needs Java (the emulator is a JVM process). 43 assertions in seven groups:

1. **a legacy account is not locked out** — the deploy-day question
2. **Accounts & Finance gets accounting + read-only leads** — the owner's
   decision, asserted rather than described
3. **strangers and suspended accounts get nothing**
4. **the owner keeps everything**
5. **`requestFanout` cannot be forged by any client**
6. **the public tracking mirror is gettable but not listable** — `allow
   read` grants both, and a listable collection of trailing phone digits,
   hotels and dates is the agency's whole customer book published to the
   internet
7. **the renamed `vendors` collection is as locked down as `hotelVendors`
   was**, and the owner can perform the migration's write — a supplier's
   `sheetWebhookUrl` is a bearer credential, and a rename that quietly
   dropped its protection would be worse than no rename

The rigs beside it need no emulator and no Java — a fake `db` and a
real local HTTP server, so they assert on what crosses the wire:

```sh
node tool/rules/fanout.test.mjs        # requests reaching vendor sheets
node tool/rules/vendorpull.test.mjs    # quotes coming back from them
node tool/rules/customeremail.test.mjs # what the customer is told
node tool/rules/track.test.mjs         # "where is my request?"
node tool/rules/reminders.test.mjs     # chasing the suppliers who went quiet
node tool/rules/e2e.test.mjs           # all of the above, one request
node tool/rules/customeremail.test.mjs # what a customer is told, and not
node tool/rules/track.test.mjs         # tracking without publishing anyone
node tool/rules/readmeter.test.mjs     # what is reading Firestore, and how much
node tool/rules/configreport.test.mjs  # what is wired, and from which home
node tool/rules/indexes.test.mjs       # the composite-index checker's rules
```

`indexes.test.mjs` tests a checker rather than the product, for a
specific reason: `tool/build/check_indexes.mjs` reports ZERO findings
against the whole codebase, and a checker that finds nothing looks
exactly like a checker that is broken. The rig asserts each query shape
Firestore treats differently, so "0 findings" stays a fact about the
code. Note the rule that reads wrong and is right — stacking *equality*
filters is free; only inequalities and cross-field sorts cost an index.

`configreport.test.mjs` guards a property rather than a behaviour:
`/healthz/config` is served publicly, so it builds a report from fully
populated fake credentials and asserts that not one of their values
appears in the JSON. A field added later that passes a value through
fails there, and again in the server rig against the real emulator.

Most of `customeremail.test.mjs` is about NOT sending: not twice, not
when it is switched off, not with a supplier's name in it, and not with
what the supplier charged. It is the only part of the pipeline that
reaches a member of the public directly.

`server.test.mjs` is the exception that DOES need the emulator: it
proves the Coolify server's trigger shells (`server/triggers.js`), and
the property under test — a restarted `onSnapshot` listener re-reads
but never re-sends — only exists against real snapshot semantics:

```sh
npx firebase-tools emulators:exec --only firestore \
  --project mavensfly-rig "node tool/rules/server.test.mjs"
```

### Running them all at once, twice, without restarting anything

```sh
FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 \
  node --test --test-concurrency=1 tool/rules/*.test.mjs
```

That used to be a coin toss. Three suites shared the project
`mavensfly-server-test`, so the last of them inherited everything the
first two wrote — and `server.test.mjs`, which asserts on counts,
markers and once-only sweeps, is exquisitely sensitive to that. It
failed as a late suite in a batch three separate times, and three
separate times the diagnosis was identical: restart the JVM, run it
alone, watch it pass 100/100. Every green batch in this project's
history was bought by killing and restarting the emulator first.

`fresh.mjs` ends that. Each emulator-backed rig now takes its project id
from its own filename and CLEARS that project before its first
assertion, so a suite is as isolated inside a batch as it is alone, and
a re-run inside one long-lived emulator is as clean as a fresh process.

Measured on one emulator started once and never restarted:

```
run 1   # tests 45   # pass 45   # fail 0
run 2   # tests 45   # pass 45   # fail 0
```

The second run is the one that matters — before this it was guaranteed
to fail, because it began with a full batch of leftovers on top of a
full batch of leftovers.

Safe under `--test-concurrency=1`, which is how these run and why: the
suites bind ports and drive real listeners.

### One thing the log will show you

A denied WRITE whose rule performed a `get()` also logs an
`evaluation error` line. Isolated against a three-rule file: `if false`
logs nothing, while both `.keys()` and `.get()` forms log it. `isStaff()`
has always done a `get()`, so this predates the permission work and is
emulator reporting rather than a fault in the condition. Do not go
hunting for it.

The one that WAS real: an earlier draft used `perms[p]`, and indexing a
map with a key it does not hold raises rather than returning null — so it
denied by throwing, reaching the right answer for the wrong reason.
`.get(p, false)` is why that message is gone.

---

# Vendor fan-out tests

```sh
node tool/rules/fanout.test.mjs      # no emulator, no Firebase, no install
```

65 assertions. The fan-out shipped unable to run — no Firebase
credentials here — so "vendor sheets not working" could not be answered
by re-reading it.

It does not actually need Firebase. It needs a `db` shaped like the Admin
SDK and an HTTP endpoint, so the test supplies a fake of the first and a
**real local HTTP server** standing in for the Apps Script Web App, then
asserts on what arrives over the wire:

- free-text service labels fold to one key ("Air Ticket" → `flight`)
- one hotel demand reaches every hotel vendor, the multi-service vendor,
  and the owner's master sheet — and *not* the flight vendor or the
  disabled one
- the row carries the reference and the requirement — and **not the
  customer's name, phone, email or their own city**, which a vendor has
  no need for and once travelled in a field labelled "From:"
- **a vendor with no endpoint is reported, not skipped silently**
- **a vendor whose sheet returns 500 does not stop the others** — its
  failure is recorded against that vendor alone
- every notifiable vendor is WhatsApp'd, staff are notified through the
  existing outbox, routed to the right desk, and an audit row is written

This is why `request-fanout.js` takes its `db` and both Twilio helpers as
arguments and imports `firebase-admin` nowhere. An earlier draft required
it out of habit, used it in no line, and made the module impossible to
execute outside a deployed function.


---

# One request, all the way through

```sh
node tool/rules/e2e.test.mjs         # no emulator, no Firebase, no install
```

39 assertions. Every other rig here tests one module against fakes, which
leaves the seams untested — and the seams are where this pipeline breaks.
The reference the fan-out writes into a supplier's sheet has to be the
exact string the pull matches quotes back on; the price the desk approves
has to be the one the customer email quotes. No single-module test can
see either.

So this drives ONE request through the real modules in order against one
shared fake Firestore and three supplier endpoints on localhost:

    submit → fan out to 3 suppliers → two answer in their sheets →
    pull → chase the third → margin → approve → customer email → track

It found a real one on its first run. `pullQuotes` marked a request
*quotations received* the moment **any** supplier typed a rate, and
`queueReminders` reads that field to decide whether a request is still
open — so from the first reply onward, the suppliers who had said nothing
were never chased. That is the exact case the reminder scheduler exists
for. `PARTIAL_RESPONSE` was already in the status enum and already in the
scheduler's open list; nothing had ever written it.

It also carries the brief's own named scenarios: a ten-supplier air
ticket request (no hotel supplier troubled, no passenger named), and a
rejected quotation reaching nobody.

Two things it asserts that are easy to get wrong in a fixture:

- **the suppliers are separate objects**, so "vendor A never sees vendor
  B's quotation" is a property of the fixture rather than an assertion
  bolted on afterwards
- **the fan-out happens three hours before the reminder sweep**. Run both
  at the same instant and every supplier has been silent for zero hours,
  nothing is ever due, and the section passes for the wrong reason.
