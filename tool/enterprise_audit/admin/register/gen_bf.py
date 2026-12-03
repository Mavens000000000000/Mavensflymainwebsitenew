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

# ---------- Added from the flow studies FD and FE (3 December), APPEND-ONLY ----------
# BF-01..BF-144 above are built exactly as before. The flow-study questions
# follow in flags_flows.py file order, numbered on from 145, each with its own
# section label. They have no group flag ('src' empty): 'xsource' names the
# study line that raised them and becomes their source_flags.
import flags_flows
N_BASE = n
FLOW_IDS = []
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
assert N_BASE == 144 and FLOW_IDS[0] == 'BF-145', (N_BASE, FLOW_IDS[:1])

assert USED_DROP==set(DROP), set(DROP)-USED_DROP
def fix(s):
    return re.sub(r'\{BF:(\w+)\}', lambda m: KEYS[m.group(1)], s)
for x in out:
    for k in ('today','why_odd','risk','question'): x[k]=fix(x[k])

doc = {"title": "Business-logic flags for the owner (BF)",
       "generated_from": "docs/admin-redesign/audit/INDEX.json business_flags (283) plus FA, FB, FC; BF-145 to BF-159 added from the flow studies FD and FE (3 December)",
       "counts": {"source_flags": len(FLAGS), "merged_flags": len(out),
                  "from_group_flags_and_fa_fb_fc": N_BASE, "from_flow_studies_fd_fe": len(FLOW_IDS),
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
A('While auditing every screen of the staff console, the auditors marked %d places where the console does something that **might be a mistake, or might be how you want the business to run**. The redesign rule is: if it could be a business rule, do not fix it silently, ask. Many places were marked by more than one auditor, so they are merged here into **%d questions** (BF-01 to BF-%d). Two later flow studies, FD (website catalogue and content) and FE (campaign pages), each re-read against the code by a second reviewer, added **%d more** on 3 December (BF-%d to BF-%d), so there are **%d questions** in all; FD also widened BF-123. Each one says what the console does today, why it looks odd, what goes wrong for staff or customers if it is a mistake, and the question to answer.' % (len(FLAGS), N_BASE, N_BASE, len(FLOW_IDS), N_BASE + 1, n, len(out)))
A('')
BASE_BY = {name: sum(1 for x in out if x['section'] == name and x['id'] not in FLOW_IDS) for _, name in SECS}
A('Order: money and numbering first (%d), then permissions and data loss (%d), then statuses (%d), then everything else (%d).' % tuple(BASE_BY[name] for _, name in SECS)
  + ' The %d questions from the flow studies FD and FE (BF-%d to BF-%d) follow in a part of their own, each naming its section; with them the sections hold %d, %d, %d and %d.' % ((len(FLOW_IDS), N_BASE + 1, n) + tuple(doc['counts']['by_section'][name] for _, name in SECS)))
A('')
A('**How to answer.** Reply with the number and your choice, for example "BF-01: keep the same number". Where you are not sure, say "discuss". Nothing in this list will be changed until you answer. Answers that need a server or database change are marked; those are outside the redesign (which changes the screens only) and would get their own approval.')
A('')
A('Each flag lists, in a part marked **Technical**, the exact places in the code and the related problem numbers from the audit (for example G03-P1 is problem 1 of screen group G03; FA, FB and FC are the sales, procurement and accounts flow studies; FD and FE are the website catalogue and campaign pages flow studies, whose own finding numbers read FD F2 or FE-1).')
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
A('### Added from the flow studies FD and FE')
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
            A('_Section: %s. Raised by the flow study %s (%s), 3 December._' % (x['section'], g, {'FD': 'website catalogue and content', 'FE': 'campaign pages'}.get(g, '')))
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
A('## Added from the flow studies FD and FE (3 December)')
A('')
A('These %d questions come from two flow studies that followed one job end to end through the console: FD, keeping the website catalogue and content up to date, and FE, campaign pages. Each study was re-read against the code by a second reviewer. They are numbered after BF-%d so that no earlier number moves; each names the section it belongs to.' % (len(FLOW_IDS), N_BASE))
A('')
for x in out:
    if x['id'] in FLOW_IDS: detail(x, flow=True)
open(AUD + 'BF-business-flags.md', 'w').write('\n'.join(L) + '\n')
print(len(out), doc['counts'])
