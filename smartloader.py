#!/usr/bin/env python3
"""Smart Loader: puts the launcher on a ZX Spectrum Next games card, with a list of the games that are there.

    python3 smartloader.py CARD [FOLDER ...]

CARD    the SD card: /Volumes/NAME on a Mac, E: on Windows, /media/you/NAME on Linux.
FOLDER  folders on the card to list. Without any, those named last time, else every folder at the top of the card that
        has games in it.

Run it again whenever the games change; favourites and recently played are kept. Then, the first time and after an
update of Smart Loader, run smartldr/install.bas on the Next.

It writes only in the card's smartldr folder. Pictures are the loading screens in your own tapes and snapshots, or a
.scr file beside a game with the same name; a .txt file beside it, with the same name, is its description.

SPDX-License-Identifier: MIT
Copyright (c) 2026 Kejoxen1138
"""
import argparse, hashlib, json, os, re, shutil, struct, sys

VERSION = '1.1'
HERE = os.path.dirname(os.path.abspath(__file__))
HOME = 'smartldr'                                       # the launcher's folder on the card
MODES = {'tap': 9, 'tzx': 2, 'dsk': 3, 'nex': 15, 'z80': 16, 'sna': 16}
TAP = {'ask': 9, '48': 19, '128': 1}
SYSTEM = {'apps', 'bin', 'dot', 'docs', 'extras', 'home', 'machines', 'nextzxos', 'nxc', 'nxc-install', 'rpi', 'src', 'sys',
          'tmp', 'tools', 'tzxbrow', 'tzxtest', 'system volume information', HOME}     # NextZXOS's own, and other launchers'
MAXFOLDERS, MAXDIR, MAXFILE, MAXTITLE = 80, 57, 109, 62
FAV, RECENT, SEARCH = 1, 2, 3                           # keys of the three lists that are not folders of games

class Game:
    def __init__(self, dir, file):
        self.dir, self.file = dir, file                 # dir from the top of the card, with /
        self.base, self.ext = file.rsplit('.', 1); self.ext = self.ext.lower()
        self.title = self.pic = self.desc = ''; self.mode = MODES[self.ext]
    path = property(lambda s: s.dir + '/' + s.file)

# ---- names
def title(base):
    """'Jetpac (1983)(Ultimate)[a].tap' is Jetpac (1983)."""
    t = re.sub(r'\[[^\]]*\]', ' ', base)
    year = re.search(r'\(((?:19|20)[0-9x]{2})\b[^)]*\)', t)
    part = re.findall(r'\(((?:side|part|tape|disk|disc)\b[^)]*)\)|[-,]\s*((?:side|part|tape|disk|disc) \w+(?: of \w+)?)', t, re.I)
    if not year: t = re.sub(r'\s+', ' ', t.replace('_', ' ')).strip(); return t or base
    name = re.sub(r'\s+', ' ', t[:year.start()].replace('_', ' ')).strip(' -') or base
    return f'{name} ({year[1]})' + ''.join(' - ' + ' '.join((a or b).split()) for a, b in part if (a or b).lower() not in name.lower())

def tap_mode(g, default):
    tags = ' '.join(re.findall(r'[\[(]([^\])]*)[\])]', g.base))
    return TAP['128'] if re.search(r'\b128K?\b', tags, re.I) else TAP['48'] if re.search(r'\b(16|48)K\b', tags, re.I) else default

ARTICLE = re.compile(r'(the|a|an|el|la|los|las|le|les|il|lo|der|die|das|un|una) (.*)', re.I)
def key(g, sub=''):
    """Where a game goes in a list: The Hobbit by its H, if that is the folder it is in."""
    t = g.title.lower(); m = ARTICLE.match(t); t = m[2] if m and len(sub) == 1 and sub.isalpha() and m[2].lstrip("'\"").startswith(sub.lower()) else t
    return re.sub(r'[^0-9a-z]', '', t) or t, g.title, g.path
