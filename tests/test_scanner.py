#!/usr/bin/env python3
"""The scanner for the Next against smartloader.py, on made-up cards. SPDX-License-Identifier: MIT

    python3 tests/test_scanner.py SCANNER [CARDS]     SCANNER: scanner/scan-host, or "scanner/scan-z80 scanner/SMARTSCN"
"""
import os, random, re, shutil, struct, subprocess, sys, tempfile
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, ROOT)
import smartloader as S
RUN = sys.argv[1].split(); N = int(sys.argv[2]) if len(sys.argv) > 2 else 20
Z = lambda b: b.split(b'\0')[0].decode()
def lists(card):
    d = open(card + '/smartldr/GAMES.DAT', 'rb').read(); n, nf, nb, sf = struct.unpack('<HBBB', d[4:9])
    fs = [(Z(r[:28]), Z(r[28:40]), *struct.unpack('<HH4B', r[40:48])) for r in (d[256 + 48 * i:][:48] for i in range(nf))]
    gs = [d[4096 + 256 * i:][:256] for i in range(n)]; gs = [(Z(r[:63]), Z(r[63:75]), Z(r[75:87]), r[87], Z(r[88:146]), Z(r[146:]), r[255]) for r in gs]
    ix = b''.join(d[4096 + 256 * n + 6144 * i:][:6144].split(b'\xff')[0] for i in range(nb)); assert len(d) == 4096 + 256 * n + 6144 * nb
    assert ix.split(b'\0')[:-1] == [re.sub('[^0-9A-Z]', '', g[0].upper()).encode() for g in gs]
    return fs, gs, sf
def data(card, kind, i): return open(f'{card}/smartldr/{kind}/{i}.{"scr" if kind == "scr" else "txt"}', 'rb').read() if i else b''
def compare(a, b, pics=True):
    (fa, ga, sa), (fb, gb, sb) = lists(a), lists(b); c = lambda fs: [(f[0].rstrip(), *f[2:]) for f in fs]; assert c(fa) == c(fb), (set(c(fa)) ^ set(c(fb)), {(g[0], g[5]) for g in ga} ^ {(g[0], g[5]) for g in gb}); assert sa == sb
    k = lambda g: re.sub('[^0-9a-z]', '', (lambda t: (S.ARTICLE.match(t) or [0, 0, t])[2])(g[0].lower()))
    for x, y in zip(ga, gb): assert x[0] == y[0] or k(x)[:19] == k(y)[:19], (x, y)      # (the Next sorts by 24 letters)
    A = {g[4] + '/' + g[5]: g for g in ga}; B = {g[4] + '/' + g[5]: g for g in gb}; assert A.keys() == B.keys()
    for p in A:
        x, y = A[p], B[p]; assert (x[0], x[3]) == (y[0], y[3]), (x, y)
        if pics: assert data(a, 'scr', x[1]) == data(b, 'scr', y[1]) and data(a, 'desc', x[2]) == data(b, 'desc', y[2]) and y[6] == 0, (x, y)
    return len(ga)
R = random.Random(int(os.environ.get('SEED', 1)))
ARTS = 'The A El Le Un an Los'.split()          # (an article always has a name after it, as a game's has)
WORDS = 'Jet Set Willy Manic Miner Ant Attack Zork II Head Over Heels Dizzy 3 Crash 84 Issue_12 Cid Mans hobbit Your Sinclair don\'t 1942 x'.split()
def scr(): return bytes(R.randrange(256) for _ in range(64)) * 96 + bytes(R.randrange(128) for _ in range(768))
def rle(d):
    o = b''; i = 0
    while i < len(d):
        n = 1
        while i + n < len(d) and d[i + n] == d[i] and n < 255: n += 1
        o += b'\xed\xed' + bytes([n, d[i]]) if n > 4 or d[i] == 0xed and n > 1 else d[i:i + n]; i += n
    return o
