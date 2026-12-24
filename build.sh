#!/bin/sh
# Rebuilds card/smartldr from source. Needs sjasmplus, txt2bas (npm), pasmo; the TZX Browser has its own build.py (SDCC).
set -eu
cd "$(dirname "$0")"
out="$PWD/card/smartldr"
mkdir -p "$out/tzxbrow" "$out/fdcemu"
(cd launcher
 sjasmplus --nologo --msg=err --raw="$out/SMARTLDR" smartldr.asm
 for n in smartldr smarttzx install; do txt2bas -t -i $n.txt; txt2bas -i $n.txt -o "$out/$n.bas"; done
 txt2bas -i root.txt -o ../install.bas)
python3 smartloader.py --version | sed "s/.* //" > z-version.txt
# (python3 scanner/build.py makes this one, with SDCC)
cp scanner/SMARTSCN "$out/"
(cd fdcemu; pasmo handler.asm handler.bin; pasmo fdcemu.asm "$out/fdcemu/FDCEMU"; rm handler.bin; cp README.txt LICENSE "$out/fdcemu/")
cp tzxbrowser/package/DOT/TZXUTIL tzxbrowser/package/TZXBROW/CHAIN.BAS tzxbrowser/package/TZXBROW/BROWSE.BAS "$out/tzxbrow/"
