# TZX Browser caller / loader handoff (v1)

It uses NextBASIC array files on the Next's volatile M: RAM disk. An incoming launch is a program replacement, not a subroutine:
BASIC variables and the caller's execution state must not be assumed to survive
LOAD. The callback is a new auto-starting program. Use a single in-flight
request; this is not a concurrent or persistent queue.

## Data flow

```
Game/cover tape frontend
  -> save m:tzxreq.tmp (original TZX, callback, contexts)
  -> LOAD C:/TZXBROW/CHAIN.BAS
TZX Browser (skips file picker, ENTER selects program and builds immediately)
  -> TZXUTIL r ... -> C:/TZXBROW/PLAY.TZX
  -> save m:tzxres.tmp (OK, generated TZX, source, contexts)
  -> LOAD callback
Callback / playback launcher
  -> read result, consume it, start the generated TZX using the chosen loader
```

The original tape is read-only. The handoff protocol needs no network, Pi
update or stock browser.cfg modification. The calling frontend adds the
request/CHAIN dispatch shown below and provides the appropriate playback
callback.
BROWSE.BAS remains the independent file-picker entry; CHAIN.BAS is built from
the same program with autostart 15 instead of 10.

From v0.3.1 onward, CHAIN is the integrated, no-confirmation mode. ENTER
is final consent to replace the application-owned scratch tape and call the
loader. It does not show the Y confirmation prompt. Range validation is
unchanged. Standalone BROWSE.BAS still asks for Y; program selection is still
interactive in both modes. The v1 request/result contract is unchanged.

## Request

Callers create a BASIC string array `t$(4,255)`, assign its rows and SAVE as
a native DATA array file (not text, not a raw binary structure):

| Row | Meaning |
| --- | --- |
| 1 | Original TZX, full drive-qualified path (e.g. D:/Tapes/Crash 084.tzx) |
| 2 | Absolute path of a trusted auto-starting callback BASIC program |
| 3 | Opaque caller context #1; optional, space-padded |
| 4 | Opaque caller context #2; optional, space-padded |

Rows 1 and 2 must be nonempty, contain at most 255 ASCII bytes, and use slash
separators with a drive prefix. Avoid relative components, double slashes and
quotes. The source cannot be inside the browser's reserved C:/TZXBROW folder.
The callback must be an installed, trusted BASIC program, not arbitrary user
input. The browser consumes the request after reading it. A missing or invalid
request fails visibly without launching a tape.

```basic
DIM t$(4,255)
LET t$(1)="D:/Tapes/Crash 084.tzx"
LET t$(2)="C:/TZXBROW/DEMORET.BAS"
LET t$(3)="DEMO"
LET t$(4)="context preserved"
SAVE "m:tzxreq.tmp" DATA t$()
CLEAR: LOAD "C:/TZXBROW/CHAIN.BAS"
```

If the caller temporarily raises CPU speed for browsing, preserve the
original speed in an opaque context and restore the intended speed before
playback or returning to the caller. Alternatively restore it before
CLEAR/LOAD into CHAIN.

## Result

After a successful cut, CHAIN saves `t$(5,255)` as `m:tzxres.tmp`
then loads the callback. X (or cancelling the picker, if subsequently used)
loads the same callback with CANCEL. No OK callback is dispatched on failed
parsing or extraction; an error is shown instead. The user may need to restart
the caller after an error. Only launch when the callback has just received OK;
never treat a pre-existing PLAY.TZX as a successful new result.

| Row | Meaning |
| --- | --- |
| 1 | OK or CANCEL |
| 2 | Extracted tape: C:/TZXBROW/PLAY.TZX on OK, blank on CANCEL |
| 3 | Original selected source (may be blank if the picker was cancelled) |
| 4 | Caller context #1, unchanged |
| 5 | Caller context #2, unchanged |

The callback must consume the result with LOAD DATA and ERASE, trim padding
from path/status fields, and dispatch only on OK. For CANCEL, return to the
caller's normal entry point. The callback may receive a different current
directory; always use absolute paths or set CD explicitly. PLAY.TZX is the
browser's single shared scratch output; do not retain it as a permanent
reference or start a second extraction while the loader needs it.

```basic
LOAD "m:tzxres.tmp" DATA t$()
ERASE "m:tzxres.tmp"
IF t$(1,1 TO 2)="OK" THEN REM launch the extracted path in t$(2)
```

## Smart Loader

Smart Loader uses this protocol for every TZX it lists, so it needs no list of which tapes have several programs. Its
`launcher/smartldr.txt` writes the request, with the CPU speed and the games drive as contexts 1 and 2. Its callback,
`launcher/smarttzx.txt`, goes back to the list on CANCEL. On OK it takes the path in result row 2, MERGEs the stock
`tzxload.bas` into itself, sets `f$` and `adj=1`, and enters it with GO TO 1, so NextZXOS's options screen appears each time.

Because tapes with one program come this way too, the automatic end must not cut off a multiload's levels: a STOP TAPE
marker with more data after it is not an end; see the README.

## Always reopen the official NextOS loading options

The stock NextZXOS loader remembers the loading configuration for a filename
in its metadata cache. Replacing the contents of PLAY.TZX does not necessarily
invalidate that configuration. For the official NextOS Browser, **hold
SYMBOL-SHIFT and press ENTER** on PLAY.TZX to adjust the options instead of
using the cached choice.

For an automated stock-loader callback, use the adjustment entry rather than
the normal entry: **set `adj=1` before entering the stock tzxload.bas at line 1**.
This is the same flag
used by the official NextZXOS alternate TZX file association.

The official 26.11a distribution's `nextzxos/browser.cfg` defines two TZX
associations. Their final operations differ only in `adj=0:goto 1` versus
`adj=1:goto 1`. Its `docs/guides/Browser.gde` documents the alternate
SYMBOL-SHIFT+ENTER action and filename metadata cache. Do not delete the
global metadata cache or generate disposable filenames to force a menu.

## Install and smoke-test

Copy package/DOT/TZXUTIL (unchanged if already installed) and
package/TZXBROW/CHAIN.BAS, DEMOCALL.BAS, DEMORET.BAS to their
corresponding C: paths. Make sure C:/TZXTEST/DEMO.TZX is installed.

1. Launch C:/TZXBROW/DEMOCALL.BAS; it should open the menu directly with the
   FIRST and SECOND programs, with no file picker.
2. Select SECOND, press ENTER (no Y); DEMORET should automatically display OK, the
   extracted path, and both contexts. The generated tape is retained.
3. Repeat and press X; DEMORET should display CANCEL.