def letter(g):
    m = ARTICLE.match(g.title); c = re.sub('[^0-9A-Z]', '', (m[2] if m else g.title).upper())[:1]; return c if 'A' <= c <= 'Z' else '0-9'

# ---- pictures: the first 6912 byte block of a tape, or the screen in a snapshot
def tape_blocks(d, ext):
    if ext == 'tap':
        p = 0
        while p + 2 <= len(d): n = d[p] | d[p + 1] << 8; yield d[p + 2:p + 2 + n]; p += 2 + n
        return
    if d[:8] != b'ZXTape!\x1a': return
    L = lambda o, k: int.from_bytes(d[o:o + k], 'little')
    skip = {0x12: 4, 0x20: 2, 0x22: 0, 0x23: 2, 0x24: 2, 0x25: 0, 0x27: 0, 0x34: 8, 0x5a: 9}
    size = {0x10: (4, 2, 2, 1), 0x11: (18, 15, 3, 1), 0x13: (1, 0, 1, 2), 0x14: (10, 7, 3, 1), 0x15: (8, 5, 3, 1), 0x16: (4, 0, 4, 1),
            0x17: (4, 0, 4, 1), 0x18: (4, 0, 4, 1), 0x19: (4, 0, 4, 1), 0x21: (1, 0, 1, 1), 0x26: (2, 0, 2, 2), 0x28: (2, 0, 2, 1),
            0x2a: (4, 0, 4, 1), 0x2b: (4, 0, 4, 1), 0x30: (1, 0, 1, 1), 0x31: (2, 1, 1, 1), 0x32: (2, 0, 2, 1), 0x33: (1, 0, 1, 3),
            0x35: (20, 16, 4, 1), 0x40: (4, 1, 3, 1), 0x4b: (4, 0, 4, 1)}
    p = 10
    while p < len(d):
        b = d[p]; p += 1
        if b in skip: p += skip[b]; continue
        if b not in size: return
        head, at, width, scale = size[b]; n = L(p + at, width) * scale
        if b in (0x10, 0x11, 0x14): yield d[p + head:p + head + n]
        p += head + n

def unpack(d, want):
    """.z80 run lengths: ED ED count byte."""
    o = bytearray(); p = 0
    while p < len(d) and len(o) < want:
        if d[p:p + 2] == b'\xed\xed' and p + 3 < len(d): o += bytes([d[p + 3]]) * d[p + 2]; p += 4
        else: o.append(d[p]); p += 1
    return bytes(o[:want])

def screen(d, ext):
    s = b''
    if ext in ('tap', 'tzx'):
        for b in tape_blocks(d, ext):
            if len(b) in (6912, 6913, 6914): s = b[len(b) > 6912:][:6912]; break
    elif ext == 'sna' and len(d) >= 49179: s = d[27:27 + 6912]
    elif ext == 'z80' and len(d) > 30:
        if d[6] | d[7]: s = unpack(d[30:], 6912) if d[12] != 255 and d[12] & 32 else d[30:30 + 6912]
        else:
            p = 32 + (d[30] | d[31] << 8)
            while p + 3 <= len(d):
                n = d[p] | d[p + 1] << 8; raw = n == 0xffff; n = 16384 if raw else n
                if d[p + 2] == 8: s = d[p + 3:p + 3 + 6912] if raw else unpack(d[p + 3:p + 3 + n], 6912); break
                p += 3 + n
    return s if len(s) == 6912 and sum(map(bool, s[:6144])) > 200 and len(set(s[6144:])) > 0 else b''

# ---- the card
def walk(card, top):
    for r, ds, fs in os.walk(os.path.join(card, top)):
        ds[:] = sorted(d for d in ds if d[0] not in '._$')
        rel = os.path.relpath(r, card).replace(os.sep, '/')
        for f in sorted(fs):
            if f[0] != '.' and '.' in f and f.rsplit('.', 1)[1].lower() in MODES: yield rel, f

