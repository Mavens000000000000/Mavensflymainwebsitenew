#!/usr/bin/env python3
"""Stamp a release version on the stylesheet and script addresses in every page.

Styles and scripts are cached by browsers for a day under fixed names. Without
a version, a returning visitor can load today's page with yesterday's script.
With `?v=<version>` on the address, a new release is a new address and is
fetched fresh; the server ignores the query string.

Usage: python3 tool/enterprise_audit/asset_version.py <site_root> <version> [--check]
"""
import os
import re
import sys

root, version = sys.argv[1], sys.argv[2]
check = "--check" in sys.argv
assert re.fullmatch(r"[0-9a-z.]{3,20}", version), "version: digits, lower-case letters and dots only"
PAT = re.compile(r'((?:href|src)=")(/assets/(?:css|js)/[A-Za-z0-9._-]+\.(?:css|js))(?:\?v=[0-9a-z.]+)?(")')
pages = changed = refs = 0
for dp, dn, fn in os.walk(root):
    dn[:] = [d for d in dn if d != ".git"]
    for f in fn:
        if not f.endswith(".html"):
            continue
        p = os.path.join(dp, f)
        s = open(p, encoding="utf-8").read()
        new, n = PAT.subn(lambda m: f"{m.group(1)}{m.group(2)}?v={version}{m.group(3)}", s)
        pages += 1
        refs += n
        for m in PAT.finditer(new):                      # every referenced file must exist
            assert os.path.isfile(os.path.join(root, m.group(2).lstrip("/"))), (p, m.group(2))
        if new != s:
            changed += 1
            if not check:
                open(p, "w", encoding="utf-8").write(new)
print(f"{pages} pages, {refs} stylesheet and script references, {changed} pages {'would change' if check else 'changed'} to v={version}")
