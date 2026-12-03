#!/usr/bin/env python3
"""Round 2, S1: lighter photographs.

The banner photograph is the largest thing a page paints. After the December
releases it is still the reason 7 of 16 tested pages miss the 2.5 s target in
the lab: the home photograph alone is 315 KB. The same photographs are used
again in cards further down the pages.

This script offers each of these photographs in AVIF, a modern format that all
current browsers read, beside the JPEG that is there today:

  <picture>
     <source ... type="image/avif" srcset="/assets/NAME.avif">
     <img src="/assets/NAME.jpg" ...>          (unchanged: older browsers, share previews)
  </picture>

Same pictures, same framing, same place on the page. The two heaviest
photographs (the Kaaba crowd on the home page and on the booking pages) also
get a lighter version for phones (screens up to 600 px wide). Banner and cards
on one page always ask for the same file, so nothing is downloaded twice.
The two logo files get a lossless WebP copy: every pixel identical, smaller.

Not touched: images that carry an id (a script sets their address), images a
script draws after a filter is used, every <head>, every word.

Usage: python3 s1_apply.py <site_root>      (safe to run twice; apply AFTER the other round-2 scripts)
"""
import filecmp
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "s1_assets")
# photograph -> (phone version or None, full version)
PHOTOS = {
    "kaaba-hero": ("kaaba-hero-960.avif", "kaaba-hero.avif"),
    "kaaba-card": ("kaaba-card-p.avif", "kaaba-card.avif"),
    "kaaba-vip": (None, "kaaba-vip.avif"),
    "plan-map": (None, "plan-map.avif"),
    "hotel-resort": (None, "hotel-resort.avif"),
    "office": (None, "office.avif"),
    "visa-paris": (None, "visa-paris.avif"),
    "tour-istanbul": (None, "tour-istanbul.avif"),
    "madinah": (None, "madinah.avif"),
    "flight-wing": (None, "flight-wing.avif"),
}
# the two logo files: a lossless WebP copy (every pixel identical to the PNG), 40 to 50% smaller
LOGOS = {"logo": "logo.webp", "logo-white": "logo-white.webp"}
START = "/* ==== round 2 S1: lighter photographs ==== */"
END = "/* ==== end round 2 S1 ==== */"
CSS = (START + "\n"
       "/* a photograph now sits inside <picture>: the wrapper makes no box, so the image keeps its place and size */\n"
       "picture{display:contents}\n"
       + END + "\n")
# an image of one of these photographs, with what stands directly before it (to see an existing wrapper)
IMG = re.compile(r'(<picture>(?:<source[^>]*>)*)?(<img\b[^>]*\bsrc="/assets/([a-z0-9-]+)\.(jpg|png)"[^>]*>)')


SCRIPT = re.compile(r"(<script\b[^>]*>.*?</script>)", re.S | re.I)


def sources(name):
    if name in LOGOS:
        return f'<source type="image/webp" srcset="/assets/{LOGOS[name]}">'
    phone, full = PHOTOS[name]
    s = ""
    if phone:
        s += f'<source media="(max-width:600px)" type="image/avif" srcset="/assets/{phone}">'
    return s + f'<source type="image/avif" srcset="/assets/{full}">'


def main(root):
    if not os.path.isfile(os.path.join(root, "assets", "css", "site.css")):
        sys.exit(f"{root}: not a site checkout (assets/css/site.css missing)")
    FILES = [f for pair in PHOTOS.values() for f in pair if f] + list(LOGOS.values())
    for f in FILES:
        if not os.path.isfile(os.path.join(ASSETS, f)):
            sys.exit(f"missing encoded picture {f} in {ASSETS}")
    changed = wrapped = skipped_id = already = 0
    used = set()
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d not in (".git", "node_modules")]
        for f in fn:
            if not f.endswith(".html"):
                continue
            p = os.path.join(dp, f)
            s = open(p, encoding="utf-8").read()
            if '<img' not in s:
                continue
            head, sep, body = s.partition("</head>")
            if not sep:
                continue

            def rep(m):
                nonlocal already, skipped_id
                name = m.group(3)
                if not ((m.group(4) == "jpg" and name in PHOTOS) or (m.group(4) == "png" and name in LOGOS)):
                    return m.group(0)
                if m.group(1):
                    already += 1
                    return m.group(0)
                if re.search(r'\sid="', m.group(2)):
                    skipped_id += 1
                    return m.group(0)
                used.add(name)
                return f"<picture>{sources(name)}{m.group(2)}</picture>"

            # never rewrite text held inside a <script> (page data, templates a script draws from)
            parts = SCRIPT.split(body)
            t = head + sep + "".join(x if SCRIPT.fullmatch(x) else IMG.sub(rep, x) for x in parts)
            if t != s:
                assert t.count("<picture>") == t.count("</picture>"), p
                wrapped += t.count("<picture>") - s.count("<picture>")
                open(p, "w", encoding="utf-8").write(t)
                changed += 1
    # photographs: copy every encoded file a page now names (or named on an earlier run)
    copied = 0
    for f in FILES:
        dst = os.path.join(root, "assets", f)
        src = os.path.join(ASSETS, f)
        if not os.path.isfile(dst) or not filecmp.cmp(src, dst, shallow=False):
            shutil.copyfile(src, dst)
            copied += 1
    # stylesheet block
    cp = os.path.join(root, "assets", "css", "site.css")
    css = open(cp, encoding="utf-8").read()
    if START in css:
        a, b = css.index(START), css.index(END) + len(END)
        new = css[:a] + CSS.rstrip("\n") + css[b:]
    else:
        new = css + ("" if css.endswith("\n") else "\n") + CSS
    css_changed = new != css
    if css_changed:
        open(cp, "w", encoding="utf-8").write(new)
    print(f"S1: {changed} pages changed ({wrapped} pictures wrapped), {already} already done, "
          f"{skipped_id} images with an id left alone, {copied} picture files copied, "
          f"stylesheet {'updated' if css_changed else 'unchanged'}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(os.path.abspath(sys.argv[1]))
