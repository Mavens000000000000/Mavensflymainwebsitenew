#!/usr/bin/env python3
"""Validate one Phase 0 audit data file (docs/admin-redesign/audit/G*.json).

Two kinds of output:

  ERROR    the file does not follow the agreed shape (missing key, bad
           enum, duplicate id, a `where` that names a file that does not
           exist or a line past the end of it). Must be fixed.

  CITATION a quoted label or snippet was not found near the line it
           cites. Either the quote or the line is wrong; open the file
           and correct whichever it is.

Exit status 0 when there are no ERRORs and no CITATIONs, 1 otherwise.

Usage: python3 tool/admin_redesign/validate_audit.py <file.json> [...]
"""
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

ENUMS = {
    "kind": {"section", "tab", "panel", "dialog", "sheet", "menu", "page",
             "banner", "widget"},
    "loading": {"skeleton", "spinner", "blank", "none", "n/a"},
    "empty": {"designed", "plain", "blank", "none", "n/a"},
    "error": {"explained", "generic", "raw", "silent", "none", "n/a"},
    "feedback": {"snackbar", "inline", "dialog", "none", "mixed", "n/a"},
    "confirms_destructive": {"yes", "no", "partial", "n/a"},
    "narrow": {"ok", "risky", "breaks", "unknown"},
    "design_system": {"new", "old", "mixed"},
}
SEVERITY = {"blocker", "major", "minor"}
CATEGORY = {
    "label-jargon", "hierarchy", "consistency", "empty-state",
    "loading-state", "error-state", "feedback", "destructive-confirm",
    "navigation-dead-end", "responsive", "accessibility-contrast",
    "status-clarity", "form-validation", "perceived-performance", "other",
}
BACKEND_KIND = {"gateway", "firestore-write", "firestore-read", "http",
                "auth", "other"}

SCREEN_KEYS = ["id", "name", "kind", "nav_section", "where", "reached_from",
               "permission", "purpose", "primary_action", "loading", "empty",
               "error", "feedback", "confirms_destructive", "narrow",
               "design_system", "redesign"]
PROBLEM_KEYS = ["id", "severity", "category", "screen", "where", "quote",
                "experience", "fix"]

WHERE_RE = re.compile(r"^([A-Za-z0-9_./-]+\.[a-z]+):(\d+)(?:-(\d+))?$")
_lines_cache = {}


def lines_of(path):
    if path not in _lines_cache:
        full = os.path.join(ROOT, path)
        if not os.path.isfile(full):
            _lines_cache[path] = None
        else:
            with open(full, encoding="utf-8", errors="replace") as f:
                _lines_cache[path] = f.read().split("\n")
    return _lines_cache[path]


def check_where(where, label, errors):
    """Return (path, line) or None; record an error when malformed."""
    if not isinstance(where, str) or not where:
        errors.append(f"{label}: empty `where`")
        return None
    m = WHERE_RE.match(where.strip())
    if not m:
        errors.append(f"{label}: `where` is not path:line — {where!r}")
        return None
    path, line = m.group(1), int(m.group(2))
    ls = lines_of(path)
    if ls is None:
        errors.append(f"{label}: file does not exist — {path}")
        return None
    if line < 1 or line > len(ls):
        errors.append(f"{label}: line {line} is past the end of {path} "
                      f"({len(ls)} lines)")
        return None
    return path, line


def norm(s):
    return re.sub(r"\s+", " ", s).strip().lower()


def quote_fragments(quote):
    """Candidate fragments of a quote worth looking for in the source."""
    out = []
    for m in re.finditer(r"'([^']{4,})'|\"([^\"]{4,})\"|`([^`]{4,})`", quote):
        frag = next(g for g in m.groups() if g)
        out.append(frag)
    if not out:
        out.append(quote)
    return [norm(f)[:60] for f in out if norm(f)]


def check_quote(quote, located, label, citations, window=80):
    if not quote or not located:
        return
    path, line = located
    ls = lines_of(path)
    lo, hi = max(0, line - 1 - window), min(len(ls), line + window)
    hay = norm(" ".join(ls[lo:hi]))
    # Dart splits long strings across adjacent literals: 'a ' 'b'.
    hay_joined = re.sub(r"['\"]\s*['\"]", "", hay)
    frags = quote_fragments(quote)
    if not any(f in hay or f in hay_joined for f in frags):
        citations.append(f"{label}: quote not found within {window} lines of "
                         f"{path}:{line} — {quote[:90]!r}")


