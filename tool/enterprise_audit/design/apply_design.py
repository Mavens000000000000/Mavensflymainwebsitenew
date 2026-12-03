#!/usr/bin/env python3
"""Build the APPROVED design into the real site (owner's approval of 3 December 2026:
B1 Option A, B2, B3, B4, B5).

It uses the very functions that built the prototype the owner approved
(build_proposal.py), so what is built is what was shown:
  B2  top bar, header menu, phone menu and footer on EVERY page
  B1  home page first screen (Option A: words on a darker photograph)
  B3  proof strip and package cards on the home page
  B4  home page tours as tappable rows
  B5  visa cards that link to the country page
The stylesheet rules are merged into site.css (Option B's rules are left out) and
the release version on stylesheet and script addresses is bumped.

Idempotent: running it twice changes nothing the second time.

Usage: python3 tool/enterprise_audit/design/apply_design.py <site_root> <version>
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_proposal as bp  # noqa: E402

site, version = os.path.abspath(sys.argv[1]), sys.argv[2]
bp.SITE = site
START, END = "/* ==== approved design, December 2026 (B1 to B5) ==== */", "/* ==== end approved design ==== */"

# ---- stylesheet ---------------------------------------------------------------
src = open(bp.CSS_SRC, encoding="utf-8").read()
cut = src.index("/* ---------- Option B for the home banner")
body = src[:cut].rstrip()
body = body[body.index("*/") + 2:].lstrip() if body.startswith("/*") else body      # drop the 'for approval, not live' header
assert "opt-b" not in body and ".green" not in body
css_path = os.path.join(site, "assets", "css", "site.css")
css = open(css_path, encoding="utf-8").read()
block = f"{START}\n{body}\n{END}\n"
if START in css:
    css = css[:css.index(START)] + block + css[css.index(END) + len(END):].lstrip("\n")
else:
    css = css.rstrip("\n") + "\n" + block
open(css_path, "w", encoding="utf-8").write(css)
assert not os.path.exists(os.path.join(site, "assets", "css", "proposal.css")), "the prototype stylesheet must not ship"
assert not os.path.exists(os.path.join(site, "option-b")), "Option B must not ship"

# ---- every link the new menus and footer offer must lead somewhere ---------------
hrefs = set(h for _, h in bp.NAV) | set(re.findall(r'href="(/[^"#]*)"', bp.MOBILE_NAV + bp.FOOTER))
missing = [h for h in sorted(hrefs) if not os.path.isfile(os.path.join(site, h.strip("/"), "index.html"))]
assert not missing, f"menu or footer links with no page: {missing}"


def current_for(route):
    """Which header item is 'this section' for a page."""
    if route == "/":
        return "/"
    rules = [(("/hajj-packages",), "/hajj-packages"),
             (("/umrah-packages", "/package/umrah-", "/book/", "/ramadan-", "/umrah-"), "/umrah-packages"),
             (("/visas", "/apply-visa"), "/visas"),
             (("/tours", "/package/", "/4-countries-tour", "/baku-tour"), "/tours"),
             (("/flights", "/group-tickets"), "/flights"),
             (("/hotels",), "/hotels"),
             (("/guides",), "/guides"),
             (("/contact",), "/contact")]
    for prefixes, item in rules:
        if any(route == p or route.startswith(p + "/") or (p.endswith("-") and route.startswith(p)) or (p == "/package/" and route.startswith(p)) or (p == "/book/" and route.startswith(p)) for p in prefixes):
            return item
    return ""


MARKS = ['<span class="util">', '<a href="/hajj-packages"', '<p class="nav-group">Umrah and Hajj</p>', 'class="container p-foot"']
done, skipped, changed = [], [], 0
for dp, dn, fn in os.walk(site):
    dn[:] = [d for d in dn if d != ".git"]
    for f in fn:
        if not f.endswith(".html"):
            continue
        p = os.path.join(dp, f)
        rel = os.path.relpath(p, site)
        s = open(p, encoding="utf-8").read()
        if '<nav class="main" aria-label="Primary">' not in s:
            skipped.append(rel)                      # redirect stubs have no header
            continue
        route = "/" + os.path.dirname(rel) if os.path.dirname(rel) else "/"
        if rel == "404.html":
            route = "/404"
        if rel == "index.html":
            t = bp.home(s)
        elif rel == os.path.join("visas", "index.html"):
            t = bp.visas(s)
        else:
            t = bp.chrome(s, current_for(route), route)
        lacking = [m for m in MARKS if m not in t]
        assert not lacking, f"{rel}: the new header or footer did not apply ({lacking})"
        assert t.count("<footer>") == 1 and t.count('<nav class="main"') == 1 and t.count('id="mobileNav"') == 1, rel
        if t != s:
            changed += 1
            open(p, "w", encoding="utf-8").write(t)
        done.append(rel)
home_html = open(os.path.join(site, "index.html"), encoding="utf-8").read()
for must in ('class="hero p-hero"', 'class="p-facts"', 'class="trust p-trust"', 'class="p-pkgs"', 'class="p-incl"', 'class="tour-list"'):
    assert must in home_html, f"home page: {must} missing"
assert "opt-b" not in home_html and "btn-wa green" not in home_html
visas_html = open(os.path.join(site, "visas", "index.html"), encoding="utf-8").read()
n_links = len(re.findall(r'<div class="visa-actions"><a href="/visas/[a-z-]+" aria-label="Requirements and fees: [^"]+ visa">Requirements and fees</a>', visas_html))
assert n_links == 19, f"visa cards linking to a country page: {n_links}, expected 19"
print(f"design applied to {len(done)} pages ({changed} changed this run); {len(skipped)} pages without a header skipped: {sorted(skipped)}")
print(f"visa cards linking to a country page: {n_links}")
print(subprocess.run([sys.executable, os.path.join(HERE, "..", "asset_version.py"), site, version], capture_output=True, text=True).stdout.strip())