def scan(card, tops, tap, told={}):
    sections, bad = {}, []
    for top in tops:
        games = []
        for d, f in walk(card, top):
            if told.get(f'{d}/{f}'.lower(), [''] * 4)[3] == 'hide': continue
            if len(d) > MAXDIR or len(f) > MAXFILE or not (d + f).isascii(): bad.append(d + '/' + f); continue
            g = Game(d, f); g.title = title(g.base)
            if g.ext == 'tap': g.mode = tap_mode(g, tap)
            games.append(g)
        same = {}
        for g in games: same.setdefault((g.dir, g.title.lower()), []).append(g)
        for gs in same.values():                        # two of a name: all of the file's own name tells them apart
            if len(gs) > 1:
                n = {}
                for g in gs: n[g.base.lower()] = n.get(g.base.lower(), 0) + 1
                for g in gs: g.title = g.base if n[g.base.lower()] == 1 else f'{g.base[:MAXTITLE - 6]} [{g.ext}]'
        for g in games:
            x = told.get(g.path.lower())
            if x: g.title, g.pic, g.desc = x[0] or g.title, x[1], x[2]; g.mode = TAP.get(x[3], g.mode) if g.ext == 'tap' else g.mode
            g.title = g.title[:MAXTITLE]
        if games: open_up(sections, top.split('/')[-1], top, games)
    return sections, bad

def open_up(sections, name, top, games):
    """A folder of a few big folders (Collection/Games/A ...) is those folders."""
    subs = {}
    for g in games: subs.setdefault(g.dir[len(top) + 1:].split('/')[0], []).append(g)
    if '' not in subs and len(subs) <= 8 and any(len(v) > 300 and len({g.dir for g in v}) > 1 for v in subs.values()):
        for s, v in subs.items(): open_up(sections, s, top + '/' + s, v)
        return
    while name in sections: name += ' '
    sections[name] = (top, games)

def by_letter(games):
    out = {}
    for g in games: out.setdefault(letter(g), []).append(g)
    return out

def arrange(sections):
    """{section: {folder: games}}; a section with one folder '' lists its games itself. At most MAXFOLDERS in all."""
    plan = {}
    for name, (top, games) in sections.items():
        subs = {}
        for g in games: subs.setdefault(g.dir[len(top) + 1:].split('/')[0], []).append(g)
        loose = subs.pop('', [])
        if not subs: plan[name] = {'': loose} if len(loose) <= 200 else by_letter(loose)
        elif len(subs) > 40 or len(games) < 3 * len(subs): plan[name] = by_letter(games) if len(games) > 60 else {'': games}
        else:
            if loose: subs['Unsorted'] = subs.get('Unsorted', []) + loose
            plan[name] = subs
    while len(plan) > 40:                               # far too many sections: the smallest go together
        small = sorted((k for k in plan if k != 'More'), key=lambda k: sum(map(len, plan[k].values())))[0]
        more = plan.setdefault('More', {'': []}); more[''] += [g for v in plan.pop(small).values() for g in v]
    kids = lambda p: 0 if list(p) == [''] else len(p)
    while 4 + len(plan) + sum(map(kids, plan.values())) > MAXFOLDERS:
        big = max(plan, key=lambda k: kids(plan[k])); games = [g for v in plan[big].values() for g in v]
        let = by_letter(games); plan[big] = let if len(let) < len(plan[big]) else {'': games}
    return plan

def details(home):
    """smartldr/details.tsv, if there: what to show in place of what is found. A line for a file: its path on the card, title,
    picture, description, 48, 128 or ask for a TAP, or hide to leave it out; for a folder, its path with / after it, and a picture. Empty: as found."""
    out = {}
    try:
        for l in open(os.path.join(home, 'details.tsv'), encoding='utf-8'):
            x = l.rstrip('\r\n').split('\t'); x += [''] * (5 - len(x)); out[x[0].lower()] = x[1:5]
    except FileNotFoundError: pass
    return out