def body(ext):
    s = scr() if R.random() < .7 else bytes(6912); w = lambda n: struct.pack('<H', n); j = lambda n: bytes(R.randrange(256) for _ in range(n)); b = b'\xff' + s + b'\0' if R.random() < .6 else s
    if ext == 'tap': return b''.join(w(len(x)) + x for x in [j(19)] * R.randrange(3) + [b] * R.randrange(2) + [j(400)])
    if ext == 'tzx':
        o = b'ZXTape!\x1a\x01\x14'
        for _ in range(R.randrange(8)):
            c = R.randrange(9); o += [b'\x30\x05hello', b'\x10' + w(9) + w(19) + j(19), b'\x12' + j(4), b'\x13\x03' + j(6), b'\x32' + w(5) + j(5), b'\x33\x02' + j(6), b'\x21\x02ab', b'\x22', b'\x35' + b'n' * 16 + struct.pack('<I', 5) + j(5)][c]
        k = R.randrange(4); n = struct.pack('<I', len(b))[:3]; return o + [b'\x10' + w(9) + w(len(b)) + b, b'\x11' + j(15) + n + b, b'\x14' + j(7) + n + b, b'\x99'][k] + b'\x20\0\0'
    if ext == 'sna': return j(27) + s + bytes(49179 - 27 - 6912) + (b'x' if R.random() < .2 else b'')
    if ext == 'z80':
        h = bytearray(30); ram = s + bytes(3000)
        if R.random() < .5: h[6] = 1; c = R.random() < .5; h[12] = 32 if c else 0; return bytes(h) + (rle(ram + bytes(30000)) if c else ram)
        pg = lambda n, d: (w(len(rle(d))) if n != 9 else b'\xff\xff') + bytes([n]) + (rle(d) if n != 9 else d.ljust(16384, b'\0')); return bytes(h) + w(23) + bytes(23) + pg(4, j(300)) + pg(9, j(99)) + (pg(8, ram) if R.random() < .7 else b'\xff\xff\x08' + ram)
    return j(50)
def name():
    b = ' '.join(R.choice(WORDS) for _ in range(R.randrange(1, 5)))
    if R.random() < .2: b = R.choice(ARTS) + ' ' + b
    if R.random() < .6: b += f' ({R.choice(["1983", "19xx", "2004", "1985-86"])})({R.choice(["Ultimate", "48K", "128K", "Side A"])})'
    if R.random() < .3: b += R.choice(['[a]', '[48K]', '[128k]', ' - Side 2', ', part 1 of 2', '(Tape 1 of 2)', '_v2', ' (disk 2)', '[t +2]', '( 16K )', '[', ' -'])
    return b
def fill(card, d, n, exts=('tap', 'tzx', 'z80', 'sna', 'dsk', 'nex')):
    os.makedirs(f'{card}/{d}', exist_ok=True); have = {x.lower() for x in os.listdir(f'{card}/{d}')}
    for _ in range(n):
        b = name(); e = R.choice(exts); f = f'{b}.{e.upper() if R.random() < .1 else e}'
        if f.lower() in have: continue
        have.add(f.lower()); open(f'{card}/{d}/{f}', 'wb').write(body(e) if n < 100 else b'')
        if R.random() < .1 and (b + '.scr').lower() not in have: have.add((b + '.scr').lower()); open(f'{card}/{d}/{b}.scr', 'wb').write(scr()[:R.choice([6912, 6912, 100])])
        if R.random() < .1 and (b + '.txt').lower() not in have: have.add((b + '.txt').lower()); open(f'{card}/{d}/{b}.txt', 'wb').write(R.choice([b' hello\r\nthere\r\n', 'caf\u00e9 \u2014 x'.encode(), b'\n ', b'a\rb' * 3000]))
