FDCEMU - +3 disk controller emulator for the ZX Spectrum Next (EXPERIMENTAL)
Earlier versions have run games on a real Next. The latest changes have only
been tested in a simulation.

Install: copy this folder to the SD card and run install.bas from the Browser.
         (Or copy FDCEMU to c:/dot by hand.)
Use:     .fdcemu game.dsk
         .fdcemu sidea.dsk sideb.dsk
         .fdcemu - game.dsk
         The +3 starts and goes straight to its Loader.
         With -, it starts the disk only if it has a format of its own, which
         NextZXOS cannot load; for any other it does nothing.
Sides:   when a game asks you to turn the disk over, hold D and tap the NMI
         button, then carry on as the game says. Do it again to go back.
         "SIDE A" or "SIDE B" shows for a second to confirm. Don't swap before
         the game asks: it would read the wrong side. If the first name ends
         "A.dsk", the matching "B.dsk" is loaded automatically.
Options: tap the NMI button on its own. D disk side, S speed, L and R joystick
         types, K sets the keys a joystick presses
         (press K, then L or R, then the six keys), ENTER back to the game.
         Q then Y quits: it hard resets the Next into NextZXOS.
         Settings last until the Next is reset. The usual NextZXOS menu is
         not available, as the Next has become a +3.
Sizes:   one image up to 512K, or two image files up to 256K each.
         The ROM defaults to c:/machines/next/plus3.rom (64K). Another can be
         given as the last argument; it must end ".rom". Quote spaces.
         Loading is slower than on a real +3.
Browser: add this line to c:/nextzxos/enBrowsext.cfg :

         FDCEmu:f.dsk:<cls:.fdcemu "|"

After:   quit from the options panel (Q), hold the reset button, or power
         cycle. A short reset only restarts the +3.

Needs a core with I/O traps (NextRegs D8-DA, marked experimental).

Supported: specify, sense drive, sense interrupt, recalibrate, seek, read ID,
read data, read deleted data, read track, write data, write deleted data,
format track, the three scan commands, CRC errors, deleted marks, weak
sectors, oversized sectors, overrun, double sided images.

WRITES ARE NOT SAVED TO THE SD CARD. They change the copy in memory, so a game
can save and reload during one session. A reset loses them.
Format only works if the new layout fits in the space the track already has,
and cannot format a track that is unformatted in the image.
Double sided images are limited to 83 tracks in total and 512K, so 40 track
disks work but 80 track (720K) disks do not.
Drive B requests are served by the disk in the emulated drive.

Build (pasmo):  pasmo handler.asm handler.bin ; pasmo fdcemu.asm FDCEMU

Changes in this copy
 - The side is reported in the results of each command, so double sided disks
   start (+3DOS retried for ever on side 1).
 - The +3 menu's Loader is chosen by itself; - as the first argument.
 - NMI opens the options panel; D held with NMI swaps the disk.
Original: https://github.com/chris-y/fdcemu (v8)
