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

Needs Java (the emulator is a JVM process). 17 assertions in five groups:

1. **a legacy account is not locked out** — the deploy-day question
2. **Accounts & Finance gets accounting + read-only leads** — the owner's
   decision, asserted rather than described
3. **strangers and suspended accounts get nothing**
4. **the owner keeps everything**
5. **`requestFanout` cannot be forged by any client**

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
