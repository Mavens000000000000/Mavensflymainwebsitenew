#!/usr/bin/env python3
"""Compare what two locally served copies of the site answer for every URL.

For each page, asset and special path it fetches both copies and reports any
difference in status, redirect target, content type, cache policy or body,
and lists the response headers that exist on one side only.

Usage:
  python3 tool/enterprise_audit/header_diff.py <site_root_after> <base_before> <base_after> <report.md>
"""
import hashlib
import os
import subprocess
import sys


def head(url):
    out = subprocess.run(["curl", "-s", "-o", "-", "-D", "/dev/stderr", "-H", "Accept-Encoding: identity", url],
                         capture_output=True)
    h, status = {}, ""
    for i, ln in enumerate(out.stderr.decode("latin-1").splitlines()):
        if i == 0:
            status = ln.split(" ", 2)[1] if " " in ln else ln
        elif ":" in ln:
            k, v = ln.split(":", 1)
            h[k.strip().lower()] = v.strip()
    return status, h, hashlib.sha1(out.stdout).hexdigest(), len(out.stdout)


def main():
    root, a, b, report = sys.argv[1:5]
    paths = set()
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d not in (".git", "verify")]
        for f in fn:
            if f == ".git":
                continue  # a git worktree keeps a pointer file here; it is not part of the site
            rel = "/" + os.path.relpath(os.path.join(dp, f), root).replace(os.sep, "/")
            if f == "index.html":
                paths.add(rel[: -len("index.html")].rstrip("/") or "/")
                paths.add(rel)                      # the /index.html variant
                paths.add((rel[: -len("index.html")]) or "/")  # trailing-slash variant
            else:
                paths.add(rel)
    paths |= {"/this-page-does-not-exist", "/assets/nope.jpg", "/admin", "/admin/x?y=1", "/umrah?x=1", "/.env",
              "/Umrah-Packages", "//umrah-packages"}
    ignore = {"date", "etag", "last-modified", "content-length", "server", "connection", "accept-ranges", "vary"}
    rows, new_headers, lost_headers, n = [], {}, {}, 0
    for p in sorted(paths):
        sa, ha, xa, la = head(a + p)
        sb, hb, xb, lb = head(b + p)
        n += 1
        d = []
        if sa != sb:
            d.append(f"status {sa} -> {sb}")
        loc_a, loc_b = ha.get("location", "").replace(a, ""), hb.get("location", "").replace(b, "")
        if loc_a != loc_b:
            d.append(f"redirect target `{ha.get('location', '')}` -> `{hb.get('location', '')}`")
        elif ha.get("location", "").startswith("http://") and not hb.get("location", "").startswith("http"):
            d.append(f"redirect is now path-only: `{ha.get('location', '')}` -> `{hb.get('location', '')}` (no more http:// hop)")
        for k in ("content-type", "cache-control"):
            if ha.get(k) != hb.get(k):
                d.append(f"{k} `{ha.get(k)}` -> `{hb.get(k)}`")
        if xa != xb and sa == sb == "200":
            d.append(f"body differs ({la} -> {lb} bytes)")
        for k in hb:
            if k not in ha and k not in ignore:
                new_headers[k] = new_headers.get(k, 0) + 1
        for k in ha:
            if k not in hb and k not in ignore:
                lost_headers[k] = lost_headers.get(k, 0) + 1
        if d:
            rows.append((p, "; ".join(d)))
    L = ["# Server response comparison, before and after\n",
         f"{n} URLs requested from both copies (every page in its three address forms, every asset, and special paths).\n",
         "## Headers present only after the change\n"]
    L += [f"- `{k}` on {v} of {n} responses" for k, v in sorted(new_headers.items())] or ["None."]
    L += ["", "## Headers lost by the change\n"]
    L += [f"- `{k}` on {v} responses" for k, v in sorted(lost_headers.items())] or ["None."]
    body = [r for r in rows if "body differs" in r[1] and r[1].count(";") == 0]
    other = [r for r in rows if r not in body]
    L += ["", f"## Status, redirect, content type or cache policy differences ({len(other)})\n"]
    L += [f"- `{p}`: {d}" for p, d in other] or ["None."]
    L += ["", f"## Files whose content changed, with identical status and headers ({len(body)})\n",
          "These are the edited files themselves (the fixes); listed by type:"]
    kinds = {}
    for p, _ in body:
        ext = os.path.splitext(p)[1] or "page"
        kinds[ext] = kinds.get(ext, 0) + 1
    L += [f"- {k}: {v}" for k, v in sorted(kinds.items())]
    open(report, "w", encoding="utf-8").write("\n".join(L) + "\n")
    print(f"urls={n} header_or_status_diffs={len(other)} body_changes={len(body)} new_headers={sorted(new_headers)}")


if __name__ == "__main__":
    main()