def settings(home, folders, tap):
    """The folders and --tap given, else those of the last time: smartldr/settings.json."""
    p = os.path.join(home, 'settings.json'); was = {}
    try:
        with open(p, encoding='utf-8') as f: was = json.load(f)
    except (OSError, ValueError): pass
    now = {'folders': folders or was.get('folders', []), 'tap': tap or was.get('tap', 'ask')}
    if folders == ['all']: now['folders'] = []
    if now != was:
        with open(p, 'w', encoding='utf-8') as f: json.dump(now, f, indent=1)
    return now['folders'], now['tap']

def cached(path):
    out = {}
    try:
        for l in open(path, encoding='utf-8'):
            p, size, when, pic = l.rstrip('\n').split('\t'); out[p] = (size, when, pic)
    except (OSError, ValueError): pass
    return out

def extras(card, home, games):
    """The games' pictures and descriptions, copied to the launcher's folder under names made from what is in them."""
    done = cached(os.path.join(home, 'pictures.txt')); lines = []; keep = set(); names = {}
    def store(kind, ext, data):
        h = hashlib.sha1(data).hexdigest(); i = f'{h[:2]}/{h[2:10]}'; keep.add(f'{kind}/{i}.{ext}')
        p = os.path.join(home, kind, h[:2], h[2:10] + '.' + ext)
        if not os.path.exists(p):
            os.makedirs(os.path.dirname(p), exist_ok=True)
            with open(p, 'wb') as f: f.write(data)
        return i
    def beside(g, ext):                                 # the file of the game's name with another ending
        d = names.get(g.dir)
        if d is None: d = names[g.dir] = {n.lower(): n for n in os.listdir(os.path.join(card, g.dir))}
        n = d.get((g.base + ext).lower()); return n and os.path.join(card, g.dir, n)
    def read(p):
        with open(p, 'rb') as f: return f.read()
    for n, g in enumerate(games):
        if n % 200 == 0 and sys.stdout.isatty(): print(f'\r  {n} of {len(games)}', end='', flush=True)
        p = os.path.join(card, g.dir, g.file); st = os.stat(p); mark = (str(st.st_size), str(int(st.st_mtime)))
        own = beside(g, '.scr')
        if g.pic: pass                                  # as details.tsv says
        elif own and os.path.getsize(own) == 6912: g.pic = store('scr', 'scr', read(own))
        elif g.ext in ('tap', 'tzx', 'z80', 'sna'):
            was = done.get(g.path)
            if was and was[:2] == mark and (not was[2] or os.path.exists(os.path.join(home, 'scr', was[2] + '.scr'))):
                g.pic = was[2]; keep.add(f'scr/{g.pic}.scr')
            elif st.st_size < 16 << 20:
                try: s = screen(read(p), g.ext)
                except (IndexError, ValueError): s = b''
                g.pic = store('scr', 'scr', s) if s else ''
            lines.append('\t'.join((g.path, *mark, g.pic)))
        t = None if g.desc else beside(g, '.txt')
        if t:
            d = read(t)[:5900].decode('utf-8', 'replace').replace('\r\n', '\n').replace('\r', '\n').encode('ascii', 'replace').strip()
            if d: g.desc = store('desc', 'txt', d)
    if sys.stdout.isatty(): print(f'\r  {len(games)} of {len(games)}')
    with open(os.path.join(home, 'pictures.txt'), 'w', encoding='utf-8') as f: f.write('\n'.join(lines) + '\n')
    for kind in ('scr', 'desc'):                        # its own copies that no game has now
        for r, _, fs in os.walk(os.path.join(home, kind)):
            for f in fs:
                rel = f'{kind}/{os.path.basename(r)}/{f}'
                if re.fullmatch(r'(scr|desc)/[0-9a-f]{2}/[0-9a-f]{8}\.(scr|txt)', rel) and rel not in keep:
                    try: os.remove(os.path.join(r, f))
                    except OSError: pass            # (it only takes room)

