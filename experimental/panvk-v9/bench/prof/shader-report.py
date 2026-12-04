import re, collections
txt = open('shaders.txt').read()
chunks = re.split(r'\n(?=Model: Mali-G57\n)', txt)
res = []
prev_tail = ''
for i, c in enumerate(chunks[1:], 1):
    # stats are at the start of chunk i; disassembly is at the end of chunk i-1
    t = re.search(r'Shader type: (\S+)', c).group(1)
    wr = re.search(r'Work registers:\s+(\d+) \((\d+)% used at (\d+)% occupancy', c)
    cyc = re.search(r'Total instruction cycles:\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+([\d.]+)\s+(\S+)', c)
    disasm = chunks[i-1].rsplit('Contains barrier', 1)[-1]
    ops = collections.Counter(m.group(1) for m in re.finditer(r'^\s+([A-Z_]+[A-Z0-9_]*)[.\s]', disasm, re.M))
    res.append(dict(type=t, regs=int(wr.group(1)), occ=int(wr.group(3)),
                    A=float(cyc.group(1)), LS=float(cyc.group(5)), V=float(cyc.group(6)),
                    T=float(cyc.group(7)), bound=cyc.group(8), ops=ops))
frag = [r for r in res if r['type'] == 'MESA_SHADER_FRAGMENT']
print(len(res), 'shaders;', len(frag), 'fragment;',
      sum(r['bound'] == 'LS' for r in frag), 'fragment LS-bound;',
      sum(r['occ'] < 100 for r in frag), 'fragment below 100% occupancy')
ls_ops = collections.Counter()
for r in frag:
    if r['bound'] == 'LS':
        for k, v in r['ops'].items():
            if k.startswith(('LD', 'ST', 'LOAD', 'STORE', 'ATOM', 'BLEND', 'LEA', 'TEX', 'VAR')):
                ls_ops[k] += v
print('load/store-ish ops in LS-bound fragment shaders:', ls_ops.most_common(12))
for r in sorted(frag, key=lambda r: -r['LS'])[:6]:
    top = [(k, v) for k, v in r['ops'].most_common() if k.startswith(('LD', 'LOAD', 'ST', 'BLEND', 'LEA'))]
    print(f"LS={r['LS']} A={r['A']} T={r['T']} regs={r['regs']} occ={r['occ']}% -> {top[:6]}")
