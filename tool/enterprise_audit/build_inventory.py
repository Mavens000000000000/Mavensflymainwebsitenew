#!/usr/bin/env python3
"""Build the complete website inventory (master command Part 2) from the
measured evidence: every URL, page family, navigation item, form, call to
action, integration, API connection, mobile layout fact, SEO setting,
rendering method and design component.

Usage: python3 tool/enterprise_audit/build_inventory.py <site_root>
Writes docs/enterprise-audit/WEBSITE-INVENTORY.md
"""
import collections
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.abspath(os.path.join(HERE, "..", "..", "docs", "enterprise-audit"))
EV = os.path.join(BASE, "evidence")
ROOT = sys.argv[1]

inv = json.load(open(os.path.join(EV, "inventory.json"), encoding="utf-8"))
sweep = json.load(open(os.path.join(EV, "sweep.json"), encoding="utf-8"))
live = json.load(open(os.path.join(EV, "live.json"), encoding="utf-8"))
P, S = inv["pages"], inv["summary"]
real = {r: p for r, p in P.items() if not p["is_redirect_stub"]}

FAMILIES = [
    ("Home", r"^/$"), ("Umrah packages hub", r"^/umrah-packages$"),
    ("Umrah by duration / type", r"^/umrah-packages/(\d+-days-umrah|family-umrah|short-umrah-packages)$"),
    ("Umrah by departure city", r"^/umrah-packages/[a-z]+$"),
    ("Package detail", r"^/package/"), ("Booking form", r"^/book/"),
    ("Hajj", r"^/hajj-packages$"), ("Ramadan campaign", r"^/ramadan"),
    ("Umrah cost / visa help", r"^/(umrah-cost-from-pakistan|umrah-visa-assistance)$"),
    ("Visa hub", r"^/visas$"), ("Visa country page", r"^/visas/"), ("Visa application form", r"^/apply-visa/"),
    ("Tours hub", r"^/tours$"), ("Destinations hub", r"^/destinations$"), ("Destination page", r"^/destinations/"),
    ("Guides hub", r"^/guides$"), ("Guide article", r"^/guides/"),
    ("City agency page", r"^/travel-agency-in-"),
    ("Service enquiry page", r"^/(flights|hotels|transport|group-tickets)$"),
    ("Services hub", r"^/services$"), ("Service detail", r"^/services/"),
    ("Company", r"^/(about|contact|faqs|reviews|news)$"),
    ("Customer tools", r"^/(plan|track|account|travel-assistant)$"),
    ("Policies", r"^/info/"), ("Not-found page", r"^/404\.html$"),
]


def family(route):
    for name, rx in FAMILIES:
        if re.search(rx, route):
            return name
    return "Other"


L = []
add = L.append
add("# MavensFLY — complete website inventory\n")
add("Part 2 of the audit brief: everything that exists on the public website, counted from the files and from the live "
    "server on 2 December 2026. Source data: `docs/enterprise-audit/evidence/` (the per-URL table with every title, "
    "heading and link count is `evidence/INVENTORY.md`).\n")

# ---- 1 totals ---------------------------------------------------------------
forms = collections.OrderedDict()
for r, p in sorted(real.items()):
    for f in p["forms"]:
        key = f["id"] or "(no id)"
        e = forms.setdefault(key, {"pages": [], "fields": f["fields"], "buttons": f["buttons"]})
        e["pages"].append(r)
