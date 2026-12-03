#!/usr/bin/env python3
"""Round 2, S1: lighter banner photographs.

The banner photograph is the largest thing a page paints. After the December
releases it is still the reason 7 of 16 tested pages miss the 2.5 s target in
the lab: the home photograph alone is 315 KB.

This script offers every banner photograph in AVIF, a modern format that all
current browsers read, beside the JPEG that is there today:

  <div class="hero-bg"><picture>
     <source ... type="image/avif" srcset="/assets/NAME.avif">
     <img src="/assets/NAME.jpg" ...>          (unchanged: older browsers, share previews)
  </picture></div>

Same pictures, same framing. The two heaviest photographs (the Kaaba crowd
on the home page and on the booking pages) also get a lighter version for
phones (screens up to 600 px wide).

Not touched: banner images that carry an id (a script sets their address),
every <head>, every word, every other image.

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
START = "/* ==== round 2 S1: lighter banner photographs ==== */"
END = "/* ==== end round 2 S1 ==== */"
CSS = (START + "\n"
       "/* the photograph now sits inside <picture>: give it the same box the image had */\n"
       ".hero-bg picture{position:absolute;inset:0;display:block}\n"
       ".hero-bg picture img{display:block}\n"
       + END + "\n")
# a banner image with no id: <div class="hero-bg"><img src="/assets/NAME.jpg" ...>
IMG = re.compile(r'(<div class="hero-bg">)(<img src="/assets/([a-z0-9-]+)\.jpg"[^>]*>)')


def sources(name):
    phone, full = PHOTOS[name]
    s = ""
    if phone:
        s += f'<source media="(max-width:600px)" type="image/avif" srcset="/assets/{phone}">'
    return s + f'<source type="image/avif" srcset="/assets/{full}">'


def main(root):
    if not os.path.isfile(os.path.join(root, "assets", "css", "site.css")):
        sys.exit(f"{root}: not a site checkout (assets/css/site.css missing)")
    for phone, full in PHOTOS.values():
        for f in (phone, full):
            if f and not os.path.isfile(os.path.join(ASSETS, f)):
                sys.exit(f"missing encoded photograph {f} in {ASSETS}")
    changed = wrapped = skipped_id = already = 0
    used = set()
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d not in (".git", "node_modules")]
        for f in fn:
            if not f.endswith(".html"):
                continue
            p = os.path.join(dp, f)
            s = open(p, encoding="utf-8").read()
            if 'class="hero-bg"' not in s:
                continue
            already += s.count('<div class="hero-bg"><picture>')
            skipped_id += len(re.findall(r'<div class="hero-bg"><img id=', s))

            def rep(m):
                name = m.group(3)
                if name not in PHOTOS:
                    return m.group(0)
                if " id=" in m.group(2):
                    return m.group(0)
                used.add(name)
                return f"{m.group(1)}<picture>{sources(name)}{m.group(2)}</picture>"

            t = IMG.sub(rep, s)
            if t != s:
                # the picture must close right after the image and before the banner's </div>
                assert t.count("<picture>") == t.count("</picture>"), p
                head_s, head_t = s.split("</head>", 1)[0], t.split("</head>", 1)[0]
                assert head_s == head_t, f"{p}: the <head> would change"
                wrapped += t.count("<picture>") - s.count("<picture>")
                open(p, "w", encoding="utf-8").write(t)
                changed += 1
    # photographs: copy every encoded file a page now names (or named on an earlier run)
    copied = 0
    for phone, full in PHOTOS.values():
        for f in (phone, full):
            if not f:
                continue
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
    print(f"S1: {changed} pages changed ({wrapped} banner photographs wrapped), {already} already done, "
          f"{skipped_id} banner images with an id left alone, {copied} photograph files copied, "
          f"stylesheet {'updated' if css_changed else 'unchanged'}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(os.path.abspath(sys.argv[1]))
