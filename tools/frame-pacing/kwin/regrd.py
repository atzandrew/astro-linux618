# regrd.py BASE OFF... : read 32-bit registers through /dev/mem (read-only)
import mmap,os,struct,sys
base=int(sys.argv[1],16)
fd=os.open('/dev/mem',os.O_RDONLY|os.O_SYNC)
m=mmap.mmap(fd,0x1000,mmap.MAP_SHARED,mmap.PROT_READ,offset=base)
for o in sys.argv[2:]:
    o=int(o,16); print(f'{base+o:#x} +{o:#05x} = {struct.unpack("<I",m[o:o+4])[0]:#010x}')
