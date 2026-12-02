#!/usr/bin/env python3
"""Regenerate sitemap.xml for the public site from the pages that exist.

Rules (audit finding A07-06):
- one entry for every real page (a folder with index.html);
- skip redirect stubs, pages marked noindex, pages whose canonical is another
  address, and the families deliberately kept out of search: application and
  booking forms, the sign-in page, the tracking tool, the services rate cards,
  and the two placeholder pages that have no content yet (/reviews, /news);
- lastmod is the date of the last commit on the given branch that changed the
  page file, so the date is never older or newer than the page.
- existing entries keep their order, so the diff shows only what changed.

Usage: python3 tool/enterprise_audit/gen_sitemap.py <site_root> <git_ref_for_dates> [--write]
"""
import os
import re
import subprocess
import sys

ORIGIN = "https://mavensflytravel.com"
SKIP = [r"^/apply-visa/", r"^/book/", r"^/account$", r"^/track$", r"^/services(/|$)", r"^/reviews$", r"^/news$", r"^/404\.html$"]

root, ref = sys.argv[1], sys.argv[2]
write = "--write" in sys.argv
pages = {}
for dp, dn, fn in os.walk(root):
    dn[:] = [d for d in dn if d not in (".git", "verify", "assets", "icons")]
    if "index.html" not in fn:
        continue
    rel = os.path.relpath(os.path.join(dp, "index.html"), root)
    route = "/" if rel == "index.html" else "/" + rel[: -len("/index.html")]
    head = open(os.path.join(dp, "index.html"), encoding="utf-8").read(6000)
    if re.search(r'http-equiv="refresh"', head, re.I):
        continue
    if re.search(r'<meta name="robots" content="[^"]*noindex', head, re.I):
        continue
    canon = re.search(r'<link rel="canonical" href="([^"]+)"', head)
    if canon and canon.group(1).rstrip("/") != (ORIGIN + route).rstrip("/"):
        continue
    if any(re.search(rx, route) for rx in SKIP):
        continue
    date = subprocess.run(["git", "-C", root, "log", "-1", "--format=%cs", ref, "--", rel],
                          capture_output=True, text=True).stdout.strip()
    pages[route] = date
old = open(os.path.join(root, "sitemap.xml"), encoding="utf-8").read()
order = [re.sub(r"^https://mavensflytravel\.com", "", u) or "/" for u in re.findall(r"<loc>([^<]+)</loc>", old)]
seq = [r for r in order if r in pages] + sorted(r for r in pages if r not in order)
out = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
for r in seq:
    loc = ORIGIN + ("/" if r == "/" else r)
    out.append(f"  <url><loc>{loc}</loc><lastmod>{pages[r]}</lastmod></url>")
out.append("</urlset>")
new = "\n".join(out) + "\n"
removed = [r for r in order if r not in pages]
added = [r for r in pages if r not in order]
print(f"entries: {len(order)} -> {len(seq)}; removed {removed}; added {added}; dates: {sorted(set(pages.values()))}")
if write:
    open(os.path.join(root, "sitemap.xml"), "w", encoding="utf-8").write(new)
    print("written")
