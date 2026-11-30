# regwr.py BASE OFF=VAL ... : TEST-ONLY register writes through /dev/mem (prints old -> new)
import mmap,os,struct,sys
base=int(sys.argv[1],16)
fd=os.open('/dev/mem',os.O_RDWR|os.O_SYNC)
m=mmap.mmap(fd,0x1000,mmap.MAP_SHARED,mmap.PROT_READ|mmap.PROT_WRITE,offset=base)
for a in sys.argv[2:]:
    o,v=a.split('='); o=int(o,16); v=int(v,16)
    old=struct.unpack('<I',m[o:o+4])[0]; m[o:o+4]=struct.pack('<I',v)
    print(f'{base+o:#x}: {old:#010x} -> {struct.unpack("<I",m[o:o+4])[0]:#010x}')
