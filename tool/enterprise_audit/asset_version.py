#!/usr/bin/env python3
"""Stamp a release version on the stylesheet and script addresses in every page.

Styles and scripts are cached by browsers for a day under fixed names. Without
a version, a returning visitor can load today's page with yesterday's script.
With `?v=<version>` on the address, a new release is a new address and is
fetched fresh. The server (nginx.conf) serves the same file for any version but lets
the CDN and browsers keep it only when the version is its own, so two releases
that overlap for a few seconds during a deploy cannot leave a wrong file cached.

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

# The server gives a long cache only to its own release's version (see nginx.conf), so the
# version written in the pages and the one the server knows must be the same.
conf = os.path.join(root, "nginx.conf")
MARK = re.compile(r'"([0-9a-z.]+)"(\s+0;\s+# mf-release-version)')
if os.path.isfile(conf):
    c = open(conf, encoding="utf-8").read()
    found = MARK.findall(c)
    if len(found) != 1:
        print("nginx.conf: no mf-release-version line, so the server treats every version alike")
    elif found[0][0] != version:
        assert not check, f"nginx.conf knows version {found[0][0]}, the pages carry {version}"
        open(conf, "w", encoding="utf-8").write(MARK.sub(lambda m: f'"{version}"{m.group(2)}', c))
        print(f"nginx.conf: release version {found[0][0]} -> {version}")
    else:
        print(f"nginx.conf: release version {version} matches the pages")
if check and changed:
    sys.exit(f"--check: {changed} pages do not carry v={version}")
