#!/usr/bin/env python3
"""Read-only check of a release on the live site: every file changed between the base commit and the
release commit, byte for byte against the release commit; the content types of AVIF and WebP
pictures; every page's status; the forwarding addresses in _redirects; the security headers; and
the cache rule for versioned files (this release's version one day, another version no-store).
GET and HEAD only: nothing is clicked or submitted.

Usage: verify_release.py <site_clone> <base_commit> <release_commit> <version> <out_json>
  e.g. verify_release.py /home/user/mavensflyhtml c00bbbf 539b8b9 20261203.4 release4-live-check.json
Used for release 4 on 4 December 2026 (evidence/round2/release4-live-check.json).
"""
import concurrent.futures as cf
import hashlib
import json
import subprocess
import sys

CLONE, BASE, REL, VERSION, OUT = sys.argv[1:6]
ORIGIN = "https://mavensflytravel.com"
UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36 release-check"


def git(*a, binary=False):
    r = subprocess.run(["git", "-C", CLONE, *a], capture_output=True, check=True)
    return r.stdout if binary else r.stdout.decode()


def fetch(url, head=False):
    cmd = ["curl", "-sS", "-m", "30", "--compressed", "-A", UA, "-D", "-", "-o", "-", url]
    if head:
        cmd = ["curl", "-sS", "-m", "30", "-A", UA, "-I", url]
    r = subprocess.run(cmd, capture_output=True)
    raw = r.stdout
    # curl prints every header block it saw (the proxy's 'Connection Established' first, then the
    # server's); take blocks off the front while they start with 'HTTP/', keep the last one
    head_txt, body = "", raw
    while body.startswith(b"HTTP/"):
        sep = body.find(b"\r\n\r\n")
        if sep < 0:
            head_txt, body = body.decode("latin-1"), b""
            break
        head_txt, body = body[:sep].decode("latin-1"), body[sep + 4:]
    lines = head_txt.split("\r\n")
    status = int(lines[0].split()[1]) if lines and len(lines[0].split()) > 1 else 0
    headers = {}
    for ln in lines[1:]:
        if ":" in ln:
            k, v = ln.split(":", 1)
            headers.setdefault(k.strip().lower(), []).append(v.strip())
    return status, headers, body


def url_for(path):
    if path.endswith("index.html"):
        d = path[: -len("index.html")].rstrip("/")
        return ORIGIN + ("/" + d if d else "/")
    if path.endswith((".css", ".js")):
        return f"{ORIGIN}/{path}?v={VERSION}"
    return f"{ORIGIN}/{path}"


def check_file(path):
    want = git("show", f"{REL}:{path}", binary=True)
    res = {"path": path}
    if path == "nginx.conf":
        st, h, b = fetch(ORIGIN + "/nginx.conf")
        res.update(kind="config", status=st, ok=(st == 404))
        return res
    if path == "404.html":
        st, h, b = fetch(ORIGIN + "/this-page-does-not-exist-release-check")
        res.update(kind="not-found", status=st, same=(b == want), ok=(st == 404 and b == want))
        return res
    url = url_for(path)
    st, h, b = fetch(url)
    same = (b == want)
    res.update(url=url, status=st, bytes=len(b), want_bytes=len(want), same=same,
               sha_live=hashlib.sha256(b).hexdigest()[:16], sha_rel=hashlib.sha256(want).hexdigest()[:16],
               content_type=(h.get("content-type") or [""])[0], cache_control=(h.get("cache-control") or [""])[0])
    ok = st == 200 and same
    if path.endswith(".avif"):
        ok = ok and res["content_type"].startswith("image/avif")
    if path.endswith(".webp"):
        ok = ok and res["content_type"].startswith("image/webp")
    res["ok"] = ok
    return res


def main():
    changed = [p for p in git("diff", "--name-only", BASE, REL).split("\n") if p]
    with cf.ThreadPoolExecutor(max_workers=4) as ex:
        files = list(ex.map(check_file, changed))
    # every page of the release answers 200 (all index.html files, not only the changed ones)
    pages = [p for p in git("ls-tree", "-r", "--name-only", REL).split("\n") if p.endswith("index.html")]
    with cf.ThreadPoolExecutor(max_workers=4) as ex:
        statuses = list(ex.map(lambda p: (p, fetch(url_for(p), head=True)[0]), pages))
    bad_pages = [(p, s) for p, s in statuses if s != 200]
    # forwarding addresses
    redirects = {}
    try:
        for line in git("show", f"{REL}:_redirects").splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[0].startswith("/"):
                redirects[parts[0]] = parts[1]
    except subprocess.CalledProcessError:
        pass
    fwd = []
    for src, dst in sorted(redirects.items()):
        st, h, b = fetch(ORIGIN + src, head=True)
        loc = (h.get("location") or [""])[0]
        fwd.append({"from": src, "to": dst, "status": st, "location": loc,
                    "ok": st in (301, 308) and loc.rstrip("/").endswith(dst.rstrip("/"))})
    # headers on the home page
    st, h, b = fetch(ORIGIN + "/", head=True)
    want_headers = ["strict-transport-security", "x-content-type-options", "x-frame-options", "referrer-policy",
                    "permissions-policy", "content-security-policy"]
    sec = {k: len(h.get(k, [])) for k in want_headers}
    # cache rule: own version one day, another version no-store
    own = fetch(f"{ORIGIN}/assets/css/site.css?v={VERSION}", head=True)[1].get("cache-control", [""])[0]
    other = fetch(f"{ORIGIN}/assets/css/site.css?v=release-check-other", head=True)[1].get("cache-control", [""])[0]
    summary = {
        "changed_files": len(files),
        "changed_ok": sum(1 for f in files if f.get("ok")),
        "changed_not_ok": [f for f in files if not f.get("ok")],
        "pages_checked": len(statuses), "pages_not_200": bad_pages,
        "forwarding": fwd, "forwarding_ok": all(x["ok"] for x in fwd) if fwd else None,
        "security_headers_count": sec,
        "cache_own_version": own, "cache_other_version": other,
    }
    json.dump({"summary": summary, "files": files}, open(OUT, "w"), indent=1)
    print(json.dumps(summary, indent=1)[:6000])


if __name__ == "__main__":
    main()
