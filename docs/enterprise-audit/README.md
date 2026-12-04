# MavensFLY enterprise audit — where everything is

Audit of the public website `mavensflytravel.com` and the business around it, 2 to 3 December 2026.
Everything the owner approved went live on 3 December 2026 in four steps (a server rule, the fixes,
the design, the repairs), each compared with the reviewed release on the live site before the next.
Design round 2 (C1 to C7, the speed proposal S1, four small follow-ups and a phone hint) went live on
4 December 2026 as release 4, checked on the live site file by file in the same way.
The release log, the checks and the undo commands are in `RELEASES.md`.

## Read these first

| What | Where |
|---|---|
| The audit report, phone-readable (summary, findings, roadmap, status, decisions) | https://claude.ai/artifact/S53fxqSH3RQJYxPDJ4vHoY |
| The approval pack: every visible change shown today beside proposed | https://claude.ai/artifact/P3Wg7BS51LYBVf4t9tD3um |
| Design round 2: seven design proposals and one speed proposal, each checked independently, every sentence of the page audited and re-checked, with the owner's answers (all approved on 3 December, live since 4 December) | https://claude.ai/artifact/1Y4wdpsywc8uATzXGkWbUj (built from `round2/pack.json` by `tool/enterprise_audit/design/build_round2_pack.py`; combining steps in `round2/COMBINE-CHECKLIST.md`; the wording audit in `round2/wording-audit/`; speed of all eight together in `evidence/round2/round2-combination-speed.md`) |
| Round 2 release page: what went live on 4 December, the speed measured before release, and the live check | https://claude.ai/artifact/LFJbVfhN58zmskZjVvxYAs (source `round2/release-check/index.html`; the live check in `evidence/round2/release4-live-check.json`) |
| Staff console redesign: the audit of every console screen, the plan in 65 batches and the owner's questions | https://claude.ai/artifact/AvXvaLayDQX7zn1w4ZEbjv (built from `docs/admin-redesign/console-pack.json`, `AUDIT.md`, `PLAN.md` and the registers by `tool/enterprise_audit/admin/build_console_pack.py`) |
| The one consolidated audit report (every finding with its 12 fields) | `AUDIT-REPORT.md` |
| The one implementation roadmap (seven days, then 30 days) | `ROADMAP.md` |
| The status report (the 21 items of the brief) | `STATUS.md` |
| The inventory of the site (every page, form, button, script, connection) | `WEBSITE-INVENTORY.md` |
| Repairs already made, with the proof for each batch | `fixes/README.md` |
| How the releases went live, what was checked, how to undo | `RELEASES.md` |
| The owner's answers and where each item stands | `approval-state.json` |

## How the report is produced

| Step | Tool | Writes |
|---|---|---|
| Evidence pack (inventory, live checks, speed, browser sweep) | `tool/enterprise_audit/site_inventory.py`, `live_check.py`, `lighthouse_run.mjs`, `sweep.cjs` | `evidence/` |
| One report per specialist, checked for real citations | `charters/`, `BRIEF.md`, `tool/enterprise_audit/validate_issues.py` | `agents/<NN>-<name>.md` and `.json` |
| Independent re-check of each specialist | `validate_issues.py --verify` | `agents/<NN>-<name>.verify.json` |
| Fold reports and re-checks into one register | `tool/enterprise_audit/merge_register.py` | `register/raw.json`, `agents.json`, `rejected.json`, `titles.tsv` |
| Merge issues into master findings, one per cause | the Chief Auditor's cluster map | `register/clusters.json`, `dropped.json`, `consolidation-review.md` |
| The Chief Auditor's own sections | `tool/enterprise_audit/report_content.py`, `render_content.py` | `register/front-matter.md`, `back-matter.md`, `roadmap.src.md`, `status.src.md` |
| The report, roadmap and status | `tool/enterprise_audit/build_report.py` | `AUDIT-REPORT.md`, `ROADMAP.md`, `STATUS.md`, `register/masters.json` |
| The phone-readable page | `tool/enterprise_audit/build_report_page.py` | `audit-report.html`, `audit-data.json` |

`build_report.py` refuses to write if any issue is unaccounted for, counted twice, or if a
hand-written section refers to a finding that no longer exists.

## Repairs: where they live

Public site repository (`MavensflyHTML`). `main` is at `496c0a0` and is what is live.

| Branch | What it holds | State |
|---|---|---|
| `claude/stage-a-lceb3b` | The cache rule that went first | Live 3 December (`d1f20fd`) |
| `claude/release-1-lceb3b` | Release 1: invisible fixes and bug fixes A1 to A6 | Live 3 December (merge `f30e1bc`) |
| `claude/release-2-lceb3b` | Release 2: the approved design B1 (Option A) and B2 to B5 | Live 3 December (merge `2760f15`) |
| `claude/release-3-lceb3b` | Release 3: two button repairs, three small repairs, the email field, the Hajj note | Live 3 December (merge `c00bbbf`) |
| `claude/followups-lceb3b` | The four small follow-ups (f1), built on release 3 | Released in release 4 (merge `496c0a0`) |
| `claude/release-4-lceb3b` | Release 4: design round 2 (C1 to C7 and S1), the four small follow-ups (f1) and the phone hint (f2); built by `tool/enterprise_audit/design/round2/build_release.sh` | Live 4 December (merge `496c0a0`) |
| `claude/visible-bug-fixes-lceb3b`, `claude/fix-email-lceb3b`, `claude/homepage-travel-redesign-lceb3b` | Earlier working branches | Superseded by the releases |
| `r2-c1` to `r2-c7` (local only) | Prototypes of the second design round | Superseded by release 4 |

The design is built by `tool/enterprise_audit/design/apply_design.py` from the same functions that built the
approved prototype (`build_proposal.py`, `design-proposals/proposal.css`).

Tests (all run on local copies; none touches the live site or its database):

| Test | What it proves |
|---|---|
| `tool/enterprise_audit/tests/sending_state.cjs` | 16 normal cases of the booking and visa forms |
| `tool/enterprise_audit/tests/sending_state_faults.cjs` | 22 injected faults: a save always runs, and a saved record is never reported as not sent |
| `tool/enterprise_audit/tests/design_checks.cjs` | Phone menu on 12 screen sizes, footer, first screen on 26 phone and 11 laptop sizes, top bar, install, untouched pages |
| `tool/enterprise_audit/design/verify_scope.py` | The design release changes only the approved parts of each page |
| `tool/enterprise_audit/tests/email_field.cjs` | The email field on the visa forms and the sign-in page |
| `tool/enterprise_audit/asset_version.py --check` | Pages and server agree on the release version |
| `tool/enterprise_audit/verify_release.py` | After a release, read-only: every changed file on the live site byte for byte, every page, redirects, headers, cache rule, picture types |

## Rules this audit kept

- Nothing clicked or submitted on the live site; no write to the production database.
- Nothing reached `main` before the owner's explicit go-ahead ("Go live: Yes, push to main", 3 December 2026; for design
  round 2, "GO LIVE AND COMPLETE EVERYTHING AS I MENTIONED", 4 December 2026); each release is exactly the tree that was reviewed.
- No invented fact: no ranking, search volume, traffic figure, licence, review or price that was not measured or read.
- Visible changes wait for approval from screenshots.
