#!/usr/bin/env python3
"""List places in the console code that open a dialog, sheet, picker or menu with no
inventory entry near them (a completeness check of the Phase 0 audit).

An inventory entry "covers" a call when one of the group files lists a screen whose
'where' is in the same file within WINDOW lines of the call. Entries often cite the
builder function rather than the call, so every hit is a candidate to check by hand,
not a proven gap.

Usage: python3 dialog_coverage.py [--json]     (run from the repository root)
"""
import glob
import json
import os
import re
import sys

WINDOW = 60
CALL = re.compile(r"\bshow(Dialog|ModalBottomSheet|GeneralDialog|DatePicker|DateRangePicker|TimePicker|Menu|SearchBar)\s*[<(]")
WHERE = re.compile(r"(lib/[\w/.\-]+\.dart):(\d+)")


def main():
    where = {}
    for f in glob.glob("docs/admin-redesign/audit/G*.json"):
        for s in json.load(open(f, encoding="utf-8")).get("screens", []):
            m = WHERE.match(s.get("where", ""))
            if m:
                where.setdefault(m.group(1), set()).add(int(m.group(2)))
    total, out = 0, []
    for dp, dn, fn in os.walk("lib/features/admin"):
        for f in sorted(fn):
            if not f.endswith(".dart"):
                continue
            p = os.path.join(dp, f)
            for i, line in enumerate(open(p, encoding="utf-8"), 1):
                m = CALL.search(line)
                if not m:
                    continue
                total += 1
                if not any(abs(i - w) <= WINDOW for w in where.get(p, ())):
                    out.append(f"{p}:{i}  ({m.group(0).rstrip('(<')})")
    if "--json" in sys.argv:
        print(json.dumps(out))
    else:
        print(f"{total} calls; {len(out)} with no inventory entry within {WINDOW} lines")
        print("\n".join(out))


if __name__ == "__main__":
    main()
