# Problems, and uninstalling

| Message | What to do |
|---|---|
| `Smart Loader has no list yet` | It is the first time, or the games card is not in: then BREAK, and put it in. |
| `Not enough memory: restart the Next` | Do that. A 1MB Next is just enough for about 14,000 games; for more, make the list on a computer. |
| `Stopped: ...`, `Cannot write in smartldr: card full?` | The list is as it was. |
| `That did not work: is the Wi-Fi on?` | Nothing was changed. Try GetIt or `.http` itself, or install by hand. |
| `GAMES.DAT is not this version's` | Run the newest `install.bas`, then press 2 and 1, or run `smartloader.py`. |
| `No c:/machines/next/enNextZX.rom` | A NextZXOS file, with the letters' shapes, is missing: restore it from the NextZXOS distribution. |
| `Smart Loader: not enough memory` | Restart the Next and try again. |
| `Cannot write c:/tmp/smartgo.bas` | The C: card is full or write-protected. |
| `The main menu is full` | It takes ten items. Remove one from `c:/nextzxos/enMenus.cfg` and run `install.bas` again. |
| `Cannot write enMenus.cfg` | Copy `c:/nextzxos/enMenus.cfg.pre-smart` over `enMenus.cfg`. |

| What happens | Why |
|---|---|
| The TZX loader cannot reach the Pi | Wait a few seconds after switching on, then try again. |
| No AY sound, or the wrong machine | SYMBOL SHIFT + ENTER on the game, then 128K or 48K. It is remembered. |
| A TAP stops while loading | It may read the tape with its own code. SYMBOL SHIFT + ENTER, and turn on "Load using Pi audio", or use a TZX of it. |
| "This program has attempted to access the +3 FDC hardware" | SYMBOL SHIFT + ENTER on the disk, then 2, FDCEMU. |
| A disk stops at "Insert tape" in FDCEMU | It does not start by itself on a real +3 either. |
| A disk image over 512K does not start in FDCEMU | That is its limit. |
| A game you added is not in the list | Press 2 on the first screen, then 1. |

## Uninstall
In NextBASIC:

    COPY "c:/nextzxos/enMenus.cfg.pre-smart" TO "c:/nextzxos/enMenus.cfg"
    ERASE "c:/dot/SMARTLDR"
    ERASE "c:/dot/SMARTSCN"
    ERASE "c:/nextzxos/smartldr.bas"
    ERASE "c:/nextzxos/smarttzx.bas"
    ERASE "c:/nextzxos/enMenus.cfg.pre-smart"

The first line puts back the menu as it was when Smart Loader was first installed. If you have changed the menu since,
delete the `S_mart Loader` line from `enMenus.cfg` instead. The TZX Browser is `c:/dot/TZXUTIL` and the folder `c:/TZXBROW`;
FDCEMU is `c:/dot/FDCEMU`. Then delete the folder `smartldr` from the games card.
