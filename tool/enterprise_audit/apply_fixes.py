#!/usr/bin/env python3
"""Apply the safe technical fixes from the enterprise audit to a MavensflyHTML checkout.

Each step is mechanical, idempotent (running it twice changes nothing more) and
prints exactly what it touched. None of them changes layout, colour, wording or
behaviour; `regress.cjs` + `regress_compare.py` prove that for every page.

Usage:
  python3 tool/enterprise_audit/apply_fixes.py <site_root> <step> [<step> ...]

Steps
  entities   Repair double-escaped HTML entities (&amp;amp; -> &amp;).
  hero       Load each page's main banner image eagerly and with high priority.
  fonts      Serve the Montserrat and Nunito font files from the site itself
             instead of fonts.googleapis.com / fonts.gstatic.com.
  logo       Point the structured-data logo at the file that exists.
  lazy       Lazy-load images that sit below the first screen.
  noindex    Mark application forms, booking forms and the sign-in page noindex.
"""
import os
import re
import subprocess
import sys

UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
GF_URL = "https://fonts.googleapis.com/css2?family=Montserrat:wght@700;800&family=Nunito:wght@400;500;600;700;800&display=swap"
FONT_MARK = "/* self-hosted fonts (Montserrat, Nunito — SIL Open Font License) */"


def html_files(root):
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d not in (".git", "verify")]
        for f in fn:
            if f.endswith(".html"):
                yield os.path.join(dp, f)


def step_entities(root):
    n_files = n_subs = 0
    for p in html_files(root):
        s = open(p, encoding="utf-8").read()
        t, n = re.subn(r"&amp;(amp|quot|#39|lt|gt);", r"&\1;", s)
        if n:
            open(p, "w", encoding="utf-8").write(t)
            n_files += 1
            n_subs += n
    print(f"entities: repaired {n_subs} double-escaped entities in {n_files} files")


HERO = re.compile(r'(<div class="hero-bg">\s*<img\b)([^>]*)(>)')


def step_hero(root):
    n = 0
    for p in html_files(root):
        s = open(p, encoding="utf-8").read()

        def fix(m):
            attrs = m.group(2)
            new = re.sub(r'\s+loading="lazy"', "", attrs)
            if "fetchpriority=" not in new:
                new += ' fetchpriority="high"'
            return m.group(1) + new + m.group(3)

        t, k = HERO.subn(fix, s, count=1)
        if k and t != s:
            open(p, "w", encoding="utf-8").write(t)
            n += 1
    print(f"hero: banner image now loads eagerly with high priority on {n} pages")


def step_fonts(root):
    css_path = os.path.join(root, "assets", "css", "site.css")
    css = open(css_path, encoding="utf-8").read()
    font_dir = os.path.join(root, "assets", "fonts")
    os.makedirs(font_dir, exist_ok=True)
    if FONT_MARK not in css:
        gf = subprocess.run(["curl", "-sS", "--fail", "-A", UA, GF_URL], capture_output=True, text=True, check=True).stdout
        blocks = re.findall(r"/\* ([a-z-]+) \*/\s*(@font-face \{.*?\})", gf, re.S)
        if len(blocks) < 10:
            sys.exit("fonts: unexpected stylesheet from Google Fonts; nothing changed")
        out, seen = [FONT_MARK], {}
        for subset, block in blocks:
            fam = re.search(r"font-family: '([^']+)'", block).group(1)
            url = re.search(r"url\((https://fonts\.gstatic\.com/[^)]+\.woff2)\)", block).group(1)
            name = f"{fam.lower()}-{subset}.woff2"
            if url not in seen:
                dest = os.path.join(font_dir, name)
                subprocess.run(["curl", "-sS", "--fail", "-A", UA, "-o", dest, url], check=True)
                seen[url] = name
            # same rule Google serves, pointing at our copy; compact form
            b = block.replace(url, f"/assets/fonts/{seen[url]}")
            b = re.sub(r"\s+", " ", b).replace("{ ", "{").replace("; }", "}").replace(": ", ":").replace("; ", ";")
            out.append(f"/* {subset} */{b}")
        css = "\n".join(out) + "\n" + css
        open(css_path, "w", encoding="utf-8").write(css)
        print(f"fonts: {len(seen)} font files saved to assets/fonts, {len(blocks)} @font-face rules added to site.css")
    else:
        print("fonts: site.css already carries the self-hosted rules")
    preload = ('<link rel="preload" href="/assets/fonts/nunito-latin.woff2" as="font" type="font/woff2" crossorigin>\n'
               '<link rel="preload" href="/assets/fonts/montserrat-latin.woff2" as="font" type="font/woff2" crossorigin>\n')
    n = 0
    for p in html_files(root):
        s = open(p, encoding="utf-8").read()
        t = re.sub(r'<link rel="preconnect" href="https://fonts\.googleapis\.com">\s*\n?', "", s)
        t = re.sub(r'<link rel="preconnect" href="https://fonts\.gstatic\.com" crossorigin>\s*\n?', "", t)
        t = re.sub(r'<link href="https://fonts\.googleapis\.com/css2\?[^"]*" rel="stylesheet">\s*\n?', "", t)
        if "/assets/fonts/nunito-latin.woff2" not in t and '<link rel="stylesheet" href="/assets/css/site.css">' in t:
            t = t.replace('<link rel="stylesheet" href="/assets/css/site.css">', preload + '<link rel="stylesheet" href="/assets/css/site.css">', 1)
        if t != s:
            open(p, "w", encoding="utf-8").write(t)
            n += 1
    print(f"fonts: Google Fonts links removed and font preloads added on {n} pages")


