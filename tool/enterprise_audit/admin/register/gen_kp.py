import os
import json, re, sys, subprocess, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
import keep_a, keep_b, keep_c

TOO_GENERAL = {"45", "documents", "sample", "Refresh", "Sheets", "margin", "blob", "toLowerCase", "aging", "PENDING",
               "deferred", "reconciled", "elapsed", "923", "onSaved", "preparedBy", "sheetId", "Duplicate", "Issue voucher",
               "Open quotation", "Load older", "barrierDismissible: false", "soldOut", "Cost price", "openingPkr",
               "Copy link", "Save quotation", "Not saved.", "MFLY-", "wa.me", "On request", "bookings.cancel",
               "accounts.costing", "whatsappEnabled", "MUTED", "dayOf", "Icons.menu", "Could not load", "procurement.manage",
               "Booking Data", "Document Branding", "documentTheme", "-TAX", "Taxes Payable", "Paid Closed",
               "Partially Paid", "tzLabel", "showDatePicker", "Open voucher", "settings/procurement", "sheetToken",
               "_index", "noindex", "Cancel invoice", "Print PDF", "Download PDF", "Autosaved", "needs review",
               "Communications log", "Quick view", "Fare sheet PDF", "Approve entry", "DRAFTS",
               "MF-VCH", "MF-INV", "MF-FILE", "MF-BKG", "MF-REQ", "not configured"}
EXTRA = {"Save gate": ["group('readiness gating'", "quotationReadinessChecks"],
         "'Load older' widens the 300-booking": ["bookingWindowProvider.notifier"],
         "Cost and margin hidden unless": ["it never asks the desk what the booking cost", "canSeeBookingCosts"],
         "Tax split on booking import": ["revenue is the total MINUS the tax"],
         "Staff mobile number normalised": ["checkPhone("],
         "Menu icon at 960": ["find.byIcon(Icons.menu)"],
         "'Connecting' screen retries": ["the lockout still works"],
         "Invoice document actions": ['"Mark paid" on a cancelled invoice', "the amount that would post is the REMAINDER"],
         "Approval flow: entries by users": ["finance approval control", "an ungoverned accounts member still posts approved"],
         "Booking number format": ["does not repeat itself across a run of documents"],
         "Accounts numbering": ["keeps the invoice shape already printed on issued PDFs", "carries the full date, day included"]}
def is_test_file(f):
    b = os.path.basename(f)
    return b.endswith("_test.dart") or b.endswith(".test.mjs") or (f.startswith("tool/build/") and b.startswith("check_"))


SCOPES = ['test', 'tool/rules', 'tool/build']

def grep(pat):
    hits = []
    for sc in SCOPES:
        try:
            r = subprocess.run(['grep', '-rnF', '--include=*.dart', '--include=*.mjs', '--include=*.sh', '--', pat, sc],
                               cwd=ROOT, capture_output=True, text=True)
        except Exception:
            continue
        for line in r.stdout.splitlines():
            f, ln, _ = line.split(':', 2)
            if is_test_file(f): hits.append((f, int(ln)))
    return hits

ALLK = keep_a.K + keep_b.K + keep_c.K
FLOWS = ['Quotation', 'Booking', 'Voucher', 'Procurement', 'Accounts', 'Leads and marketing', 'Catalogue',
         'Staff and settings', 'Shell']
used = {}
for k in ALLK:
    for i in k['src']:
        used.setdefault(i, []).append(k['behaviour'][:40])
missing = sorted(set(range(len(KEEP))) - set(used))
dups = {i: v for i, v in used.items() if len(v) > 1}
print('keep items', len(ALLK), 'missing', missing, 'dups', dups)

out = []
n = 0
for fl in FLOWS:
    for k in [x for x in ALLK if x['flow'] == fl]:
        n += 1
        kid = 'KP-%03d' % n
        where = []
        for i in k['src']:
            w = KEEP[i]['where'].strip()
            if w not in where: where.append(w)
        for w in k['xwhere']:
            if w not in where: where.append(w)
        groups = []
        for i in k['src']:
            g = KEEP[i]['group']
            if g not in groups: groups.append(g)
        tests = []
        pats = list(k['pats'])
        for kk, vv in EXTRA.items():
            if k['behaviour'].startswith(kk): pats += vv
        for p in pats:
            if p in TOO_GENERAL: continue
            if p.startswith('check_') and os.path.exists(os.path.join(ROOT, 'tool/build', p + '.mjs')):
                tests.append({'file': 'tool/build/%s.mjs (build guard)' % p, 'pins': p}); continue
            h = grep(p)
            # prefer real tests over guards, and keep at most two places per pattern
            h.sort(key=lambda t: (0 if t[0].startswith('test/') else 1 if t[0].startswith('tool/rules') else 2, t[0], t[1]))
            files_seen = []
            for f, ln in h:
                if f in [x[0] for x in files_seen]: continue
                files_seen.append((f, ln))
                if len(files_seen) == 2: break
            for f, ln in files_seen:
                tests.append({'file': '%s:%d' % (f, ln), 'pins': p})
        out.append(dict(id=kid, flow=fl, behaviour=k['behaviour'], where=where, why=k['why'],
                        tests=['%s (pins "%s")' % (t['file'], t['pins']) for t in tests] or ['no test'],
                        named_in_request=bool(k['named']), named_as=k['named'] or '',
                        groups=groups, source_count=len(k['src'])))

