# gpusample-span.py TAG...: KWin GPU span per frame (render start -> last KWin job done)
import csv,sys
def q(v,p): v=sorted(v); return v[min(len(v)-1,int(p*len(v)))]
for tag in sys.argv[1:]:
    L=[[int(x) for x in l.split()] for l in list(open(f'gs-{tag}.txt'))[1:]]
    kdone=[b[0]/1e6 for a,b in zip(L,L[1:]) if b[1]>a[1] or b[2]>a[2]]
    rows=sorted([[int(x) for x in r] for r in list(csv.reader(open(f'kwinperf-{tag}.csv')))[1:] if int(r[2])],key=lambda r:r[2])
    m={l.split()[0]:int(l.split()[1]) for l in open(f'marks-{tag}')}
    rs=[r[2]/1e6 for r in rows if m['menu_start']<=r[2]<=m['menu_end']]
    sp=[]
    for a,b in zip(rs,rs[1:]):
        d=[t for t in kdone if a<t<=b]
        if d and b-a<60: sp.append(d[-1]-a)
    print(f"{tag}: KWin GPU span per frame (render start -> last KWin job done): med {q(sp,.5):.1f} p90 {q(sp,.9):.1f} ms, n={len(sp)}")
