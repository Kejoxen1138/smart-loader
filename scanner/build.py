#!/usr/bin/env python3
"""Builds SMARTSCN: 8K at $2000 (crt0.s; the variables and the stack are there too), then 8K at $8000 and three more that take turns at $A000. Needs SDCC. SPDX-License-Identifier: MIT"""
import os, re, subprocess
R = os.path.dirname(os.path.abspath(__file__)); B = R + '/build'; os.makedirs(B, exist_ok=True)
run = lambda *a: subprocess.run(a, cwd=B, check=True)
run('sdasz80', '-o', 'crt0.rel', '../src/crt0.s')
for n in ('sys', 'scan', 'read', 'list', 'pics'):
    seg = ['--codeseg', n.upper(), '--constseg', n.upper()] if n in ('read', 'list', 'pics') else []
    run('sdcc', '-mz80', '--std-c11', '--opt-code-size', '--max-allocs-per-node', '10000', *seg, '-c', f'../src/{n}.c')
# read, list and pics are for the same place: linked at $1A000 and so on, where the low 16 bits are $A000
run('sdcc', '-mz80', '--no-std-crt0', '--code-loc', '0x8000', '--data-loc', '0x2200', '-Wl-b_READ=0x1a000', '-Wl-b_LIST=0x2a000', '-Wl-b_PICS=0x3a000',
    'crt0.rel', 'sys.rel', 'scan.rel', 'read.rel', 'list.rel', 'pics.rel', '-o', 'scan.ihx')
mem = {}; m = open(B + '/scan.map').read(); up = 0
for l in open(B + '/scan.ihx'):
    d = bytes.fromhex(l[1:]); assert sum(d) % 256 == 0
    if d[3] == 4: up = (d[4] << 8 | d[5]) << 16
    if d[3] == 0:
        for i, x in enumerate(d[4:-1], up + (d[1] << 8 | d[2])): assert i not in mem; mem[i] = x
size = lambda n: [int(x, 16) for x in re.search(rf'^{n}\s+(\w+)\s+(\w+)\s+=', m, re.M).groups()][1]
low = max(i for i in mem if i < 0x4000); data = 0x2200 + size('_DATA'); assert not re.search(r'^_INITIALIZED ', m, re.M)
print(f'low part to {low:04x}, variables to {data:04x};', {n: size(n) for n in ('_CODE', '_READ', '_LIST', '_PICS')})
assert low < 0x2200 and data <= 0x3c80 and all(size(n) < 8192 for n in ('_CODE', '_READ', '_LIST', '_PICS'))
out = bytearray(mem.get(i, 0) for a in (0x2000, 0x8000, 0x1a000, 0x2a000, 0x3a000) for i in range(a, a + 8192)); out[-1] = 0x5a
assert len(mem) == sum(i in mem for a in (0x2000, 0x8000, 0x1a000, 0x2a000, 0x3a000) for i in range(a, a + 8192))
open(R + '/SMARTSCN', 'wb').write(out); print(len(out), 'bytes')
