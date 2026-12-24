#!/bin/sh
# Makes download/smart-loader.zip from the last commit. Its address never changes, so GetIt always has the version on main:
# https://raw.githubusercontent.com/Kejoxen1138/smart-loader/main/download/smart-loader.zip
set -eu
cd "$(dirname "$0")"
python3 tests/test_smartloader.py
[ "$(cat z-version.txt)" = "$(python3 smartloader.py --version | sed "s/.* //")" ]; grep -q "v\$=\"$(cat z-version.txt)\"" launcher/smartldr.txt
[ "$(git ls-files | grep -v ^download | tail -1)" = z-version.txt ]        # updates need it to be the last
git archive --format=zip --prefix=smart-loader/ -o download/smart-loader.zip HEAD
git add download/smart-loader.zip
git commit -m "download/smart-loader.zip: $(python3 smartloader.py --version)"
