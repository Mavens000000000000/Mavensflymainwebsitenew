#!/usr/bin/env python3
"""Chief Auditor, step 1: fold every specialist's issues and every skeptic's
verdicts into one raw register.

- A refuted issue is removed and kept in rejected.json with the reason.
- A corrected issue takes the skeptic's corrected text.
- Every issue takes the skeptic's final severity, status and approval.
- Issues the skeptic added are included, marked as such.

Nothing is rewritten by hand here; this step is mechanical so it can be re-run.

Usage: python3 tool/enterprise_audit/merge_register.py
"""
import glob
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
BASE = os.path.abspath(os.path.join(HERE, "..", "..", "docs", "enterprise-audit"))
AG = os.path.join(BASE, "agents")
OUT = os.environ.get("MF_AUDIT_REG") or os.path.join(BASE, "register")   # override only for dry runs
SEV = ["Critical", "High", "Medium", "Low", "Enhancement"]


def main():
    os.makedirs(OUT, exist_ok=True)
    issues, rejected, agents = [], [], []
    for path in sorted(glob.glob(os.path.join(AG, "*.json"))):
        if path.endswith(".verify.json"):
            continue
        d = json.load(open(path, encoding="utf-8"))
        slug = os.path.basename(path)[:-5]
        vpath = path[:-5] + ".verify.json"
        v = None
        if os.path.isfile(vpath):
            try:
                v = json.load(open(vpath, encoding="utf-8"))
            except ValueError:
                print(f"  (skipping {os.path.basename(vpath)}: not readable yet, a skeptic is still writing it)")
        verdicts = {x["id"]: x for x in (v or {}).get("verdicts", []) if x.get("id") and x.get("verdict") in ("confirmed", "corrected", "reclassified", "refuted")}
        complete = v is not None and all(it["id"] in verdicts for it in d["issues"])
        tally = {"confirmed": 0, "corrected": 0, "reclassified": 0, "refuted": 0, "unverified": 0, "added": 0}
        for it in d["issues"]:
            it = dict(it)
            it["agent"], it["agent_name"], it["agent_slug"] = d["agent"], d["agent_name"], slug
            vd = verdicts.get(it["id"])
            if vd is None:
                it["verdict"], it["verify_note"] = "unverified", ""
                tally["unverified"] += 1
                issues.append(it)
                continue
            tally[vd["verdict"]] += 1
            it["verdict"], it["verify_note"] = vd["verdict"], vd.get("note", "")
            if vd["verdict"] == "refuted":
                rejected.append({"id": it["id"], "agent_name": d["agent_name"], "title": it["title"],
                                 "claimed_severity": it["severity"], "why_rejected": vd.get("note", "")})
                continue
            it["original_severity"], it["original_status"] = it["severity"], it["status"]
            it["severity"] = vd.get("final_severity", it["severity"])
            it["status"] = vd.get("final_status", it["status"])
            it["approval"] = vd.get("final_approval", it["approval"])
            for k, val in (vd.get("corrections") or {}).items():
                if k in it and k not in ("id",):
                    it[k] = val
            issues.append(it)
        # issues a skeptic adds are taken only from a finished re-check, and only when they carry every field the report prints
        NEED = ("id", "title", "affected", "evidence", "current", "why", "solution", "severity", "status", "business_benefit",
                "technical_benefit", "effort", "approval", "change_type", "fix_repo")
        for it in ((v or {}).get("added_issues", []) if complete else []):
            if any(k not in it for k in NEED) or it["severity"] not in SEV:
                print(f"  (skipping an added issue in {os.path.basename(vpath)}: incomplete)")
                continue
            it = dict(it)
            it["agent"], it["agent_name"], it["agent_slug"] = d["agent"], d["agent_name"], slug
            it["verdict"], it["verify_note"] = "added by skeptic", ""
            tally["added"] += 1
            issues.append(it)
        agents.append({"agent": d["agent"], "name": d["agent_name"], "slug": slug, "summary": d.get("summary", ""),
                       "scope_covered": d.get("scope_covered", []), "not_covered": d.get("not_covered", []),
                       "strengths": d.get("strengths", []), "owner_questions": d.get("owner_questions", []),
                       "issues_reported": len(d["issues"]),
                       # a skeptic that was cut off leaves a partial file: its verdicts count, the report is not "re-checked" until all are in
                       "verified_by_skeptic": complete, "tally": tally,
                       "skeptic_overall": (v or {}).get("overall", "")})
    issues.sort(key=lambda i: (SEV.index(i["severity"]) if i["severity"] in SEV else 9, i["id"]))
    json.dump(issues, open(os.path.join(OUT, "raw.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    json.dump(rejected, open(os.path.join(OUT, "rejected.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    json.dump(agents, open(os.path.join(OUT, "agents.json"), "w", encoding="utf-8"), indent=1, ensure_ascii=False)
    with open(os.path.join(OUT, "titles.tsv"), "w", encoding="utf-8") as f:
        for i in issues:
            f.write("\t".join([i["id"], i["severity"], i["status"], i["approval"], i["change_type"], i["fix_repo"],
                               i["effort"], i["title"].replace("\t", " "), i["affected"].replace("\t", " ").replace("\n", " ")[:120]]) + "\n")
    by = {}
    for i in issues:
        by[i["severity"]] = by.get(i["severity"], 0) + 1
    st = {}
    for i in issues:
        st[i["status"]] = st.get(i["status"], 0) + 1
    print(f"agents={len(agents)} accepted={len(issues)} rejected={len(rejected)} severity={by} status={st}")
    for a in agents:
        print(f"  {a['agent']} {a['name'][:38]:38} reported={a['issues_reported']:3} {a['tally']} skeptic={'yes' if a['verified_by_skeptic'] else 'NO'}")


if __name__ == "__main__":
    main()