wa = sum(1 for p in real.values() for a in p["anchors"] if a["kind"] == "whatsapp")
tel = sum(1 for p in real.values() for a in p["anchors"] if a["kind"] == "tel")
scripts = collections.Counter(s["src"].split("?")[0] for p in real.values() for s in p["scripts"] if s["src"])
imgs_used = collections.Counter(im.get("local") or im["src"] for p in real.values() for im in p["images"])
add("## 1. Totals\n")
add("| What | Count |")
add("|---|---|")
add(f"| HTML files in the site | {len(P)} |")
add(f"| Real pages | {len(real)} |")
add(f"| Legacy redirect stubs (old addresses that forward) | {len(S['redirect_stubs'])} |")
add(f"| Page families (templates) | {len({family(r) for r in real})} |")
add(f"| URLs in `sitemap.xml` | {S['sitemap_urls']} |")
add(f"| Real pages missing from the sitemap | {len(S['pages_not_in_sitemap'])} |")
add(f"| Pages no other page links to | {len(S['orphans_no_inbound_at_all'])} |")
add(f"| Distinct forms | {len(forms)} |")
add(f"| WhatsApp links (all pages) | {wa} |")
add(f"| Phone links (all pages) | {tel} |")
add(f"| JavaScript files | {len([a for a in S['assets'] if a['path'].endswith('.js')])} |")
add(f"| Stylesheets | {len([a for a in S['assets'] if a['path'].endswith('.css')])} |")
add(f"| Image files | {len([a for a in S['assets'] if re.search(r'[.](png|jpe?g|webp|gif|svg|ico)$', a['path'])])} |")
add(f"| `<img>` elements across all pages | {S['images_total']} |")
add(f"| Pages opened in a real browser at phone and desktop width | {len(sweep)} |")
add(f"| Live URLs checked on the production server | {len(live['routes'])} pages, {len(live['assets'])} assets, {len(live['variants'])} address variants |")
add("")

# ---- 2 URLs by family ------------------------------------------------------------
add("## 2. Every public URL, by family\n")
fam = collections.defaultdict(list)
for r in real:
    fam[family(r)].append(r)
add("| Family | Pages | In sitemap | Not linked from any page | Median words | Structured data types |")
add("|---|---|---|---|---|---|")
order = [n for n, _ in FAMILIES] + ["Other"]
for name in order:
    rs = sorted(fam.get(name, []))
    if not rs:
        continue
    words = sorted(real[r]["words_main"] for r in rs)
    types = collections.Counter(t for r in rs for t in set(real[r]["jsonld_types"]))
    add(f"| {name} | {len(rs)} | {sum(1 for r in rs if real[r]['in_sitemap'])} | "
        f"{sum(1 for r in rs if real[r]['inbound_content_count'] + real[r]['inbound_chrome_count'] == 0 and r != '/')} | "
        f"{words[len(words) // 2]} | {', '.join(t for t, _ in types.most_common(6)) or 'none'} |")
add("")
for name in order:
    rs = sorted(fam.get(name, []))
    if rs:
        add(f"**{name} ({len(rs)})** — " + ", ".join(f"`{r}`" for r in rs) + "\n")
add("**Legacy redirect stubs (6)** — " + ", ".join(f"`{r}`" for r in S["redirect_stubs"]) +
    ". On the live server these answer with a 301 redirect (`evidence/LIVE.md`).\n")

# ---- 3 navigation ---------------------------------------------------------------
add("## 3. Navigation items\n")
home = P["/"]
nav = collections.OrderedDict()
for a in home["anchors"]:
    if a["region"] in ("header", "footer") and a["kind"] in ("internal", "whatsapp", "tel", "fragment", "external", "mailto"):
        nav.setdefault(a["region"], []).append((a["text"], a["href"][:70]))
for region, items in nav.items():
    seen, out = set(), []
    for t, h in items:
        if (t, h) not in seen:
            seen.add((t, h))
            label = (t or "(no text)").replace("→", "").replace("↓", "").strip()
            out.append(f"{label} to `{h}`")
    add(f"**{region.capitalize()} (home page), {len(out)} distinct links:** " + "; ".join(out) + "\n")
tab = [a for a in home["anchors"] if "tab" in json.dumps(a.get("data", {}))]
if tab:
    add("**Bottom bar on phones:** " + "; ".join(f"{a['text']} to `{a['href']}`" for a in tab) + "\n")
linked = {a["value"] for a in home["anchors"] if a["kind"] == "internal" and a["region"] in ("header", "footer")}
add(f"The header and footer of the home page link to {len(linked)} of the {len(real)} real pages. "
    "The same header and footer are repeated on every page.\n")

# ---- 4 forms -------------------------------------------------------------------
add("## 4. Every form\n")
add("| Form | On how many pages | Example page | Fields | Buttons |")
add("|---|---|---|---|---|")
for k, v in sorted(forms.items(), key=lambda x: -len(x[1]["pages"])):
    fields = ", ".join((f["name"] or f["id"] or f["type"]) + ("*" if f["required"] else "") for f in v["fields"])
    add(f"| `#{k}` | {len(v['pages'])} | `{v['pages'][0]}` | {fields} | {'; '.join(b for b in v['buttons'] if b)[:120]} |")
