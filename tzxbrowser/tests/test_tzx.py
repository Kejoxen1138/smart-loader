#!/usr/bin/env python3
"""Regression tests and an original diagnostic tape, no third-party games."""
import hashlib
import pathlib
import struct
import subprocess
import tempfile
import unittest
from functools import reduce
from operator import xor
ROOT=pathlib.Path(__file__).resolve().parents[1]
EXE=ROOT/'tzxutil-host'
HEADER=b'ZXTape!\x1a\x01\x14'
def u16(v): return struct.pack('<H',v)
def u24(v): return v.to_bytes(3,'little')
def u32(v): return struct.pack('<I',v)
def checksum(data): return data+bytes([reduce(xor,data,0)])
def rom(payload,pause=1000): return b'\x10'+u16(pause)+u16(len(payload))+payload
def program(name,text):
    # Single BASIC line 10: PRINT "text", ROM token PRINT (0xf5).
    line=b'\xf5"'+text.encode('ascii')+b'"\x0d'
    body=b'\x00\x0a'+u16(len(line))+line
    head=checksum(b'\x00\x00'+name.encode('ascii').ljust(10,b' ')+u16(len(body))+u16(10)+u16(len(body)))
    return [rom(head),rom(checksum(b'\xff'+body))]
def group(name):
    t=name.encode('ascii')
    return b'\x21'+bytes([len(t)])+t
def label(name):
    t=name.encode('ascii')
    return b'\x30'+bytes([len(t)])+t
STOP=b'\x20\x00\x00'
DEMO=[group('FIRST DEMO'),*program('FIRST','FIRST PROGRAM'),b'\x22',STOP,
      group('SECOND DEMO'),*program('SECOND','SECOND PROGRAM'),b'\x22',STOP]
