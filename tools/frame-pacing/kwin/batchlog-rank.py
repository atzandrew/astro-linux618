# batchlog-rank.py TAG: match PAN_BATCHLOG batches (blog-TAG.txt) to job_trace jobs, rank batch types by GPU time
import re,collections,sys,bisect
tag=sys.argv[1]
m={}
for l in open(f'marks-{tag}'):
    p=l.split()
    if p[0]=='pids': K=int(p[2])
    else: m[p[0]]=int(p[1])
B=[]
for l in open(f'blog-{tag}.txt'):
    t=int(l.split()[0]); d=dict(re.findall(r'(\w+)=("[^"]*"|\S+)',l))
    if m['menu_start']<=t<=m['menu_end']: B.append((t,d))
J=[list(map(int,l.split())) for l in list(open(f'jt-{tag}.txt'))[1:]]
J.sort(key=lambda j:j[5])
last=collections.defaultdict(int); F=[]
for js,tg,push,dep,run,hw,irq,done in J:
    start=max(hw,last[js]); last[js]=irq
    if tg==K and js==0: F.append((push,(irq-start)/1e6,start))
F.sort(); fp=[f[0] for f in F]
agg=collections.defaultdict(list); used=set(); unmatched=0
for t,d in B:
    i=bisect.bisect_right(fp,t)-1
    if i<0 or t-fp[i]>2e6 or i in used:
        unmatched+=1; continue
    used.add(i)
    key=(d['fb'],d['fmt'],'shared' if d['shared']=='1' else 'off',f"pre{d['preload']}",d['kind'],d['reason'].strip('"')[:28])
    agg[key].append(F[i][1])
def q(v,p): v=sorted(v); return v[int(p*(len(v)-1))]
print('batches',len(B),'matched',len(used),'unmatched',unmatched,'kwin frag jobs',len(F))
rows=sorted(agg.items(),key=lambda kv:-sum(kv[1]))
print(f"{'fb':>10} {'fmt':>16} {'target':>6} {'pre':>4} {'kind':>14} {'reason':28} {'n':>5} {'med ms':>7} {'p90':>6} {'max':>6} {'total ms':>8}")
for k,v in rows[:22]:
    print(f"{k[0]:>10} {k[1]:>16} {k[2]:>6} {k[3]:>4} {k[4]:>14} {k[5]:28} {len(v):5d} {q(v,.5):7.2f} {q(v,.9):6.2f} {max(v):6.2f} {sum(v):8.1f}")
