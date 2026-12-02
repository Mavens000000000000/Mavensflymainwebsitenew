#!/usr/bin/env python3
"""Live checks of the MavensFLY public site (read-only GET/HEAD requests).

Fetches every route of a MavensflyHTML checkout from the live origin and
records what the server actually returns: status, redirects, headers,
compression, timings, and whether the body equals the file in the repo.
Also probes host variants, duplicate properties, files that should not be
public, and well-known files.

Nothing here writes to the site. Concurrency is kept low on purpose.

Usage:
  python3 tool/enterprise_audit/live_check.py <site_root> <out_dir>
"""
import concurrent.futures as cf
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile

ORIGIN = "https://mavensflytravel.com"
UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36 site-audit"

W = ("%{http_code}|%{size_download}|%{time_namelookup}|%{time_connect}|"
     "%{time_appconnect}|%{time_starttransfer}|%{time_total}|%{http_version}|"
     "%{num_redirects}|%{url_effective}|%{redirect_url}")


def fetch(url, follow=False, encoding="br, gzip", method="GET", ua=UA, keep_body=False):
    with tempfile.TemporaryDirectory() as td:
        hp, bp = os.path.join(td, "h"), os.path.join(td, "b")
        cmd = ["curl", "-sS", "--max-time", "40", "-A", ua, "-D", hp, "-o", bp,
               "-w", W, "-H", f"Accept-Encoding: {encoding}"]
        if follow:
            cmd += ["-L", "--max-redirs", "8"]
        if method == "HEAD":
            cmd += ["-I"]
        cmd.append(url)
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
        except subprocess.TimeoutExpired:
            return {"url": url, "error": "timeout"}
        if out.returncode != 0 and not out.stdout:
            return {"url": url, "error": (out.stderr or "").strip()[:200]}
        parts = out.stdout.split("|")
        rec = {"url": url}
        try:
            rec.update({
                "status": int(parts[0]), "wire_bytes": int(parts[1]),
                "t_connect": float(parts[3]), "t_tls": float(parts[4]),
                "ttfb": float(parts[5]), "t_total": float(parts[6]),
                "http_version": parts[7], "redirects": int(parts[8]),
                "effective_url": parts[9], "redirect_url": parts[10],
            })
        except Exception:  # noqa: BLE001
            rec["error"] = "parse: " + out.stdout[:120]
            return rec
        headers = {}
        chain = []
        try:
            raw = open(hp, encoding="latin-1").read()
            blocks = [b for b in re.split(r"\r?\n\r?\n", raw) if b.strip()]
            for b in blocks:
                lines = b.splitlines()
                h = {}
                for ln in lines[1:]:
                    if ":" in ln:
                        k, v = ln.split(":", 1)
                        k = k.strip().lower()
                        h[k] = (h[k] + ", " + v.strip()) if k in h else v.strip()
                chain.append({"status_line": lines[0].strip(), "location": h.get("location", "")})
                headers = h
        except Exception:  # noqa: BLE001
            pass
        rec["headers"] = headers
        rec["chain"] = chain
        body = b""
        if os.path.exists(bp):
            body = open(bp, "rb").read()
        enc = headers.get("content-encoding", "")
        rec["content_encoding"] = enc
        decoded = body
        try:
            if enc == "br":
                import brotli  # type: ignore
                decoded = brotli.decompress(body)
            elif enc == "gzip":
                import gzip
                decoded = gzip.decompress(body)
        except Exception:  # noqa: BLE001
            decoded = None
        if decoded is None:
            # fall back to curl's own decoder
            try:
                r2 = subprocess.run(["curl", "-sS", "--compressed", "--max-time", "40", "-A", ua, url] + (["-L"] if follow else []),
                                    capture_output=True, timeout=60)
                decoded = r2.stdout
            except Exception:  # noqa: BLE001
                decoded = b""
        rec["decoded_bytes"] = len(decoded)
        rec["sha1"] = hashlib.sha1(decoded).hexdigest()
        if keep_body:
            rec["_body"] = decoded
        return rec


