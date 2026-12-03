# MavensFLY enterprise audit — where everything is

Audit of the public website `mavensflytravel.com` and the business around it, 2 to 3 December 2026.
Nothing on the live site has been changed yet. On 3 December the owner approved the invisible fixes, the bug
fixes A1 to A6 and the design B1 (Option A) and B2 to B5. Both releases are built and independently checked.
They wait for the owner's explicit go-ahead to change the live branch: see `RELEASES.md`.

## Read these first

| What | Where |
|---|---|
| The audit report, phone-readable (summary, findings, roadmap, status, decisions) | https://claude.ai/artifact/S53fxqSH3RQJYxPDJ4vHoY |
| The approval pack: every visible change shown today beside proposed | https://claude.ai/artifact/P3Wg7BS51LYBVf4t9tD3um |
| The one consolidated audit report (every finding with its 12 fields) | `AUDIT-REPORT.md` |
| The one implementation roadmap (seven days, then 30 days) | `ROADMAP.md` |
| The status report (the 21 items of the brief) | `STATUS.md` |
| The inventory of the site (every page, form, button, script, connection) | `WEBSITE-INVENTORY.md` |
| Repairs already made, with the proof for each batch | `fixes/README.md` |
| How the two releases go live, what to check, how to undo | `RELEASES.md` |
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

Public site repository (`MavensflyHTML`). Nothing is merged to `main`; the live branch is still `8d59e6a`.

| Branch | What it holds | State |
|---|---|---|
| `claude/stage-a-lceb3b` | One cache rule in `nginx.conf` that goes live first (no page changes) | Ready |
| `claude/release-1-lceb3b` | Release 1: invisible fixes and bug fixes A1 to A6, with the forms correction found in review | Approved 3 December, ready |
| `claude/release-2-lceb3b` | Release 2: the approved design B1 (Option A) and B2 to B5 on all 168 pages | Approved 3 December, ready |
| `claude/visible-bug-fixes-lceb3b` | The two button repairs and the three small repairs | Waiting for the owner's answer |
| `claude/fix-email-lceb3b` | Email field on the visa forms accepts a dot before the @ | Waiting for the owner's answer |
| `claude/homepage-travel-redesign-lceb3b` | The first batch of invisible fixes on its own (now part of release 1) | Superseded |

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

## Rules this audit kept

- Nothing clicked or submitted on the live site; no write to the production database.
- No file of the live site changed; nothing merged to `main`. The one attempt to push the first step, after the owner's
  "put them live", was refused by the workspace's safety rule and is waiting for the owner's explicit word.
- No invented fact: no ranking, search volume, traffic figure, licence, review or price that was not measured or read.
- Visible changes wait for approval from screenshots.
