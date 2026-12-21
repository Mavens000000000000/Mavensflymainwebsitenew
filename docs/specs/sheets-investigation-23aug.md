# The four "worth investigating" items, and a clasp proposal

Written 23 August 2026, alongside the nine-defect branch. Everything
below was traced in the source and against the live console; nothing
here was deployed, deleted or reconfigured.

---

## 1 · Vendor sheet freshness never updates — all four read `tabs —`

**Answer: one real defect, and one thing that is working as designed.**

The vendor list renders `pull <lastSyncAt> · tabs <lastTabSyncAt>`
(`admin_hotel_desk.dart`). `lastTabSyncAt` is written in exactly one
place — `_rememberVerify`, which runs after **Sync tabs** and after
**Verify layout** in the vendor editor. There is no other writer,
client or server: `syncVendorTabs` has one call site in the whole
codebase.

**The defect.** Creating a vendor's sheet builds every ticked service's
tab, laid out to the registry, in that one Gateway call. `_createSheet`
then wrote `sheetId` and `sheetUrl` and nothing else. So a brand new,
perfectly correct sheet read `tabs —` for ever, indistinguishable from
one that had never been synced — the same shape as defect 7, a write
that says nothing. **Fixed on this branch:** a successful create now
stamps `lastTabSyncAt`, `syncHealthy: true` and clears
`lastSyncError`, because the create *is* a tab build.

**Not a defect.** For the four existing vendors, `tabs —` is the honest
answer: nobody has pressed Sync tabs or Verify layout since the stamp
was introduced. Pressing **Verify layout** on each vendor is a read-only
call that fills the stamp and reports the layout — that is the way to
clear all four, and it is the owner's to run.

**Not changed, deliberately.** `lastTabSyncAt` could be stamped
server-side on every `syncVendorTabs` forward. That would be a second
writer of a field the editor owns, for a path that is only ever reached
from that editor. It buys nothing today and would need undoing the day
a cron sync exists.

---

## 2 · ZZ INTERNAL TEST VENDOR has no Sheet URL or endpoint

**Answer: yes, there is a "create the sheet for this vendor" path — and
the test vendor does not currently satisfy its preconditions.**

Admin → Vendors → open the vendor → **Create the sheet**. It calls
`createVendorSheet` on the Gateway, which makes a spreadsheet in the
Vendors folder owned by the MavensFly account, builds a tab per ticked
service, saves the id on the vendor record, and only then shares it with
the vendor's email as Editor. It is idempotent — a second press adopts
the existing sheet rather than minting a second one.

It refuses, with a snackbar, unless **all three** are set first:

- a vendor **name**,
- a vendor **email** (or a contact that is an email address) — the
  Editor invite goes there,
- **at least one ticked service** — that is the tab list.

For the ZZ INTERNAL TEST VENDOR, set the email to an address the owner
controls (**not** a supplier's, and not the CEO's WhatsApp — this is an
email invite), tick the services to be tested, then press it. The sheet
lands in the Vendors folder and is shared with that address only; no
`Anyone with the link` sharing is used anywhere in this path, and
`tool/build/check_sharing.mjs` fails the build if it ever is.

No per-sheet `/exec` endpoint is needed for a sheet created this way —
see item 4.

---

## 3 · The empty master sheet endpoint in Vendor pipeline

**Answer: empty is correct now. The field is legacy, and nothing is
being lost by it — but it should be relabelled or removed, and that is
the owner's call.**

`masterSheetWebhook` has three consumers:

| Consumer | What an empty value means today |
|---|---|
| `request-fanout.js` — one master row per request | No master row. **Superseded by the Central Leads register** (Gateway v20), which is one row per master Request Number, every service, every source. |
| `customer-email.js` — the "is any email endpoint armed" guard | Satisfied by SMTP credentials or `gatewayUrl`; both are configured. |
| `email-channel.js` — last-resort send path | Only consulted when `gatewayUrl` is **empty**. It is not. |

So the empty field costs nothing. It is a leftover of the pre-Gateway
architecture, and leaving a live-looking settings field that does
nothing is how somebody eventually pastes a URL into it and creates a
second, silent write path. **Recommendation, needing the owner's
say-so:** relabel it *"Legacy master sheet endpoint — leave empty"* in
the pipeline dialog, and delete the field and its three branches once
the owner confirms no old sheet still depends on it.

---

## 4 · Is `tool/sheets/mavensfly-sheet-endpoint.gs` superseded?

**Answer: yes for every vendor on the Gateway, no for a vendor still
holding a `sheetWebhookUrl` — and the code already says so.**

`deliverToVendor` in `functions/request-fanout.js` prefers the Gateway
whenever the vendor has a `sheetId` and a Gateway is configured. It
falls back to the per-vendor `/exec` script in exactly one case: the
Gateway answered `forbidden_sheet` **and** the vendor still has a
`sheetWebhookUrl`. That is a vendor whose sheet has not been through
`allowSheet` yet. The branch carries its own removal condition, dated
2026-08-12:

