import json, re, os
ROOT=os.environ.get('MF_ROOT') or os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','..','..'))
AUD=ROOT+'/docs/admin-redesign/audit/'
IDX=json.load(open(AUD+'INDEX.json'))
FLAGS=IDX['business_flags']; KEEP=IDX['must_keep']; PROBS=IDX['problems']
def parse_where(w):
    m=re.match(r'\s*([^:\s]+):(\d+)', w)
    if not m: return None,None
    f=m.group(1); 
    return os.path.basename(f), int(m.group(2))
PW=[(p, *parse_where(p['where'])) for p in PROBS]
SKIPCAT={'responsive','accessibility-contrast','hierarchy','consistency','loading-state','perceived-performance','empty-state'}
PID=re.compile(r'\bG\d\d-P\d+\b')
def related_for_flags(idxs, win=6, extra=()):
    out=[]
    for i in idxs:
        fl=FLAGS[i]
        for m in PID.findall(fl['what']+' '+fl['why_odd']): out.append(m)
        b,l=parse_where(fl['where'])
        if b is None: continue
        for p,pb,pl in PW:
            if pb==b and pl is not None and abs(pl-l)<=win and p['group']==fl['group'] and p['category'] not in SKIPCAT:
                out.append(p['id'])
    out+=list(extra)
    seen=[];
    for o in out:
        if o not in seen: seen.append(o)
    return seen
def search(rx, fields=('quote','experience','where')):
    r=re.compile(rx, re.I)
    return [(p['id'],p['severity'],p['where'],p['quote'][:80]) for p in PROBS if any(r.search(p.get(f,'') or '') for f in fields)]
