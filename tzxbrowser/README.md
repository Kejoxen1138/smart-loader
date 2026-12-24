# TZX Browser 0.3.3 for the ZX Spectrum Next

Part of Smart Loader, which installs it; it also works on its own. MIT licence, except the test's Z80 core in `tests/z80`
(MIT, Nicolas Allemand).

Experimental standalone tape-block browser for NextZXOS. Built for a Next with the stock Pi accelerator and AlpineNext; it does not need Wi-Fi, SSH, the HTTP tape player, or a new Pi image. It uses NextZXOS to index and extract a range of physical TZX blocks, then leaves loading to the existing stock TZX association.

## Integrating another frontend

For an automated loader-to-browser-to-loader round trip, use the [v1 handoff protocol](docs/INTEGRATION.md). It defines the two RAM-disk array files, the CHAIN.BAS entry point, and a callback returning the selected tape to the existing loader. A standalone round-trip demo is included. CHAIN.BAS skips both the file picker and the Y confirmation: ENTER builds and dispatches immediately. For the official stock loader, use the adjustment entry (`adj=1`) to reopen loading options even when PLAY.TZX has cached settings.

## Install on your **Next's main SD**, not the Pi microSD

Copy the **contents** of `package/` in this repository onto the root of your Next's main SD card (C:). Merge the existing DOT directory — don't replace or erase it. No original system files are changed. The new files are:

- `C:/DOT/TZXUTIL` — compiled Z80 dot command
- `C:/TZXBROW/BROWSE.BAS` — pre-tokenized NextBASIC program (launch directly)
- `C:/TZXBROW/BROWSE.TXT` — editable NextBASIC interface source
- `C:/TZXTEST/DEMO.TZX` — original two-program diagnostic tape
- `C:/TZXBROW/CHAIN.BAS` — caller-supplied tape browser entry point
- `C:/TZXBROW/DEMOCALL.BAS` and `DEMORET.BAS` — handoff smoke-test programs

The BAS file is already compiled, so no on-device conversion is necessary. From NextBASIC enter:

```
LOAD "C:/TZXBROW/BROWSE.BAS"
```

It should auto-start, and thereafter you can launch BROWSE.BAS from the usual NextOS Browser. If it returns to BASIC instead, enter RUN.

## How to use

Select a TZX outside C:/TZXBROW using the file picker. The menu initially lists only identifiable checksummed ROM BASIC program headers (a few bytes after the checksum are allowed), retaining the physical block numbers. If none exist, it opens the full block list. The compact start and stop maps are built once; the displayed page is cached in RAM and only the selection highlight and status are redrawn when stepping within a page.

- Up/down arrows or Q/A: select a start
- Left/right arrows or O/P: previous/next page
- F: switch between program-only and all-block views
- G: jump to the next identified BASIC program
- E: set the inclusive final block (all-block view only)
- C: restore automatic end selection
- ENTER: preview the selected range and confirm with Y
- N: choose another tape; X: leave

The automatic end is the first explicit unconditional STOP TAPE marker at or after the selected start that has another BASIC program next, or nothing more, after it; or end-of-file if there is none. A stop with more data after it is a multiload's pause before a level: it is kept inside the selection. A conditional stop-in-48K marker is intentionally not treated as an unconditional end. Switch to all blocks with F and use E to override the inferred boundary if more blocks are needed. All-block mode shows P BASIC headers, G group starts, T text metadata, S stop markers and ! flow-control/snapshot markers, plus raw data blocks. Custom loaders are not necessarily identifiable as named BASIC programs.

After a confirmed build the menu sets the current directory to C:/TZXBROW and returns to BASIC. In the normal NextOS Browser open **PLAY.TZX** with ENTER. The stock loader and Pi tape controls will work as usual. Hold Symbol Shift while pressing ENTER on PLAY.TZX to change previously cached loading options. Standalone BROWSE.BAS deliberately retains the manual stock-loader launch; the separate CHAIN.BAS entry automatically invokes the caller's callback instead.

The application owns INDEX.BIN and PLAY.TZX in this folder. INDEX.BIN is regenerated and PLAY.TZX is replaced only after Y confirmation. Do not store anything valuable at either of those names. Copy or rename PLAY.TZX if you want to keep a particular extract; the original TZX is always opened read-only. In the event of a reported SD write failure, do not launch the partial PLAY.TZX: rebuild it.

## Hardware smoke test

