# How it works

```
main menu item          c:/nextzxos/enMenus.cfg
  -> smartldr.bas       finds the drive with smartldr/GAMES.DAT and runs .smartldr D
    -> .smartldr        the list; writes the choice to c:/tmp/smartgo.bas and returns
    -> .smartscn        if there is no list, or for key 2: makes smartldr/GAMES.DAT
  <- smartldr.bas       MERGEs that file: m (mode), d$ (folder), f$ (file)
    -> tapload.bas ...  NextZXOS's own loader for the file's type
```

A dot command has 8K and must return to BASIC, so it only shows the list; BASIC starts the game. `smartgo.bas` is a +3DOS
BASIC file with no lines, only variables and a `$80` end mark: MERGE keeps variables, where LOAD would clear them.

| Mode | File | Started by |
|---|---|---|
| 1, 19, 9 | TAP: 128K, 48K, not known | `tapload.bas` |
| 2 | TZX | the TZX Browser, `smarttzx.bas`, then `tzxload.bas` |
| 3 | disk image | `.fdcemu -`, which starts it if a track is not nine 512 byte sectors or has deleted data; else `booter.bas` |
| 15 | NEX | `.nexload` |
| 16 | snapshot | `snapload.bas` |
| 20 | (key 2) | `smartldr.bas`: `.smartscn`, or an update |

128 is added if SYMBOL SHIFT is held: the loader's options are shown, even if it has some saved.

NextZXOS's Browser starts a loader with `LOAD "tapload.bas":f$=...:adj=0:GO TO 1`, as a direct command. A program cannot:
LOAD would replace it. So `smartldr.bas` has only lines from 9000, MERGEs the loader (lines 10 to 3970) into itself and goes
to its start. Options are kept with NextZXOS's `.metadata`; for a game that has none, `smartldr.bas` saves the mode first, in the
form the loader itself uses. The hand-off to the TZX Browser is in
[tzxbrowser/docs/INTEGRATION.md](../tzxbrowser/docs/INTEGRATION.md).

## GAMES.DAT
Numbers are little-endian; texts are ASCII, padded with zeros.

| At | |
|---|---|
| 0 | `ZXG3`, u16 games, u8 folders, u8 index blocks, u8 the search's folder; to 256 |
| 256 | 80 folders of 48 bytes: name 28, picture 12, u16 first game, u16 games, u8 first child, u8 children, u8 parent, u8 key |
| 4096 | the games, 256 bytes each: title 63, picture 12, description 12, mode 1, folder 58, file 110 |
| then | the titles for searching, in blocks of 6144: capitals and digits alone, a 0 after each, `$FF` after the last |

Folder 0 is the first screen. A folder's children are together, and so are its games. Key: a letter's folder has the letter
(`#` for 0-9), 1 is favourites, 2 recently played, 3 search, 4 any other. A picture or description is `xx/yyyyyyyy`, for
`scr/xx/yyyyyyyy.scr` or `desc/xx/yyyyyyyy.txt`. `FAVS.DAT` and `RECENTS.DAT` are a count and that many game numbers, u16;
`smartloader.py` renumbers them when it makes a new list.

`smartloader.py` keeps the card's own folders where it can. A folder with very many subfolders, or one for every game, becomes
A to Z, and so do the largest ones if there are more than 80 in all.

A game's last byte, 255, is 1 if its picture has not been looked for yet; only the scanner on the Next leaves that.

## The scanner on the Next
`.smartscn D` makes the same list as `smartloader.py`, with the same rules, for the card in drive D. `tests/test_scanner.py` compares the
two. It is a dot command of 40K: 8K at $2000 with the start-up code, the variables and the stack, 8K at $8000, and three parts of 8K
that take turns at $A000. Its tables are in 8K pages from NextZXOS, about 71 of them for 14,700 games.

1. It reads the list there is, and `details.tsv` for the lines that say `hide`. A game in the list keeps its title, picture and mode.
2. It goes through the folders. A file is known by the CRC-32 of its path. New ones go to `NEWGAMES.TMP`.
3. If anything is new or gone, it sorts, writes `GAMES.NEW` with its header last, and then puts it in place of `GAMES.DAT`. BREAK before
   that changes nothing. Favourites and recently played get their new numbers.
4. It looks for the new games' pictures and descriptions and writes each into the finished list.

The two sort alike to 24 letters and digits of a title. Titles and folder pictures from `details.tsv` are only read by
`smartloader.py`; the Next keeps what is in the list.

## Updates over Wi-Fi
`smartldr.bas` gets a zip with NextZXOS's `.http` and unpacks it to `c:/tmp` with `.unzip`, which checks each file's CRC. The last file in the zip is
`z-version.txt`; the old one is erased first, so if a new one is there the whole zip came. Then it asks, and runs the new `install.bas`.
The Next has no TLS, so nothing proves who sent the file: the same goes for all that GetIt brings.

The zip comes from GetIt's server, which fetches `download/smart-loader.zip` from this repository. For another place, put a host and
a path, a line each, in `c:/nextzxos/smartldr.url`.

## details.tsv
What to show in place of what `smartloader.py` finds: text with tabs, UTF-8, a line for each file or folder.

    My games/A/Ant Attack.tap<tab>Ant Attack (1983)<tab>000/00201<tab>000/00201<tab>48
    My games/A/<tab><tab>000/00201

A file's path on the card, its title, its picture and its description (in `smartldr/scr` and `smartldr/desc`, without the ending,
11 letters at most), and `48`, `128` or `ask` for a TAP, or `hide` to leave any file out. A folder ends in `/` and has only a picture. Leave empty what is to stay
as found; a line for a file that is not there does nothing.

## Building
`./build.sh` rebuilds `card/smartldr`: it needs [sjasmplus](https://github.com/z00m128/sjasmplus),
[txt2bas](https://github.com/remy/txt2bas) and [pasmo](https://pasmo.speccy.org). `python3 scanner/build.py` makes the scanner, with
[SDCC](https://sdcc.sourceforge.net) 4.2. Tests:

    python3 tests/test_smartloader.py
    cc -O2 -w -o scan-z80 tests/scan-z80.c tzxbrowser/tests/z80/z80.c && python3 tests/test_scanner.py "./scan-z80 scanner/SMARTSCN"
    python3 tests/next_scan_test.py ZESARUX_SRC
    python3 tests/next_test.py ZESARUX_SRC      # on NextZXOS in the ZEsarUX emulator, about ten minutes
    cd tzxbrowser && cc -DHOST -O2 src/tzxutil.c -o tzxutil-host && for t in tests/test_*.py; do python3 $t; done

## Three things to know about NextZXOS
- A dot command that opens a file on a drive letter that does not exist can crash it; BASIC reports an error. So BASIC
  looks for the card.
- `IDE_BANK` takes its inputs in the alternate registers but answers in the normal ones.
- `.http` goes wrong if `Content-Length` is the last header of the answer.
