#!/usr/bin/env python3
"""Smart Loader on real NextZXOS, in ZEsarUX: a made-up card, install, browse, play. SPDX-License-Identifier: MIT

    python3 tests/next_test.py ZESARUX_SRC [WORK_DIR]

ZESARUX_SRC  a built ZEsarUX's src folder (github.com/chernandezba/zesarux: ./configure && make); it has the emulator
             and tbblue.mmc, a card image with NextZXOS.
Needs mtools and Pillow. The emulator has drive C: alone, and no Pi and no I/O traps: a TZX stops at the Pi, and a disk
for FDCEMU at the +3's menu.
"""
import os, shutil, struct, subprocess, sys, tempfile, time
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
from zrcp import Z

SRC = sys.argv[1] if len(sys.argv) > 1 else os.environ.get('ZESARUX_SRC') or sys.exit(__doc__)
WORK = sys.argv[2] if len(sys.argv) > 2 else tempfile.mkdtemp(prefix='smartldr-test-')
os.makedirs(WORK, exist_ok=True)
CARD = os.path.join(WORK, 'card.mmc')
OFFSET = 2048 * 512                                     # tbblue.mmc's FAT partition
ITEM = b'S_mart Loader:bload "c:/nextzxos/smartldr.bas"'
SPACE, CAPS = 128, 135                                  # ZEsarUX's utils.h, enum util_teclas
failed = []

def read(p):
    with open(p, 'rb') as f: return f.read()

def check(what, ok):
    print('  ok  ' if ok else ' FAIL ', what, flush=True)
    if not ok: failed.append(what)

# ---- the card
def mt(cmd, *args, **kw):
    return subprocess.run([cmd, '-i', f'{CARD}@@{OFFSET}', *args], env=dict(os.environ, MTOOLS_SKIP_CHECK='1'),
                          capture_output=True, **kw)
def get(p):
    r = mt('mtype', '::' + p); return r.stdout if r.returncode == 0 else None
_made = set()
def put(p, data):
    d = ''
    for part in p.split('/')[1:-1]:
        d += '/' + part
        if d.lower() not in _made: mt('mmd', '-D', 's', '::' + d); _made.add(d.lower())
    with tempfile.NamedTemporaryFile(dir=WORK) as t:
        t.write(data); t.flush(); mt('mcopy', '-o', t.name, '::' + p, check=True)

def tap(text):
    """A tape with one BASIC program that starts itself: 10 PRINT text, 20 PAUSE 0."""
    code = b''
    for n, line in ((10, b'\xf5"' + text.encode() + b'"\r'), (20, b'\xf20\x0e\0\0\0\0\0\r')):
        code += struct.pack('>H', n) + struct.pack('<H', len(line)) + line
    def block(flag, d):
        b = bytes([flag]) + d; x = 0
        for c in b: x ^= c
        return struct.pack('<H', len(b) + 1) + b + bytes([x])
    return block(0, b'\0test      ' + struct.pack('<HHH', len(code), 10, len(code))) + block(255, code)

def snapshot():
    """A 48K .z80 that sets a red border for ever."""
    h = bytearray(30); h[6:8] = struct.pack('<H', 0x8000); h[8:10] = struct.pack('<H', 0xff00); h[29] = 1
    ram = bytearray(49152); ram[0x4000:0x4006] = bytes([0x3e, 2, 0xd3, 0xfe, 0x18, 0xfa]); ram[6144:6912] = b'\x38' * 768
    return bytes(h + ram)

