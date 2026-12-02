#!/usr/bin/env python3
"""Static inventory of the MavensFLY public website (a MavensflyHTML checkout).

Reads every .html file under the site root and records, per page, the facts
an auditor needs: URL, title, description, canonical, robots, Open Graph,
headings, structured data, links, images, forms, calls to action, scripts and
visible word count. Then derives the cross-page facts no single page shows:
sitemap coverage, orphan pages, broken internal links, duplicate titles and
descriptions, and near-duplicate bodies.

It measures; it does not judge. Nothing here is a recommendation.

Usage:
  python3 tool/enterprise_audit/site_inventory.py <site_root> <out_dir>
"""
import hashlib
import html
import json
import os
import re
import struct
import sys
import xml.etree.ElementTree as ET
from html.parser import HTMLParser
from urllib.parse import urlparse, urljoin, unquote

ORIGIN = "https://mavensflytravel.com"
HOSTS = {"mavensflytravel.com", "www.mavensflytravel.com"}

VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link",
        "meta", "param", "source", "track", "wbr"}
REGIONS = {"header", "nav", "main", "footer", "aside", "form", "dialog"}
SKIP_TEXT = {"script", "style", "noscript", "template", "svg"}


def norm_ws(s):
    return re.sub(r"\s+", " ", s or "").strip()


def route_of(rel):
    rel = rel.replace(os.sep, "/")
    if rel == "index.html":
        return "/"
    if rel.endswith("/index.html"):
        return "/" + rel[: -len("/index.html")]
    return "/" + rel


def image_size(path):
    """(width, height) for PNG / JPEG / GIF / WebP without third-party libs."""
    try:
        with open(path, "rb") as f:
            head = f.read(32)
            if head[:8] == b"\x89PNG\r\n\x1a\n":
                return struct.unpack(">II", head[16:24])
            if head[:6] in (b"GIF87a", b"GIF89a"):
                return struct.unpack("<HH", head[6:10])
            if head[:4] == b"RIFF" and head[8:12] == b"WEBP":
                f.seek(0)
                data = f.read(64)
                if data[12:16] == b"VP8 ":
                    w, h = struct.unpack("<HH", data[26:30])
                    return (w & 0x3FFF, h & 0x3FFF)
                if data[12:16] == b"VP8L":
                    b = data[21:25]
                    bits = b[0] | (b[1] << 8) | (b[2] << 16) | (b[3] << 24)
                    return ((bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1)
                if data[12:16] == b"VP8X":
                    w = 1 + (data[24] | (data[25] << 8) | (data[26] << 16))
                    h = 1 + (data[27] | (data[28] << 8) | (data[29] << 16))
                    return (w, h)
                return None
            if head[:2] == b"\xff\xd8":
                f.seek(2)
                while True:
                    marker = f.read(2)
                    if len(marker) < 2:
                        return None
                    while marker[0] != 0xFF:
                        marker = marker[1:] + f.read(1)
                    code = marker[1]
                    if code in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7,
                                0xC9, 0xCA, 0xCB, 0xCD, 0xCE, 0xCF):
                        f.read(3)
                        h, w = struct.unpack(">HH", f.read(4))
                        return (w, h)
                    if code in (0xD8, 0x01) or 0xD0 <= code <= 0xD7:
                        continue
                    size = struct.unpack(">H", f.read(2))[0]
                    f.seek(size - 2, 1)
    except Exception:  # noqa: BLE001
        return None
    return None


