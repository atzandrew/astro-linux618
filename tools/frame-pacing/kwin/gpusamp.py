# gpusamp.py OUT SECONDS PID...: every ~0.5 ms, panfrost fdinfo engine ns (fragment, vertex-tiler) per pid
import sys,time,os,glob
out,secs=sys.argv[1],float(sys.argv[2]); pids=sys.argv[3:]
fds={}
for p in pids:
    l=[]
    for f in glob.glob(f'/proc/{p}/fdinfo/*'):
        try:
            if 'drm-driver:\tpanfrost' in open(f).read(): l.append(f)
        except OSError: pass
    fds[p]=l
o=open(out,'w'); o.write('t '+' '.join(f'{p}f {p}v' for p in pids)+'\n')
end=time.monotonic()+secs
while time.monotonic()<end:
    t=time.monotonic_ns(); row=[str(t)]
    for p in pids:
        fr=vt=0
        for f in fds[p]:
            try:
                for ln in open(f):
                    if ln.startswith('drm-engine-fragment:'): fr+=int(ln.split()[1])
                    elif ln.startswith('drm-engine-vertex-tiler:'): vt+=int(ln.split()[1])
            except OSError: pass
        row+= [str(fr),str(vt)]
    o.write(' '.join(row)+'\n'); time.sleep(0.0003)
