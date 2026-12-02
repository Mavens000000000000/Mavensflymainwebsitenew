#!/usr/bin/env python3
"""Check a specialist's audit data file (docs/enterprise-audit/agents/NN-*.json).

Checks the shape every specialist must follow, and checks every quotation
against the real file it cites, so an invented citation cannot pass.

Usage:
  python3 tool/enterprise_audit/validate_issues.py <file.json> [more.json ...]

Roots a quote may cite (the "root" field):
  site      the public website checkout   (/home/user/mavensflyhtml)
  console   this repository               (admin console, server, rules)
  evidence  docs/enterprise-audit/evidence
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
ROOTS = {
    "site": os.environ.get("MF_SITE_ROOT", "/home/user/mavensflyhtml"),
    "console": REPO,
    "evidence": os.path.join(REPO, "docs", "enterprise-audit", "evidence"),
}

SEVERITY = {"Critical", "High", "Medium", "Low", "Enhancement"}
STATUS = {"verified", "recommendation", "opportunity", "needs-owner-data"}
EFFORT = {"S", "M", "L", "XL"}
APPROVAL = {"none", "owner-visual", "owner-content", "owner-account", "owner-decision"}
CHANGE = {"technical", "content", "visual", "external-account", "process"}
FIX_REPO = {"MavensflyHTML", "Mavensflymainwebsitenew", "Cloudflare", "Coolify", "Google", "Firebase", "Other", "None"}

TOP = ["agent", "agent_name", "summary", "scope_covered", "not_covered", "strengths", "issues", "owner_questions"]
ISSUE = ["id", "title", "affected", "evidence", "quotes", "current", "why", "solution", "severity", "status",
         "business_benefit", "technical_benefit", "effort", "approval", "change_type", "fix_repo"]


def norm(s):
    return re.sub(r"\s+", " ", s or "").strip()


def check_quote(q, where, errors, cites):
    if not isinstance(q, dict) or not all(k in q for k in ("root", "file", "line", "text")):
        errors.append(f"{where}: quote must have root, file, line, text")
        return
    root = ROOTS.get(q["root"])
    if not root:
        errors.append(f"{where}: unknown quote root {q['root']!r} (use site, console or evidence)")
        return
    p = os.path.join(root, q["file"])
    if not os.path.isfile(p):
        errors.append(f"{where}: quoted file does not exist: {q['root']}:{q['file']}")
        return
    try:
        lines = open(p, encoding="utf-8", errors="replace").read().split("\n")
    except Exception as e:  # noqa: BLE001
        errors.append(f"{where}: cannot read {q['file']}: {e}")
        return
    try:
        ln = int(q["line"])
    except Exception:  # noqa: BLE001
        errors.append(f"{where}: line must be a number")
        return
    if ln < 1 or ln > len(lines):
        errors.append(f"{where}: line {ln} is outside {q['file']} ({len(lines)} lines)")
        return
    want = norm(q["text"])
    if len(want) < 8:
        errors.append(f"{where}: quote text too short to check ({want!r})")
        return
    lo, hi = max(0, ln - 1 - 40), min(len(lines), ln + 40)
    window = norm(" ".join(lines[lo:hi]))
    if want not in window:
        # minified single-line files: search the cited line itself fully
        if want not in norm(lines[ln - 1]):
            cites.append(f"{where}: text not found near {q['root']}:{q['file']}:{ln} -> {want[:90]!r}")


def validate(path):
    errors, cites = [], []
    try:
        d = json.load(open(path, encoding="utf-8"))
    except Exception as e:  # noqa: BLE001
        return [f"not valid JSON: {e}"], []
    for k in TOP:
        if k not in d:
            errors.append(f"missing top-level key {k!r}")
    agent = str(d.get("agent", ""))
    if not re.fullmatch(r"\d{2}|QC|C\d{2}", agent):
        errors.append("agent must be a two-digit number like '07'")
    for k in ("scope_covered", "not_covered", "strengths", "issues", "owner_questions"):
        if k in d and not isinstance(d[k], list):
            errors.append(f"{k} must be a list")
    for i, s in enumerate(d.get("strengths", []) if isinstance(d.get("strengths"), list) else []):
        if not isinstance(s, dict) or not s.get("what") or not s.get("evidence"):
            errors.append(f"strengths[{i}] needs 'what' and 'evidence'")
    seen = set()
    issues = d.get("issues", []) if isinstance(d.get("issues"), list) else []
    for i, it in enumerate(issues):
        w = f"issues[{i}]"
        if not isinstance(it, dict):
            errors.append(f"{w}: not an object")
            continue
        iid = str(it.get("id", ""))
        w = iid or w
        for k in ISSUE:
            if k not in it:
                errors.append(f"{w}: missing {k!r}")
        if not re.fullmatch(rf"A{re.escape(agent)}-\d{{2}}", iid):
            errors.append(f"{w}: id must look like A{agent}-01")
        if iid in seen:
            errors.append(f"{w}: duplicate id")
        seen.add(iid)
        if it.get("severity") not in SEVERITY:
            errors.append(f"{w}: severity must be one of {sorted(SEVERITY)}")
        if it.get("status") not in STATUS:
            errors.append(f"{w}: status must be one of {sorted(STATUS)}")
        if it.get("effort") not in EFFORT:
            errors.append(f"{w}: effort must be one of {sorted(EFFORT)}")
        if it.get("approval") not in APPROVAL:
            errors.append(f"{w}: approval must be one of {sorted(APPROVAL)}")
        if it.get("change_type") not in CHANGE:
            errors.append(f"{w}: change_type must be one of {sorted(CHANGE)}")
        if it.get("fix_repo") not in FIX_REPO:
            errors.append(f"{w}: fix_repo must be one of {sorted(FIX_REPO)}")
        for k in ("title", "affected", "evidence", "current", "why", "solution", "business_benefit", "technical_benefit"):
            v = it.get(k)
            if not isinstance(v, str) or len(v.strip()) < (3 if k == "affected" else 12):
                errors.append(f"{w}: {k} is empty or too short")
        if isinstance(it.get("title"), str) and len(it["title"]) > 140:
            errors.append(f"{w}: title longer than 140 characters")
        qs = it.get("quotes", [])
        if not isinstance(qs, list):
            errors.append(f"{w}: quotes must be a list")
            qs = []
        for j, q in enumerate(qs):
            check_quote(q, f"{w} quote {j + 1}", errors, cites)
        if it.get("status") == "verified" and not qs and not re.search(r"https?://|\$ |curl |evidence/|live\.json|sweep\.json|inventory\.json|lighthouse", it.get("evidence", "")):
            errors.append(f"{w}: a 'verified' issue needs at least one quote, or evidence naming the command/URL/evidence file that shows it")
        if it.get("status") == "verified" and it.get("change_type") == "visual" and it.get("approval") == "none":
            errors.append(f"{w}: a visual change always needs owner approval (approval cannot be 'none')")
    return errors, cites


VERDICTS = {"confirmed", "corrected", "reclassified", "refuted"}


def check_issue_list(agent, issues, errors, cites):
    """Run the issue checks over a list by wrapping it in a minimal document."""
    import tempfile
    doc = {"agent": agent, "agent_name": "x", "summary": "x", "scope_covered": [], "not_covered": [],
           "strengths": [], "owner_questions": [], "issues": issues}
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as f:
        json.dump(doc, f)
        tmp = f.name
    e, c = validate(tmp)
    os.unlink(tmp)
    errors.extend(e)
    cites.extend(c)


def validate_verify(path):
    errors, cites = [], []
    try:
        d = json.load(open(path, encoding="utf-8"))
    except Exception as e:  # noqa: BLE001
        return [f"not valid JSON: {e}"], []
    for k in ("agent", "verdicts", "added_issues", "overall"):
        if k not in d:
            errors.append(f"missing top-level key {k!r}")
    src = path.replace(".verify.json", ".json")
    if not os.path.isfile(src):
        return errors + [f"specialist data file not found: {src}"], cites
    orig = json.load(open(src, encoding="utf-8"))
    want = [it.get("id") for it in orig.get("issues", [])]
    got = {}
    for i, v in enumerate(d.get("verdicts", []) if isinstance(d.get("verdicts"), list) else []):
        w = str(v.get("id", f"verdicts[{i}]")) if isinstance(v, dict) else f"verdicts[{i}]"
        if not isinstance(v, dict):
            errors.append(f"{w}: not an object")
            continue
        if v.get("id") in got:
            errors.append(f"{w}: more than one verdict for this id")
        got[v.get("id")] = v
        if v.get("id") not in want:
            errors.append(f"{w}: no such issue id in the specialist's file")
        if v.get("verdict") not in VERDICTS:
            errors.append(f"{w}: verdict must be one of {sorted(VERDICTS)}")
        if not isinstance(v.get("note"), str) or len(v["note"].strip()) < 20:
            errors.append(f"{w}: note must say what you checked and found")
        if v.get("final_severity") not in SEVERITY:
            errors.append(f"{w}: final_severity must be one of {sorted(SEVERITY)}")
        if v.get("final_status") not in STATUS:
            errors.append(f"{w}: final_status must be one of {sorted(STATUS)}")
        if v.get("final_approval") not in APPROVAL:
            errors.append(f"{w}: final_approval must be one of {sorted(APPROVAL)}")
        cor = v.get("corrections", {})
        if not isinstance(cor, dict):
            errors.append(f"{w}: corrections must be an object")
        else:
            for k in cor:
                if k not in ISSUE:
                    errors.append(f"{w}: corrections has unknown field {k!r}")
        if v.get("verdict") == "corrected" and not cor:
            errors.append(f"{w}: a 'corrected' verdict must give the corrected text in corrections")
    for iid in want:
        if iid not in got:
            errors.append(f"{iid}: no verdict given")
    added = d.get("added_issues", [])
    if not isinstance(added, list):
        errors.append("added_issues must be a list")
    elif added:
        for it in added:
            if isinstance(it, dict) and not re.fullmatch(rf"A{re.escape(str(d.get('agent', '')))}-9\d", str(it.get("id", ""))):
                errors.append(f"{it.get('id')}: added issue ids must be A{d.get('agent')}-91, -92, ...")
        check_issue_list(str(d.get("agent", "")), added, errors, cites)
    if not isinstance(d.get("overall"), str) or len(d.get("overall", "").strip()) < 40:
        errors.append("overall must be a few sentences")
    return errors, cites


def main():
    args = sys.argv[1:]
    verify = "--verify" in args
    args = [a for a in args if a != "--verify"]
    bad = 0
    for path in args:
        is_verify = verify or path.endswith(".verify.json")
        errors, cites = (validate_verify if is_verify else validate)(path)
        name = os.path.basename(path)
        for e in errors:
            print(f"ERROR {name}: {e}")
        for c in cites:
            print(f"CITATION {name}: {c}")
        if errors or cites:
            bad += 1
            continue
        d = json.load(open(path, encoding="utf-8"))
        if is_verify:
            tally = {}
            for v in d["verdicts"]:
                tally[v["verdict"]] = tally.get(v["verdict"], 0) + 1
            print(f"OK {name}: {len(d['verdicts'])} verdicts {tally}, {len(d['added_issues'])} added")
        else:
            sev = {}
            for it in d["issues"]:
                sev[it["severity"]] = sev.get(it["severity"], 0) + 1
            print(f"OK {name}: {len(d['issues'])} issues {sev}, {len(d['strengths'])} strengths")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