def validate(path):
    errors, citations = [], []
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
    except Exception as e:  # noqa: BLE001
        return [f"not valid JSON: {e}"], []

    for key in ["group", "title", "files", "screens", "problems",
                "business_flags", "must_keep", "backend", "refuted"]:
        if key not in data:
            errors.append(f"missing top-level key `{key}`")
    if errors:
        return errors, citations
    group = data["group"]

    seen = set()
    screen_ids = set()
    for i, s in enumerate(data["screens"]):
        label = f"screens[{i}] {s.get('id', '?')}"
        for k in SCREEN_KEYS:
            if k not in s:
                errors.append(f"{label}: missing `{k}`")
        sid = s.get("id", "")
        if not re.match(rf"^{re.escape(group)}-S\d+$", sid):
            errors.append(f"{label}: id must look like {group}-S<n>")
        if sid in seen:
            errors.append(f"{label}: duplicate id")
        seen.add(sid)
        screen_ids.add(sid)
        for k, allowed in ENUMS.items():
            if k in s and s[k] not in allowed:
                errors.append(f"{label}: `{k}` is {s[k]!r}; allowed: "
                              f"{sorted(allowed)}")
        check_where(s.get("where"), label, errors)

    for i, p in enumerate(data["problems"]):
        label = f"problems[{i}] {p.get('id', '?')}"
        for k in PROBLEM_KEYS:
            if k not in p:
                errors.append(f"{label}: missing `{k}`")
        pid = p.get("id", "")
        if not re.match(rf"^{re.escape(group)}-P\d+$", pid):
            errors.append(f"{label}: id must look like {group}-P<n>")
        if pid in seen:
            errors.append(f"{label}: duplicate id")
        seen.add(pid)
        if p.get("severity") not in SEVERITY:
            errors.append(f"{label}: severity {p.get('severity')!r}")
        if p.get("category") not in CATEGORY:
            errors.append(f"{label}: category {p.get('category')!r}; "
                          f"allowed: {sorted(CATEGORY)}")
        if p.get("screen") and p["screen"] not in screen_ids:
            errors.append(f"{label}: screen {p['screen']!r} is not in "
                          f"`screens`")
        located = check_where(p.get("where"), label, errors)
        check_quote(p.get("quote", ""), located, label, citations)

    for i, b in enumerate(data["business_flags"]):
        label = f"business_flags[{i}]"
        for k in ["where", "what", "why_odd"]:
            if k not in b:
                errors.append(f"{label}: missing `{k}`")
        check_where(b.get("where"), label, errors)
    for i, b in enumerate(data["must_keep"]):
        label = f"must_keep[{i}]"
        for k in ["behaviour", "where"]:
            if k not in b:
                errors.append(f"{label}: missing `{k}`")
        check_where(b.get("where"), label, errors)
    for i, b in enumerate(data["backend"]):
        label = f"backend[{i}]"
        for k in ["kind", "name", "where"]:
            if k not in b:
                errors.append(f"{label}: missing `{k}`")
        if b.get("kind") not in BACKEND_KIND:
            errors.append(f"{label}: kind {b.get('kind')!r}; allowed: "
                          f"{sorted(BACKEND_KIND)}")
        check_where(b.get("where"), label, errors)
    for i, r in enumerate(data["refuted"]):
        for k in ["id", "why"]:
            if k not in r:
                errors.append(f"refuted[{i}]: missing `{k}`")
    return errors, citations


def main():
    bad = 0
    for path in sys.argv[1:]:
        errors, citations = validate(path)
        name = os.path.basename(path)
        if not errors and not citations:
            try:
                with open(path, encoding="utf-8") as f:
                    d = json.load(f)
                print(f"OK    {name}: {len(d['screens'])} screens, "
                      f"{len(d['problems'])} problems, "
                      f"{len(d['refuted'])} refuted")
            except Exception:  # noqa: BLE001
                print(f"OK    {name}")
            continue
        bad = 1
        for e in errors:
            print(f"ERROR    {name}: {e}")
        for c in citations:
            print(f"CITATION {name}: {c}")
    sys.exit(bad)


if __name__ == "__main__":
    main()