class TestTZX(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.d=pathlib.Path(self.temp.name)
        self.src=self.d/'in.tzx'
        self.idx=self.d/'index.bin'
        self.out=self.d/'play.tzx'
    def tape(self,blocks):
        self.src.write_bytes(HEADER+b''.join(blocks))
    def call(self,*args,success=True):
        p=subprocess.run([str(EXE),*map(str,args)],capture_output=True)
        self.assertEqual(p.returncode==0,success,p.stderr.decode())
        return p
    def index(self):
        self.call('index',self.src,self.idx)
        data=self.idx.read_bytes()
        self.assertEqual(len(data)%32,0)
        return [data[i:i+32].decode('ascii') for i in range(0,len(data),32)]
    def cut(self,a,b,success=True):
        return self.call('cut',self.src,a,b,self.out,success=success)
    def test_demo_index(self):
        self.tape(DEMO)
        r=self.index()
        self.assertEqual(len(r),10)
        self.assertIn('P BASIC FIRST',r[1])
        self.assertIn('P BASIC SECOND',r[6])
        self.assertIn('G GROUP SECOND',r[5])
        self.assertIn('S STOP TAPE',r[4])
        self.assertEqual(r[6][:5],'00007')
    def test_second_demo_exact(self):
        self.tape(DEMO)
        digest=hashlib.sha256(self.src.read_bytes()).digest()
        self.cut(7,10)
        self.assertEqual(self.out.read_bytes(),HEADER+b''.join(DEMO[6:]))
        self.assertEqual(hashlib.sha256(self.src.read_bytes()).digest(),digest)
    def test_end_zero_and_single(self):
        self.tape(DEMO); self.cut(3,0)
        self.assertEqual(self.out.read_bytes(),HEADER+b''.join(DEMO[2:]))
        self.out.unlink()
        self.cut(2,2)
        self.assertEqual(self.out.read_bytes(),HEADER+DEMO[1])
    def test_never_overwrites(self):
        self.tape(DEMO);self.out.write_bytes(b'keep me')
        self.cut(1,2,False)
        self.assertEqual(self.out.read_bytes(),b'keep me')
    def test_large_turbo_and_fake_magic(self):
        raw=b'\x30\x07FAKE!!!'+bytes(range(256))*300
        turbo=b'\x11'+b'\x00'*12+b'\x08'+u16(1000)+u24(len(raw))+raw
        blocks=[turbo,STOP,label('END')]
        self.tape(blocks);r=self.index()
        self.assertEqual(len(r),3)
        self.assertIn('Turbo data',r[0])
        self.cut(1,1)
        self.assertEqual(self.out.read_bytes(),HEADER+turbo)
    def test_invalid_checksums_not_candidates(self):
        self.tape([rom(b'\x00\x00'+b'A'*16+b'\x01')])
        self.assertNotEqual(self.index()[0][6],'P')
    def test_control_flow_partial_refused_full_preserved(self):
        blocks=[b'\x23'+u16(1),STOP,label('end')]
        self.tape(blocks)
        self.cut(1,2,False);self.assertFalse(self.out.exists())
        self.cut(2,0)
        self.assertEqual(self.out.read_bytes(),HEADER+b''.join(blocks[1:]))
        self.out.unlink();self.cut(1,0)
        self.assertEqual(self.out.read_bytes(),HEADER+b''.join(blocks))
    def test_complete_and_partial_loops(self):
        blocks=[label('outside'),b'\x24'+u16(2),STOP,b'\x25',label('after')]
        self.tape(blocks);self.cut(3,4,False);self.cut(2,3,False);self.cut(2,4)
        self.assertEqual(self.out.read_bytes(),HEADER+b''.join(blocks[1:4]))
    def test_truncated_and_unknown(self):
        for tape in (b'junk',HEADER,HEADER+b'\x10\0\0\x10\0\x00',HEADER+b'\x99',HEADER+b'\x24\x01\x00'):
            self.src.write_bytes(tape)
            self.call('index',self.src,self.idx,success=False)
            self.assertFalse(self.idx.exists())
    def test_bad_ranges(self):
        self.tape(DEMO)
        for a,b in [(0,2),(11,0),(5,4),(1,11),(65537,0),('x',0),(-1,0)]:
            self.cut(a,b,False)
            self.assertFalse(self.out.exists())
    def test_other_block_sizes(self):
        blocks=[b'\x12'+b'\0'*4,b'\x13\x02'+b'\0'*4,
          b'\x14'+b'\0'*7+u24(4)+b'abcd',
          b'\x15'+b'\0'*5+u24(3)+b'abc',b'\x18'+u32(5)+b'abcde',
          b'\x19'+u32(7)+b'abcdefg',b'\x2b'+u32(1)+b'\x01',
          b'\x31\x01\x03MSG',b'\x32'+u16(3)+b'abc',
          b'\x33\x02'+b'\0'*6,b'\x35'+b'\0'*16+u32(2)+b'ab',
          b'\x4b'+u32(3)+b'abc',b'\x5a'+b'\0'*9,STOP]
        self.tape(blocks)
        self.assertEqual(len(self.index()),len(blocks))
        self.cut(2,13)
        self.assertEqual(self.out.read_bytes(),HEADER+b''.join(blocks[1:13]))
    def test_stop_before_more_data_is_not_an_end(self):
        level=rom(checksum(b'\xff'+b'level'*20))
        self.tape([*program('GAME','ONE'),STOP,level,STOP,label('next'),*program('OTHER','TWO'),STOP])
        self.assertEqual([x[6] for x in self.index() if x[6] in 'PS'],['P','S','P','S'])
        self.assertIn('Pause for more data',self.index()[2])
        self.assertIn('S STOP TAPE',self.index()[4])
    def test_header_with_bytes_after_its_checksum(self):
        h,d=program('LONG','X')
        self.tape([rom(h[5:]+b'\x00'),d])
        self.assertIn('P BASIC LONG',self.index()[0])
if __name__=='__main__':
    dest=ROOT/'package/TZXTEST/DEMO.TZX'
    dest.parent.mkdir(parents=True,exist_ok=True)
    dest.write_bytes(HEADER+b''.join(DEMO))
    unittest.main(verbosity=2)
