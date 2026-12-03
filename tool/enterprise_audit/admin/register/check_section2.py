import json,re
import os
A=os.path.abspath(os.path.join(os.environ.get('MF_ROOT') or os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','..','..'),'docs','admin-redesign'))+'/'
b=json.load(open(A+'audit/BF-business-flags.json'))
au=open(A+'AUDIT.md').read()
sec2=au.split('## 2.')[1].split('## 3.')[0]
lines=re.findall(r'- \[\*\*(BF-\d+)\*\* (.*?)\]\(audit/BF-business-flags.md#(.*?)\)\. (.*?) _\((.*?); (\d+) choices?\)_',sec2)
print('lines',len(lines))
fl={f['id']:f for f in b['flags']}
seen=[l[0] for l in lines]
print('missing',sorted(set(fl)-set(seen)),'dup',[x for x in seen if seen.count(x)>1])
# anchors in BF md
md=open(A+'audit/BF-business-flags.md').read()
heads=re.findall(r'^#+ (BF-\d+.*)$',md,re.M)
def slug(h):
    s=h.strip().lower()
    s=re.sub(r'[^\w\- ]','',s)
    return s.replace(' ','-')
anchors={slug(h) for h in heads}
bad=0
for i,(id_,title,anc,q,sect,n) in enumerate(lines):
    f=fl[id_]
    probs=[]
    if title!=f['title']: probs.append(('title',title,f['title']))
    if sect!=f['section']: probs.append(('sect',sect,f['section']))
    if int(n)!=len(f['options']): probs.append(('n',n,len(f['options'])))
    if q.strip()!=f['question'].strip(): probs.append(('q',q,f['question']))
    if anc not in anchors: probs.append(('anchor',anc))
    if probs: bad+=1; print(id_,probs)
print('bad',bad)
# ordering
prev=None
for id_,title,anc,q,sect,n in lines:
    key=(0 if int(n)==1 else 1, int(n)>1 and len(fl[id_]['question']))
    print(id_, n, len(fl[id_]['question'])) if False else None
ql=[(int(n),len(fl[i]['question'])) for i,_,_,_,_,n in lines]
viol=[(lines[k][0],ql[k],lines[k+1][0],ql[k+1]) for k in range(len(ql)-1) if ql[k]>ql[k+1]]
print('order viol (choices,len):',viol[:20],len(viol))
