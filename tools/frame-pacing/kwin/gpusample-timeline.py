# gpusample-timeline.py TAG LO_MS HI_MS: panfrost fdinfo job completions (gs-TAG.txt) vs KWin frames
import csv,sys
tag=sys.argv[1]; lo=float(sys.argv[2]); hi=float(sys.argv[3])
L=[l.split() for l in open(f'gs-{tag}.txt')]; hdr=L[0][1:]; L=[[int(x) for x in r] for r in L[1:]]
ev=[]
for c,name in enumerate(hdr):
    who=('KW' if c<2 else 'PS')+('frag' if name.endswith('f') else 'vt  ')
    for a,b in zip(L,L[1:]):
        d=(b[c+1]-a[c+1])/1e6
        if d>0.01: ev.append((b[0]/1e6, f'      {who} job(s) done, {d:5.2f} ms in slot'))
rows=[[int(x) for x in r] for r in list(csv.reader(open(f'kwinperf-{tag}.csv')))[1:]]
for r in rows:
    if r[2]: ev.append((r[2]/1e6,f'KW render start (gl end +{(r[3]-r[2])/1e6:.1f}), target {r[0]/1e6:.1f}'))
    ev.append((r[1]/1e6,f'FLIP of target {r[0]/1e6:.1f} ({(r[0]-r[1])/1e6:+.1f})'))
m={l.split()[0]:int(l.split()[1]) for l in open(f'marks-{tag}')}
ev.sort(); a=m['menu_start']/1e6
for t,s in ev:
    if a+lo<=t<=a+hi: print(f'{t-a:9.1f} {s}')
