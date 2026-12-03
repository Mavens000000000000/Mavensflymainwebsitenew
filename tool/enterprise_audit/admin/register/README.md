# Console owner questions (BF) and keep list (KP): the generators

These scripts write the two registers of the staff console audit (Phase 0 of the redesign):

| Script | Reads | Writes |
|---|---|---|
| `gen_bf.py` | `flags_money.py`, `flags_perm.py`, `flags_status.py`, `flags_rest.py` (the 144 merged questions from the screen groups and the flow studies FA, FB, FC), `flags_flows.py` (from BF-145, appended later from the flow studies: BF-145 to BF-159 from FD and FE, BF-160 from FB), `docs/admin-redesign/audit/INDEX.json` | `docs/admin-redesign/audit/BF-business-flags.json` and `.md` |
| `gen_kp.py` | `keep_a.py`, `keep_b.py`, `keep_c.py`, `INDEX.json`, the tests under `test/` (to say which keep items a test pins) | `docs/admin-redesign/audit/KP-keep-list.json` and `.md` |
| `check_section2.py` | `BF-business-flags.json`, `BF-business-flags.md`, `docs/admin-redesign/AUDIT.md` | nothing; prints whether the question list in AUDIT.md section 2 matches the register (title, section, number of choices, question text, links), and whether it keeps the order: one-choice questions first, then two-, three- and four-choice, each group from the shortest question to the longest |

Usage, from anywhere:

```
python3 tool/enterprise_audit/admin/register/gen_bf.py
python3 tool/enterprise_audit/admin/register/gen_kp.py
python3 tool/enterprise_audit/admin/register/check_section2.py   # must print: bad 0, missing [], dup [], order viol ... 0
```

`MF_ROOT=<dir>` makes them read and write under another copy of the repository (used to prove that a run reproduces the committed files byte for byte).

**Numbering rule.** `gen_bf.py` numbers the questions in section order (money, permissions, statuses, everything else) for the first 144, then appends `flags_flows.py` from BF-145. A new question must be appended (a new entry at the end of `flags_flows.py`, or a new file appended the same way). Inserting one into the four section files would renumber every question after it, and those numbers are cited in AUDIT.md, the group reports and the redesign plan.

Copied into the repository on 3 December 2026 from the working copies used to build the registers; run on that day, both generators reproduced the committed JSON and Markdown byte for byte.
