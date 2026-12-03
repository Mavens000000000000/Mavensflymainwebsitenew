#!/usr/bin/env python3
"""Prove that the design release changed only what was approved.

Compares two checkouts of the site file by file:
  - <head> must be identical on every page, apart from the release version on
    stylesheet and script addresses;
  - inside <main> only the home page and the visa hub may differ;
  - outside <main> only the top bar, the header (menu and phone menu) and the
    footer may differ;
  - no file other than HTML, the stylesheet and nginx.conf may differ at all.

Usage: python3 tool/enterprise_audit/design/verify_scope.py <before_root> <after_root>
Exit status 1 if anything outside those rules differs.
"""
import filecmp
import os
import re
import sys

before, after = sys.argv[1], sys.argv[2]
MAIN_MAY_DIFFER = {"index.html", os.path.join("visas", "index.html")}
OTHER_MAY_DIFFER = {os.path.join("assets", "css", "site.css"), "nginx.conf"}
VER = re.compile(r"\?v=[0-9a-z.]+")


def files(root):
    out = set()
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d != ".git"]
        for f in fn:
            if f != ".git":
                out.add(os.path.relpath(os.path.join(dp, f), root))
    return out


def part(s, start, end):
    """The text from the first `start` to the matching `end`, and the page without it."""
    i = s.find(start)
    if i < 0:
        return "", s
    j = s.find(end, i)
    assert j > 0, (start, end)
    return s[i:j + len(end)], s[:i] + s[j + len(end):]


fb, fa = files(before), files(after)
problems = []
if fb != fa:
    problems.append(f"file list differs: only before {sorted(fb - fa)[:5]}, only after {sorted(fa - fb)[:5]}")
pages = head_same = main_same = main_diff = chrome_only = 0
for rel in sorted(fb & fa):
    pb, pa = os.path.join(before, rel), os.path.join(after, rel)
    if not rel.endswith(".html"):
        if not filecmp.cmp(pb, pa, shallow=False) and rel not in OTHER_MAY_DIFFER:
            problems.append(f"{rel}: differs, and it is not a page, the stylesheet or nginx.conf")
        continue
    b, a = (VER.sub("", open(p, encoding="utf-8").read()) for p in (pb, pa))
    pages += 1
    hb, rb = part(b, "<head>", "</head>")
    ha, ra = part(a, "<head>", "</head>")
    if hb == ha:
        head_same += 1
    else:
        problems.append(f"{rel}: <head> differs")
    mb, rb = part(rb, "<main", "</main>")
    ma, ra = part(ra, "<main", "</main>")
    if mb == ma:
        main_same += 1
    elif rel in MAIN_MAY_DIFFER:
        main_diff += 1
    else:
        problems.append(f"{rel}: <main> differs")
    for start, end in (('<div class="topbar"', "</div>\n</div>"), ("<header", "</header>"), ("<footer", "</footer>")):
        _, rb = part(rb, start, end)
        _, ra = part(ra, start, end)
    if rb == ra:
        chrome_only += 1
    else:
        # show the first differing line to make the report useful
        lb, la = rb.splitlines(), ra.splitlines()
        first = next((f"{x[:90]!r} -> {y[:90]!r}" for x, y in zip(lb, la) if x != y), "length differs")
        problems.append(f"{rel}: something outside top bar, header, footer and <main> differs: {first}")
print(f"{pages} pages: <head> identical on {head_same}; <main> identical on {main_same}, changed on {main_diff} "
      f"(allowed: {sorted(MAIN_MAY_DIFFER)}); everything outside top bar, header, footer and <main> identical on {chrome_only}")
for p in problems[:40]:
    print("PROBLEM", p)
print("scope check", "FAILED" if problems else "passed")
sys.exit(1 if problems else 0)