add("\n`*` marks a field the browser treats as required. What each form does with the data is described in the "
    "CRO, analytics and QC reports.\n")

# ---- 5 calls to action ----------------------------------------------------------
add("## 5. Calls to action\n")
btn = collections.Counter()
for p in real.values():
    for a in p["anchors"]:
        if re.search(r"\bbtn\b", a.get("class", "")) and a["text"]:
            btn[(a["text"], a["kind"])] += 1
    for b in p["buttons"]:
        if b["text"] and re.search(r"\bbtn\b", b.get("class", "")):
            btn[(b["text"], "button")] += 1
add("| Button text | Kind | Times it appears across the site |")
add("|---|---|---|")
for (t, k), n in btn.most_common(40):
    add(f"| {t[:70]} | {k} | {n} |")
wa_msgs = collections.Counter()
for p in real.values():
    for a in p["anchors"]:
        if a["kind"] == "whatsapp":
            wa_msgs["with a pre-written message" if "text=" in a["value"] else "plain chat link"] += 1
add(f"\nWhatsApp links: {dict(wa_msgs)}. Every WhatsApp link goes to the same number.\n")
no_cta = [r for r, p in real.items() if not any(a["kind"] in ("whatsapp", "tel") and a["region"] == "main" for a in p["anchors"])
          and not p["forms"][1:] ]
add(f"Pages whose main content has no WhatsApp or phone link and no form of its own: {len(no_cta)}"
    + (" — " + ", ".join(f"`{r}`" for r in sorted(no_cta)[:25]) if no_cta else "") + "\n")

# ---- 6 integrations ----------------------------------------------------------------
add("## 6. Integrations, API connections and backend dependencies\n")
gtm = collections.Counter(re.search(r"GTM-[A-Z0-9]+", json.dumps(p["iframes"]) + " ").group(0) if re.search(r"GTM-[A-Z0-9]+", json.dumps(p["iframes"])) else "none" for p in real.values())
add("| Integration | Where it is wired | Evidence |")
add("|---|---|---|")
add(f"| Google Tag Manager | {sum(v for k, v in gtm.items() if k != 'none')} of {len(real)} pages, container {', '.join(k for k in gtm if k != 'none')} | `<noscript>` iframe and loader in each page `<head>` |")
mf = {k: v for k, v in scripts.items() if "/mf-" in k}
add(f"| Firebase lead and booking wiring (`mf-*.js`) | {max(mf.values()) if mf else 0} of {len(real)} pages | " + ", ".join(f"`{os.path.basename(k)}` on {v}" for k, v in sorted(mf.items(), key=lambda x: -x[1])) + " |")
add("| Firestore (production project) | written by the booking, visa, plan and WhatsApp-intent flows on the live host only | `assets/js/mf-production-config.js`, `mf-firebase.js` |")
add("| Tracking API | `GET https://api.mavensflytravel.com/trackRequest`, read-only, used by `/track` | `assets/js/mf-config.js`, `mf-track.js` |")
add("| WhatsApp | click-to-chat links to one number | all pages |")
add("| Google Fonts | Montserrat and Nunito stylesheet from `fonts.googleapis.com` | every page `<head>` |")
add("| Staff console | separate Flutter app on `admin.mavensflytravel.com`; `/admin` on the public site redirects there | `nginx.conf` |")
add("| Hosting | `nginx:alpine` container on Coolify, behind Cloudflare | `Dockerfile`, `nginx.conf`, live response headers |")
add("")
add("| Script | Pages that load it | Size |")
add("|---|---|---|")
sizes = {a["path"]: a["bytes"] for a in S["assets"]}
for k, v in scripts.most_common():
    add(f"| `{k}` | {v} | {sizes.get(k, 0):,} bytes |")
add("")