def make(card, i):
    for t in R.sample(['Games', 'demos', 'Cover tapes', 'Zoo', 'apps', 'My stuff', '_x', 'Utilities 1'], R.randrange(1, 6)):
        c = R.randrange(6)
        if c == 0: fill(card, t, R.randrange(30))
        elif c == 1: [fill(card, f'{t}/{x}', R.randrange(1, 12)) for x in R.sample('ABCDEFGHI', 5) + ['0-9']]
        elif c == 2: [fill(card, f'{t}/{x} game', 1) for x in range(R.choice([5, 45]))]
        elif c == 3: fill(card, t, 5); [fill(card, f'{t}/{x}', 6) for x in ('Mags/Crash', 'mags2/Your Sinclair/1986', 'aaa', 'Zed', *(['Unsorted'] if R.random() < .5 else []))]
        elif c == 4: [fill(card, f'{t}/Big/{x}', 110) for x in 'ABCHT']; fill(card, f'{t}/Small', 4)
        else: fill(card, t, 260)
    if i % 7 == 6: [fill(card, f'top{x}', R.randrange(1, 5)) for x in range(50)]
    if i % 7 == 5: [fill(card, f'top{x}/{y}', 4) for x in range(9) for y in range(12)]
def scan(card):
    r = subprocess.run(RUN + [card], capture_output=True, text=True); assert r.returncode == 0, (r.stdout[-600:], r.stderr[-3000:])
def loader(card, *a): return subprocess.run([sys.executable, ROOT + '/smartloader.py', card, *a], capture_output=True, text=True)
tot = 0
for i in range(N):
    with tempfile.TemporaryDirectory() as w:
        a, b = w + '/a', w + '/b'; os.mkdir(a); make(a, i); shutil.copytree(a, b, copy_function=shutil.copyfile)
        if loader(a).returncode: r = subprocess.run(RUN + [b], capture_output=True, text=True); assert r.returncode == 1 and 'No games' in r.stdout; continue
        scan(b); tot += compare(a, b); was = open(b + '/smartldr/GAMES.DAT', 'rb').read()
        scan(b); assert was == open(b + '/smartldr/GAMES.DAT', 'rb').read()             # nothing new: nothing changed
        # favourites, then some games go and some come; a list made on the computer is kept to
        for c in (a, b):
            _, g, _ = lists(c); ids = [(x[4], x[5]) for x in g]; pick = sorted(ids)[::3][:60]; [open(f'{c}/smartldr/{f}', 'wb').write(struct.pack(f'<{len(pick) + 1}H', len(pick), *map(ids.index, pick))) for f in ('FAVS.DAT', 'RECENTS.DAT')]
        gone = R.sample(ids, len(ids) // 4); [os.remove(f'{c}/{d}/{f}') for d, f in gone for c in (a, b)]
        top = sorted({d for d, _ in ids})[0]; fill(a, top, 9); fill(a, 'Brand new', 7); shutil.copytree(a, b, dirs_exist_ok=True, copy_function=shutil.copyfile, ignore=lambda d, n: ['smartldr'] if d == a else [])
        hide = R.choice([x for x in ids if x not in gone]); [open(c + '/smartldr/details.tsv', 'w').write(f'x/y.tap\tq\n{hide[0]}/{hide[1]}\t\t\t\thide\n') for c in (a, b)]
        assert loader(a).returncode == 0; scan(b); (_, ga, _), (_, gb, _) = lists(a), lists(b); assert sorted((x[4], x[5], x[3]) for x in ga) == sorted((x[4], x[5], x[3]) for x in gb)
        marks = lambda c, g: [(g[k][4], g[k][5]) for f in ('FAVS.DAT', 'RECENTS.DAT') for d in [open(f'{c}/smartldr/{f}', 'rb').read()] for k in struct.unpack(f'<{len(d) // 2}H', d)[1:]]
        assert marks(a, ga) == marks(b, gb); assert sorted(os.listdir(b + '/smartldr')) == sorted(set(os.listdir(b + '/smartldr')) - {'NEWGAMES.TMP', 'SEARCH.TMP', 'GAMES.NEW'})
        print('ok', i, len(ga), flush=True)
print(f'{N} cards, {tot} games: the same')
