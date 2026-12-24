#!/bin/sh
set -eu
cd "$(dirname "$0")"
# Requires Remy Sharp's txt2bas CLI (npm install --global txt2bas).
dir=package/TZXBROW
for name in BROWSE DEMOCALL DEMORET; do
  txt2bas -i "$dir/$name.TXT" -t
  txt2bas -i "$dir/$name.TXT" -o "$dir/$name.BAS" -A 10
done
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT HUP INT TERM
sed 's/^#autostart 10$/#autostart 15/' "$dir/BROWSE.TXT" > "$tmp"
txt2bas -i "$tmp" -t
txt2bas -i "$tmp" -o "$dir/CHAIN.BAS" -A 15
