# MavensFLY enterprise audit — where everything is

Audit of the public website `mavensflytravel.com` and the business around it, 2 to 3 December 2026.
Nothing on the live site was changed. Repairs sit on branches and wait for the owner's go-ahead.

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

Public site repository (`MavensflyHTML`), nothing merged to `main`:

- `claude/homepage-travel-redesign-lceb3b`: invisible technical fixes (8 commits).
- `claude/visible-bug-fixes-lceb3b`: on top of the first; visible bug fixes A1 to A5 and two button repairs (7 commits).

Design proposals B1 to B5 exist only as a prototype
(`tool/enterprise_audit/design/build_proposal.py`, `design-proposals/proposal.css`); they are not on
any branch that deploys.

## Rules this audit kept

- Nothing clicked or submitted on the live site; no write to the production database.
- No file of the live site changed; nothing merged to `main`.
- No invented fact: no ranking, search volume, traffic figure, licence, review or price that was not measured or read.
- Visible changes wait for approval from screenshots.
