import json, re, sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
import flags_money, flags_perm, flags_status, flags_rest

SECS = [('money', 'Money and numbering'), ('perm', 'Permissions and data loss'),
        ('status', 'Statuses'), ('rest', 'Everything else')]
ALL = flags_money.F + flags_perm.F + flags_status.F + flags_rest.F
PIDS = {p['id'] for p in PROBS}
SEV = {p['id']: p['severity'] for p in PROBS}

def norm_where(w):
    w = w.strip()
    return w

KEYS = {}
DROP = {'Vouchers cannot be edited':['G10-P7'],'Expenses are always paid':['G10-P14'],"'Follow-ups due' means":['G02-P46'],'The AI model is a free':['G14-P33'],
 'The supplier form says':['G06-P58'],'Supplier priority':['G06-P58'],'Small booking rules':['G08-P4','G08-P5'],'Two staff editing one booking':['G08-P4'],
 'Negative balances are shown':['G11-P31'],'Prices, words and settings saved':['G14-P23'],'Dashboard tiles whose words':['G02-P13'],'Who sees company-wide':['G02-P10','G02-P11'],
 'Totals count only the newest':['G02-P10','G02-P11'],'Opening balances and account':['G10-P24'],'Bank reconciliation lists only':['G11-P5'],'Supplier messaging credentials':['G07-P25']}
USED_DROP=set()
out = []
n = 0
for sec, _ in SECS:
    for f in [x for x in ALL if x['sec'] == sec]:
        n += 1
        fid = 'BF-%02d' % n
        if f.get('key'): KEYS[f['key']] = fid
        where = []
        for i in f['src']:
            w = norm_where(FLAGS[i]['where'])
            if w not in where: where.append(w)
        for w in f.get('xwhere', []):
            if w not in where: where.append(w)
        groups = []
        for i in f['src']:
            g = FLAGS[i]['group']
            if g not in groups: groups.append(g)
        rel = related_for_flags(f['src'], win=10)
        for k,v in DROP.items():
            if f['title'].startswith(k):
                USED_DROP.add(k); rel=[r for r in rel if r not in v]
        for r in f.get('xrel', []):
            if r not in rel: rel.append(r)
        for r in rel:
            m = re.match(r'(G\d\d)-P', r)
            if m and m.group(1) not in groups: groups.append(m.group(1))
        probs = [r for r in rel if r in PIDS]
        others = [r for r in rel if r not in PIDS]
        bad = [r for r in rel if re.match(r'G\d\d-P\d+$', r) and r not in PIDS]
        if bad: print('UNKNOWN problem id', fid, bad)
        out.append(dict(id=fid, section=dict(SECS)[sec], title=f['title'], today=f['today'],
                        why_odd=f['why'], risk=f['risk'], question=f['question'],
                        options=f['opts'], where=where,
                        related=groups + sorted(probs, key=lambda x: (x.split('-')[0], int(x.split('P')[1]))) + others,
                        source_flags=[{'group': FLAGS[i]['group'], 'where': FLAGS[i]['where']} for i in f['src']]))

# ---------- Added later from the flow studies, APPEND-ONLY ----------
# BF-01..BF-144 above are built exactly as before. The flow-study questions
# follow in flags_flows.py file order, numbered on from 145, each with its own
# section label. They have no group flag ('src' empty): 'xsource' names the
# study line that raised them and becomes their source_flags. Today they come
# from FD and FE (BF-145..BF-159) and FB (BF-160); every sentence below that
# describes them is built from STUDY and the entries, so a question from any
# flow study can be appended without editing this file (add the study to
# STUDY if it is not there). An entry may carry 'date' (default 3 December).
import flags_flows
STUDY = {'FA': 'sales', 'FB': 'procurement', 'FC': 'accounts and admin',
         'FD': 'website catalogue and content', 'FE': 'campaign pages'}
