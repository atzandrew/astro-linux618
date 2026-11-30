# wl-timeline.py TAG [LO_MS SPAN_MS]: KWin frames + plasmashell WAYLAND_DEBUG events on one clock (wl-TAG.txt)
import csv,re,sys
tag=sys.argv[1]
m={l.split()[0]:(int(l.split()[1]),int(l.split()[2])) for l in open(f'marks-{tag}')}
mono,real=m['menu_start']; off=mono/1e6-real/1e6  # mono_ms - real_ms
rus=real//1000; base=(rus-(rus%2**32))/1000
ev=[]
for l in open(f'wl-{tag}.txt'):
    g=re.match(r'\[ *(\d+)\.(\d+)\] (\{[^}]*\})?\s*(->)?\s*(\S+)',l)
    if not g: continue
    t=base+int(g[1])+int(g[2])/1000+off
    s=g[5]
    if re.match(r'wl_surface#\d+\.commit',s) or re.match(r'wl_callback#\d+\.done',s) or 'frame(' in s or 'attach' in s:
        ev.append((t,'PS',(g[3] or '')+s+' '+(g[2] and '')+(g[4] and '' or '')))
rows=[[int(x) for x in r] for r in list(csv.reader(open(f'kwinperf-{tag}.csv')))[1:]]
a,b=m['menu_start'][0]/1e6,m['menu_end'][0]/1e6
for r in rows:
    if r[2]: ev.append((r[2]/1e6,'KW',f'render start (end +{(r[3]-r[2])/1e6:.1f}) target {r[0]/1e6:.1f} pred {r[8]/1e6:.1f}'))
    ev.append((r[1]/1e6,'KW',f'FLIP  (target-flip {(r[0]-r[1])/1e6:+.1f})'))
ev.sort()
t0=None
lo=float(sys.argv[2]) if len(sys.argv)>2 else a; hi=lo+float(sys.argv[3]) if len(sys.argv)>3 else b
for t,w,s in ev:
    if lo<=t<=hi:
        print(f"{t:12.1f} {w} {s}")
