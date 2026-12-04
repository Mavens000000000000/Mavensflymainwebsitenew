# RB: starting state of the 76 rigs under tool/rules

Batch 0.1, step S8. Run on 4 December 2026 at 03:05 UTC on branch `console/batch-0.1`, commit `15a33fa`. Batch 0.1 changes nothing the rigs read: compared with the base `4ddf951`, nothing under `tool/rules`, `server`, `functions`, `lib` or `firestore.rules` differs. The result below is therefore the starting state of the code the redesign begins from. It is **recorded, not fixed**. The per-rig data is in `RB-rigs-baseline.json`.

**In plain words:** 75 of the 76 rigs pass and 1 fails. The failing rig, `gatewaycontract.test.mjs`, fails one of its 16 checks. The check reads the source and does not use the network, so the failure is real and not caused by the blocked network. No rig was skipped. No rig output mentions a network error.

## Tally

| | Count |
|---|---:|
| Rigs (`tool/rules/*.test.mjs`) | 76 |
| Pass | 75 |
| Fail | 1 (`gatewaycontract.test.mjs`) |
| Skip | 0 |
| Failures caused only by the blocked network | 0 |
| Rigs that use the Firestore emulator | 7 |
| node:test results in the record run | 231: 230 pass, 1 fail, 0 skipped, 0 cancelled |
| Checks the rigs count themselves ("N passed, M failed" lines) | 3,437 |
| Record run | 58.5 s of tests, 62 s including the emulator start, exit 1 |

## How it was run

- **Command.** The step from `.github/workflows/deploy.yml:313-321`, exactly:
  - `npm ci --no-audit --no-fund` in `tool/rules` and in `server`;
  - then `firebase emulators:exec --only firestore --project mavensfly-rules-test "cd tool/rules && node --test --test-concurrency=1 *.test.mjs"` with `NODE_PATH=<worktree>/server/node_modules`.
  - The only addition is two reporters: `--test-reporter=tap` to a file and `--test-reporter=spec` to the log.
- **Tools.**
  - firebase-tools 15.38.1, pinned. It is installed in the session scratchpad, not globally.
  - Firestore emulator `cloud-firestore-emulator-v1.22.0.jar`. Its md5 and sha256 match the values firebase-tools expects.
  - OpenJDK 21.0.13.1.
  - Node 22.23.5. CI uses Node 20; the lead accepted Node 22 (Q6). No rig failed in a way that points at the Node version.
- **No credentials.** `GOOGLE_APPLICATION_CREDENTIALS`, `FIREBASE_TOKEN` and `CLOUDSDK_AUTH_ACCESS_TOKEN` were unset. The firebase-tools config went to a fresh folder, so no cached login was available.
- **Network blocked.** The block was applied after `npm ci` and after the emulator jar was cached, and it had two layers:
  - The plan's `HTTPS_PROXY=HTTP_PROXY=http://127.0.0.1:9` (lower-case forms too).
  - A network namespace (`unshare -n`) with loopback only. It was needed because direct connections to the internet are open on this machine, and Node's built-in `fetch` ignores the proxy variables. Inside the namespace the emulator and the rigs could reach 127.0.0.1 and nothing else.
  - The one rig check that probes outside hosts, `server.test.mjs` "/healthz/net reports reachability per host", passed. It asks only for a per-host answer, and every host reported unreachable.
  - The exact command was not saved with these runs. After the batch 0.1 safety review it was saved as a script (`rigs.sh` in the session scratchpad; the command is in `batches/batch-0.1.md`, "Review fixes") that prints `ip -o link` from inside the namespace before the emulator starts. Run on the batch head after the review, it showed only `lo` and gave the same result: 231 tests, 230 pass, 1 fail (`gatewaycontract.test.mjs`).
- **Per-rig attribution.** In node:test's TAP output, a passing test does not name its file. So a second pass ran under the same emulator settings, with each `*.test.mjs` run on its own with the same `node --test` flags. It took 65 s, and its results match the record run: the same single failing file, and per-file test counts that add up to the same 231. The times in the table come from this pass and include each file's Node start-up.

## The failure

**`gatewaycontract.test.mjs`**, check 2, "no accepted action is unroutable":

> quotationSave, quotationPdfStore, quotationVoucher, quotationStatus, quotationBookings, quotationMasters — accepted by the API, handled by nobody, forwarded to a Gateway that will answer "unsupported action"

- **Network-only:** no. The check parses `server/app.js` and the Apps Script source, and opens no connection.
- **Cause, from reading the code only.** None of this was confirmed at run time.
  - The six quotation actions are on the API's accepted list (`server/app.js:153-154`).
  - The comment above them (`server/app.js:136-151`) says the job runner sends them to the quotation web app through `functions/quotation-channel.js`, not to the vendor Gateway. `functions/quotation-channel.js:99` lists `quotationSave`.
  - The rig knows only three routes: server-only, the route's own branch, and the Apps Script Gateway. It does not know the quotation channel.
  - The rig was last changed on 1 October (`0edec56`). The quotation actions were added on 24 November (`a083558`).
  - So the rig most likely lags the code rather than the API being broken. A later batch must decide which side is wrong.