N_BASE = n
FLOW_IDS = []
FLOW_DATE = {}
for f in flags_flows.F:
    n += 1
    fid = 'BF-%02d' % n
    FLOW_IDS.append(fid)
    if f.get('key'): KEYS[f['key']] = fid
    where = []
    for i in f['src']:
        w = norm_where(FLAGS[i]['where'])
        if w not in where: where.append(w)
    for w in f.get('xwhere', []):
        if w not in where: where.append(w)
    groups = []
    for i in f['src']:
        g = FLAGS[i]['group']
        if g not in groups: groups.append(g)
    rel = related_for_flags(f['src'], win=10) if f['src'] else []
    for r in f.get('xrel', []):
        if r not in rel: rel.append(r)
    for r in rel:
        m = re.match(r'(G\d\d)-P', r)
        if m and m.group(1) not in groups: groups.append(m.group(1))
    probs = [r for r in rel if r in PIDS]
    others = [r for r in rel if r not in PIDS]
    bad = [r for r in rel if re.match(r'G\d\d-P\d+$', r) and r not in PIDS]
    if bad: print('UNKNOWN problem id', fid, bad)
    if f['src']:
        sflags = [{'group': FLAGS[i]['group'], 'where': FLAGS[i]['where']} for i in f['src']]
    else:
        sflags = [{'group': x['group'], 'where': x['where']} for x in f.get('xsource', [])]
    out.append(dict(id=fid, section=dict(SECS)[f['sec']], title=f['title'], today=f['today'],
                    why_odd=f['why'], risk=f['risk'], question=f['question'],
                    options=f['opts'], where=where,
                    related=groups + sorted(probs, key=lambda x: (x.split('-')[0], int(x.split('P')[1]))) + others,
                    source_flags=sflags))
    FLOW_DATE[fid] = f.get('date', '3 December')
assert N_BASE == 144 and FLOW_IDS[0] == 'BF-145', (N_BASE, FLOW_IDS[:1])

assert USED_DROP==set(DROP), set(DROP)-USED_DROP
# Which flow studies raised the appended questions, in order of first use, and how many each.
FLOW_STUDY_OF = {x['id']: x['source_flags'][0]['group'] for x in out if x['id'] in FLOW_IDS}
FLOW_STUDIES = []
for fid in FLOW_IDS:
    if FLOW_STUDY_OF[fid] not in FLOW_STUDIES: FLOW_STUDIES.append(FLOW_STUDY_OF[fid])
assert all(g in STUDY for g in FLOW_STUDIES), FLOW_STUDIES
FLOW_BY_STUDY = {g: sum(1 for v in FLOW_STUDY_OF.values() if v == g) for g in FLOW_STUDIES}
def and_list(xs):
    return xs[0] if len(xs) == 1 else ', '.join(xs[:-1]) + ' and ' + xs[-1]
FLOW_DATES = sorted(set(FLOW_DATE.values()))
WHEN = 'on ' + and_list(FLOW_DATES)
FLOW_RANGE = 'BF-%d to BF-%d' % (N_BASE + 1, n) if len(FLOW_IDS) > 1 else 'BF-%d' % n
def fix(s):
    return re.sub(r'\{BF:(\w+)\}', lambda m: KEYS[m.group(1)], s)
for x in out:
    for k in ('today','why_odd','risk','question'): x[k]=fix(x[k])

doc = {"title": "Business-logic flags for the owner (BF)",
       "generated_from": "docs/admin-redesign/audit/INDEX.json business_flags (283) plus FA, FB, FC; %s added later from the flow studies %s (%s)" % (FLOW_RANGE, and_list(FLOW_STUDIES), and_list(FLOW_DATES)),
       "counts": {"source_flags": len(FLAGS), "merged_flags": len(out),
                  "from_group_flags_and_fa_fb_fc": N_BASE, "from_flow_studies_appended": len(FLOW_IDS),
                  "appended_by_flow_study": FLOW_BY_STUDY,
                  "by_section": {name: sum(1 for x in out if x['section'] == name) for _, name in SECS}},
       "flags": out}
json.dump(doc, open(AUD + 'BF-business-flags.json', 'w'), indent=2, ensure_ascii=False)

# ---------- Markdown ----------
L = []
A = L.append
A('# Business-logic flags: questions for the owner (BF)')
A('')
A('Phase 0 of the staff console redesign. Read-only: nothing here has been changed in the console.')
A('')
A('## What this is')
A('')
A('While auditing every screen of the staff console, the auditors marked %d places where the console does something that **might be a mistake, or might be how you want the business to run**. The redesign rule is: if it could be a business rule, do not fix it silently, ask. Many places were marked by more than one auditor, so they are merged here into **%d questions** (BF-01 to BF-%d). Later, the flow studies, each re-read against the code by a second reviewer, added **%d more** %s (%s): %s. So there are **%d questions** in all; FD also widened BF-123. Each one says what the console does today, why it looks odd, what goes wrong for staff or customers if it is a mistake, and the question to answer.' % (len(FLAGS), N_BASE, N_BASE, len(FLOW_IDS), WHEN, FLOW_RANGE, and_list(['%d from %s (%s)' % (FLOW_BY_STUDY[g], g, STUDY[g]) for g in FLOW_STUDIES]), len(out)))
A('')
BASE_BY = {name: sum(1 for x in out if x['section'] == name and x['id'] not in FLOW_IDS) for _, name in SECS}
A('Order: money and numbering first (%d), then permissions and data loss (%d), then statuses (%d), then everything else (%d).' % tuple(BASE_BY[name] for _, name in SECS)
  + ' The %d questions added later from the flow studies (%s) follow in a part of their own, each naming its section; with them the sections hold %d, %d, %d and %d.' % ((len(FLOW_IDS), FLOW_RANGE) + tuple(doc['counts']['by_section'][name] for _, name in SECS)))
