# perflog-intervals.py TAG...: frame intervals / refreshes per frame / render time from kwinperf-TAG.csv + marks-TAG (cwd)
import csv,sys,collections
def q(v,p): v=sorted(v); return v[min(len(v)-1,int(p*len(v)))] if v else float('nan')
for tag in sys.argv[1:]:
    rows=[[int(x) for x in r] for r in list(csv.reader(open(f'kwinperf-{tag}.csv')))[1:]]
    m={l.split()[0]:int(l.split()[1]) for l in open(f"marks-{tag}") if l.split()[1].isdigit()}
    for n in [k[:-6] for k in m if k.endswith('_start')]:
        a,b=m[n+'_start'],m[n+'_end']; R=sorted([r for r in rows if a<=r[1]<=b],key=lambda r:r[1])
        ref=R[0][5]/1e6; iv=[(y[1]-x[1])/1e6 for x,y in zip(R,R[1:])]
        act=[i for i in iv if i<100]   # intervals inside animations (gaps between toggles excluded)
        nvb=collections.Counter(min(round(i/ref),4) for i in act)
        rt=[(r[3]-r[2])/1e6 for r in R if r[2]]
        print(f"{tag:6} {n:4}: refresh {ref:.2f} ms | {len(act)} intervals: med {q(act,.5):5.1f} p90 {q(act,.9):5.1f} p99 {q(act,.99):5.1f} | refreshes/frame {dict(sorted(nvb.items()))} | render med {q(rt,.5):.1f} p90 {q(rt,.9):.1f} max {max(rt):.1f}")