def step_logo(root):
    """Structured data names the logo at /logo.png, which does not exist; the file is /assets/logo.png."""
    n = 0
    for p in html_files(root):
        s = open(p, encoding="utf-8").read()
        t = s.replace('"https://mavensflytravel.com/logo.png"', '"https://mavensflytravel.com/assets/logo.png"')
        if t != s:
            open(p, "w", encoding="utf-8").write(t)
            n += 1
    print(f"logo: structured-data logo address corrected on {n} pages")


def step_lazy(root):
    """Lazy-load images that are below the first screen on both a phone and a desktop.

    Which images those are comes from the measured browser sweep
    (docs/enterprise-audit/evidence/sweep.json), not from a guess: an image
    file is left eager on a page if ANY copy of it is inside the first screen
    at 390 px, 768 px or 1440 px wide. The banner image is never touched.
    """
    import json
    here = os.path.dirname(os.path.abspath(__file__))
    ev = os.path.abspath(os.path.join(here, "..", "..", "docs", "enterprise-audit", "evidence"))
    sweep = json.load(open(os.path.join(ev, "sweep.json"), encoding="utf-8"))
    inv = json.load(open(os.path.join(ev, "inventory.json"), encoding="utf-8"))["pages"]
    n_pages = n_imgs = 0
    for route, pg in inv.items():
        if route not in sweep:
            continue
        seen_any, eager = False, set()
        for vp in ("mobile", "tablet", "desktop"):
            for im in (sweep[route].get(vp) or {}).get("imgs", []):
                seen_any = True
                if im["inFold"]:
                    eager.add(im["src"].split("?")[0])
        if not seen_any:
            continue
        p = os.path.join(root, pg["file"])
        s = open(p, encoding="utf-8").read()
        count = [0]

        def fix(m):
            tag = m.group(0)
            src = re.search(r'src="([^"]+)"', tag)
            if not src or "loading=" in tag or "fetchpriority=" in tag:
                return tag
            if src.group(1).split("?")[0] in eager:
                return tag
            count[0] += 1
            return tag[:-1] + ' loading="lazy">'

        # leave the banner block alone
        parts = re.split(r'(<div class="hero-bg">.*?</div>)', s, flags=re.S)
        for i in range(0, len(parts), 2):
            parts[i] = re.sub(r"<img\b[^>]*>", fix, parts[i])
        t = "".join(parts)
        if t != s:
            open(p, "w", encoding="utf-8").write(t)
            n_pages += 1
            n_imgs += count[0]
    print(f"lazy: {n_imgs} below-the-fold images set to lazy-load on {n_pages} pages")


NOINDEX = re.compile(r"^(apply-visa/[^/]+|book/[^/]+|account)/index\.html$")


def step_noindex(root):
    """Application forms, booking forms and the sign-in page: keep out of search, links still followed.

    The previous site sent this rule as a response header; it was lost in the
    move. nginx sends the header again (see nginx.conf); the meta tag makes the
    rule survive a change of server.
    """
    n = 0
    tag = '<meta name="robots" content="noindex,follow">\n'
    for p in html_files(root):
        rel = os.path.relpath(p, root).replace(os.sep, "/")
        if not NOINDEX.match(rel):
            continue
        s = open(p, encoding="utf-8").read()
        if 'name="robots"' in s:
            continue
        t = s.replace('<link rel="canonical"', tag + '<link rel="canonical"', 1)
        if t != s:
            open(p, "w", encoding="utf-8").write(t)
            n += 1
    print(f"noindex: robots meta added to {n} form pages")


STEPS = {"entities": step_entities, "hero": step_hero, "fonts": step_fonts, "logo": step_logo, "lazy": step_lazy,
         "noindex": step_noindex}


def main():
    root = sys.argv[1]
    for name in sys.argv[2:]:
        if name not in STEPS:
            sys.exit(f"unknown step {name!r}; choose from {sorted(STEPS)}")
        STEPS[name](root)


if __name__ == "__main__":
    main()
