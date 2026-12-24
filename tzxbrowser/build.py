#!/usr/bin/env python3
"""Build a NextZXOS dot command from SDCC Intel HEX, checking its memory map."""
from pathlib import Path
import re, subprocess
root=Path(__file__).resolve().parent
b=root/'build'
b.mkdir(exist_ok=True)
def cmd(*args): subprocess.run(args,cwd=b,check=True)
cmd('sdasz80','-o','crt0.rel','../src/crt0.s')
for name in ('tzxutil','esxio'):
    cmd('sdcc','-mz80','--std-c99','--opt-code-size','--max-allocs-per-node','20000','-c',f'../src/{name}.c')
cmd('sdcc','-mz80','--no-std-crt0','--code-loc','0x2020','--data-loc','0x3b00','crt0.rel','tzxutil.rel','esxio.rel','-o','tzxutil.ihx')
m=(b/'tzxutil.map').read_text()
def area(n):
    v=re.search(r'^'+re.escape(n)+r'\s+([0-9A-Fa-f]+)\s+([0-9A-Fa-f]+)\s+=',m,re.M)
    assert v,n
    return tuple(int(k,16) for k in v.groups())
code,cs=area('_CODE')
data,ds=area('_DATA')
assert code==0x2020 and code+cs<=data and data+ds<=0x4000
mem={}
for line in (b/'tzxutil.ihx').read_text().splitlines():
    assert line[0]==':'
    raw=bytes.fromhex(line[1:]); assert not sum(raw)%256 and raw[0]==len(raw)-5
    count,addr,kind=raw[0],int.from_bytes(raw[1:3],'big'),raw[3]
    if kind==1: break
    assert kind==0, f'Unexpected Intel HEX record type {kind}'
    for i,x in enumerate(raw[4:4+count],addr):
        assert 0x2000<=i<0x4000 and i not in mem
        mem[i]=x
assert min(mem)==0x2000
output=bytes(mem.get(i,0) for i in range(0x2000,max(max(mem)+1,data+ds)))
target=root/'package/DOT/TZXUTIL'
target.parent.mkdir(parents=True,exist_ok=True)
target.write_bytes(output)
print(f'{target}: {len(output)} bytes; code {cs}, data {ds}; fits 8K')