> Once every vendor's sheetId is allowed and one delivery has been
> verified end-to-end on the Gateway, clear their sheetWebhookUrl and
> delete this branch — two live delivery paths is how a browser sync and
> a server sync ended up hitting different scripts for the same vendor.
> Do not let this note quietly become permanent.

**What still points operators at the old script**, and should be
retired with the branch, not before it:

- `admin_hotel_desk.dart:5718` — "Deploy
  `tool/sheets/mavensfly-sheet-endpoint.gs` on their sheet and paste the
  `/exec` URL into Edit."
- `admin_hotel_desk.dart:7125` — the helper text under the **Sheet
  endpoint URL (…/exec)** field.
- `lib/data/models/vendor.dart:136` — the field's own doc comment.
- `functions/request-fanout.js:41` — the architecture note.

**Recommended order, none of it done here:** confirm every vendor's
`sheetId` is allowed and has one verified Gateway delivery → clear
`sheetWebhookUrl` on each → delete the `mode: "exec"` branch, the field
and the four notes → keep the `.gs` file in the repo, marked
superseded, because a vendor who owns their own sheet may need it again.

---

## Proposal: deploy the Gateway from CI with clasp

**Not wired up. This needs the owner's approval before anything is
added to `deploy.yml`, and no credential has been created.**

### The problem this solves

`tool/sheets/mavensfly-gateway.gs` is deployed by opening the Apps
Script editor, selecting all, pasting, and choosing *Deploy → Manage
deployments → New version*. Everything about that is manual, and the
failure is silent in a specific way: Apps Script keeps serving the
previous version, so the code in `main` and the code answering the URL
disagree with no error anywhere.

That is not hypothetical. It is exactly how the register lost its Tours
tab: v24 edited the list, `main` was correct, and the live sheet was
still being served by v21. The health check's `version` field exists
solely because of this, and asking the owner to read a number off a URL
is a workaround for the deploy not being automatic.

(The v25 change in this PR reduces the blast radius — the service tab
list now arrives with the request, so a stale Gateway no longer means a
missing tab. It does not remove the general problem.)

### The shape

> Superseded on 21 December 2026: `deploy.yml` is gone and GitHub deploys
> nothing (`AGENTS.md`). Do not add the job below; it is kept as the record
> of what was proposed in August.

Add a job to `.github/workflows/deploy.yml`, after the existing build
and guards, gated on `main` only:

```yaml
  gateway:
    needs: [build]
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: npm i -g @google/clasp@2
      - run: echo "$CLASPRC" > ~/.clasprc.json
        env: { CLASPRC: "${{ secrets.CLASP_CREDENTIALS }}" }
      - run: clasp push --force            # source only
      - run: clasp deploy --deploymentId "$DEPLOY_ID" --description "$GITHUB_SHA"
        env: { DEPLOY_ID: "${{ secrets.GATEWAY_DEPLOYMENT_ID }}" }
      - run: node tool/build/check_gateway_version.mjs   # new guard
```

`.clasp.json` sits beside `tool/sheets/appsscript.json`, which already
exists, with `rootDir` pointing at `tool/sheets/`.

### The four things that make it safe

1. **The deployment ID is pinned in a secret.** `clasp deploy` without
   `--deploymentId` creates a *new* deployment with a *new* `/exec` URL,
   and every vendor endpoint, every settings row and every pasted link
   would keep pointing at the old one. Pinning it means the URL never
   changes — the same reason the manual instructions say "pencil icon,
   same deployment".
2. **A guard closes the loop.** A new `check_gateway_version.mjs` reads
   `version:` out of the `.gs` and `GET`s the live `/exec`, and fails
   the workflow when they disagree. Without it, a failed deploy is
   still silent — the whole point is to stop "pushed" and "serving"
   from being different things.
3. **`clasp push` only, never `clasp pull`.** A pull would overwrite the
   repo with whatever is in the editor, and hand-edits in the editor are
   precisely what this removes.
4. **No Drive scope.** The clasp credential needs only
   `script.projects` and `script.deployments`. It never touches a
   spreadsheet: the Gateway acts as its own owner at runtime, as it does
   now.

### What the owner would have to do once

- Run `clasp login` locally on the account that owns the Gateway script
  and paste the resulting `~/.clasprc.json` into the `CLASP_CREDENTIALS`
  repository secret.
- Copy the current deployment ID from *Manage deployments* into
  `GATEWAY_DEPLOYMENT_ID`. **The existing one** — creating a new
  deployment would change the URL.

### What it does not solve

The refresh token in `.clasprc.json` expires and has to be replaced.
That is a once-every-several-months chore in exchange for never again
having a Gateway version that disagrees with `main`. It is a real cost
and it should be a deliberate choice, which is why nothing here has
been wired up.
