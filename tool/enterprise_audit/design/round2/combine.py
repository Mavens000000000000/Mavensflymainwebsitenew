#!/usr/bin/env python3
"""Combine the approved round-2 proposals on one copy of the site.

Applies each proposal's apply script in the fixed order (C3, C2, C7, C1, C5, C6, C4, S1),
runs every script a second time to prove it changes nothing, and reports which files each
script touched. The copy must be a clean git checkout of the base (go-4 or later).

C1 has a second step, c1_card_apply.py (the booking page's package card in the page from the
start). It runs after C4 and before S1, once main.js is final, so the card it writes is the one
main.js draws; S1 stays last.

Usage: python3 combine.py <site_root> <id> [<id> ...]      e.g. combine.py /home/user/mavensflyhtml-r2-all c1 c2 c3 s1
"""
import hashlib
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ORDER = ["c3", "c2", "c7", "c1", "c5", "c6", "c4", "s1"]
# (proposal id, apply script, name in the report): every step of every proposal, in the order run
STEPS = [("c3", "c3_apply.py", "c3"), ("c2", "c2_apply.py", "c2"), ("c7", "c7_apply.py", "c7"),
         ("c1", "c1_apply.py", "c1"), ("c5", "c5_apply.py", "c5"), ("c6", "c6_apply.py", "c6"),
         ("c4", "c4_apply.py", "c4"), ("c1", "c1_card_apply.py", "c1-card"), ("s1", "s1_apply.py", "s1")]


def snapshot(root):
    out = {}
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d != ".git"]
        for f in fn:
            p = os.path.join(dp, f)
            out[os.path.relpath(p, root)] = hashlib.sha1(open(p, "rb").read()).hexdigest()
    return out


def diff(a, b):
    return sorted(k for k in set(a) | set(b) if a.get(k) != b.get(k))


def main(root, ids):
    unknown = [i for i in ids if i not in ORDER]
    if unknown:
        sys.exit(f"unknown proposal ids: {unknown} (known: {ORDER})")
    if subprocess.run(["git", "-C", root, "status", "--porcelain"], capture_output=True, text=True).stdout.strip():
        sys.exit(f"{root} is not clean: start from a clean checkout of the base")
    todo = [(name, script) for i, script, name in STEPS if i in ids]
    report, failed = [], False
    for i, script in todo:
        script = os.path.join(HERE, script)
        before = snapshot(root)
        r = subprocess.run([sys.executable, script, root], capture_output=True, text=True)
        if r.returncode != 0:
            report.append(f"{i}: FAILED\n{(r.stdout + r.stderr)[-1500:]}")
            failed = True
            break
        mid = snapshot(root)
        r2 = subprocess.run([sys.executable, script, root], capture_output=True, text=True)
        after = snapshot(root)
        again = diff(mid, after)
        report.append(f"{i}: {len(diff(before, mid))} files changed; second run "
                      + ("changed nothing" if r2.returncode == 0 and not again else f"CHANGED {len(again)} files (exit {r2.returncode})"))
        if again or r2.returncode != 0:
            failed = True
    print("\n".join(report))
    print("order applied:", " ".join(name for name, _ in todo), "| result:", "FAILED" if failed else "OK")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(os.path.abspath(sys.argv[1]), [a.lower() for a in sys.argv[2:]])
