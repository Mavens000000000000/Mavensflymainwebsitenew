# Firestore rules tests

`firestore.rules` decides who can read a customer's phone number. It had
never been executed by anything.

That mattered when the rules gained a permission check: every existing
staff document predates `perms`, so a check written the obvious way —
`perms[p] == true` — would have signed the entire team out of the portal
the business runs on, at the moment of deploy. This proves it does not.

```sh
cd tool/rules && npm install          # once
cd /home/user/Mavensflymainwebsitenew
npx firebase-tools emulators:exec --only firestore \
  --project mavensfly-rules-test "node tool/rules/rules.test.mjs"
```

Needs Java (the emulator is a JVM process). 33 assertions in seven groups:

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

The two rigs beside it need no emulator and no Java — a fake `db` and a
real local HTTP server, so they assert on what crosses the wire:

```sh
node tool/rules/fanout.test.mjs        # requests reaching vendor sheets
node tool/rules/vendorpull.test.mjs    # quotes coming back from them
node tool/rules/customeremail.test.mjs # what a customer is told, and not
node tool/rules/track.test.mjs         # tracking without publishing anyone
```

Most of `customeremail.test.mjs` is about NOT sending: not twice, not
when it is switched off, not with a supplier's name in it, and not with
what the supplier charged. It is the only part of the pipeline that
reaches a member of the public directly.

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

31 assertions. The fan-out shipped unable to run — no Firebase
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
- the row carries reference, customer name and phone, and the form fields
- **a vendor with no endpoint is reported, not skipped silently**
- **a vendor whose sheet returns 500 does not stop the others** — its
  failure is recorded against that vendor alone
- every notifiable vendor is WhatsApp'd, staff are notified through the
  existing outbox, routed to the right desk, and an audit row is written

This is why `request-fanout.js` takes its `db` and both Twilio helpers as
arguments and imports `firebase-admin` nowhere. An earlier draft required
it out of habit, used it in no line, and made the module impossible to
execute outside a deployed function.