- **Why nobody saw it.** The deploy workflow has not succeeded on `main` since 2 October (BL-baseline.md), and its recent runs stop at earlier checks. So this rig has probably not run in CI since the quotation actions arrived; that last point was not confirmed against the CI logs. It will fail the deploy pipeline once the earlier checks are repaired.

## Other findings

- **`singleProjectMode` does not refuse other project ids.** `firebase.json` sets `"singleProjectMode": true`, and the emulator runs as `mavensfly-rules-test`. Five rigs use their own project ids: `mavensfly-bookingdocs-test`, `-costing-test`, `-quotationnumber-test`, `-server-test` and `-voucherroute-test`. The emulator (v1.22.0) logged "Multiple projectIds are not recommended in single project mode" for each of them and served them anyway. The plan's concern (S8) does not happen with this emulator version: it is a warning, not a refusal.
- **The emulator writes `firestore-debug.log`** into the folder it starts from. The file is git-ignored (`.gitignore:3`). It was moved out of the worktree after each run.
- **IPv6 warnings.** The emulator hub and logging ports warn that `::1` is not available inside the namespace. This had no effect.

## Per rig

"node:test passed" counts the rig's results as Node's test runner reports them. A rig that keeps its own tally appears there as 1 test. "Own checks" are the rig's own "N passed, M failed" lines, where it prints them.

