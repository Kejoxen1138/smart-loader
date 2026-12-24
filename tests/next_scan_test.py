#!/usr/bin/env python3
"""On real NextZXOS, in ZEsarUX: the first run with no list, new games, and updates over a pretend Wi-Fi chip. SPDX-License-Identifier: MIT

    python3 tests/next_scan_test.py ZESARUX_SRC [WORK_DIR]

As next_test.py. For the updates ZEsarUX's uartbridge.c needs a line at the start of uartbridge_available(), as it can only
be told of a serial port in its menus:
    static int t; if (!t && getenv("UART")) { t = 1; strcpy(uartbridge_name, getenv("UART")); uartbridge_enable(); }
"""
import io, os, shutil, struct, subprocess, sys, time, zipfile
from next_test import *
import esp, next_test
BASE = os.path.join(next_test.WORK, 'base.mmc'); CARD = next_test.CARD
def lines(n): return [l.rstrip() for l in n.text().split('\n') if l.strip()]
def package(version):                                   # the zip that release.sh makes, with another version in it
    z = io.BytesIO(); names = subprocess.run(['git', 'ls-files'], cwd=ROOT, capture_output=True, text=True, check=True).stdout.split('\n')
    with zipfile.ZipFile(z, 'w', zipfile.ZIP_DEFLATED) as f:
        for n in sorted(x for x in names if x and not x.startswith('download')): f.writestr('smart-loader/' + n, version if n == 'z-version.txt' else read(f'{ROOT}/{n}'))
    return z.getvalue()

shutil.copy(os.path.join(next_test.SRC, 'tbblue.mmc'), CARD)
pic = bytes(range(1, 65)) * 96 + b'\x38' * 768; block = b'\xff' + pic + b'\0'
put('/My tapes/Alpha (1984)(Me)[48K].tap', tap('LAUNCHED 48K')); put('/My tapes/Beta (1986)(Me)[128K].tap', struct.pack('<H', len(block)) + block + tap('LAUNCHED 128K'))
for r, _, fs in os.walk(ROOT + '/card'):
    for f in fs: put('/downloads/smart-loader/' + os.path.relpath(os.path.join(r, f), ROOT), read(os.path.join(r, f)))
put('/downloads/smart-loader/install.bas', read(ROOT + '/install.bas'))
n = Next(); n.basic(); n.keys('cd "/downloads/smart-loader"\n'); time.sleep(2); n.keys('load "install.bas"\n'); time.sleep(18); n.off()
check('the installer at the top of the zip installs', get('/DOT/SMARTSCN') == read(ROOT + '/card/smartldr/SMARTSCN'))
n = Next(); n.keys('s'); time.sleep(6); n.shot('first'); check('with no list it offers to look for games', 'no list yet' in n.text()); n.keys('\n'); time.sleep(14); n.shot('scan')
check('it finds them', ' 0 gone' in n.text()); n.keys(' '); time.sleep(6); n.keys('m'); n.keys('\n'); time.sleep(2); n.each('6'); n.shot('scanned'); n.keys('\n'); time.sleep(20)
check('and they start', 'LAUNCHED 128K' in n.text()); n.off(); d = get('/smartldr/GAMES.DAT'); i = d.index(b'Beta (1986)'); p = d[i + 63:i + 74].decode()
check('a tape has its loading screen', get(f'/smartldr/scr/{p}.scr') == pic); shutil.copy(CARD, BASE)
k = (i - 4096) // 256; put('/smartldr/FAVS.DAT', struct.pack('<2H', 1, k)); put('/My tapes/Aardvark.tap', tap('LAUNCHED new'))
n = Next(); n.keys('s'); time.sleep(6); n.keys('2'); time.sleep(4); n.keys('1'); time.sleep(12); n.shot('new'); check('key 2 finds a new game', ': 1 new, 0 gone' in n.text()); n.off()
check('a favourite is the same game after it', get('/smartldr/FAVS.DAT') == struct.pack('<2H', 1, k + 1))
whole = package(b'9.9\n'); hurt = bytearray(whole); j = whole.index(b'card/smartldr/SMARTSCN') + 3000; hurt[j:j + 40] = bytes(40)
for name, f, says in (('half', whole[:len(whole) // 2], 'did not work'), ('damaged', bytes(hurt), 'did not work'), ('missing', None, 'did not work'), ('the same version', package(read(ROOT + '/z-version.txt')), 'have the newest'), ('a new version', whole, 'Version 9.9')):
    shutil.copy(BASE, CARD); next_test._made.clear(); put('/nextzxos/smartldr.url', b'updates.test\n/z\n'); put('/dot/FDCEMU', b'old'); os.environ['UART'] = esp.serve({('updates.test', '/z'): f} if f else {})
    n = Next(); n.keys('s'); time.sleep(5); n.keys('2'); time.sleep(4); n.keys('2'); time.sleep(100 if f else 15); n.shot('update-' + name.split()[-2 if ' ' in name else 0]); check(f'an update that is {name}: "{says}"', says in n.text())
    n.keys('\n'); time.sleep(22); n.off(); check('  ' + ('is installed' if 'new v' in name else 'changes nothing'), (get('/dot/FDCEMU') == b'old') != ('new v' in name))
print('all passed' if not failed else f'{len(failed)} FAILED: ' + '; '.join(failed)); sys.exit(bool(failed))
