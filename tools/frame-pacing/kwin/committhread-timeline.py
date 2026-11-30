# committhread-timeline.py TAG LO_MS HI_MS: KWin commit-thread sleeps / fence polls / commits vs flips (st-TAG.txt)
import csv,re,sys
tag=sys.argv[1]; lo=float(sys.argv[2]); hi=float(sys.argv[3])
m={l.split()[0]:l.split()[1:] for l in open(f'marks-{tag}')}
mono,real=map(int,m['menu_start'][:2]); off=(mono-real)/1e6
ev=[]
for l in open(f'st-{tag}.txt'):
    p=l.split(None,1); t=float(p[0])*1e3+off; s=p[1]
    d=re.search(r'<([\d.]+)>\s*$',s); d=float(d[1])*1e3 if d else 0
    if 'ATOMIC' in s: ev.append((t,'    commit ioctl'))
    elif s.startswith('clock_nanosleep'):
        ns=int(re.search(r'tv_nsec=(\d+)',s)[1]); ev.append((t,f'    sleep until {t+ns/1e6:.1f}'))
    elif s.startswith('ppoll'):
        ev.append((t,'    poll fence '+('READY' if 'revents' in s else 'not ready')))
    elif 'FUTEX_WAIT' in s:
        ev.append((t,f'    wait {d:.1f} (until {t+d:.1f})'))
rows=[[int(x) for x in r] for r in list(csv.reader(open(f'kwinperf-{tag}.csv')))[1:]]
for r in rows:
    if r[2]: ev.append((r[2]/1e6,f'  KW render start, end +{(r[3]-r[2])/1e6:.1f}, target {r[0]/1e6:.1f}'))
    ev.append((r[1]/1e6,f'FLIP of target {r[0]/1e6:.1f} ({(r[0]-r[1])/1e6:+.1f})'))
ev.sort(); a=mono/1e6
for t,s in ev:
    if a+lo<=t<=a+hi: print(f'{t:10.1f} {s}')
