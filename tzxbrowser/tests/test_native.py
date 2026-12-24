#!/usr/bin/env python3
"""The built Next program itself, run on a Z80 core, must match the host build.
The host tests cannot see a compiler fault: SDCC 4.2 once broke every header past 64K."""
import pathlib, subprocess, tempfile, unittest
from test_tzx import EXE, HEADER, ROOT, STOP, label, program, rom
Z = ROOT/'tests/z80'
class Native(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.t = tempfile.TemporaryDirectory(); cls.d = pathlib.Path(cls.t.name)
        subprocess.run(['cc', '-O2', '-w', '-o', cls.d/'run', Z/'run.c', Z/'z80.c'], check=True)
    @classmethod
    def tearDownClass(cls): cls.t.cleanup()
    def same(self, blocks, first):
        src, a, b = self.d/'in.tzx', self.d/'a', self.d/'b'
        src.write_bytes(HEADER+b''.join(blocks))
        for host, native in ((['index', src, a], []), (['cut', src, str(first), '0', a], [f'r {first} 0'])):
            for f in (a, b): f.unlink(missing_ok=True)
            subprocess.run([EXE, *host], check=True)
            r = subprocess.run([self.d/'run', ROOT/'package/DOT/TZXUTIL', src, b, *native], capture_output=True, text=True)
            self.assertTrue(r.stdout.startswith('ok'), r.stdout)
            self.assertEqual(a.read_bytes(), b.read_bytes())
    def test_small(self): self.same([*program('A', 'A'), STOP, label('NEXT'), *program('B', 'B')], 5)
    def test_past_64k(self):
        big = rom(bytes(40000))
        self.same([*program('A', 'A'), big, big, STOP, label('NEXT'), *program('B', 'B'), big, big, *program('C', 'C')], 11)
if __name__ == '__main__': unittest.main()