doc = {"title": "Behaviours the redesign must keep (KP)",
       "generated_from": "docs/admin-redesign/audit/INDEX.json must_keep (404 entries, all groups)",
       "test_search": "grep -rnF over test/, tool/rules/ and tool/build/ for each item's labels, keys and class names; 'no test' when nothing matches",
       "counts": {"source_entries": len(KEEP), "keep_items": len(out),
                  "named_in_request": sum(1 for x in out if x['named_in_request']),
                  "with_no_test": sum(1 for x in out if x['tests'] == ['no test']),
                  "by_flow": {fl: sum(1 for x in out if x['flow'] == fl) for fl in FLOWS}},
       "keep": out}
json.dump(doc, open(AUD + 'KP-keep-list.json', 'w'), indent=2, ensure_ascii=False)
print(doc['counts'])

# ---------- Markdown ----------
L = []
A = L.append
c = doc['counts']
A('# Behaviours the redesign must keep (KP)')
A('')
A('Phase 0 of the staff console redesign. Read-only: nothing here has been changed in the console.')
A('')
A('## What this is')
A('')
A('The auditors listed %d things that work today and must survive the redesign (restyled, never removed). Many were listed by several auditors, so they are merged here into **%d items**, grouped by the job staff are doing. For each: what the behaviour is, where it lives in the code, why it matters to the business, and which automated test or build check pins it today. "no test" means nothing in `test/`, `tool/rules/` or `tool/build/` checks it, so the redesign must take extra care there (or add a test).' % (c['source_entries'], c['keep_items']))
A('')
A('Items per flow: ' + ', '.join('%s %d' % (k, v) for k, v in c['by_flow'].items()) + '. Items with no test: %d.' % c['with_no_test'])
A('')
A('## The eight the request names')
A('')
A('The owner\'s request names six behaviours to keep, plus the PDF themes and the Urdu/English pre-print language gate:')
A('')
for x in out:
    if x['named_in_request']:
        A('- **%s** %s: %s' % (x['id'], x['named_as'], 'pinned by %d test reference(s)' % len(x['tests']) if x['tests'] != ['no test'] else 'no test'))
A('')
A('The list KPI strip and the per-row actions are named for the Quotations list; the same patterns on other lists (Procurement Desk, Booking CRM, Invoices, Leads, Group Tickets, Dashboard) are listed under their flows and should be kept the same way.')
A('')
A('---')
A('')
for fl in FLOWS:
    items = [x for x in out if x['flow'] == fl]
    if not items: continue
    A('## %s (%d)' % (fl, len(items)))
    A('')
    for x in items:
        tag = ' **[named in the request: %s]**' % x['named_as'] if x['named_in_request'] else ''
        A('### %s%s' % (x['id'], tag))
        A('')
        A(x['behaviour'])
        A('')
        A('**Why it matters.** ' + x['why'])
        A('')
        A('**Pinned by.** ' + ('no test' if x['tests'] == ['no test'] else '; '.join('`%s`' % t for t in x['tests'])))
        A('')
        A('<details><summary>Technical: where it lives</summary>')
        A('')
        A('- ' + '; '.join('`%s`' % w for w in x['where']))
        A('- Audit groups: ' + ', '.join(x['groups']) + ' (%d source entries merged)' % x['source_count'])
        A('')
        A('</details>')
        A('')
A('---')
A('')
A('## Items no test pins (%d)' % c['with_no_test'])
A('')
A('These depend on care during the redesign; each is a candidate for a new test before its screen is restyled.')
A('')
for x in out:
    if x['tests'] == ['no test']:
        A('- **%s** (%s) %s' % (x['id'], x['flow'], x['behaviour'][:140].rstrip() + ('…' if len(x['behaviour']) > 140 else '')))
A('')
A('<details><summary>Technical: how the test column was made</summary>')
A('')
A('For each item, its distinctive labels, keys and class names were searched with `grep -rnF` in `test/`, `tool/rules/` and `tool/build/`, counting only real test files (`*_test.dart`, `*.test.mjs`) and the `tool/build/check_*.mjs` build guards. Up to two places per search term are listed, as file:line plus the term found. Terms too general to mean anything (for example "Refresh" or a number prefix used as sample data) were not counted. A listed place shows the term is checked there; it does not prove every part of the item is covered.')
A('')
A('</details>')
open(AUD + 'KP-keep-list.md', 'w').write('\n'.join(L) + '\n')
print('md written', len(L))