A('')
A('**How to answer.** Reply with the number and your choice, for example "BF-01: keep the same number". Where you are not sure, say "discuss". Nothing in this list will be changed until you answer. Answers that need a server or database change are marked; those are outside the redesign (which changes the screens only) and would get their own approval.')
A('')
A('Each flag lists, in a part marked **Technical**, the exact places in the code and the related problem numbers from the audit (for example G03-P1 is problem 1 of screen group G03; ' + and_list(['%s (%s)' % (g, STUDY[g]) for g in sorted(STUDY)]) + ' are the flow studies, whose own finding numbers read, for example, FD F2, FE-1 or FB step 1b).')
A('')
A('## Answer sheet (all questions, short form)')
A('')
for _, name in SECS:
    A('### ' + name)
    A('')
    for x in out:
        if x['section'] != name or x['id'] in FLOW_IDS: continue
        A('- **%s** %s  ' % (x['id'], x['question']))
        A('  Choices: ' + ' / '.join('(%s) %s' % (chr(97 + i), o) for i, o in enumerate(x['options'])))
    A('')
A('### Added later from the flow studies')
A('')
for x in out:
    if x['id'] not in FLOW_IDS: continue
    A('- **%s** %s _(%s)_  ' % (x['id'], x['question'], x['section']))
    A('  Choices: ' + ' / '.join('(%s) %s' % (chr(97 + i), o) for i, o in enumerate(x['options'])))
A('')
A('---')
A('')
def detail(x, flow=False):
        A('### %s. %s' % (x['id'], x['title']))
        A('')
        if flow:
            g = x['source_flags'][0]['group'] if x['source_flags'] else ''
            A('_Section: %s. Raised by the flow study %s (%s), %s._' % (x['section'], g, STUDY[g], FLOW_DATE[x['id']]))
            A('')
        A('**What the console does today.** ' + x['today'])
        A('')
        A('**Why it may be a mistake, or may be intended.** ' + x['why_odd'])
        A('')
        A('**If it is a mistake, what goes wrong.** ' + x['risk'])
        A('')
        A('**Question for you.** ' + x['question'])
        A('')
        for i, o in enumerate(x['options']):
            A('- (%s) %s' % (chr(97 + i), o))
        A('')
        A('<details><summary>Technical</summary>')
        A('')
        A('- Where: ' + '; '.join('`%s`' % w for w in x['where']))
        A('- Related: ' + ', '.join(x['related']))
        if flow:
            A('- Raised by: ' + '; '.join('flow study %s `%s`' % (s['group'], s['where']) for s in x['source_flags']))
        else:
            A('- Merged from: ' + '; '.join('%s `%s`' % (s['group'], s['where']) for s in x['source_flags']) if x['source_flags'] else '- Merged from: flow study only (FA / FB / FC), not a group flag')
        A('')
        A('</details>')
        A('')
for _, name in SECS:
    A('## ' + name)
    A('')
    for x in out:
        if x['section'] != name or x['id'] in FLOW_IDS: continue
        detail(x)
A('## Added later from the flow studies')
A('')
A('These %d questions come from flow studies that each followed one job end to end through the console and were each re-read against the code by a second reviewer: %s. They are numbered after BF-%d, in the order they were added, so that no earlier number moves; each names the section it belongs to and the study that raised it.' % (len(FLOW_IDS), and_list(['%d from %s (%s)' % (FLOW_BY_STUDY[g], g, STUDY[g]) for g in FLOW_STUDIES]), N_BASE))
A('')
for x in out:
    if x['id'] in FLOW_IDS: detail(x, flow=True)
open(AUD + 'BF-business-flags.md', 'w').write('\n'.join(L) + '\n')
print(len(out), doc['counts'])