# ---- the emulator
class Next:
    def __init__(self):
        self.p = subprocess.Popen(['./zesarux', '--noconfigfile', '--nowelcomemessage', '--machine', 'tbblue', '--vo', 'null',
            '--ao', 'null', '--enable-mmc', '--mmc-file', CARD, '--enable-divmmc-ports', '--tbblue-autoconfigure-sd-already-asked',
            '--enable-remoteprotocol'], cwd=SRC, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        time.sleep(22); self.z = Z()
        self.keys('\n', 300); time.sleep(3); self.keys('y', 300); time.sleep(22)      # the video test, then the welcome
        self.keys(' ', 300); time.sleep(6)
    def keys(self, s, t=150):
        for i in range(0, len(s), 5):                   # (it loses keys sent in longer runs)
            c = s[i:i + 5]
            self.z.cmd(f'send-keys-ascii {t} ' + ' '.join(str(13 if q == '\n' else ord(q)) for q in c), 1)
            time.sleep(len(c) * t / 1000 * 2.2 + .3)
    def each(self, s):
        for c in s: self.keys(c); time.sleep(1)
    def brk(self):
        for k, d in ((CAPS, 1), (SPACE, 1), (SPACE, 0), (CAPS, 0)): self.z.cmd(f'send-keys-event {k} {d}', 1); time.sleep(.5 if d else 0)
        time.sleep(4)
    def delete(self):
        for k, d in ((CAPS, 1), (48, 1), (48, 0), (CAPS, 0)): self.z.cmd(f'send-keys-event {k} {d}', 1); time.sleep(.2)
        time.sleep(.3)
    def shot(self, name):
        bmp = os.path.join(WORK, 'shot.bmp')
        if os.path.exists(bmp): os.remove(bmp)
        self.z.cmd(f'save-screen {bmp}', 4)
        for _ in range(20):
            try: im = Image.open(bmp); im.load(); break
            except Exception: time.sleep(.5)
        im = im.convert('RGB'); im.save(os.path.join(WORK, name + '.png')); return im
    def text(self): return self.z.cmd('get-ocr', 3)
    def basic(self): self.keys('n'); time.sleep(4)
    def off(self): self.p.kill(); self.p.wait(); time.sleep(1)


OWN = 'North.dsk'                                       # a disk with one 4K sector a track, which NextZXOS cannot load
def own_disk():
    head = b'EXTENDED CPC DSK File\r\nDisk-Info\r\n'.ljust(34) + b'test'.ljust(14) + bytes([2, 1, 0, 0, 17, 17]); head = head.ljust(256, b'\0')
    track = lambda t: (b'Track-Info\r\n\0\0\0\0' + bytes([t, 0, 0, 0, 5, 1, 82, 229, t, 0, 1, 5, 0, 0, 0, 16])).ljust(256, b'\0') + bytes(4096)
    return head + track(0) + track(1)

def make_card(menu=None):
    shutil.copy(os.path.join(SRC, 'tbblue.mmc'), CARD); tree = os.path.join(WORK, 'tree'); shutil.rmtree(tree, ignore_errors=True)
    games = {'My tapes/Alpha (1984)(Me)[48K].tap': tap('LAUNCHED 48K'), 'My tapes/Beta (1986)(Me)[128K].tap': tap('LAUNCHED 128K'),
             'snaps/red.z80': snapshot(), 'disks/' + OWN: own_disk(), 'cover/two demos, v1.tzx': read(ROOT + '/tzxbrowser/package/TZXTEST/DEMO.TZX')}
    for p, d in games.items():
        p = os.path.join(tree, p); os.makedirs(os.path.dirname(p), exist_ok=True)
        with open(p, 'wb') as f: f.write(d)
    print(subprocess.run([sys.executable, ROOT + '/smartloader.py', tree], capture_output=True, text=True, check=True).stdout)
    for r, _, fs in os.walk(tree):
        for f in fs: put('/' + os.path.relpath(os.path.join(r, f), tree).replace(os.sep, '/'), read(os.path.join(r, f)))
    if menu: put('/NEXTZXOS/enMenus.cfg', menu)

def go(folder, down=0):
    n = Next(); n.keys('s'); time.sleep(6); n.keys('0'); time.sleep(1); n.keys(folder); time.sleep(1); n.keys('\n'); time.sleep(2)
    if down: n.each('6' * down)
    n.shot('list-' + folder); n.keys('\n'); return n

def main():
    print('files in', WORK); make_card(); check('there is no main menu file yet', get('/NEXTZXOS/enMenus.cfg') is None)
    n = Next(); n.basic(); n.keys('cd "/smartldr"\n'); time.sleep(2); n.keys('load "install.bas"\n'); time.sleep(26); n.shot('install'); n.off()
    cfg = get('/NEXTZXOS/enMenus.cfg') or b''; check('the main menu has the item, once', cfg.count(ITEM) == 1)
    check('and is otherwise the standard one', cfg.replace(ITEM + b'\r\n', b'').replace(ITEM + b'\n', b'') == get('/NEXTZXOS/enMenus-example.cfg'))
    for f, src in (('/DOT/SMARTLDR', 'SMARTLDR'), ('/DOT/TZXUTIL', 'tzxbrow/TZXUTIL'), ('/DOT/FDCEMU', 'fdcemu/FDCEMU'), ('/TZXBROW/CHAIN.BAS', 'tzxbrow/CHAIN.BAS')):
        check(f + ' is installed', get(f) == read(f'{ROOT}/card/smartldr/{src}'))
    n = Next(); n.shot('menu'); n.keys('s'); time.sleep(6); n.shot('top'); n.off()
    n = go('m'); time.sleep(20); n.shot('tap48'); check('a 48K tape starts', 'LAUNCHED 48K' in n.text()); n.off()
    n = go('m', 1); time.sleep(20); n.shot('tap128'); check('a 128K tape starts', 'LAUNCHED 128K' in n.text()); n.off()
    n = go('s'); time.sleep(15); im = n.shot('snap'); check('a snapshot starts', im.getpixel((5, 300))[0] > 150 and im.getpixel((5, 300))[1] < 40); n.off()
    n = go('d'); time.sleep(15); n.shot('disk'); check('a disk of its own format goes to FDCEMU', '128 +2A' in n.text() and 'Loader' in n.text()); n.off()
    n = go('c'); time.sleep(20); n.shot('tzx'); t = n.text(); check('a TZX opens in the TZX Browser', 'FIRST' in t and 'SECOND' in t); n.off()
    r = get('/smartldr/RECENTS.DAT'); check('the games are in recently played', r and r[0] == 5)
    print('all passed' if not failed else f'{len(failed)} FAILED: ' + '; '.join(failed)); sys.exit(bool(failed))

if __name__ == '__main__': main()