def slim(rec, keys=("server", "content-type", "cache-control", "cf-cache-status", "content-encoding", "last-modified", "etag",
                    "x-robots-tag", "strict-transport-security", "x-content-type-options", "x-frame-options",
                    "content-security-policy", "referrer-policy", "permissions-policy", "alt-svc", "vary", "location",
                    "age", "expires", "link", "cross-origin-opener-policy", "x-powered-by", "via", "nel", "report-to")):
    h = rec.get("headers", {})
    out = {k: v for k, v in rec.items() if k not in ("headers", "_body")}
    out["h"] = {k: (h[k][:300]) for k in keys if k in h}
    out["header_names"] = sorted(h.keys())
    return out


def main():
    root, out_dir = sys.argv[1], sys.argv[2]
    os.makedirs(out_dir, exist_ok=True)
    inv = json.load(open(os.path.join(out_dir, "inventory.json"), encoding="utf-8"))
    pages = inv["pages"]

    # ---- 1. every route --------------------------------------------------
    def check_route(route):
        pg = pages[route]
        url = ORIGIN + route
        r = fetch(url, keep_body=True)
        body = r.pop("_body", b"") if isinstance(r, dict) else b""
        local = open(os.path.join(root, pg["file"]), "rb").read()
        rec = slim(r)
        rec["route"] = route
        rec["repo_bytes"] = len(local)
        rec["matches_repo"] = (hashlib.sha1(local).hexdigest() == r.get("sha1"))
        if not rec["matches_repo"] and body:
            text = body.decode("utf-8", "replace")
            rec["diff_hint"] = {
                "cf_email_protection": "email-protection" in text or "__cf_email__" in text,
                "cf_rocket_loader": "rocket-loader" in text,
                "cf_beacon": "cloudflareinsights" in text,
                "cf_challenge": "challenge-platform" in text,
                "live_title": (re.search(r"<title>(.*?)</title>", text, re.S).group(1).strip()[:120] if re.search(r"<title>(.*?)</title>", text, re.S) else ""),
            }
        return rec

    routes = sorted(pages)
    with cf.ThreadPoolExecutor(max_workers=4) as ex:
        route_results = list(ex.map(check_route, routes))

    # ---- 2. URL variants (sample) ---------------------------------------
    sample = ["/umrah-packages", "/visas", "/contact", "/package/umrah-economy-15",
              "/travel-agency-in-lahore", "/guides", "/hajj-packages", "/about"]
    variants = []
    for r in sample:
        for suffix in ("", "/", "/index.html", "?utm_source=test", "/?x=1"):
            v = slim(fetch(ORIGIN + r + suffix))
            v["variant_of"] = r
            v["suffix"] = suffix
            variants.append(v)
    for u in ("/index.html", "/INDEX.HTML", "/Umrah-Packages", "/umrah-packages/15-days-umrah/", "//umrah-packages"):
        v = slim(fetch(ORIGIN + u))
        v["variant_of"] = "(case / root)"
        v["suffix"] = u
        variants.append(v)

    # ---- 3. host variants ------------------------------------------------
    hosts = []
    for u in ("http://mavensflytravel.com/", "http://mavensflytravel.com/umrah-packages?a=1",
              "https://www.mavensflytravel.com/", "https://www.mavensflytravel.com/umrah-packages?a=1",
              "http://www.mavensflytravel.com/visas"):
        nf = slim(fetch(u))
        fl = slim(fetch(u, follow=True))
        hosts.append({"url": u, "first": nf, "final": fl})

    # ---- 4. not-found behaviour -----------------------------------------
    notfound = []
    for u in ("/this-page-does-not-exist-zz9", "/umrah-packages/no-such-package", "/package/no-such-id",
              "/apply-visa/nowhere", "/assets/nope.jpg", "/wp-login.php", "/.env", "/.git/HEAD", "/.git/config",
              "/nginx.conf", "/Dockerfile", "/.dockerignore", "/README.md", "/_redirects", "/verify/",
              "/assets/", "/assets/js/", "/package.json", "/server-status", "/backup.zip",
              "/assets/js/mf-staging-config.js", "/assets/js/mf-production-config.js", "/assets/js/mf-config.js"):
        v = slim(fetch(ORIGIN + u))
        v["path"] = u
        notfound.append(v)

    # ---- 5. well-known / crawler files ----------------------------------
    wellknown = []
    keep = {}
    for u in ("/robots.txt", "/sitemap.xml", "/llms.txt", "/llms-full.txt", "/ads.txt", "/humans.txt",
              "/.well-known/security.txt", "/security.txt", "/favicon.ico", "/favicon.png", "/manifest.json",
              "/og-image.png", "/apple-touch-icon.png", "/icons/Icon-192.png", "/sitemap_index.xml",
              "/feed", "/rss.xml", "/browserconfig.xml", "/.well-known/assetlinks.json",
              "/.well-known/apple-app-site-association", "/service-worker.js", "/sw.js", "/flutter_service_worker.js"):
        r = fetch(ORIGIN + u, keep_body=True)
        body = r.pop("_body", b"")
        v = slim(r)
        v["path"] = u
        if u in ("/robots.txt", "/sitemap.xml") and body:
            keep[u] = body.decode("utf-8", "replace")
            local = os.path.join(root, u.lstrip("/"))
            if os.path.isfile(local):
                v["matches_repo"] = open(local, "rb").read() == body
        wellknown.append(v)
    if "/robots.txt" in keep:
        open(os.path.join(out_dir, "live-robots.txt"), "w", encoding="utf-8").write(keep["/robots.txt"])

    # ---- 6. assets -------------------------------------------------------
    def check_asset(a):
        r = slim(fetch(ORIGIN + a["path"]))
        r["path"] = a["path"]
        r["repo_bytes"] = a["bytes"]
        return r
    asset_list = [a for a in inv["summary"]["assets"]
                  if re.search(r"\.(css|js|png|jpe?g|webp|svg|ico|json|xml|txt)$", a["path"])
                  and not a["path"].startswith("/.git")]
    with cf.ThreadPoolExecutor(max_workers=4) as ex:
        assets = list(ex.map(check_asset, asset_list))

    # ---- 7. duplicate properties ----------------------------------------
    dup = []
    for host in ("https://admin.mavensflytravel.com", "https://mavensfly.web.app", "https://mavensfly.firebaseapp.com",
                 "https://staging.mavensflytravel.com"):
        for path in ("/", "/umrah-packages", "/visas", "/robots.txt", "/sitemap.xml", "/contact", "/package/umrah-economy-15"):
            r = fetch(host + path, keep_body=True)
            body = r.pop("_body", b"")
            v = slim(r)
            v["host"], v["path"] = host, path
            text = body.decode("utf-8", "replace") if body else ""
            if text and "<html" in text.lower():
                m = re.search(r'<link[^>]+rel="canonical"[^>]*href="([^"]+)"', text) or re.search(r'<link[^>]+href="([^"]+)"[^>]*rel="canonical"', text)
                v["canonical"] = m.group(1) if m else ""
                m = re.search(r'<meta[^>]+name="robots"[^>]*content="([^"]+)"', text)
                v["meta_robots"] = m.group(1) if m else ""
                m = re.search(r"<title>(.*?)</title>", text, re.S)
                v["title"] = m.group(1).strip()[:120] if m else ""
                v["has_gtm"] = "GTM-" in text
                v["is_flutter"] = "flutter" in text.lower()
            elif text and path == "/robots.txt":
                v["robots_head"] = text[:400]
            dup.append(v)

    # ---- 8. bot user agents (does the edge treat crawlers differently?) --
    bots = []
    for name, ua in (("Googlebot", "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)"),
                     ("Bingbot", "Mozilla/5.0 (compatible; bingbot/2.0; +http://www.bing.com/bingbot.htm)"),
                     ("GPTBot", "Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko); compatible; GPTBot/1.2; +https://openai.com/gptbot"),
                     ("ClaudeBot", "Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko; compatible; ClaudeBot/1.0; +claudebot@anthropic.com)"),
                     ("PerplexityBot", "Mozilla/5.0 AppleWebKit/537.36 (KHTML, like Gecko; compatible; PerplexityBot/1.0; +https://perplexity.ai/perplexitybot)"),
                     ("facebookexternalhit", "facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)"),
                     ("WhatsApp", "WhatsApp/2.23.20.0")):
        for path in ("/", "/umrah-packages", "/robots.txt"):
            v = slim(fetch(ORIGIN + path, ua=ua))
            v["bot"], v["path"] = name, path
            bots.append(v)

    out = {"origin": ORIGIN, "routes": route_results, "variants": variants, "hosts": hosts,
           "notfound": notfound, "wellknown": wellknown, "assets": assets, "duplicates": dup, "bots": bots}
    json.dump(out, open(os.path.join(out_dir, "live.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)

    # ---- markdown --------------------------------------------------------
    L = ["# MavensFLY public website — live checks\n",
         f"Origin `{ORIGIN}`. Read-only requests through the audit container. "
         "Timings are from a cloud data centre, not from Pakistan, so use them to compare pages with each other, not as visitor speed.\n",
         "Generated by `tool/enterprise_audit/live_check.py`.\n"]
    ok = [r for r in route_results if r.get("status") == 200]
    L.append(f"## Routes ({len(route_results)})\n")
    L.append(f"- 200 OK: {len(ok)}; other: {len(route_results) - len(ok)}")
    L.append(f"- live body equals repo file: {sum(1 for r in route_results if r.get('matches_repo'))} of {len(route_results)}")
    encs = {}
    for r in route_results:
        encs[r.get("content_encoding", "") or "none"] = encs.get(r.get("content_encoding", "") or "none", 0) + 1
    L.append(f"- content-encoding seen: {encs}")
    ttfbs = sorted(r["ttfb"] for r in route_results if "ttfb" in r)
    if ttfbs:
        L.append(f"- time to first byte from the audit container: median {ttfbs[len(ttfbs)//2]*1000:.0f} ms, slowest {ttfbs[-1]*1000:.0f} ms")
    L.append("")
    L.append("| Route | Status | Redirect to | Encoding | Wire bytes | Decoded | TTFB ms | Cache-Control | CF cache | = repo |")
    L.append("|---|---|---|---|---|---|---|---|---|---|")
    for r in route_results:
        h = r.get("h", {})
        L.append(f"| `{r['route']}` | {r.get('status', r.get('error'))} | {h.get('location', '')} | {r.get('content_encoding', '')} | "
                 f"{r.get('wire_bytes', '')} | {r.get('decoded_bytes', '')} | {r.get('ttfb', 0)*1000:.0f} | {h.get('cache-control', '')} | "
                 f"{h.get('cf-cache-status', '')} | {'yes' if r.get('matches_repo') else 'NO'} |")
    L.append("")
    L.append("## Response headers on the home page\n")
    home = next((r for r in route_results if r["route"] == "/"), None)
    if home:
        L.append("Header names returned: " + ", ".join(f"`{n}`" for n in home.get("header_names", [])) + "\n")
        for k in ("strict-transport-security", "x-content-type-options", "x-frame-options", "content-security-policy",
                  "referrer-policy", "permissions-policy"):
            L.append(f"- `{k}`: {home.get('h', {}).get(k, '**absent**')}")
        L.append("")

    def table(title, rows, cols):
        L.append(f"## {title}\n")
        L.append("| " + " | ".join(c[0] for c in cols) + " |")
        L.append("|" + "---|" * len(cols))
        for r in rows:
            L.append("| " + " | ".join(str(c[1](r)) for c in cols) + " |")
        L.append("")

    table("URL variants of the same page", variants, [
        ("Page", lambda r: f"`{r['variant_of']}`"), ("Variant", lambda r: f"`{r['suffix'] or '(none)'}`"),
        ("Status", lambda r: r.get("status", r.get("error"))), ("Location", lambda r: r.get("h", {}).get("location", "")),
        ("Bytes", lambda r: r.get("decoded_bytes", ""))])
    table("Host and protocol variants", hosts, [
        ("Requested", lambda r: f"`{r['url']}`"), ("First response", lambda r: r["first"].get("status", r["first"].get("error"))),
        ("Location", lambda r: r["first"].get("h", {}).get("location", "")),
        ("Hops", lambda r: r["final"].get("redirects", "")), ("Ends at", lambda r: f"`{r['final'].get('effective_url', '')}`"),
        ("Final status", lambda r: r["final"].get("status", ""))])
    table("Paths that should not exist or should not be public", notfound, [
        ("Path", lambda r: f"`{r['path']}`"), ("Status", lambda r: r.get("status", r.get("error"))),
        ("Type", lambda r: r.get("h", {}).get("content-type", "")), ("Bytes", lambda r: r.get("decoded_bytes", ""))])
    table("Crawler and well-known files", wellknown, [
        ("Path", lambda r: f"`{r['path']}`"), ("Status", lambda r: r.get("status", r.get("error"))),
        ("Type", lambda r: r.get("h", {}).get("content-type", "")), ("Bytes", lambda r: r.get("decoded_bytes", "")),
        ("Cache-Control", lambda r: r.get("h", {}).get("cache-control", "")),
        ("= repo", lambda r: {True: "yes", False: "NO"}.get(r.get("matches_repo"), ""))])
    table("Static assets", sorted(assets, key=lambda a: -a.get("repo_bytes", 0)), [
        ("Path", lambda r: f"`{r['path']}`"), ("Status", lambda r: r.get("status", r.get("error"))),
        ("Repo bytes", lambda r: r.get("repo_bytes", "")), ("Wire bytes", lambda r: r.get("wire_bytes", "")),
        ("Encoding", lambda r: r.get("content_encoding", "")), ("Cache-Control", lambda r: r.get("h", {}).get("cache-control", "")),
        ("CF cache", lambda r: r.get("h", {}).get("cf-cache-status", ""))])
    table("Other hosts serving the public site", dup, [
        ("Host", lambda r: r["host"].replace("https://", "")), ("Path", lambda r: f"`{r['path']}`"),
        ("Status", lambda r: r.get("status", r.get("error"))), ("Location", lambda r: r.get("h", {}).get("location", "")),
        ("Bytes", lambda r: r.get("decoded_bytes", "")), ("Title", lambda r: r.get("title", "")),
        ("Canonical", lambda r: r.get("canonical", "")), ("Meta robots", lambda r: r.get("meta_robots", "")),
        ("X-Robots-Tag", lambda r: r.get("h", {}).get("x-robots-tag", ""))])
    table("What crawlers and link-preview bots receive", bots, [
        ("Bot", lambda r: r["bot"]), ("Path", lambda r: f"`{r['path']}`"),
        ("Status", lambda r: r.get("status", r.get("error"))), ("Bytes", lambda r: r.get("decoded_bytes", "")),
        ("Server", lambda r: r.get("h", {}).get("server", ""))])
    open(os.path.join(out_dir, "LIVE.md"), "w", encoding="utf-8").write("\n".join(L) + "\n")
    print(f"routes={len(route_results)} ok={len(ok)} match_repo={sum(1 for r in route_results if r.get('matches_repo'))} "
          f"assets={len(assets)} dup={len(dup)}")


if __name__ == "__main__":
    main()
