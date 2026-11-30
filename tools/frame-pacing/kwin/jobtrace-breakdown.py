# jobtrace-breakdown.py TAG: per-job time split (scheduler, submit, slot wait, GPU exec, IRQ) from jt-TAG.txt
import sys,collections
tag=sys.argv[1]
m={}
for l in open(f'marks-{tag}'):
    p=l.split()
    if p[0]=='pids': pids={int(p[2]):'kwin',int(p[4]):'plasma'}
    else: m[p[0]]=int(p[1])
J=[list(map(int,l.split())) for l in list(open(f'jt-{tag}.txt'))[1:]]
J=[j for j in J if m['menu_start']<=j[7]<=m['menu_end']]
J.sort(key=lambda j:j[5])
def q(v,p): v=sorted(v); return v[min(len(v)-1,int(p*len(v)))] if v else float('nan')
lastdone=collections.defaultdict(int)
st=collections.defaultdict(lambda: collections.defaultdict(list))
for js,tg,push,dep,run,hw,irq,done in J:
    who=pids.get(tg,'other'); k=(who,'frag' if js==0 else 'vt' if js==1 else f'js{js}')
    ready=max(push,dep)
    start=max(hw,lastdone[js]); lastdone[js]=irq
    st[k]['ready->run (sched worker)'].append((run-ready)/1e3)
    st[k]['run->hw submit'].append((hw-run)/1e3)
    st[k]['hw->start (slot busy)'].append((start-hw)/1e3)
    st[k]['start->irq (GPU exec)'].append((irq-start)/1e3)
    st[k]['irq->done (IRQ thread)'].append((done-irq)/1e3)
    st[k]['dep-wait (push->dep)'].append(max(0,dep-push)/1e3)
for k in sorted(st):
    print(k, 'jobs', len(st[k]['run->hw submit']))
    for n,v in st[k].items(): print(f'   {n:28} med {q(v,.5):8.0f} us  p90 {q(v,.9):8.0f}  sum {sum(v)/1e3:8.1f} ms')
