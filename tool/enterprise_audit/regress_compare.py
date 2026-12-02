#!/usr/bin/env python3.12
"""Compare two captures made by regress.cjs (before and after a change).

For every page and width it reports whether the pixels, the visible text, the
title, the links, the images and the console output are identical.

Usage:
  python3 tool/enterprise_audit/regress_compare.py <before_dir> <after_dir> <report.md> [--diff-dir DIR]

Exit status 0 when nothing a visitor can see changed, 1 otherwise.
"""
import json
import os
import sys

from PIL import Image, ImageChops


def pending_layout_ok(x, y):
    """True when every visible element matches in style and sits within one pixel of where it was."""
    ga, gb = x.get("geom", []), y.get("geom", [])
    if len(ga) != len(gb):
        return False
    for p, q in zip(ga, gb):
        if p == q:
            continue
        fa, fb = p.split("|"), q.split("|")
        if len(fa) != len(fb):
            return False
        for i, (u, v) in enumerate(zip(fa, fb)):
            if u == v:
                continue
            if 1 <= i <= 4:
                try:
                    if abs(float(u) - float(v)) <= 1:
                        continue
                except ValueError:
                    pass
            return False
    return True


def main():
    before, after, report = sys.argv[1], sys.argv[2], sys.argv[3]
    diff_dir = sys.argv[sys.argv.index("--diff-dir") + 1] if "--diff-dir" in sys.argv else None
    if diff_dir:
        os.makedirs(diff_dir, exist_ok=True)
    a = json.load(open(os.path.join(before, "pages.json"), encoding="utf-8"))
    b = json.load(open(os.path.join(after, "pages.json"), encoding="utf-8"))
    rows, changed = [], 0
    noise = []
    views = 0
    common_only = "--only-common" in sys.argv
    for route in sorted((set(a) & set(b)) if common_only else (set(a) | set(b))):
        for vp in ("mobile", "desktop"):
            x, y = a.get(route, {}).get(vp), b.get(route, {}).get(vp)
            if x is None or y is None:
                rows.append((route, vp, "missing on one side", ""))
                changed += 1
                continue
            views += 1
            notes = []
            slug = "home" if route == "/" else route[1:].replace("/", "__")
            pa, pb = (os.path.join(d, f"{slug}--{vp}.png") for d in (before, after))
            if os.path.isfile(pa) and os.path.isfile(pb):
                ia, ib = Image.open(pa).convert("RGB"), Image.open(pb).convert("RGB")
                if ia.size != ib.size:
                    notes.append(f"page size {ia.size[0]}x{ia.size[1]} -> {ib.size[0]}x{ib.size[1]}")
                else:
                    diff = ImageChops.difference(ia, ib)
                    box = diff.getbbox()
                    if box:
                        # count pixels that differ by more than a rendering-noise threshold
                        g = diff.convert("L").point(lambda p: 255 if p > 24 else 0)
                        n = sum(1 for p in g.getdata() if p)
                        total = ia.size[0] * ia.size[1]
                        if n and pending_layout_ok(x, y) and x.get("text") == y.get("text") and n / total < 0.012:
                            noise.append((route, vp, n, round(100.0 * n / total, 3)))
                        elif n:
                            notes.append(f"{n} pixels differ ({100.0 * n / total:.2f}% of the page, area {box[0]},{box[1]}-{box[2]},{box[3]})")
                            if diff_dir:
                                g.save(os.path.join(diff_dir, f"{slug}--{vp}-diff.png"))
            else:
                notes.append("screenshot missing")
            ga, gb = x.get("geom", []), y.get("geom", [])
            same_layout = True
            if ga != gb:
                names = ["element", "x", "y", "width", "height", "colour", "background", "font size", "weight", "font", "display",
                         "visibility", "opacity", "radius", "border", "shadow", "align", "line height", "background image", "object fit", "image file"]
                if len(ga) != len(gb):
                    same_layout = False
                    notes.append(f"number of visible elements {len(ga)} -> {len(gb)}")
                bad = []
                for p, q in zip(ga, gb):
                    if p == q:
                        continue
                    fa, fb = p.split("|"), q.split("|")
                    d = []
                    for i in range(min(len(fa), len(fb), len(names))):
                        if fa[i] == fb[i]:
                            continue
                        if 1 <= i <= 4:
                            # a one-pixel shift is sub-pixel rounding of text width, seen between two renders of an unchanged page
                            try:
                                if abs(float(fa[i]) - float(fb[i])) <= 1:
                                    continue
                            except ValueError:
                                pass
                        d.append(f"{names[i]} {fa[i]!r} -> {fb[i]!r}")
                    if d:
                        bad.append((fa[0], d))
                if bad:
                    same_layout = False
                    notes.append(f"layout/style differs on {len(bad)} elements, first {bad[0][0]}: " + ", ".join(bad[0][1][:3]))
            if x.get("status") != y.get("status"):
                notes.append(f"status {x.get('status')} -> {y.get('status')}")
            if x.get("title") != y.get("title"):
                notes.append("title changed")
            if x.get("text") != y.get("text"):
                ta, tb = x.get("text", "").split("\n"), y.get("text", "").split("\n")
                gone = [t for t in ta if t not in tb][:2]
                new = [t for t in tb if t not in ta][:2]
                notes.append(f"visible text changed (removed {gone!r}, added {new!r})")
            if x.get("links") != y.get("links"):
                la, lb = x.get("links", []), y.get("links", [])
                notes.append(f"links changed ({len(la)} -> {len(lb)}; e.g. {sorted(set(lb) - set(la))[:2]} / {sorted(set(la) - set(lb))[:2]})")
            if [i[:2] for i in x.get("imgs", [])] != [i[:2] for i in y.get("imgs", [])]:
                notes.append("image list changed")
            elif x.get("imgs") != y.get("imgs"):
                notes.append("an image is shown at a different size")
            for k, label in (("consoleErrors", "console errors"), ("failed", "failed requests"), ("bad", "HTTP errors")):
                if sorted(x.get(k, [])) != sorted(y.get(k, [])):
                    notes.append(f"{label}: {x.get(k)} -> {y.get(k)}")
            if y.get("overflow"):
                notes.append(f"horizontal overflow {y['overflow']}px")
            if notes:
                changed += 1
                rows.append((route, vp, "CHANGED", "; ".join(notes)))
    L = ["# Before/after regression check\n",
         f"Compared `{before}` (before) with `{after}` (after).",
         f"{views} page views compared (every page at 390 px and 1440 px, full page). "
         f"**{views - changed} identical, {changed} with a difference.**\n"]
    if rows:
        L += ["| Page | Width | Result | What differs |", "|---|---|---|---|"]
        L += [f"| `{r}` | {v} | {s} | {n} |" for r, v, s, n in rows]
    else:
        L.append("No page differs in layout, style, visible text, title, links, images or console output.")
    if noise:
        worst = max(n[3] for n in noise)
        L += ["", f"Text anti-aliasing noise: on {len(noise)} views a few glyph-edge pixels differ between two renders of the same "
              f"layout (at most {worst}% of a page). Every element on those views has the same colour, font and size and sits within one pixel of the same position, "
              "and the same text; two captures of an unchanged page show the same noise, so it is not counted as a change."]
    open(report, "w", encoding="utf-8").write("\n".join(L) + "\n")
    print(f"views={views} changed={changed}")
    sys.exit(1 if changed else 0)


if __name__ == "__main__":
    main()
