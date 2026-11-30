# xfer-overlap.py TAG: share of each KWin fragment job's GPU run time that overlaps a panel frame
# transfer (trigger = KWin flip timestamp, ~15.9 ms per transfer). Found the RDMA priority bug:
# slow jobs (>5 ms) 98 % inside a transfer, normal ones 26 %. Needs kwinperf-TAG.csv, marks-TAG, jt-TAG.txt.
import csv,collections,bisect,sys
tag=sys.argv[1]; XFER=15.9e6
m={}
for l in open(f'marks-{tag}'):
    p=l.split()
    if p[0]=='pids': K=int(p[2])
    else: m[p[0]]=int(p[1])
fl=sorted(int(r[1]) for r in list(csv.reader(open(f'kwinperf-{tag}.csv')))[1:])
def overlap(a,b):
    i=bisect.bisect_right(fl,b)
    return sum(max(0,min(b,f+XFER)-max(a,f)) for f in fl[max(0,i-3):i])
J=sorted((list(map(int,l.split())) for l in list(open(f'jt-{tag}.txt'))[1:]),key=lambda j:j[5])
last=collections.defaultdict(int); X=[]
for js,tg,push,dep,run,hw,irq,done in J:
    start=max(hw,last[js]); last[js]=irq
    if tg==K and js==0 and m['menu_start']<=irq<=m['menu_end'] and irq>start: X.append(((irq-start)/1e6,start,irq))
for lab,S in [('slow >5 ms',[x for x in X if x[0]>5]),('normal 0.3-3 ms',[x for x in X if 0.3<x[0]<3])]:
    if S:
        fr=[overlap(s,e)/(e-s) for d,s,e in S]
        print(f"{lab:16} n={len(S):4}  mean share inside a panel transfer {sum(fr)/len(fr):.2f}")