# ---- GAMES.DAT; docs/HOW-IT-WORKS.md
def fit(s, n):
    b = s.encode('ascii', 'replace'); assert len(b) < n, s; return b.ljust(n, b'\0')

def write_list(plan, told={}):
    names = list(plan); first = 1 + len(names)
    folders = [['Smart Loader', '', 0, 0, 1, len(names) + 3, 0, 0]] + [[n[:27], '', 0, 0, 0, 0, 0, 4] for n in names]
    folders += [['Favourites', '', 0, 0, 0, 0, 0, FAV], ['Recently played', '', 0, 0, 0, 0, 0, RECENT], ['Search', '', 0, 0, 0, 0, 0, SEARCH]]
    out = []; pic = lambda gs: next((g.pic for g in gs if g.pic and g.ext in ('tap', 'tzx')), '') or next((g.pic for g in gs if g.pic), '')
    def cover(gs, up):                                  # the picture details.tsv has for the folder they are in, or a game's
        d = os.path.commonpath([g.dir for g in gs]) + '/'; d = d if up is None or d.split('/')[-2].lower() == up.lower() else ''
        x = told.get(d.replace(os.sep, '/').lower()); return x[1] if x and x[1] else pic(gs)
    for i, n in enumerate(names, 1):
        subs = plan[n]; allof = sorted((g for v in subs.values() for g in v), key=key); folders[i][1] = cover(allof, n)
        if list(subs) == ['']: folders[i][2:4] = [len(out), len(allof)]; out += allof; continue
        folders[i][3:6] = [len(allof), len(folders), len(subs)]
        for sub in sorted(subs, key=str.lower):
            gs = sorted(subs[sub], key=lambda g: key(g, sub))
            k = 35 if sub == '0-9' else ord(sub.upper()) if len(sub) == 1 and sub.isascii() and sub.isalpha() else 4
            folders.append([sub[:27], cover(gs, sub), len(out), len(gs), 0, 0, i, k]); out += gs
    assert len(folders) <= MAXFOLDERS and len(out) < 65536
    body = b''.join(fit(g.title, 63) + fit(g.pic, 12) + fit(g.desc, 12) + bytes([g.mode]) + fit(g.dir, 58) + fit(g.file, 110) for g in out)
    table = b''.join(fit(f[0], 28) + fit(f[1], 12) + struct.pack('<HH4B', *f[2:]) for f in folders)
    blocks = [b'']
    for g in out:
        t = re.sub(r'[^0-9A-Z]', '', g.title.upper()).encode() + b'\0'
        if len(blocks[-1]) + len(t) > 6143: blocks.append(b'')
        blocks[-1] += t
    assert len(blocks) < 256
    head = b'ZXG3' + struct.pack('<HBBB', len(out), len(folders), len(blocks), len(names) + 3)
    return out, head.ljust(256, b'\0') + table.ljust(3840, b'\0') + body + b''.join((b + b'\xff').ljust(6144, b'\0') for b in blocks)

