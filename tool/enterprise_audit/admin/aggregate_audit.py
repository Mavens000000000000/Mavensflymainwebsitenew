#!/usr/bin/env python3
"""Aggregate the console audit (Phase 0) into one index and two plain tables.

Reads every docs/admin-redesign/audit/G*.json (one per screen group, written by the
audit workflow and re-read by a skeptic) and writes, next to them:

  INDEX.json      every screen, problem, business flag and must-keep behaviour, with its group,
                  plus counts by severity, category, section and design system
  INVENTORY.md    one row per screen, dialog and panel: what it is for, its primary action, and
                  how it handles loading, empty, error and narrow screens
  PROBLEMS.md     every problem, blockers first, grouped by category, with where it is and the fix

Nothing is invented here: every row is copied from the group files. Run it again whenever a
group file changes.

Usage: python3 aggregate_audit.py [audit_dir]
"""
import collections
import glob
import json
import os
import sys

AUDIT = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(
    os.path.dirname(__file__), "..", "..", "..", "docs", "admin-redesign", "audit"))
SEV_ORDER = ["blocker", "major", "minor"]


def cell(v, n=160):
    s = " ".join(str(v if v is not None else "").split())
    s = s.replace("|", "\\|")
    return s if len(s) <= n else s[: n - 1] + "…"


def main():
    files = sorted(glob.glob(os.path.join(AUDIT, "G[0-9][0-9]-*.json")) + glob.glob(os.path.join(AUDIT, "GX-*.json")))
    if not files:
        sys.exit(f"no group files in {AUDIT}")
    groups, screens, problems, flags, keep, backend = [], [], [], [], [], []
    for f in files:
        d = json.load(open(f, encoding="utf-8"))
        g = d["group"]
        groups.append({"group": g, "title": d.get("title", ""), "file": os.path.basename(f),
                       "files": [x["path"] if isinstance(x, dict) else x for x in d.get("files", [])],
                       "screens": len(d.get("screens", [])), "problems": len(d.get("problems", []))})
        for s in d.get("screens", []):
            screens.append(dict(s, group=g))
        for p in d.get("problems", []):
            problems.append(dict(p, group=g))
        for b in d.get("business_flags", []):
            flags.append(dict(b, group=g))
        for k in d.get("must_keep", []):
            keep.append(dict(k, group=g))
        for b in d.get("backend", []):
            backend.append(dict(b, group=g))
    by_id = {s["id"]: s for s in screens}
    sev = collections.Counter(p.get("severity") for p in problems)
    cat = collections.Counter(p.get("category") for p in problems)
    sec = collections.defaultdict(collections.Counter)
    for p in problems:
        s = by_id.get(p.get("screen"), {})
        sec[s.get("nav_section", "(unknown)")][p.get("severity")] += 1
    ds = collections.Counter(s.get("design_system") for s in screens)
    kinds = collections.Counter(s.get("kind") for s in screens)
    narrow = collections.Counter(s.get("narrow") for s in screens)
    counts = {"groups": len(groups), "screens": len(screens), "problems": len(problems),
              "by_severity": dict(sev), "by_category": dict(cat.most_common()),
              "by_section": {k: dict(v) for k, v in sorted(sec.items())},
              "screens_by_kind": dict(kinds), "screens_by_design_system": dict(ds),
              "screens_narrow": dict(narrow), "business_flags": len(flags), "must_keep": len(keep),
              "backend_calls": len(backend)}
    json.dump({"counts": counts, "groups": groups, "screens": screens, "problems": problems,
               "business_flags": flags, "must_keep": keep, "backend": backend},
              open(os.path.join(AUDIT, "INDEX.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    # INVENTORY.md
    L = ["# Console inventory: every screen, dialog and panel\n",
         f"Generated from the {len(groups)} group files ({', '.join(g['group'] for g in groups)}). "
         f"{len(screens)} entries. Columns copied from the audit; 'design system' says whether the screen uses the older "
         "console kit, the newer one, or a mix.\n"]
    for g in groups:
        L.append(f"\n## {g['group']} · {g['title']}\n")
        L.append("| Id | Name | Kind | Section | Where | Primary action | Loading | Empty | Error | Narrow | Design system |")
        L.append("|---|---|---|---|---|---|---|---|---|---|---|")
        for s in (x for x in screens if x["group"] == g["group"]):
            L.append("| " + " | ".join(cell(s.get(k), n) for k, n in [
                ("id", 12), ("name", 70), ("kind", 12), ("nav_section", 24), ("where", 70), ("primary_action", 60),
                ("loading", 40), ("empty", 40), ("error", 40), ("narrow", 12), ("design_system", 10)]) + " |")
    open(os.path.join(AUDIT, "INVENTORY.md"), "w", encoding="utf-8").write("\n".join(L) + "\n")

    # PROBLEMS.md
    L = ["# Console problems, blockers first\n",
         f"{len(problems)} problems from {len(groups)} group files: " +
         ", ".join(f"{sev.get(k, 0)} {k}" for k in SEV_ORDER) + ". Each one quotes the code it was found in.\n"]
    for k in SEV_ORDER:
        ps = [p for p in problems if p.get("severity") == k]
        if not ps:
            continue
        L.append(f"\n## {k.capitalize()} ({len(ps)})\n")
        for c, n in collections.Counter(p.get("category") for p in ps).most_common():
            L.append(f"\n### {k} · {c} ({n})\n")
            for p in (x for x in ps if x.get("category") == c):
                s = by_id.get(p.get("screen"), {})
                L.append(f"- **{p['id']}** · {cell(s.get('name', p.get('screen')), 80)} · `{p.get('where')}`  \n"
                         f"  {cell(p.get('experience'), 600)}  \n  *Fix:* {cell(p.get('fix'), 400)}")
    open(os.path.join(AUDIT, "PROBLEMS.md"), "w", encoding="utf-8").write("\n".join(L) + "\n")
    print(json.dumps(counts, indent=1))


if __name__ == "__main__":
    main()