class Page(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.stack = []
        self.lang = ""
        self.body_attrs = {}
        self.title = ""
        self._in_title = False
        self.metas = []            # list of dicts
        self.links = []            # <link> elements
        self.scripts = []          # dicts
        self._script = None
        self.styles_len = 0
        self._in_style = False
        self.jsonld_raw = []
        self.headings = []         # (level, text, region)
        self._heading = None
        self.anchors = []          # dicts
        self._anchor = None
        self.images = []
        self.forms = []
        self._form = None
        self.buttons = []
        self._button = None
        self.iframes = []
        self.inline_style_attrs = 0
        self.text_parts = {"main": [], "header": [], "footer": [], "other": []}
        self.ids = set()
        self.labels_for = set()
        self.raw_escapes = []

    # region bookkeeping -------------------------------------------------
    def region(self):
        for tag in reversed(self.stack):
            if tag in ("header", "footer", "main"):
                return tag
            if tag == "nav":
                # nav inside header/footer resolves on the next loop turn
                continue
        if "nav" in self.stack:
            return "header"
        return "other"

    def in_skip(self):
        return any(t in SKIP_TEXT for t in self.stack)

    def handle_starttag(self, tag, attrs):
        a = {k: (v if v is not None else "") for k, v in attrs}
        if "id" in a and a["id"]:
            self.ids.add(a["id"])
        if "style" in a:
            self.inline_style_attrs += 1
        if tag == "html":
            self.lang = a.get("lang", "")
        elif tag == "body":
            self.body_attrs = a
        elif tag == "title" and "svg" not in self.stack:
            self._in_title = True
        elif tag == "meta":
            self.metas.append(a)
        elif tag == "link":
            self.links.append(a)
        elif tag == "script":
            self._script = {"src": a.get("src", ""), "type": a.get("type", ""),
                            "async": "async" in a, "defer": "defer" in a,
                            "module": a.get("type") == "module",
                            "inline_len": 0, "_buf": [],
                            "in_head": "head" in self.stack}
        elif tag == "style":
            self._in_style = True
        elif tag in ("h1", "h2", "h3", "h4", "h5", "h6"):
            self._heading = {"level": int(tag[1]), "_buf": [],
                             "region": self.region()}
        elif tag == "a":
            self._anchor = {"href": a.get("href", ""), "rel": a.get("rel", ""),
                            "target": a.get("target", ""),
                            "aria_label": a.get("aria-label", ""),
                            "class": a.get("class", ""),
                            "region": self.region(), "_buf": [],
                            "has_img": False,
                            "data": {k: v for k, v in a.items()
                                     if k.startswith("data-")}}
        elif tag == "img":
            self.images.append({
                "src": a.get("src", ""), "alt": a.get("alt"),
                "width": a.get("width", ""), "height": a.get("height", ""),
                "loading": a.get("loading", ""),
                "decoding": a.get("decoding", ""),
                "fetchpriority": a.get("fetchpriority", ""),
                "srcset": a.get("srcset", ""), "sizes": a.get("sizes", ""),
                "region": self.region(),
            })
            if self._anchor is not None:
                self._anchor["has_img"] = True
                if a.get("alt"):
                    self._anchor["_buf"].append(a.get("alt"))
        elif tag == "iframe":
            self.iframes.append({"src": a.get("src", ""),
                                 "title": a.get("title", ""),
                                 "loading": a.get("loading", "")})
        elif tag == "form":
            self._form = {"id": a.get("id", ""), "class": a.get("class", ""),
                          "action": a.get("action", ""),
                          "method": a.get("method", ""),
                          "novalidate": "novalidate" in a,
                          "region": self.region(), "fields": [],
                          "buttons": []}
            self.forms.append(self._form)
        elif tag in ("input", "select", "textarea"):
            field = {"tag": tag, "type": a.get("type", "text" if tag == "input" else tag),
                     "name": a.get("name", ""), "id": a.get("id", ""),
                     "required": "required" in a,
                     "placeholder": a.get("placeholder", ""),
                     "autocomplete": a.get("autocomplete", ""),
                     "inputmode": a.get("inputmode", ""),
                     "aria_label": a.get("aria-label", ""),
                     "pattern": a.get("pattern", "")}
            if self._form is not None:
                self._form["fields"].append(field)
        elif tag == "label":
            if a.get("for"):
                self.labels_for.add(a["for"])
        elif tag == "button":
            self._button = {"type": a.get("type", ""), "id": a.get("id", ""),
                            "class": a.get("class", ""),
                            "aria_label": a.get("aria-label", ""),
                            "region": self.region(), "_buf": [],
                            "data": {k: v for k, v in a.items()
                                     if k.startswith("data-")},
                            "in_form": self._form is not None}
        if tag not in VOID:
            self.stack.append(tag)

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        if tag not in VOID and self.stack and self.stack[-1] == tag:
            self.stack.pop()

    def handle_endtag(self, tag):
        if tag == "title":
            self._in_title = False
        elif tag == "script" and self._script is not None:
            body = "".join(self._script.pop("_buf"))
            self._script["inline_len"] = len(body)
            if "ld+json" in self._script["type"]:
                self.jsonld_raw.append(body)
            self.scripts.append(self._script)
            self._script = None
        elif tag == "style":
            self._in_style = False
        elif tag in ("h1", "h2", "h3", "h4", "h5", "h6") and self._heading:
            self._heading["text"] = norm_ws("".join(self._heading.pop("_buf")))
            self.headings.append(self._heading)
            self._heading = None
        elif tag == "a" and self._anchor is not None:
            self._anchor["text"] = norm_ws(" ".join(self._anchor.pop("_buf")))
            self.anchors.append(self._anchor)
            self._anchor = None
        elif tag == "button" and self._button is not None:
            self._button["text"] = norm_ws(" ".join(self._button.pop("_buf")))
            if self._form is not None:
                self._form["buttons"].append(self._button["text"])
            self.buttons.append(self._button)
            self._button = None
        elif tag == "form":
            self._form = None
        # pop to the matching open tag (tolerates unclosed <p>, <li>)
        if tag in self.stack:
            while self.stack:
                t = self.stack.pop()
                if t == tag:
                    break

    def handle_data(self, data):
        if self._in_title:
            self.title += data
            return
        if self._script is not None:
            self._script["_buf"].append(data)
            return
        if self._in_style:
            self.styles_len += len(data)
            return
        if self.in_skip():
            return
        if self._heading is not None:
            self._heading["_buf"].append(data)
        if self._anchor is not None:
            self._anchor["_buf"].append(data)
        if self._button is not None:
            self._button["_buf"].append(data)
        if "body" in self.stack:
            self.text_parts[self.region()].append(data)


def meta_get(metas, key, attr="name"):
    for m in metas:
        if m.get(attr, "").lower() == key.lower():
            return m.get("content", "")
    return None


def jsonld_types(node, out):
    if isinstance(node, dict):
        t = node.get("@type")
        if isinstance(t, list):
            out.extend(str(x) for x in t)
        elif t:
            out.append(str(t))
        for v in node.values():
            jsonld_types(v, out)
    elif isinstance(node, list):
        for v in node:
            jsonld_types(v, out)


def normalise_internal(href, page_route):
    """Return ('internal', route) | ('asset', path) | (kind, value)."""
    href = (href or "").strip()
    if not href:
        return ("empty", "")
    low = href.lower()
    if low.startswith("tel:"):
        return ("tel", href[4:])
    if low.startswith("mailto:"):
        return ("mailto", href[7:])
    if low.startswith("javascript:"):
        return ("javascript", href)
    if low.startswith("sms:"):
        return ("sms", href)
    if href.startswith("#"):
        return ("fragment", href)
    base = ORIGIN + (page_route if page_route.endswith("/") else page_route + "/")
    if page_route == "/":
        base = ORIGIN + "/"
    full = urljoin(base if not href.startswith("/") else ORIGIN + "/", href)
    u = urlparse(full)
    if u.scheme in ("http", "https") and u.netloc.lower() in HOSTS:
        path = unquote(u.path) or "/"
        if re.search(r"\.(?!html?$)[a-z0-9]{2,5}$", path, re.I):
            return ("asset", path)
        if path.endswith("/index.html"):
            path = path[: -len("index.html")]
        if len(path) > 1 and path.endswith("/"):
            path = path[:-1]
        return ("internal", path)
    if u.scheme in ("http", "https"):
        host = u.netloc.lower()
        if host in ("wa.me", "api.whatsapp.com", "web.whatsapp.com"):
            return ("whatsapp", full)
        return ("external", full)
    return ("other", href)


def shingles(text, k=5):
    words = re.findall(r"[a-z0-9']+", text.lower())
    return {" ".join(words[i:i + k]) for i in range(max(0, len(words) - k + 1))}


def main():
    root, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    pages = {}
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in (".git", "verify")]
        for fn in filenames:
            if not fn.endswith(".html"):
                continue
            full = os.path.join(dirpath, fn)
            rel = os.path.relpath(full, root)
            raw = open(full, encoding="utf-8", errors="replace").read()
            p = Page()
            try:
                p.feed(raw)
            except Exception as e:  # noqa: BLE001
                print("parse error", rel, e, file=sys.stderr)
            route = route_of(rel)
            head_raw = raw[: raw.lower().find("</head>")] if "</head>" in raw.lower() else raw
            refresh = None
            for m in p.metas:
                if m.get("http-equiv", "").lower() == "refresh":
                    refresh = m.get("content", "")
            canon = [l.get("href", "") for l in p.links
                     if "canonical" in l.get("rel", "").lower()]
            hreflang = [{"hreflang": l.get("hreflang"), "href": l.get("href")}
                        for l in p.links if l.get("hreflang")]
            stylesheets = [l.get("href", "") for l in p.links
                           if "stylesheet" in l.get("rel", "").lower()]
            preloads = [{"href": l.get("href", ""), "as": l.get("as", "")}
                        for l in p.links if "preload" in l.get("rel", "").lower()]
            preconnects = [l.get("href", "") for l in p.links
                           if "preconnect" in l.get("rel", "").lower()
                           or "dns-prefetch" in l.get("rel", "").lower()]
            jsonld, jsonld_errors, types = [], [], []
            for block in p.jsonld_raw:
                try:
                    obj = json.loads(block)
                    jsonld.append(obj)
                    jsonld_types(obj, types)
                except Exception as e:  # noqa: BLE001
                    jsonld_errors.append(str(e)[:120])
            og = {m.get("property"): m.get("content", "") for m in p.metas
                  if m.get("property", "").startswith("og:")}
            tw = {m.get("name"): m.get("content", "") for m in p.metas
                  if m.get("name", "").startswith("twitter:")}
            # double-escaped entities left in the SOURCE (e.g. &amp;amp;)
            double_esc = sorted(set(re.findall(r"&amp;(?:amp|quot|#39|lt|gt);", head_raw)))
            double_esc_fields = []
            for m in re.finditer(r'<meta\s+(?:name|property)="([^"]+)"\s+content="([^"]*&amp;(?:amp|quot|#39|lt|gt);[^"]*)"', head_raw):
                double_esc_fields.append(m.group(1))
            anchors = []
            for a in p.anchors:
                kind, value = normalise_internal(a["href"], route)
                anchors.append({"kind": kind, "value": value, "href": a["href"],
                                "text": a["text"] or a["aria_label"],
                                "has_text": bool(a["text"] or a["aria_label"]),
                                "region": a["region"], "rel": a["rel"],
                                "target": a["target"], "class": a["class"],
                                "data": a["data"]})
            main_text = norm_ws(" ".join(p.text_parts["main"]))
            all_text = norm_ws(" ".join(sum(p.text_parts.values(), [])))
            images = []
            for im in p.images:
                kind, value = normalise_internal(im["src"], route)
                rec = dict(im)
                rec["kind"] = kind
                if kind == "asset":
                    local = os.path.join(root, value.lstrip("/"))
                    rec["local"] = value
                    rec["exists"] = os.path.isfile(local)
                    if rec["exists"]:
                        rec["bytes"] = os.path.getsize(local)
                        dim = image_size(local)
                        if dim:
                            rec["natural_w"], rec["natural_h"] = dim
                images.append(rec)
            for f in p.forms:
                for fld in f["fields"]:
                    fld["has_label"] = bool(fld["id"] and fld["id"] in p.labels_for) or bool(fld["aria_label"])
            pages[route] = {
                "route": route,
                "file": rel.replace(os.sep, "/"),
                "bytes": len(raw.encode("utf-8")),
                "lang": p.lang,
                "page_key": p.body_attrs.get("data-page-key", ""),
                "body_data": {k: v for k, v in p.body_attrs.items() if k.startswith("data-")},
                "title": norm_ws(p.title),
                "title_len": len(norm_ws(p.title)),
                "description": meta_get(p.metas, "description"),
                "description_len": len(meta_get(p.metas, "description") or ""),
                "keywords": meta_get(p.metas, "keywords"),
                "robots": meta_get(p.metas, "robots"),
                "viewport": meta_get(p.metas, "viewport"),
                "theme_color": meta_get(p.metas, "theme-color"),
                "canonical": canon,
                "hreflang": hreflang,
                "meta_refresh": refresh,
                "og": og,
                "twitter": tw,
                "double_escaped_entities": double_esc,
                "double_escaped_fields": sorted(set(double_esc_fields)),
                "headings": [{"level": h["level"], "text": h["text"], "region": h["region"]} for h in p.headings],
                "h1": [h["text"] for h in p.headings if h["level"] == 1],
                "jsonld_types": types,
                "jsonld_errors": jsonld_errors,
                "jsonld": jsonld,
                "stylesheets": stylesheets,
                "preloads": preloads,
                "preconnects": preconnects,
                "scripts": [{k: v for k, v in s.items()} for s in p.scripts],
                "inline_style_attrs": p.inline_style_attrs,
                "style_block_chars": p.styles_len,
                "anchors": anchors,
                "images": images,
                "iframes": p.iframes,
                "forms": p.forms,
                "buttons": [{"text": b["text"] or b["aria_label"], "type": b["type"], "id": b["id"],
                             "class": b["class"], "region": b["region"], "in_form": b["in_form"],
                             "data": b["data"]} for b in p.buttons],
                "words_main": len(re.findall(r"\w+", main_text)),
                "words_all": len(re.findall(r"\w+", all_text)),
                "main_text_hash": hashlib.sha1(main_text.encode()).hexdigest()[:12],
                "_main_text": main_text,
                "ids": sorted(p.ids),
            }

    routes = set(pages)

    # ---- sitemap ------------------------------------------------------
    sitemap = []
    sm_path = os.path.join(root, "sitemap.xml")
    if os.path.isfile(sm_path):
        try:
            tree = ET.parse(sm_path)
            ns = {"s": "http://www.sitemaps.org/schemas/sitemap/0.9"}
            for u in tree.getroot().findall("s:url", ns):
                loc = (u.findtext("s:loc", default="", namespaces=ns) or "").strip()
                sitemap.append({
                    "loc": loc,
                    "lastmod": u.findtext("s:lastmod", default="", namespaces=ns),
                    "changefreq": u.findtext("s:changefreq", default="", namespaces=ns),
                    "priority": u.findtext("s:priority", default="", namespaces=ns),
                })
        except Exception as e:  # noqa: BLE001
            print("sitemap parse error", e, file=sys.stderr)
    sm_routes = {}
    for s in sitemap:
        u = urlparse(s["loc"])
        path = u.path or "/"
        if len(path) > 1 and path.endswith("/"):
            path = path[:-1]
        sm_routes[path] = s

    # ---- link graph ---------------------------------------------------
    inbound = {r: {"content": set(), "chrome": set()} for r in routes}
    broken_links, broken_assets, fragment_misses = [], [], []
    for r, pg in pages.items():
        for a in pg["anchors"]:
            if a["kind"] == "internal":
                target = a["value"]
                if target in routes:
                    if target != r:
                        bucket = "content" if a["region"] in ("main", "other") else "chrome"
                        inbound[target][bucket].add(r)
                else:
                    as_file = os.path.join(root, target.lstrip("/"))
                    if not (os.path.isfile(as_file) or os.path.isdir(as_file)):
                        broken_links.append({"from": r, "href": a["href"], "resolved": target, "text": a["text"], "region": a["region"]})
            elif a["kind"] == "asset":
                if not os.path.isfile(os.path.join(root, a["value"].lstrip("/"))):
                    broken_assets.append({"from": r, "href": a["href"]})
            elif a["kind"] == "fragment":
                frag = a["value"][1:]
                if frag and frag not in pg["ids"] and frag != "top":
                    fragment_misses.append({"from": r, "href": a["value"], "text": a["text"]})
        for im in pg["images"]:
            if im.get("kind") == "asset" and not im.get("exists"):
                broken_assets.append({"from": r, "href": im["src"]})
        for s in pg["scripts"]:
            if s["src"] and s["src"].startswith("/"):
                if not os.path.isfile(os.path.join(root, s["src"].split("?")[0].lstrip("/"))):
                    broken_assets.append({"from": r, "href": s["src"]})
        for href in pg["stylesheets"]:
            if href.startswith("/") and not os.path.isfile(os.path.join(root, href.split("?")[0].lstrip("/"))):
                broken_assets.append({"from": r, "href": href})

    for r, pg in pages.items():
        pg["inbound_content"] = sorted(inbound[r]["content"])
        pg["inbound_chrome_count"] = len(inbound[r]["chrome"])
        pg["inbound_content_count"] = len(inbound[r]["content"])
        pg["in_sitemap"] = r in sm_routes
        pg["is_redirect_stub"] = bool(pg["meta_refresh"])
        canon = pg["canonical"][0] if pg["canonical"] else ""
        pg["canonical_self"] = (canon.rstrip("/") == (ORIGIN + r).rstrip("/")) if canon else False

    def dupes(key):
        groups = {}
        for r, pg in pages.items():
            if pg["is_redirect_stub"]:
                continue
            v = pg[key] if key != "h1" else " | ".join(pg["h1"])
            if v:
                groups.setdefault(v, []).append(r)
        return {k: sorted(v) for k, v in groups.items() if len(v) > 1}

    # ---- near-duplicate bodies ---------------------------------------
    sh = {r: shingles(pg["_main_text"]) for r, pg in pages.items()
          if not pg["is_redirect_stub"] and pg["words_main"] >= 80}
    near = []
    keys = sorted(sh)
    for i, a in enumerate(keys):
        for b in keys[i + 1:]:
            A, B = sh[a], sh[b]
            if not A or not B:
                continue
            inter = len(A & B)
            if inter == 0:
                continue
            j = inter / len(A | B)
            if j >= 0.5:
                near.append({"a": a, "b": b, "jaccard": round(j, 3),
                             "words_a": pages[a]["words_main"], "words_b": pages[b]["words_main"]})
    near.sort(key=lambda x: -x["jaccard"])

    # ---- assets -------------------------------------------------------
    assets = []
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in (".git", "verify")]
        for fn in filenames:
            if fn.endswith(".html"):
                continue
            full = os.path.join(dirpath, fn)
            rel = "/" + os.path.relpath(full, root).replace(os.sep, "/")
            rec = {"path": rel, "bytes": os.path.getsize(full)}
            if re.search(r"\.(png|jpe?g|gif|webp)$", fn, re.I):
                dim = image_size(full)
                if dim:
                    rec["w"], rec["h"] = dim
            assets.append(rec)
    assets.sort(key=lambda x: -x["bytes"])
    used_assets = set()
    for pg in pages.values():
        for im in pg["images"]:
            if im.get("local"):
                used_assets.add(im["local"])
        for s in pg["scripts"]:
            if s["src"].startswith("/"):
                used_assets.add(s["src"].split("?")[0])
        for href in pg["stylesheets"]:
            if href.startswith("/"):
                used_assets.add(href.split("?")[0])
    css_text = ""
    for a in assets:
        if a["path"].endswith(".css"):
            css_text += open(os.path.join(root, a["path"].lstrip("/")), encoding="utf-8", errors="replace").read()
    for m in re.finditer(r"url\((['\"]?)([^)'\"]+)\1\)", css_text):
        used_assets.add(m.group(2) if m.group(2).startswith("/") else "/assets/css/" + m.group(2))

    summary = {
        "origin": ORIGIN,
        "html_files": len(pages),
        "redirect_stubs": sorted(r for r, p in pages.items() if p["is_redirect_stub"]),
        "indexable_pages": len([1 for p in pages.values() if not p["is_redirect_stub"]]),
        "sitemap_urls": len(sitemap),
        "sitemap_not_on_disk": sorted(r for r in sm_routes if r not in routes),
        "pages_not_in_sitemap": sorted(r for r, p in pages.items() if not p["in_sitemap"] and not p["is_redirect_stub"]),
        "missing_title": sorted(r for r, p in pages.items() if not p["title"] and not p["is_redirect_stub"]),
        "missing_description": sorted(r for r, p in pages.items() if not p["description"] and not p["is_redirect_stub"]),
        "missing_canonical": sorted(r for r, p in pages.items() if not p["canonical"] and not p["is_redirect_stub"]),
        "canonical_not_self": sorted(r for r, p in pages.items() if p["canonical"] and not p["canonical_self"] and not p["is_redirect_stub"]),
        "noindex": sorted(r for r, p in pages.items() if p["robots"] and "noindex" in p["robots"].lower()),
        "no_h1": sorted(r for r, p in pages.items() if not p["h1"] and not p["is_redirect_stub"]),
        "multiple_h1": sorted(r for r, p in pages.items() if len(p["h1"]) > 1),
        "title_too_long_gt60": sorted(r for r, p in pages.items() if p["title_len"] > 60 and not p["is_redirect_stub"]),
        "title_short_lt30": sorted(r for r, p in pages.items() if 0 < p["title_len"] < 30 and not p["is_redirect_stub"]),
        "description_too_long_gt160": sorted(r for r, p in pages.items() if p["description_len"] > 160),
        "description_short_lt70": sorted(r for r, p in pages.items() if 0 < p["description_len"] < 70 and not p["is_redirect_stub"]),
        "duplicate_titles": dupes("title"),
        "duplicate_descriptions": dupes("description"),
        "duplicate_h1": dupes("h1"),
        "double_escaped_meta": sorted(r for r, p in pages.items() if p["double_escaped_fields"]),
        "jsonld_errors": {r: p["jsonld_errors"] for r, p in pages.items() if p["jsonld_errors"]},
        "pages_without_jsonld": sorted(r for r, p in pages.items() if not p["jsonld_types"] and not p["is_redirect_stub"]),
        "orphans_no_inbound_at_all": sorted(r for r, p in pages.items() if not p["is_redirect_stub"] and r != "/" and p["inbound_content_count"] == 0 and p["inbound_chrome_count"] == 0),
        "only_chrome_inbound": sorted(r for r, p in pages.items() if not p["is_redirect_stub"] and r != "/" and p["inbound_content_count"] == 0 and p["inbound_chrome_count"] > 0),
        "broken_internal_links": broken_links,
        "broken_assets": broken_assets,
        "fragment_misses": fragment_misses,
        "near_duplicates_ge_0_5": near,
        "images_missing_alt": sum(1 for p in pages.values() for im in p["images"] if im["alt"] is None),
        "images_empty_alt": sum(1 for p in pages.values() for im in p["images"] if im["alt"] == ""),
        "images_without_dimensions": sum(1 for p in pages.values() for im in p["images"] if not (im["width"] and im["height"])),
        "images_total": sum(len(p["images"]) for p in pages.values()),
        "assets": assets,
        "unused_assets": sorted(a["path"] for a in assets if a["path"] not in used_assets and re.search(r"\.(png|jpe?g|gif|webp|svg|js|css)$", a["path"])),
        "low_word_pages_lt200": sorted(((r, p["words_main"]) for r, p in pages.items() if not p["is_redirect_stub"] and p["words_main"] < 200), key=lambda x: x[1]),
    }

    slim = {}
    for r, pg in pages.items():
        d = dict(pg)
        d.pop("_main_text")
        slim[r] = d
    with open(os.path.join(out_dir, "inventory.json"), "w", encoding="utf-8") as f:
        json.dump({"summary": summary, "sitemap": sitemap, "pages": slim}, f, indent=1, ensure_ascii=False)
    with open(os.path.join(out_dir, "main_text.json"), "w", encoding="utf-8") as f:
        json.dump({r: pg["_main_text"] for r, pg in pages.items()}, f, ensure_ascii=False)

    # ---- markdown -----------------------------------------------------
    L = []
    L.append("# MavensFLY public website — static inventory\n")
    L.append(f"Source: MavensflyHTML checkout. {len(pages)} HTML files, "
             f"{summary['indexable_pages']} real pages, {len(summary['redirect_stubs'])} redirect stubs, "
             f"{len(sitemap)} sitemap URLs.\n")
    L.append("Generated by `tool/enterprise_audit/site_inventory.py`. Facts only.\n")
    L.append("## Every page\n")
    L.append("| URL | Title (len) | Desc len | H1 | Words | Sitemap | Inbound content / chrome | JSON-LD | Forms | Imgs |")
    L.append("|---|---|---|---|---|---|---|---|---|---|")
    for r in sorted(pages):
        p = pages[r]
        if p["is_redirect_stub"]:
            L.append(f"| `{r}` | *redirect stub: {p['meta_refresh']}* | | | | {'yes' if p['in_sitemap'] else 'no'} | | | | |")
            continue
        types = ", ".join(sorted(set(p["jsonld_types"]))) or "none"
        h1 = (p["h1"][0] if p["h1"] else "**none**")
        if len(p["h1"]) > 1:
            h1 += f" (+{len(p['h1']) - 1} more)"
        L.append(f"| `{r}` | {p['title']} ({p['title_len']}) | {p['description_len']} | {h1} | {p['words_main']} | "
                 f"{'yes' if p['in_sitemap'] else '**no**'} | {p['inbound_content_count']} / {p['inbound_chrome_count']} | {types} | "
                 f"{len(p['forms'])} | {len(p['images'])} |")
    L.append("")

    def section(title, items, fmt=lambda x: f"- `{x}`"):
        L.append(f"## {title} ({len(items)})\n")
        if not items:
            L.append("None.\n")
            return
        for it in items:
            L.append(fmt(it))
        L.append("")

    section("Redirect stubs (meta refresh files)", summary["redirect_stubs"])
    section("Sitemap URLs with no file on disk", summary["sitemap_not_on_disk"])
    section("Real pages missing from the sitemap", summary["pages_not_in_sitemap"])
    section("Pages with a noindex robots meta", summary["noindex"])
    section("Missing title", summary["missing_title"])
    section("Missing meta description", summary["missing_description"])
    section("Missing canonical", summary["missing_canonical"])
    section("Canonical does not point to the page itself", summary["canonical_not_self"],
            lambda r: f"- `{r}` > canonical `{pages[r]['canonical'][0]}`")
    section("No H1", summary["no_h1"])
    section("More than one H1", summary["multiple_h1"],
            lambda r: f"- `{r}`: " + " | ".join(pages[r]["h1"]))
    section("Title longer than 60 characters", summary["title_too_long_gt60"],
            lambda r: f"- `{r}` ({pages[r]['title_len']}): {pages[r]['title']}")
    section("Description longer than 160 characters", summary["description_too_long_gt160"],
            lambda r: f"- `{r}` ({pages[r]['description_len']})")
    section("Description shorter than 70 characters", summary["description_short_lt70"],
            lambda r: f"- `{r}` ({pages[r]['description_len']}): {pages[r]['description']}")
    L.append(f"## Duplicate titles ({len(summary['duplicate_titles'])} groups)\n")
    for t, rs in summary["duplicate_titles"].items():
        L.append(f"- \"{t}\": " + ", ".join(f"`{r}`" for r in rs))
    L.append("")
    L.append(f"## Duplicate descriptions ({len(summary['duplicate_descriptions'])} groups)\n")
    for t, rs in summary["duplicate_descriptions"].items():
        L.append(f"- \"{t[:90]}\": " + ", ".join(f"`{r}`" for r in rs))
    L.append("")
    L.append(f"## Duplicate H1 ({len(summary['duplicate_h1'])} groups)\n")
    for t, rs in summary["duplicate_h1"].items():
        L.append(f"- \"{t[:90]}\": " + ", ".join(f"`{r}`" for r in rs))
    L.append("")
    section("Pages whose meta tags contain double-escaped entities (e.g. `&amp;amp;`)", summary["double_escaped_meta"],
            lambda r: f"- `{r}`: " + ", ".join(pages[r]["double_escaped_fields"]))
    section("Pages with no structured data", summary["pages_without_jsonld"])
    section("Orphans: no inbound internal link at all", summary["orphans_no_inbound_at_all"])
    section("Linked only from header/footer (never from page content)", summary["only_chrome_inbound"])
    section("Broken internal links", summary["broken_internal_links"],
            lambda b: f"- on `{b['from']}` ({b['region']}): `{b['href']}` > `{b['resolved']}` (\"{b['text'][:50]}\")")
    section("Broken asset references", summary["broken_assets"],
            lambda b: f"- on `{b['from']}`: `{b['href']}`")
    section("In-page #links whose target id does not exist", summary["fragment_misses"],
            lambda b: f"- on `{b['from']}`: `{b['href']}` (\"{b['text'][:50]}\")")
    section("Near-duplicate page bodies (Jaccard >= 0.5 on 5-word shingles of main text)", summary["near_duplicates_ge_0_5"],
            lambda n: f"- {n['jaccard']:.3f}  `{n['a']}` ({n['words_a']} w) vs `{n['b']}` ({n['words_b']} w)")
    section("Thin pages (fewer than 200 words in main)", summary["low_word_pages_lt200"],
            lambda x: f"- `{x[0]}`: {x[1]} words")
    L.append("## Images\n")
    L.append(f"- total `<img>`: {summary['images_total']}; missing alt attribute: {summary['images_missing_alt']}; "
             f"empty alt: {summary['images_empty_alt']}; without width+height: {summary['images_without_dimensions']}\n")
    L.append("## Assets by size\n")
    L.append("| File | Bytes | Pixels |")
    L.append("|---|---|---|")
    for a in assets[:60]:
        L.append(f"| `{a['path']}` | {a['bytes']:,} | {a.get('w', '')}{'x' if a.get('w') else ''}{a.get('h', '')} |")
    L.append("")
    section("Asset files no page or stylesheet references", summary["unused_assets"])
    with open(os.path.join(out_dir, "INVENTORY.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(L) + "\n")
    print(f"pages={len(pages)} real={summary['indexable_pages']} sitemap={len(sitemap)} "
          f"broken_links={len(broken_links)} broken_assets={len(broken_assets)} "
          f"near_dupes={len(near)} orphans={len(summary['orphans_no_inbound_at_all'])}")


if __name__ == "__main__":
    main()