def keep_marks(home, out):
    """Favourites and recently played are record numbers: the same games' new ones."""
    try:
        with open(os.path.join(home, 'GAMES.DAT'), 'rb') as f: old = f.read()
    except OSError: return
    z = lambda b: b.split(b'\0')[0].decode('latin-1'); new = {g.path.lower(): i for i, g in enumerate(out)}
    if old[:4] != b'ZXG3': return
    for name in ('FAVS.DAT', 'RECENTS.DAT'):
        p = os.path.join(home, name)
        try:
            with open(p, 'rb') as f: d = f.read()
        except OSError: continue
        n = min(int.from_bytes(d[:2], 'little'), len(d) // 2 - 1); got = []
        for i in struct.unpack(f'<{n}H', d[2:2 + 2 * n]) if n > 0 else ():
            r = old[4096 + 256 * i:][:256] if i < int.from_bytes(old[4:6], 'little') else b''
            j = new.get((z(r[88:146]) + '/' + z(r[146:])).lower()) if r else None
            if j is not None: got.append(j)
        with open(p, 'wb') as f: f.write(struct.pack(f'<{len(got) + 1}H', len(got), *got))

def main():
    ap = argparse.ArgumentParser(description='Puts Smart Loader on a ZX Spectrum Next games card, with a list of its games.')
    ap.add_argument('--version', action='version', version='Smart Loader ' + VERSION)
    ap.add_argument('card', help='the SD card: /Volumes/NAME, E: or /media/you/NAME')
    ap.add_argument('folder', nargs='*', help='folders on the card to list (default: as last time, else all with games in them; "all" goes back to that)')
    ap.add_argument('--tap', choices=sorted(TAP), help="machine for a .tap whose name doesn't say (default: ask, the first time)")
    ap.add_argument('--no-pictures', action='store_true', help='quicker: no loading screens or descriptions')
    a = ap.parse_args(); card = a.card + os.sep if re.fullmatch(r'[A-Za-z]:', a.card) else a.card
    if not os.path.isdir(card): sys.exit(f'There is no folder {card}')
    home = os.path.join(card, HOME); named = [f.replace('\\', '/').strip('/') for f in a.folder]
    for t in named:
        if t != 'all' and not os.path.isdir(os.path.join(card, t)): sys.exit(f'There is no folder {t} on the card')
    os.makedirs(home, exist_ok=True); tops, tap = settings(home, named, a.tap)
    tops = [t for t in tops if os.path.isdir(os.path.join(card, t))] or [f for f in sorted(os.listdir(card), key=str.lower)
            if os.path.isdir(os.path.join(card, f)) and f[0] not in '._$' and f.lower() not in SYSTEM]
    print('Looking for games...'); told = details(os.path.join(card, HOME)); sections, bad = scan(card, tops, TAP[tap], told)
    if not sections: sys.exit('No games found (' + ', '.join('.' + m for m in MODES) + '), in folders at the top of the card or in those you name.')
    plan = arrange(sections); games = [g for p in plan.values() for v in p.values() for g in v]
    if len(games) > 65000: sys.exit(f'{len(games)} games are more than one list can have (65000). Name fewer folders.')
    src = os.path.join(HERE, 'card', HOME)
    if not a.no_pictures: print('Pictures and descriptions...'); extras(card, home, games)
    out, data = write_list(plan, told); keep_marks(home, out)
    with open(os.path.join(home, 'GAMES.NEW'), 'wb') as f: f.write(data)
    os.replace(os.path.join(home, 'GAMES.NEW'), os.path.join(home, 'GAMES.DAT'))
    for r, _, fs in os.walk(src):
        to = os.path.join(home, os.path.relpath(r, src)); os.makedirs(to, exist_ok=True)
        for f in fs: shutil.copyfile(os.path.join(r, f), os.path.join(to, f))
    for n, p in plan.items(): print(f'  {n}: {sum(map(len, p.values()))} games' + ('' if list(p) == [''] else f' in {len(p)} folders'))
    print(f'{len(out)} games, {sum(bool(g.pic) for g in out)} with a picture, {sum(bool(g.desc) for g in out)} with a description.')
    if bad:
        with open(os.path.join(home, 'left-out.txt'), 'w', encoding='utf-8') as f: f.write('\n'.join(bad) + '\n')
        print(f'{len(bad)} files left out: a folder path over {MAXDIR} letters, a name over {MAXFILE}, or letters outside ASCII. They are in {HOME}/left-out.txt.')
    elif os.path.exists(os.path.join(home, 'left-out.txt')): os.remove(os.path.join(home, 'left-out.txt'))
    print(f'Eject the card. On the Next, run {HOME}/install.bas, the first time and after an update.')

if __name__ == '__main__': main()
