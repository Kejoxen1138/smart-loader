# Smart Loader for the ZX Spectrum Next

A games menu for your SD card. It shows your folders of games with their loading screens beside them, finds any title,
keeps favourites and recently played, and starts each game with NextZXOS's own loader for its type.

- **Your card, as it is.** Nothing is moved or renamed. Smart Loader looks at the card on the Next itself and makes the list.
  No computer is needed.
- **Tapes, disks, snapshots and NEX files:** `.tap` `.tzx` `.dsk` `.z80` `.sna` `.nex`
- **TZX tapes with several programs:** pick one, and only that part is played (the TZX Browser, included).
- **+3 disks that NextZXOS cannot read** start through an emulated +3 disk controller (FDCEMU, included), by themselves.
- **Loading screens** come from your own tapes and snapshots.

No games, pictures or ROMs are included.

## What you need
- A ZX Spectrum Next with NextZXOS. TZX tapes also need its Raspberry Pi accelerator, as they do in NextZXOS.
- Your games in folders on an SD card: the Next's own, or a second one.

## Install
1. Download [smart-loader.zip](https://github.com/Kejoxen1138/smart-loader/raw/main/download/smart-loader.zip), unpack it and copy the
   folder `smart-loader` to the Next's own SD card, anywhere.
2. On the Next, open that folder in the Browser and run `install.bas`.
3. Choose **Smart Loader** in the main menu. The first time, it looks for your games: in every folder at the top of the
   card, except NextZXOS's own.

A few hundred games take a minute or two, most of it for their pictures. BREAK stops at the pictures, and it goes on with the
rest the next time you look for games.

**When your games change,** press 2 on the first screen, then 1. Favourites and recently played stay.

**A newer Smart Loader:** press 2, then 2. This needs the Next's Wi-Fi, and will work once Smart Loader is on GetIt. Until then,
do steps 1 and 2 again.

### From a computer instead
For a very large collection a computer is quicker. With Python 3 and the card in it, in the unpacked folder:

| | |
|---|---|
| Mac | `python3 smartloader.py /Volumes/MYCARD` |
| Windows | `py smartloader.py E:` |
| Linux | `python3 smartloader.py /media/me/MYCARD` |

To choose folders, name them: `python3 smartloader.py /Volumes/MYCARD Games "Cover tapes"`. The Next keeps to those too. You can
use both ways, in any order.

## Keys
| Key | |
|---|---|
| Up, down / left, right | move / turn the page |
| ENTER or SPACE | open a folder, or play |
| SYMBOL SHIFT + ENTER | options: 128K or 48K, joystick, speed; for a disk, NextZXOS or FDCEMU |
| BREAK | back a folder; from the first screen, out |
| 9 | search |
| 0 | the first screen |
| A to Z | go to that letter |
| F / I | favourite, or not / the whole description |
| 1 | help |
| 2 | look for new games, or get a newer Smart Loader |

A Kempston joystick moves, turns the page and plays.

In a disk game started through FDCEMU, tap NMI for its options: disk side, speed, joysticks, the keys a joystick presses,
and Quit. When the game asks you to turn the disk over, and not before, hold D and tap NMI.

## Good to know
- **128K or 48K.** A TAP with `(128K)` or `(48K)` in its name starts in that mode. For others NextZXOS asks the first time
  and remembers. On a computer, `--tap 128` or `--tap 48` chooses for all of them.
- **Your own pictures and text.** `Jetpac.scr` beside `Jetpac.tap` is its picture, and `Jetpac.txt` its description.
  On the Next they are read when the game is new; the computer looks each time.
- **The folders you name** and `--tap` are remembered, on the Next too. `all` goes back to every folder.
- **Titles, pictures and folder pictures of your own** can be put in `smartldr/details.tsv`: see `docs/HOW-IT-WORKS.md`.
- **Left out:** a folder path over 57 letters, a file name over 109, or letters outside plain ASCII. It says how many; on a
  computer, `smartldr/left-out.txt` lists them.
- **What a disk game saves is lost** when you leave FDCEMU.

More: [problems and uninstalling](docs/TROUBLESHOOTING.md), [how it works](docs/HOW-IT-WORKS.md).

## Has it been tested?
Yes, on a real ZX Spectrum Next with a card of 14,683 games on 24 December 2026: installing, TAP, TZX, snapshots, ordinary +3
disks, and disks that need FDCEMU. New in 1.1 and so far tried only in an emulator: looking for
games on the Next, and updates. NEX files have not been tried. Please [report](https://github.com/Kejoxen1138/smart-loader/issues) what goes wrong.

## Credits and licences
The launcher is **GPL-3.0-or-later**, as it follows [NXC Games](https://github.com/jattree/nxc). FDCEMU is by
[Chris Young](https://github.com/chris-y/fdcemu), public domain, with changes listed in `fdcemu/README.txt`. The rest is
**MIT**. Details are in [LICENSE](LICENSE). Smart Loader was written with the help of Claude (Anthropic).
