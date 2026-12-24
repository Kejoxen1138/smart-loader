#!/usr/bin/env python3
"""The list builder on made-up cards. No games needed: python3 tests/test_smartloader.py"""
import os, struct, subprocess, sys, tempfile, unittest
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, ROOT)
import smartloader as S
PIC = bytes(range(1, 256)) * 24 + bytes(24) + b'\x38' * 768
def tap(*blocks): return b''.join(struct.pack('<H', len(b)) + b for b in blocks)
def tzx(*blocks): return b'ZXTape!\x1a\x01\x14' + b''.join(b'\x10\xe8\x03' + struct.pack('<H', len(b)) + b for b in blocks)
def pack(d):
    o = b''
    for i in range(0, len(d), 200): o += b'\xed\xed' + bytes([200, d[i]]) if len(set(d[i:i + 200])) == 1 and len(d[i:i + 200]) == 200 else d[i:i + 200]
    return o
class Card(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup); self.c = t.name
    def put(self, p, d=b'x'):
        p = os.path.join(self.c, p); os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'wb') as f: f.write(d)
    def get(self, p):
        with open(os.path.join(self.c, p), 'rb') as f: return f.read()
    def run_it(self, *a, ok=True):
        r = subprocess.run([sys.executable, ROOT + '/smartloader.py', self.c, *a], capture_output=True, text=True)
        self.assertEqual(r.returncode == 0, ok, r.stdout + r.stderr); return r.stdout + r.stderr
    def read(self):
        """GAMES.DAT, checked as the launcher uses it: (folders, records)."""
        d = self.get('smartldr/GAMES.DAT'); z = lambda b: b.split(b'\0')[0].decode()
        self.assertEqual(d[:4], b'ZXG3'); n, nf, nb, sr = struct.unpack('<HBBB', d[4:9]); self.assertEqual(len(d), 4096 + 256 * n + 6144 * nb)
        F = []
        for i in range(nf):
            e = d[256 + 48 * i:][:48]; F.append((z(e[:28]), z(e[28:40]), *struct.unpack('<HH4B', e[40:])))
        R = [(z(r[:63]), z(r[63:75]), z(r[75:87]), r[87], z(r[88:146]), z(r[146:])) for r in (d[4096 + 256 * i:][:256] for i in range(n))]
        self.assertEqual((F[sr][0], F[sr][7]), ('Search', 3)); self.assertLessEqual(nf, 80); seen = []
        for i, (name, pic, first, count, child, kids, par, k) in enumerate(F):
            for j in range(child, child + kids): self.assertEqual(F[j][6], i)
            if i and kids: self.assertEqual(sum(F[j][3] for j in range(child, child + kids)), count)
            if i and not kids: seen += range(first, first + count)
        self.assertEqual(sorted(seen), list(range(n)))          # every game in one folder, once
        for r in R:
            self.assertTrue(os.path.exists(os.path.join(self.c, r[4], r[5])))
            for p in (r[1] and f'scr/{r[1]}.scr', r[2] and f'desc/{r[2]}.txt'):
                if p: self.assertTrue(os.path.exists(os.path.join(self.c, 'smartldr', p)), p)
        t = b''.join(d[4096 + 256 * n + 6144 * b:][:6144].split(b'\xff')[0] for b in range(nb)); self.assertEqual(t.count(b'\0'), n)
        return F, R
    def test_untidy(self):
        self.put('My Tapes/loose one.tap', tap(bytes(19), b'\xff' + PIC + b'\0')); self.put('My Tapes/A/Ant Attack (1983)(Quicksilva).tzx', tzx(b'\xff' + PIC + b'\0'))
        for i in range(8): self.put(f'My Tapes/A/deep/er/game {i}.TAP'); self.put(f'My Tapes/B/b{i}.z80')
        self.put('snaps/one.sna', bytes(27) + PIC + bytes(49179 - 27 - 6912)); self.put('snaps/one.txt', b'About this\r\none')
        self.put('snaps/two.z80', bytes(6) + b'\0\x80' + bytes(4) + b'\x20' + bytes(17) + pack(PIC) + bytes(9000))
        self.put('snaps/v3.z80', bytes(30) + struct.pack('<H', 54) + bytes(54) + struct.pack('<H', 5) + b'\4' + bytes(5) + struct.pack('<H', len(pack(PIC))) + b'\x08' + pack(PIC))
        self.put('snaps/broken.z80', b'\1\2\3'); self.put('snaps/broken.tzx', b'ZXTape!\x1a\x01\x14\x10'); self.put('machines/next/x.nex'); self.put('snaps/._one.sna'); self.put('snaps/Caf\u00e9.tap')
        self.put('snaps/Same (1985)(A).tap'); self.put('snaps/Same (1985)(B)[128K].tap'); self.put('disks/D (48K).tap'); self.put('disks/game.dsk'); self.put('disks/x.nex')
        out = self.run_it(); F, R = self.read(); T = {r[0]: r for r in R}
        self.assertEqual([f[0] for f in F[1:4]], ['disks', 'My Tapes', 'snaps']); self.assertIn('Unsorted', [f[0] for f in F]); self.assertIn('1 files left out', out)
        for t in ('loose one', 'Ant Attack (1983)', 'one', 'two', 'v3'): self.assertEqual(self.get(f'smartldr/scr/{T[t][1]}.scr'), PIC, t)
        self.assertEqual(self.get(f"smartldr/desc/{T['one'][2]}.txt"), b'About this\none'); self.assertEqual(T['Same (1985)(B)[128K]'][3], 1); self.assertEqual(T['D (48K)'][3], 19)
        self.assertEqual((T['game'][3], T['x'][3], T['loose one'][3]), (3, 15, 9)); self.assertNotIn('Café', T)
        for f in ('SMARTLDR', 'install.bas', 'tzxbrow/TZXUTIL', 'fdcemu/FDCEMU'): self.get('smartldr/' + f)
    def test_marks_are_kept(self):
        for n in 'bdf': self.put(f'g/{n}.tap')
        self.run_it(); self.put('smartldr/FAVS.DAT', struct.pack('<4H', 3, 2, 0, 1)); self.put('smartldr/RECENTS.DAT', struct.pack('<2H', 1, 1))
        for n in 'ace': self.put(f'g/{n}.tap')
        os.remove(self.c + '/g/d.tap'); self.run_it()           # a b c e f
        self.assertEqual(self.get('smartldr/FAVS.DAT'), struct.pack('<3H', 2, 4, 1)); self.assertEqual(self.get('smartldr/RECENTS.DAT'), struct.pack('<H', 0))
    def test_a_folder_for_each_game(self):
        for i in range(300): self.put(f'Games/Game {i:03} {chr(65 + i % 26)}/{chr(65 + i % 26)}{i}.tap')
        self.run_it(); F, _ = self.read(); self.assertEqual(sum(f[6] == 1 and f[7] >= 65 for f in F), 26)
    def test_too_many_folders(self):
        for s in range(60):
            for k in range(5):
                for i in range(4): self.put(f'Set {s}/part {k}/{chr(65 + i)}{i}.tap')
        self.run_it('--no-pictures'); _, R = self.read(); self.assertEqual(len(R), 1200)
    def test_named_folders_only(self):
        self.put('a/b/x.tap'); self.put('a/c/y.tap'); self.run_it('a/b'); F, R = self.read(); self.assertEqual([r[5] for r in R], ['x.tap']); self.assertEqual(F[1][0], 'b')
    def test_one_big_folder_is_opened(self):
        for s in ('Games', 'Demos'):
            for i in range(400): self.put(f'All/{s}/{chr(65 + i % 20)}/{i}.tap')
        self.run_it('--no-pictures'); F, _ = self.read(); self.assertEqual([f[0] for f in F[1:3]], ['Demos', 'Games'])
    def test_folders_are_remembered(self):
        self.put('a/x.tap'); self.put('b/y.tap'); self.run_it('b', '--tap', '128'); self.put('b/z.tap'); self.run_it()
        R = self.read()[1]; self.assertEqual([(r[5], r[3]) for r in R], [('y.tap', 1), ('z.tap', 1)]); self.run_it('all'); self.assertEqual(len(self.read()[1]), 3)
        self.assertIn('no folder c', self.run_it('c', ok=False))
    def test_details(self):
        self.put('g/A/the one.tap', tap(b'\xff' + PIC + b'\0')); self.put('g/A/two.tap'); self.put('g/B/three.z80'); self.put('smartldr/scr/000/00001.scr', PIC[::-1]); self.put('smartldr/desc/000/00001.txt', b'x')
        self.put('smartldr/details.tsv', b'g/A/THE ONE.tap\tThe Aone (1984)\t000/00001\t000/00001\t48\ng/B/\t\t000/00001\ng/B/gone.tap\tx\ng/A/second.tap\t\t\t\thide\n'); self.put('g/A/second.tap')
        self.run_it(); F, R = self.read(); T = {r[5]: r for r in R}
        self.assertEqual(T['the one.tap'][:4], ('The Aone (1984)', '000/00001', '000/00001', 19)); self.assertEqual(T['two.tap'][0], 'two')
        self.assertEqual(len(R), 3); self.get('smartldr/scr/000/00001.scr')
    def test_nothing(self): self.assertIn('No games found', self.run_it(ok=False))
    def test_long_names(self):
        self.put('g/' + 'n' * 106 + '.tap'); self.put('g/' + 'n' * 105 + '.tap'); self.put('g/' + 'd' * 60 + '/x.tap')
        self.assertIn('2 files left out', self.run_it()); self.assertEqual(len(self.read()[1]), 1)
if __name__ == '__main__': unittest.main()