1. Launch BROWSE.BAS, select C:/TZXTEST/DEMO.TZX.
2. Expected entries: 00002 P BASIC FIRST; 00007 P BASIC SECOND.
3. Select block 7 (SECOND in the program list). Its automatic end should be block 10. Press ENTER, confirm Y.
4. Launch C:/TZXBROW/PLAY.TZX from the standard Browser.
5. The second program should load and print **SECOND PROGRAM**, without loading FIRST PROGRAM.
6. Reset to NextOS, run BROWSE.BAS again, and test a real CRASH cover tape.

If the BASIC frontend reports a runtime error, you can separately test the compiled dot command:

```
.tzxutil i "C:/TZXTEST/DEMO.TZX"
.tzxutil c 7 10 "C:/TZXTEST/DEMO.TZX"
```

The c command deliberately refuses to overwrite an existing PLAY.TZX. Only r (replace) may overwrite the application's reserved output.

## Native parser API

The parser is independent of the UI and intended to be reused from another NextBASIC frontend.

```
.tzxutil i "C:/absolute path/tape.tzx"
.tzxutil c 7 12 "C:/absolute path/tape.tzx"
.tzxutil r 7 0 "C:/absolute path/tape.tzx"
```

From BASIC, the stock .$ command passes a single-letter string variable to a dot command (see BROWSE.TXT). The index uses 32-byte fixed-size records; zero-based offsets 0–4 decimal block number, 5 space, 6 marker character, 7 space, 8–30 space-padded ASCII label, 31 space. Positions/ranges are one-based; final block 0 means EOF. The index can be opened as a binary file stream, seek to (block-1)*32, read 32 bytes. Quoted paths should be full drive-qualified absolute paths, no relative components. Scratch sources under C:/TZXBROW/ are rejected.

The engine copies the ten-byte TZX header and selected complete original block bodies without modifying timing or payload. It supports the known TZX 1.x block-length layouts, including standard/turbo ROM data, tones, pauses, groups, custom data, CSW, generalized recordings and several legacy extensions. It does not interpret the contents of turbo, compressed data or arbitrary custom loaders. Unknown block IDs, invalid lengths, malformed loop nesting, and partial slices containing jumps, calls, selections or snapshots fail safely. A slice starting inside a loop or ending before a loop close is rejected. Complete original tape ranges are permitted even if they contain flow-control. Group delimiters are informational rather than enforced (a slice can start at a BASIC header within a group). Maximum 9,999 blocks, files up to 2 GiB; limited by available SD space. Copying large tapes takes time. 

## Build and tests

`tests/test_native.py` runs the built `TZXUTIL` itself on a Z80 core: the host tests cannot see compiler faults (v0.3.2 was built wrongly by SDCC 4.2 and failed with "Truncated TZX block" on tapes with a header past 64K; fixed in v0.3.3).

Source is in `src/` and `package/TZXBROW/BROWSE.TXT`. Requires SDCC Z80 / sdasz80, Python 3 and a host C compiler for regressions. Rebuild BASIC with `./build-basic.sh` (requires Remy Sharp’s txt2bas CLI), or with the stock NextOS .txt2bas dot command.

```
python3 build.py
cc -DHOST -std=c99 -O2 -Wall -Wextra src/tzxutil.c -o tzxutil-host
python3 tests/test_tzx.py
python3 tests/test_native.py
python3 tests/test_menu_model.py
python3 tests/test_handoff_contract.py
```

The build produces package/DOT/TZXUTIL; the test script generates package/TZXTEST/DEMO.TZX and checks the host parser. All 13 host regression tests pass. Binary is 7,571 bytes (under the 8 KiB dot-command window); the build validates code and data placement and Intel HEX checksums. On a real Next, the index screen has been verified on a 51-block CRASH cover tape with a manually supplied full path. The bundled BAS is tokenized and syntax-validated using Remy Sharp’s open-source txt2bas parser and checked for valid +3DOS header and BASIC line records. The user reports v0.2 works on their physical Next. The host tests do not independently verify all hardware behaviours, custom loaders or stop/playback edge cases. The menu map model has six passing host tests and the handoff contract has three passing structural tests; these do not execute the BASIC program. No game assets are bundled.

This is a prototype, not a fully validated replacement for the official loader.

## Attribution

The BASIC interface is tokenized with [Remy Sharp’s txt2bas](https://github.com/remy/txt2bas). The native utility uses the documented NextZXOS/esxDOS API. No third-party game or tape content is included.
