# Smart Loader for the ZX Spectrum Next

A games menu for your SD card. It shows your folders of games with their loading screens beside them, finds any title,
keeps favourites and recently played, and starts each game with NextZXOS's own loader for its type.

- **Your card, as it is.** Nothing is moved or renamed. A small program on your computer looks at the card and writes the
  list.
- **Tapes, disks, snapshots and NEX files:** `.tap` `.tzx` `.dsk` `.z80` `.sna` `.nex`
- **TZX tapes with several programs:** pick one, and only that part is played (the TZX Browser, included).
- **+3 disks that NextZXOS cannot read** start through an emulated +3 disk controller (FDCEMU, included), by themselves.
- **Loading screens** come from your own tapes and snapshots.

No games, pictures or ROMs are included.

## What you need
- A ZX Spectrum Next with NextZXOS. TZX tapes also need its Raspberry Pi accelerator, as they do in NextZXOS.
- Your games in folders on an SD card: the Next's own, or a second one.
- Python 3 on a computer, from [python.org](https://www.python.org/downloads/) if you do not have it. Nothing else.

## Install
1. Download `smart-loader-1.0.zip` from the [latest release](https://github.com/Kejoxen1138/smart-loader/releases/latest) and
   unpack it.
2. Put the card in your computer. In a terminal, in the unpacked folder:

   | | |
   |---|---|
   | Mac | `python3 smartloader.py /Volumes/MYCARD` |
   | Windows | `py smartloader.py E:` |
   | Linux | `python3 smartloader.py /media/me/MYCARD` |

   It lists every folder at the top of the card that has games in it, except NextZXOS's own. To choose, name them:
   `python3 smartloader.py /Volumes/MYCARD Games "Cover tapes"`
3. Eject the card, put it in the Next, open the folder `smartldr` in the Browser and run `install.bas`.
4. Choose **Smart Loader** in the main menu.

**When your games change,** do step 2 again. Favourites and recently played stay. Step 3 is only for the first time and
after an update of Smart Loader.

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

A Kempston joystick moves, turns the page and plays.

In a disk game started through FDCEMU, tap NMI for its options: disk side, speed, joysticks, the keys a joystick presses,
and Quit. When the game asks you to turn the disk over, and not before, hold D and tap NMI.

## Good to know
- **128K or 48K.** A TAP with `(128K)` or `(48K)` in its name starts in that mode. For others NextZXOS asks the first time
  and remembers. `--tap 128` or `--tap 48` chooses for all of them.
- **Your own pictures and text.** `Jetpac.scr` beside `Jetpac.tap` is its picture, and `Jetpac.txt` its description.
- **The folders you name** and `--tap` are remembered for the next time. `all` goes back to every folder.
- **Titles, pictures and folder pictures of your own** can be put in `smartldr/details.tsv`: see `docs/HOW-IT-WORKS.md`.
- **Left out:** a folder path over 57 letters, a file name over 109, or letters outside plain ASCII. The program says how
  many, and lists them in `smartldr/left-out.txt`.
- **What a disk game saves is lost** when you leave FDCEMU.

More: [problems and uninstalling](docs/TROUBLESHOOTING.md), [how it works](docs/HOW-IT-WORKS.md).

## Has it been tested?
Yes, on a real ZX Spectrum Next with a card of 14,683 games on 24 December 2026: installing, TAP, TZX, snapshots, ordinary +3
disks, and disks that need FDCEMU. NEX files have not been tried. Please [report](https://github.com/Kejoxen1138/smart-loader/issues) what goes wrong.

## Credits and licences
The launcher is **GPL-3.0-or-later**, as it follows [NXC Games](https://github.com/jattree/nxc). FDCEMU is by
[Chris Young](https://github.com/chris-y/fdcemu), public domain, with changes listed in `fdcemu/README.txt`. The rest is
**MIT**. Details are in [LICENSE](LICENSE). Smart Loader was written with the help of Claude (Anthropic).