| Rig | Result | Time (s, alone) | node:test passed | Own checks passed / failed | Uses the Firestore emulator | First failure line |
|---|---|---:|---:|---:|---|---|
| `apigates.test.mjs` | pass | 0.07 | 1/1 | 35 / 0 |  |  |
| `b2cspeed.test.mjs` | pass | 0.07 | 1/1 | 90 / 0 |  |  |
| `bookingalerts.test.mjs` | pass | 0.12 | 25/25 | – |  |  |
| `bookingdoc.test.mjs` | pass | 0.08 | 1/1 | 26 / 0 |  |  |
| `bookingdocs.test.mjs` | pass | 3.23 | 1/1 | 18 / 0 | yes |  |
| `bookingmirror.test.mjs` | pass | 0.12 | 1/1 | 110 / 0 |  |  |
| `bookingtrack.test.mjs` | pass | 0.09 | 12/12 | – |  |  |
| `bookingvoucher.test.mjs` | pass | 0.12 | 18/18 | – |  |  |
| `campaignlead.test.mjs` | pass | 0.14 | 22/22 | – |  |  |
| `campaignseo.test.mjs` | pass | 0.08 | 7/7 | – |  |  |
| `centrallead.test.mjs` | pass | 0.24 | 1/1 | 48 / 0 |  |  |
| `configreport.test.mjs` | pass | 0.10 | 1/1 | 27 / 0 |  |  |
| `costingprivacy.test.mjs` | pass | 1.46 | 1/1 | 20 / 0 | yes |  |
| `customeremail.test.mjs` | pass | 2.29 | 1/1 | 53 / 0 |  |  |
| `docextract.test.mjs` | pass | 0.08 | 1/1 | 50 / 0 |  |  |
| `driveattach.test.mjs` | pass | 0.09 | 1/1 | 31 / 0 |  |  |
| `drivestorage.test.mjs` | pass | 0.13 | 1/1 | 42 / 0 |  |  |
| `e2e.test.mjs` | pass | 0.37 | 1/1 | 51 / 0 |  |  |
| `fanout.test.mjs` | pass | 0.67 | 1/1 | 261 / 0 |  |  |
| `fastreminder.test.mjs` | pass | 0.07 | 1/1 | 19 / 0 |  |  |
| `gateway.test.mjs` | pass | 1.75 | 1/1 | 172 / 0 |  |  |
| `gatewaycontract.test.mjs` | fail | 0.08 | 0/1 | 15 / 1 |  | FAIL  no accepted action is unroutable — quotationSave, quotationPdfStore, quotationVoucher, quotationStatus, quotationBookings, quotationMasters — accepted by the API, handled by nobody, forwarded to a Gateway that will answer "unsupported action" |
| `gatewayversion.test.mjs` | pass | 0.11 | 5/5 | – |  |  |
| `guidesections.test.mjs` | pass | 0.11 | 1/1 | 20 / 0 |  |  |
| `headerplan.test.mjs` | pass | 0.07 | 1/1 | 79 / 0 |  |  |
| `indexes.test.mjs` | pass | 0.08 | 1/1 | 36 / 0 |  |  |
| `journey.test.mjs` | pass | 1.18 | 1/1 | 66 / 0 |  |  |
| `leadhandling.test.mjs` | pass | 0.12 | 17/17 | – |  |  |
| `leadsheet.test.mjs` | pass | 0.08 | 1/1 | 26 / 0 |  |  |
| `leadsync.test.mjs` | pass | 0.10 | 1/1 | 56 / 0 |  |  |
| `margin.test.mjs` | pass | 0.07 | 1/1 | 17 / 0 |  |  |
| `migrateexec.test.mjs` | pass | 0.10 | 1/1 | 54 / 0 |  |  |
| `migratetab.test.mjs` | pass | 0.09 | 1/1 | 48 / 0 |  |  |
| `newsprerender.test.mjs` | pass | 0.09 | 1/1 | 38 / 0 |  |  |
| `newsslug.test.mjs` | pass | 0.08 | 1/1 | 18 / 0 |  |  |
| `notifyevents.test.mjs` | pass | 0.13 | 33/33 | – |  |  |
| `notifypolicy.test.mjs` | pass | 0.07 | 1/1 | 20 / 0 |  |  |
| `partymatch.test.mjs` | pass | 0.11 | 1/1 | 39 / 0 |  |  |
| `pdfkey.test.mjs` | pass | 0.10 | 1/1 | 16 / 0 |  |  |
| `phone.test.mjs` | pass | 0.11 | 1/1 | 14 / 0 |  |  |
| `promoprerender.test.mjs` | pass | 0.10 | 14/14 | – |  |  |
| `quotationadapter.test.mjs` | pass | 0.25 | 1/1 | 133 / 0 |  |  |
| `quotationnative.test.mjs` | pass | 0.10 | 1/1 | 138 / 0 |  |  |
| `quotationnative2.test.mjs` | pass | 0.14 | 1/1 | 171 / 0 |  |  |
| `quotationnative3.test.mjs` | pass | 0.10 | 1/1 | 29 / 0 |  |  |
| `quotationnative4.test.mjs` | pass | 0.14 | 1/1 | 60 / 0 |  |  |
| `quotationnative5.test.mjs` | pass | 0.12 | 1/1 | 51 / 0 | yes |  |
| `quotationnumber.test.mjs` | pass | 1.06 | 1/1 | 21 / 0 | yes |  |
| `quotedoc.test.mjs` | pass | 0.31 | 1/1 | 32 / 0 |  |  |
| `quotefallback.test.mjs` | pass | 0.07 | 1/1 | 41 / 0 |  |  |
| `quoterates.test.mjs` | pass | 0.07 | 1/1 | 49 / 0 |  |  |
| `readmeter.test.mjs` | pass | 0.07 | 1/1 | 20 / 0 |  |  |
| `readvolume.test.mjs` | pass | 0.07 | 1/1 | 11 / 0 |  |  |
| `reminders.test.mjs` | pass | 0.06 | 1/1 | 27 / 0 |  |  |
| `rules.test.mjs` | pass | 3.89 | 1/1 | 172 / 0 | yes |  |
| `seooverrides.test.mjs` | pass | 0.07 | 1/1 | 36 / 0 |  |  |
| `server.test.mjs` | pass | 33.34 | 1/1 | 143 / 0 | yes |  |
| `servicename.test.mjs` | pass | 0.07 | 1/1 | 18 / 0 |  |  |
| `sharing.test.mjs` | pass | 0.07 | 1/1 | 26 / 0 |  |  |
| `sheetcreate.test.mjs` | pass | 0.06 | 1/1 | 31 / 0 |  |  |
| `silentloss.test.mjs` | pass | 0.06 | 1/1 | 31 / 0 |  |  |
| `staffnotify.test.mjs` | pass | 0.12 | 12/12 | – |  |  |
| `staffparity.test.mjs` | pass | 0.19 | 1/1 | 23 / 0 |  |  |
| `ticketextract.test.mjs` | pass | 0.49 | 1/1 | 64 / 0 |  |  |
| `track.test.mjs` | pass | 0.08 | 1/1 | 29 / 0 |  |  |
| `vendorhealth.test.mjs` | pass | 0.07 | 1/1 | 47 / 0 |  |  |
| `vendormessage.test.mjs` | pass | 0.08 | 1/1 | 18 / 0 |  |  |
| `vendorpull.test.mjs` | pass | 0.21 | 1/1 | 70 / 0 |  |  |
| `vendorstatus.test.mjs` | pass | 4.97 | 1/1 | 45 / 0 |  |  |
| `vendortemplate.test.mjs` | pass | 0.07 | 1/1 | 14 / 0 |  |  |
| `voucher.test.mjs` | pass | 0.22 | 1/1 | 71 / 0 |  |  |
| `voucherperm.test.mjs` | pass | 0.08 | 1/1 | 14 / 0 |  |  |
| `voucherroute.test.mjs` | pass | 0.87 | 1/1 | 26 / 0 | yes |  |
| `watemplates.test.mjs` | pass | 0.07 | 1/1 | 40 / 0 |  |  |
| `wavalidate.test.mjs` | pass | 0.07 | 1/1 | 38 / 0 |  |  |
| `wavariables.test.mjs` | pass | 0.07 | 1/1 | 82 / 0 |  |  |