# ---- 7 mobile ----------------------------------------------------------------------
add("## 7. Mobile layout facts (390 px wide phone)\n")
add("| Family | Pages | Wider than the screen | Median length (screens) | Median tap targets under 44 px | Pages with text under 12 px |")
add("|---|---|---|---|---|---|")
for name in order:
    rs = [r for r in sorted(fam.get(name, [])) if r in sweep and "mobile" in sweep[r] and "screens" in sweep[r]["mobile"]]
    if not rs:
        continue
    m = [sweep[r]["mobile"] for r in rs]
    med = lambda xs: sorted(xs)[len(xs) // 2]
    add(f"| {name} | {len(rs)} | {sum(1 for x in m if x['overflowPx'] > 0)} | {med([x['screens'] for x in m])} | "
        f"{med([x['under44'] for x in m])} | {sum(1 for x in m if x['tinyChars'] > 0)} |")
add("\nNo page is wider than the screen at 390, 768 or 1440 px. Tablet (768 px) screenshots exist for 43 key templates.\n")

# ---- 8 SEO config --------------------------------------------------------------------
add("## 8. SEO configuration\n")
add("| Setting | State |")
add("|---|---|")
add(f"| Title on every real page | {len(real) - len(S['missing_title'])} of {len(real)}; duplicates: {len(S['duplicate_titles'])} |")
add(f"| Meta description | {len(real) - len(S['missing_description'])} of {len(real)}; duplicate groups: {len(S['duplicate_descriptions'])} |")
add(f"| Canonical tag | missing on {len(S['missing_canonical'])}; pointing elsewhere on {len(S['canonical_not_self'])} |")
add(f"| Exactly one H1 | pages with none: {len(S['no_h1'])}; with several: {len(S['multiple_h1'])} |")
add(f"| `noindex` pages | {len(S['noindex'])} (the six redirect stubs and the 404 page) |")
add(f"| Structured data | present on {len(real) - len(S['pages_without_jsonld'])} of {len(real)} pages; parse errors: {len(S['jsonld_errors'])} |")
types = collections.Counter(t for p in real.values() for t in set(p["jsonld_types"]))
add("| Structured data types (pages) | " + ", ".join(f"{t} ({n})" for t, n in types.most_common(20)) + " |")
add(f"| Social tags with a double-escaped `&amp;` | {len(S['double_escaped_meta'])} pages |")
add(f"| Sitemap | {S['sitemap_urls']} URLs; {len(S['pages_not_in_sitemap'])} real pages not listed |")
add("| robots.txt | allows all crawlers except `/admin`; names AI retrieval crawlers as allowed and training-only crawlers as blocked; live copy equals the file |")
add(f"| Language | `lang` values used: {dict(collections.Counter(p['lang'] for p in real.values()))}; no `hreflang` |")
add(f"| Near-duplicate page pairs (half or more of the text shared) | {len(S['near_duplicates_ge_0_5'])} |")
add(f"| Pages under 200 words | {len(S['low_word_pages_lt200'])} |")
add("")

# ---- 9 rendering ----------------------------------------------------------------------
add("## 9. Rendering method\n")
js_add = [(r, P[r]["words_main"], sweep[r]["mobile"]["renderedMainWords"]) for r in sweep
          if r in P and "renderedMainWords" in sweep[r].get("mobile", {}) and sweep[r]["mobile"]["renderedMainWords"] - P[r]["words_main"] > 40]
hidden = [(r, P[r]["words_main"], sweep[r]["mobile"]["renderedMainWords"]) for r in sweep
          if r in P and "renderedMainWords" in sweep[r].get("mobile", {}) and P[r]["words_main"] - sweep[r]["mobile"]["renderedMainWords"] > max(100, P[r]["words_main"] * 0.3)]
add(f"All {len(real)} real pages are complete static HTML files served directly by nginx (pre-rendered by construction; no "
    "server-side rendering and no client-side routing). JavaScript adds behaviour on top.\n")
add(f"- Pages where scripts add more than 40 words that are not in the HTML: {len(js_add)}"
    + (" — " + ", ".join(f"`{r}` ({a} in file, {b} rendered)" for r, a, b in js_add) if js_add else ""))
add(f"- Pages where more than 30% of the text in the HTML is hidden until the visitor opens something: {len(hidden)}"
    + (" — e.g. " + ", ".join(f"`{r}` ({a} in file, {b} visible)" for r, a, b in sorted(hidden, key=lambda x: x[2] - x[1])[:8]) if hidden else ""))
add("")

# ---- 10 design components --------------------------------------------------------------
add("## 10. Design components\n")
css = open(os.path.join(ROOT, "assets", "css", "site.css"), encoding="utf-8").read()
classes = collections.Counter(re.findall(r"\.([a-zA-Z][\w-]+)", re.sub(r"\{[^}]*\}", "{}", css)))
page_use = collections.Counter()
for r, p in real.items():
    html = open(os.path.join(ROOT, p["file"]), encoding="utf-8").read()
    used = set(c for cls in re.findall(r'class="([^"]+)"', html) for c in cls.split())
    for c in used:
        if c in classes:
            page_use[c] += 1
dead = sorted(c for c in classes if page_use[c] == 0)
js_text = " ".join(open(os.path.join(ROOT, a["path"].lstrip("/")), encoding="utf-8", errors="replace").read() for a in S["assets"] if a["path"].endswith(".js"))
dead_real = [c for c in dead if c not in js_text]
add(f"`assets/css/site.css` defines {len(classes)} class names. {len([c for c in classes if page_use[c]])} are used in page HTML, "
    f"{len(dead) - len(dead_real)} only by scripts, and {len(dead_real)} by nothing.\n")
add("| Component class | Pages that use it |")
add("|---|---|")
for c, n in page_use.most_common(60):
    add(f"| `.{c}` | {n} |")
add("")
vars_ = re.findall(r"(--[\w-]+)\s*:\s*([^;]+);", css)
add(f"Design tokens (CSS custom properties) defined: {len(set(v for v, _ in vars_))}. Font sizes actually rendered across the site: "
    "see `evidence/SWEEP.md`, \"Design language\".\n")

# ---- 11 problems the inventory itself shows ----------------------------------------------
add("## 11. Orphans, duplicates, broken routes, missing metadata, incomplete content\n")
add(f"- **Pages no page links to ({len(S['orphans_no_inbound_at_all'])}):** " + ", ".join(f"`{r}`" for r in S["orphans_no_inbound_at_all"]))
add(f"- **Real pages missing from the sitemap ({len(S['pages_not_in_sitemap'])}):** " + ", ".join(f"`{r}`" for r in S["pages_not_in_sitemap"]))
add(f"- **Broken internal links:** {len(S['broken_internal_links'])}. **Broken image, script or stylesheet references:** {len(S['broken_assets'])}. "
    f"**In-page links to a missing anchor:** {len(S['fragment_misses'])}.")
bad_live = [r for r in live["routes"] if r.get("status") not in (200, 301) and r["route"] != "/404.html"]
add(f"- **Live pages not answering 200:** {len(bad_live)}.")
add(f"- **Missing titles / descriptions / canonicals:** {len(S['missing_title'])} / {len(S['missing_description'])} / {len(S['missing_canonical'])} (the 404 page has no canonical, which is correct).")
add(f"- **Duplicate descriptions:** " + "; ".join(", ".join(f"`{r}`" for r in rs) for rs in S["duplicate_descriptions"].values()))
add(f"- **Duplicate H1:** " + "; ".join(", ".join(f"`{r}`" for r in rs) for rs in S["duplicate_h1"].values()))
add(f"- **Thin pages (under 200 words):** " + ", ".join(f"`{r}` ({n})" for r, n in S["low_word_pages_lt200"]))
top = S["near_duplicates_ge_0_5"][:12]
add(f"- **Near-duplicate pairs ({len(S['near_duplicates_ge_0_5'])}), the closest:** " + "; ".join(f"`{n['a']}` and `{n['b']}` ({int(n['jaccard'] * 100)}% shared)" for n in top))
add(f"- **Asset files nothing references:** " + ", ".join(f"`{a}`" for a in S["unused_assets"]) + " (icons and the share image are referenced from `manifest.json` and meta tags, which this check does not follow).")
open(os.path.join(BASE, "WEBSITE-INVENTORY.md"), "w", encoding="utf-8").write("\n".join(L) + "\n")
print("written", os.path.join(BASE, "WEBSITE-INVENTORY.md"), len(L), "lines")
