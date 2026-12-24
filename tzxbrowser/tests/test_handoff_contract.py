"""Structural binary and source checks; not a NextBASIC runtime test."""
import pathlib
import re
import struct
import unittest

ROOT=pathlib.Path(__file__).resolve().parents[1]/"package"/"TZXBROW"

def read_bas(name):
    b=(ROOT/(name+".BAS")).read_bytes()
    assert b[:9]==b"PLUS3DOS\x1a"
    assert sum(b[:127])%256==b[127]
    assert struct.unpack_from("<I",b,11)[0]==len(b)
    assert b[15]==0
    length,entry,prg=struct.unpack_from("<HHH",b,16)
    assert length==prg==len(b)-128
    lines={}; i=128
    while i<len(b):
        n,size=struct.unpack_from(">H",b,i)[0],struct.unpack_from("<H",b,i+2)[0]
        assert size>0 and n not in lines and b[i+size+3]==13
        lines[n]=b[i+4:i+4+size]
        i+=4+size
    assert i==len(b) and entry in lines
    return entry,lines

class Handoff(unittest.TestCase):
    def test_entrypoints_share_program(self):
        row_a,lines_a=read_bas("BROWSE")
        row_b,lines_b=read_bas("CHAIN")
        self.assertEqual((row_a,row_b),(10,15))
        self.assertEqual(lines_a,lines_b)
        self.assertIn(b'm:tzxreq.tmp',lines_b[16])
        self.assertIn(b'C:/TZXBROW/PLAY.TZX',lines_b[1420])
        self.assertIn(b'm:tzxres.tmp',lines_b[1430])
    def test_callback_and_demo_entrypoints(self):
        for n in ("DEMOCALL","DEMORET"):
            start,lines=read_bas(n)
            self.assertEqual(start,10)
    def test_confirmation_only_for_standalone(self):
        source=(ROOT/"BROWSE.TXT").read_text()
        # Linked launches skip the prompt only after range validation.
        self.assertIn('745 IF linked=1 THEN GO TO 805',source)
        self.assertLess(source.index('740 IF finish>0 AND finish<sel'),source.index('745 IF linked=1'))
        self.assertLess(source.index('745 IF linked=1'),source.index('780 PRINT'))
        self.assertIn('800 IF k$<>"y" AND k$<>"Y"',source)
        _,lines=read_bas("CHAIN")
        self.assertIn(745,lines)
        self.assertIn(805,lines)
        self.assertIn('805 IF INKEY$<>"" THEN GO TO 805',source)
    def test_source_line_targets(self):
        for p in ROOT.glob("*.TXT"):
            source=p.read_text()
            lines={int(m[1]) for m in re.finditer(r"(?m)^(\d+) ",source)}
            for m in re.finditer(r"GO (?:TO|SUB) (\d+)",source):
                self.assertIn(int(m[1]),lines,(p.name,m[1]))

if __name__=="__main__": unittest.main(verbosity=2)
