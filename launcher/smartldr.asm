; Smart Loader - a NextZXOS dot command: the card's folders of games with the loading screen beside them, favourites
; and recently played, on Layer 2 (320x256, 256 colours).
; The structure follows NXC Games (jattree/nxc, GPL-3.0-or-later): a dot command shows its screen, writes a hand-off
; file of BASIC variables and returns; a small BASIC program (smartldr.bas) then runs NextZXOS's loader for the file.
; SPDX-License-Identifier: GPL-3.0-or-later
;
; Copyright (C) 2026 Kejoxen1138, and for what follows NXC Games the NextTang contributors.
;
; Usage:  .smartldr D    the list (D = the letter of the drive with smartldr/GAMES.DAT; default D). It must be a drive
;                        that exists: NextZXOS goes wrong when a dot command opens a file on one that does not, so
;                        smartldr.bas finds it first.
;         .smartldr -    puts "Smart Loader" in the NextZXOS main menu (c:/nextzxos/enMenus.cfg), once
; Needs:  smartldr/GAMES.DAT (made by smartloader.py), scr/ and desc/ beside it, and the font from
;         c:/machines/next/enNextZX.rom (ROM 3, offset $FD00).
; Out:    c:/tmp/smartgo.bas : +3DOS BASIC file holding m (mode, 0 = nothing chosen, 20 = key 2), d$ (folder), f$ (file).
; Build:  sjasmplus --nologo --raw=SMARTLDR smartldr.asm

        DEVICE ZXSPECTRUMNEXT

M_P3DOS         equ $94
F_OPEN          equ $9a
F_CLOSE         equ $9b
F_READ          equ $9d
F_WRITE         equ $9e
F_SEEK          equ $9f
F_MKDIR         equ $aa
F_UNLINK        equ $ad
F_RENAME        equ $b0
IDE_BANK        equ $01bd
BANK_TOTAL      equ 0
BANK_ALLOC      equ 1
BANK_RESERVE    equ 2
BANK_FREE       equ 3

; Memory: this code and the stack at $2000-$3FFF; page S at $6000, page D at $E000, Layer 2 a page at a time at $C000.
; Every file is read and written at $6000 (page D is put there for its own), and both are mapped again after each call.
; ---- page S, scratch
SCRBUF          equ $6000                   ; a .scr, 6912 bytes
ILUT            equ $7b00                   ; five pages: byte -> ink in each of 5 columns, 0..8
TXT             equ $6000                   ; a description
TXTMAX          equ 6000
CURREC          equ $6000                   ; the chosen record, 256
OUTB            equ $6100                   ; hand-off file image
TABLE           equ $6000                   ; GAMES.DAT's folders
MENU            equ $6000                   ; enMenus.cfg
; ---- page D
RECBUF          equ $e000                   ; the page: ROWS records x 256
HDR             equ $f700                   ; GAMES.DAT's header, 256; once checked, only its first 64 are kept, and:
CE              equ HDR+64                  ; the open folder's entry
PE              equ HDR+128                 ; and its parent's
FAV             equ $f800                   ; favourites: count word + words
REC             equ $fb24                   ; recent: count word + words
WID             equ $fba0                   ; 96 letter widths, the gap included
FONT            equ $fc00                   ; 96 letters x 8 columns, bit 7 the top
MAXFAV          equ 400
MAXREC          equ 60

; ---- a record's fields
R_SCR           equ 63
R_DESC          equ 75
R_MODE          equ 87
R_DIR           equ 88
R_FILE          equ 146

; ---- page H, at $C000 when it is needed: the records a search found
HITS            equ $c000
MAXHIT          equ 4000
QMAX            equ 20                      ; letters in a search
H_SEARCH        equ HDR+8                   ; the search's folder

; ---- a folder's entry, 48 bytes
E_SCR           equ 28
E_FIRST         equ 40
E_COUNT         equ 42
E_CHILD         equ 44
E_NCH           equ 45
E_PAR           equ 46
E_KEY           equ 47

; ---- the screen: 8 or more pixels clear at each side for a TV
ROWS            equ 23
ROWH            equ 10
LSTX              equ 8
LSTW              equ 142
LSTY              equ 11
PX              equ 152                     ; picture and panel
PW              equ 160
PXR             equ PX+PW
PH              equ 120
IY0             equ LSTY+PH+4                 ; the panel under the picture
BOT             equ LSTY+ROWS*ROWH            ; 241
KEYY            equ BOT-9
CNTY            equ KEYY-11

K_BLACK         equ 0
K_WHITE         equ $ff
K_GREY          equ $b6
K_DIM           equ $6e
K_CYAN          equ $1f
K_YELLOW        equ $f8
K_BOX           equ $25
K_CLEAR         equ $05                     ; the transparent colour: no picture blend or text uses it

        org $2000
start:  di
        ld      (savesp),sp
        ; ---- the argument (HL, 0 if none): a drive letter, or - for the menu job
        ld      c,'D'
        ld      a,h
        or      l
        jr      z,.drv
.sp:    ld      a,(hl)
        inc     hl
        cp      ' '
        jr      z,.sp
        cp      '-'
        jr      z,.job
        and     $df
        cp      'A'
        jr      c,.drv
        cp      'Z'+1
        jr      nc,.drv
        ld      c,a
        jr      .drv
.job:   ld      a,1
        ld      (menujob),a
.drv:   ld      a,c
        call    set_drive
        ; ---- what is changed is kept
        ld      hl,regs
        ld      de,oldregs
.sv:    ld      a,(hl)
        inc     hl
        inc     hl
        cp      $ff
        jr      z,.svd
        call    rdreg
        ld      (de),a
        inc     de
        jr      .sv
.svd:   ; ---- pages (IDE_BANK is a ROM call: the caller's stack stays in use)
        call    take_page
        jr      c,.nomem
        ld      (pgs),a
        call    take_page
        jr      c,.nomem
        ld      (pgd),a
        call    take_page
        jr      c,.nomem
        ld      (pgh),a
        ld      a,(menujob)
        or      a
        jr      nz,.mem
        call    take_l2
        jr      nc,.mem
.nomem: ld      hl,m_nomem
        ld      (errmsg),hl
        jp      give_back
.mem:   ld      sp,stacktop
        call    remap
        ld      a,(menujob)
        or      a
        jp      nz,menu_job
        call    init
        call    main
        ; fall into the normal end
; the end. errmsg: 0, or a message. From any depth.
finish: ld      a,(pgl2)
        or      a
        call    nz,all_up                   ; BASIC must not see BREAK, nor the ENTER that chose
        ld      a,(dath)
        ld      (fh),a
        inc     a
        call    nz,close_fh
        ld      hl,regs                     ; the display and the paging as they were
        ld      de,oldregs
.rs:    ld      a,(hl)
        inc     hl
        inc     hl
        cp      $ff
        jr      z,.clip
        ld      bc,$243b
        out     (c),a
        inc     b
        ld      a,(de)
        inc     de
        out     (c),a
        jr      .rs
.clip:  nextreg $1c,1
        nextreg $18,0
        nextreg $18,255
        nextreg $18,0
        nextreg $18,191
        ld      sp,(savesp)
give_back:
        ld      hl,pages
.f:     ld      a,(npages)
        or      a
        jr      z,.done
        dec     a
        ld      (npages),a
        ld      e,(hl)
        inc     hl
        push    hl
        ld      hl,BANK_FREE
        call    ide_bank
        pop     hl
        jr      .f
.done:  ei
        ld      hl,(errmsg)
        ld      a,h
        or      l
        ret     z                           ; carry clear: success
        xor     a                           ; carry set, A = 0: the message at HL
        scf
        ret

; HL = message: end with it
die:    ld      (errmsg),hl
        jp      finish

; NextREGs kept, and what the list wants in them ($FF ends)
regs:   defb    $53,0, $56,0, $57,0         ; (paging: set apart)
        defb    $07,3                       ; 28MHz
        defb    $12,0                       ; (Layer 2's bank: set apart)
        defb    $14,K_CLEAR
        defb    $15,0                       ; sprites off, Layer 2 over the ULA
        defb    $16,0, $17,0, $71,0
        defb    $43,$10                     ; Layer 2's first palette
        defb    $4a,0                       ; black beyond the picture
        defb    $6b,0                       ; no tilemap
        defb    $70,$10                     ; 320x256
        defb    $69,$80                     ; Layer 2 on
        defb    $ff
NREGS           equ ($-regs)/2
SETREGS         equ regs+6

; ---- pages. IDE_BANK: L = the reason, E = a page -> E; carry set = success. A = E on return.
ide_bank:
        ld      h,0
        push    hl
        push    de
        exx
        pop     de
        pop     hl
        exx
        ; (M_P3DOS takes HL and DE from the other set)
        ld      de,IDE_BANK
        ld      c,7
        rst     $08
        defb    M_P3DOS
        ld      a,e                         ; (the answer is in this set)
        ret

; A = E: note a page of ours
note:   push    hl
        push    de
        ld      e,a
        ld      a,(npages)
        inc     a
        ld      (npages),a
        ld      hl,pages-1
        add     a,l
        ld      l,a
        jr      nc,.n
        inc     h
.n:     ld      (hl),e
        ld      a,e
        pop     de
        pop     hl
        ret

; A = a new page; carry set if none
take_page:
        ld      hl,BANK_ALLOC
        call    ide_bank
        ccf
        ret     c
        call    note
        or      a
        ret

; ten pages in a row for Layer 2, from the highest; carry set if there are none
take_l2:
        ld      hl,BANK_TOTAL
        call    ide_bank
        jr      c,.t
        ld      a,96
.t:     sub     10
        and     $fe
.run:   cp      24                          ; (NextZXOS's own are below)
        ret     c
        ld      (pgl2),a
        ld      e,a
        ld      b,10
.p:     push    bc
        push    de
        ld      hl,BANK_RESERVE
        call    ide_bank
        pop     de
        pop     bc
        jr      nc,.no
        inc     e
        djnz    .p
        ld      a,(pgl2)
        ld      b,10
.nt:    call    note
        inc     a
        djnz    .nt
        or      a
        ret
.no:    ld      a,10                        ; one is taken: the ones before it go back
        sub     b
        ld      b,a
        jr      z,.nx
.bk:    dec     e
        push    bc
        push    de
        ld      hl,BANK_FREE
        call    ide_bank
        pop     de
        pop     bc
        djnz    .bk
.nx:    ld      a,(pgl2)
        sub     2
        jr      .run

rdreg:  push    bc
        ld      bc,$243b
        out     (c),a
        inc     b
        in      a,(c)
        pop     bc
        ret

; S at $6000, D at $E000. Keeps all.
remap:  push    af
        ld      a,(pgs)
        nextreg $53,a
        ld      a,(pgd)
        nextreg $57,a
        pop     af
        ret

m_nomem: defb   "Smart Loader: not enough memor",'y'+$80
m_font:  defb   "No c:/machines/next/enNextZX.ro",'m'+$80
m_dat:   defb   "No smartldr/GAMES.DAT on a car",'d'+$80
m_old:   defb   "GAMES.DAT is not this version'",'s'+$80
m_go:    defb   "Cannot write c:/tmp/smartgo.ba",'s'+$80
m_nomenu: defb  "No main menu in enMenus.cf",'g'+$80
m_full:  defb   "The main menu is ful",'l'+$80
m_wr:    defb   "Cannot write enMenus.cf",'g'+$80

; =====================================================================================================================
; start-up: font, tables, header, favourites, recents, then the screen
set_drive:                                  ; A = the letter of the card's drive
        ld      (p_dat),a
        ld      (p_scr),a
        ld      (p_desc),a
        ld      (p_fav),a
        ld      (p_rec),a
        ld      (drive),a
        ret

init:   ld      hl,p_dat                    ; GAMES.DAT stays open for the whole run
        call    open_rd
        ld      hl,m_dat
        jp      c,die
        ld      (dath),a
        ld      (fh),a
        ld      hl,HDR
        ld      bc,256
        call    read_d
        ld      hl,(HDR+2)
        ld      de,'G'+'3'*256
        or      a
        sbc     hl,de
        ld      hl,m_old
        jp      nz,die
        ld      hl,(HDR+4)
        ld      (total),hl
        call    make_font
        call    make_ilut
        ld      hl,FAV
        ld      de,p_fav
        ld      bc,MAXFAV
        call    load_list
        ld      hl,REC
        ld      de,p_rec
        ld      bc,MAXREC
        call    load_list
        xor     a                           ; opens at the top, or on the game played last
        call    set_fold
        ld      hl,(REC)
        ld      a,h
        or      l
        jr      z,.scr
        ld      a,(HDR+6)
        ld      b,a
        ld      c,0
.ff:    push    bc                          ; the folder it is in
        ld      a,c
        call    entry
        ld      de,E_FIRST
        add     hl,de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ld      c,(hl)
        inc     hl
        ld      b,(hl)
        inc     hl
        inc     hl
        ld      a,(hl)
        or      a
        jr      nz,.fn
        ld      hl,(REC+2)
        sbc     hl,de
        jr      c,.fn
        push    hl
        or      a
        sbc     hl,bc
        pop     hl
        jr      c,.fy
.fn:    pop     bc
        inc     c
        djnz    .ff
        jr      .scr
.fy:    ld      (cur),hl
        ld      de,ROWS/2
        or      a
        sbc     hl,de
        jr      nc,.ft
        ld      hl,0
.ft:    ld      (top),hl
        pop     bc
        ld      a,c
        call    set_fold
.scr:   call    fix_top
        call    cls                         ; drawn before it is shown
        nextreg $1c,1
        nextreg $18,0                       ; the clip window: all of it
        nextreg $18,159
        nextreg $18,0
        nextreg $18,255
        ld      hl,SETREGS
.r:     ld      a,(hl)
        inc     hl
        cp      $ff
        jr      z,.pal
        ld      bc,$243b
        out     (c),a
        inc     b
        cp      $12
        ld      a,(hl)
        jr      nz,.w
        ld      a,(pgl2)
        rrca
.w:     inc     hl
        out     (c),a
        jr      .r
.pal:   nextreg $40,0                       ; colour n is RRRGGGBB, as after a reset
        xor     a
.pl:    nextreg $41,a
        inc     a
        jr      nz,.pl
        ret

; The ROM's letters on their side, a column to a byte, moved to the left edge, and each one's width
make_font:
        ld      hl,p_font
        call    open_rd
        ld      hl,m_font
        jp      c,die
        ld      (fh),a
        ld      bc,0
        ld      de,$fd00
        call    seek_set
        ld      hl,$6000
        ld      bc,768
        call    read_fh
        call    close_fh
        ld      hl,FONT
        ld      de,FONT+1
        ld      bc,767
        ld      (hl),0
        ldir
        ld      ix,$6000
        ld      de,FONT
        ld      hl,WID
        ld      b,96
.g:     push    bc
        push    hl
        push    de
        push    ix                          ; which columns have ink
        pop     hl
        ld      b,8
        xor     a
.or:    or      (hl)
        inc     hl
        djnz    .or
        ld      c,a                         ; C: the columns
        ld      a,4                         ; a space
        ld      (tmpcnt),a
        inc     c
        dec     c
        jr      z,.gd
.lead:  bit     7,c                         ; none at the left
        jr      nz,.cols
        sla     c
        push    ix
        pop     hl
        ld      b,8
.sh:    sla     (hl)
        inc     hl
        djnz    .sh
        jr      .lead
.cols:  xor     a
        ld      (tmpcnt),a
.col:   push    ix                          ; the next column, from bit 7 of each row
        pop     hl
        ld      b,8
.bit:   sla     (hl)
        rla
        inc     hl
        djnz    .bit
        ld      (de),a
        inc     de
        ld      a,(tmpcnt)
        inc     a
        ld      (tmpcnt),a
        sla     c
        jr      nz,.col
        cp      8
        jr      nc,.gd
        inc     a                           ; and a gap
        ld      (tmpcnt),a
.gd:    ld      bc,8
        add     ix,bc
        pop     hl
        add     hl,bc
        ex      de,hl
        pop     hl
        ld      a,(tmpcnt)
        ld      (hl),a
        inc     hl
        pop     bc
        djnz    .g
        ret

; ILUT: 8 pixels across 5 columns, each column 8/5 of a pixel wide, in fifths
make_ilut:
        ld      de,ILUT
        ld      hl,iw
.t:     ld      c,8                         ; (this column's eight weights at HL)
        ld      b,0
        push    hl
        pop     ix
.b:     push    ix
        pop     hl
        push    bc
        ld      c,e
        ld      b,8
        xor     a
.p:     rl      c
        jr      nc,.z
        add     a,(hl)
.z:     inc     hl
        djnz    .p
        pop     bc
        ld      (de),a
        inc     e
        jr      nz,.b
        inc     d
        ld      a,d
        cp      (ILUT>>8)+5
        jr      c,.t
        ret
iw:     defb    5,3,0,0,0,0,0,0
        defb    0,2,5,1,0,0,0,0
        defb    0,0,0,4,4,0,0,0
        defb    0,0,0,0,1,5,2,0
        defb    0,0,0,0,0,0,3,5

; HL = buffer, DE = path, BC = most entries: read a list file. Missing: none. Only records there are, are kept.
load_list:
        ld      (recp),hl
        push    bc
        xor     a
        ld      (hl),a
        inc     hl
        ld      (hl),a
        ex      de,hl
        call    open_rd
        pop     bc
        ret     c
        ld      (fh),a
        push    bc
        ld      h,b
        ld      l,c
        add     hl,hl
        inc     hl
        inc     hl
        ld      b,h
        ld      c,l
        ld      hl,(recp)
        call    read_d                      ; BC: what was read
        call    close_fh
        ld      hl,(recp)
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        inc     hl
        ex      de,hl                       ; HL: its count, no more than the most
        pop     bc
        or      a
        sbc     hl,bc
        jr      nc,.most
        add     hl,bc
        ld      b,h
        ld      c,l
.most:  ld      h,d
        ld      l,e                         ; HL from, DE to
        push    de
        ld      a,b
        or      c
        jr      z,.end
.l:     push    bc
        ld      c,(hl)
        inc     hl
        ld      b,(hl)
        inc     hl
        push    hl
        ld      hl,(total)
        scf
        sbc     hl,bc                       ; total-1-n
        pop     hl
        jr      c,.no
        ld      a,c
        ld      (de),a
        inc     de
        ld      a,b
        ld      (de),a
        inc     de
.no:    pop     bc
        dec     bc
        ld      a,b
        or      c
        jr      nz,.l
.end:   ex      de,hl
        pop     de
        or      a
        sbc     hl,de
        srl     h
        rr      l
        ex      de,hl
        ld      hl,(recp)
        ld      (hl),e
        inc     hl
        ld      (hl),d
        ret

; =====================================================================================================================
; files (esxDOS). Each call leaves S and D mapped.
open_rd:
        ld      b,$01
        jr      open_x
open_wr:
        ld      b,$0e                       ; write, create new and delete an old one
open_x: ld      a,'*'
        rst     $08
        defb    F_OPEN
        jp      remap

close_fh:
        ld      a,(fh)
        rst     $08
        defb    F_CLOSE
        jp      remap

seek_set:                                   ; BCDE = offset, from the start
        ld      a,(fh)
        ld      l,0
        rst     $08
        defb    F_SEEK
        jp      remap

read_d: ld      a,(pgd)                     ; HL in page D
        nextreg $53,a
        res     7,h
read_fh:                                    ; HL = buffer, BC = count -> BC = count read (0 on error)
        ld      a,(fh)
        rst     $08
        defb    F_READ
        call    remap
        ret     nc
        ld      bc,0
        ret

write_d:
        ld      a,(pgd)
        nextreg $53,a
        res     7,h
write_fh:                                   ; carry set if not all of it was written
        ld      a,b
        or      c
        ret     z
        push    bc
        ld      a,(fh)
        rst     $08
        defb    F_WRITE
        call    remap
        pop     hl
        ret     c
        sbc     hl,bc
        ret     z
        scf
        ret

; record DE of GAMES.DAT: the file put at offset 4096 + 256*r
seek_rec:
        ld      a,(dath)
        ld      (fh),a
        ld      hl,16
        add     hl,de
        ld      b,0
        ld      c,h
        ld      d,l
        ld      e,0
        jp      seek_set

; HL = a list (count + words), DE = its path: written
save_list:
        push    hl
        ex      de,hl
        call    open_wr
        pop     hl
        ret     c
        ld      (fh),a
        ld      c,(hl)
        inc     hl
        ld      b,(hl)
        dec     hl
        inc     bc
        sla     c
        rl      b
        call    write_d
        jp      close_fh

; =====================================================================================================================
; views: 0 the games in a folder, 1 favourites, 2 recent, 3 the folders in a folder, 4 what a search found
; A = a folder: opened, with its view. The cursor is the caller's.
set_fold:
        ld      (fold),a
        call    load_table
        ld      a,(fold)
        call    entry
        ld      de,CE
        ld      bc,48
        ldir
        ld      a,(CE+E_PAR)
        call    entry
        ld      de,PE
        ld      bc,48
        ldir
        ld      a,(CE+E_NCH)
        or      a
        ld      a,3
        jr      nz,.v
        ld      a,(CE+E_KEY)                ; 1 and 2 are their own views, 3 is view 4
        cp      3
        jr      c,.v
        ld      a,4
        jr      z,.v
        xor     a
.v:     ld      (view),a
set_count:
        ld      a,(view)
        or      a
        ld      hl,(CE+E_COUNT)
        jr      z,.st
        dec     a
        ld      hl,(FAV)
        jr      z,.st
        dec     a
        ld      hl,(REC)
        jr      z,.st
        dec     a
        ld      hl,(nhit)
        jr      nz,.st
        ld      a,(CE+E_NCH)
        ld      l,a
        ld      h,0
.st:    ld      (vcount),hl
        ret

; the folders, at TABLE
load_table:
        ld      a,(dath)
        ld      (fh),a
        ld      bc,0
        ld      de,256
        call    seek_set
        ld      hl,TABLE
        ld      bc,3840
        jp      read_fh

; A = a folder -> HL = its entry at TABLE. Uses DE.
entry:  ld      l,a
        ld      h,0
        add     hl,hl
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      d,h
        ld      e,l
        add     hl,hl
        add     hl,de
        ld      de,TABLE
        add     hl,de
        ret

; DE = position in the view -> DE = record number
recno:  ld      a,(view)
        or      a
        jr      nz,.o
        ld      hl,(CE+E_FIRST)
        add     hl,de
        ex      de,hl
        ret
.o:     cp      4
        jr      nz,.fr
        ld      a,(pgh)
        nextreg $56,a
        ld      hl,HITS
        jr      .l
.fr:    ld      hl,FAV+2
        dec     a
        jr      z,.l
        ld      hl,REC+2
.l:     add     hl,de
        add     hl,de
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ret

; DE = record number of the cursor; carry set if the view is empty
cur_recno:
        ld      hl,(vcount)
        ld      a,h
        or      l
        scf
        ret     z
        ld      de,(cur)
        call    recno
        or      a
        ret

; HL = the cursor's record in RECBUF
cur_ptr:
        ld      a,(cur)
        ld      hl,top
        sub     (hl)
        add     a,RECBUF>>8
        ld      h,a
        ld      l,0
        ret

; the top row so that the cursor is on the page, and the page full if it can be
fix_top:
        ld      hl,(vcount)                 ; the last top there is
        ld      de,ROWS
        or      a
        sbc     hl,de
        jr      nc,.m
        ld      hl,0
.m:     ld      de,(top)
        or      a
        sbc     hl,de
        jr      nc,.up
        add     hl,de
        ld      (top),hl
.up:    ld      hl,(cur)
        ld      de,(top)
        or      a
        sbc     hl,de
        jr      nc,.dn
        ld      hl,(cur)
        ld      (top),hl
        ret
.dn:    ld      de,ROWS
        or      a
        sbc     hl,de
        ret     c
        ld      hl,(cur)
        ld      de,ROWS-1
        or      a
        sbc     hl,de
        ld      (top),hl
        ret

; the rows from (top)
load_page:
        ld      h,RECBUF>>8                 ; all blank
        ld      b,ROWS
.bl:    ld      l,0
        ld      (hl),0
        inc     h
        djnz    .bl
        ld      hl,(vcount)                 ; B: rows there are
        ld      de,(top)
        or      a
        sbc     hl,de
        ld      a,h
        or      l
        ret     z
        ld      a,h
        or      a
        jr      nz,.all
        ld      a,l
        cp      ROWS
        jr      c,.n
.all:   ld      a,ROWS
.n:     ld      b,a
        ld      a,(view)
        cp      3
        jr      z,.fold
        or      a
        jr      nz,.each
        push    bc                          ; they are together in the file
        ld      de,(top)
        call    recno
        call    seek_rec
        pop     bc
        ld      c,0
        ld      hl,RECBUF
        jp      read_d
.each:  ld      c,0
.e:     push    bc
        ld      b,0
        ld      hl,(top)
        add     hl,bc
        ex      de,hl
        call    recno
        call    seek_rec
        pop     bc
        push    bc
        ld      a,c
        add     a,RECBUF>>8
        ld      h,a
        ld      l,0
        ld      bc,256
        call    read_d
        pop     bc
        inc     c
        djnz    .e
        ret
.fold:  push    bc                          ; folders, as records with a name, a picture, and at R_FILE the count
        call    load_table
        pop     bc
        ld      c,0
.f:     push    bc
        ld      a,(top)
        add     a,c
        ld      hl,CE+E_CHILD
        add     a,(hl)
        call    entry
        ld      a,c
        add     a,RECBUF>>8
        ld      d,a
        ld      e,0
        ld      bc,E_SCR
        ldir
        ld      e,R_SCR
        ld      bc,12
        ldir
        ld      e,R_DESC
        xor     a
        ld      (de),a
        inc     hl                          ; (past the first record)
        inc     hl
        ld      e,R_FILE
        ldi
        ldi
        ld      bc,E_KEY-E_CHILD
        add     hl,bc
        ld      a,(hl)                      ; favourites and recent have their own counts
        ld      hl,(FAV)
        dec     a
        jr      z,.put
        ld      hl,(REC)
        dec     a
        jr      z,.put
        ld      hl,(nhit)
        dec     a
        jr      nz,.fx
.put:   ld      e,R_FILE
        ld      a,l
        ld      (de),a
        inc     e
        ld      a,h
        ld      (de),a
.fx:    pop     bc
        inc     c
        djnz    .f
        ret

; =====================================================================================================================
; the loop: returns when the program should leave
main:   call    load_page
        call    draw_all
        call    all_up                      ; the ENTER that started it is not a choice
        xor     a
        ld      (lastkey),a
        call    awake
.loop:  call    frame
        call    getkey
        ld      b,a
        ld      a,(lastkey)
        cp      b
        jr      nz,.new
        ld      a,b
        or      a
        jr      z,.idle
        cp      5
        jr      nc,.idle                    ; only 1..4 repeat
        ld      hl,hold
        inc     (hl)
        ld      a,(hl)
        cp      16
        jr      c,.idle
        ld      (hl),13
        jr      .act
.new:   ld      a,b
        ld      (lastkey),a
        xor     a
        ld      (hold),a
        ld      a,b
        or      a
        jr      z,.idle
.act:   push    bc
        call    awake
        pop     bc
        ld      a,b
        call    do_key
        or      a
        ret     nz
        jr      .loop
.idle:  ld      a,(shown)
        or      a
        jr      nz,.loop
        ld      hl,rest
        inc     (hl)
        ld      a,(hl)
        cp      10
        jr      c,.loop
        ld      a,1
        ld      (shown),a
        call    draw_preview
        jr      .loop

awake:  xor     a
        ld      (rest),a
        ld      (shown),a
        ret

do_key: ld      b,a
        ld      a,(view)
        cp      3
        ld      a,b
        jr      nz,.g
        cp      5
        jp      z,open_row
        cp      7                           ; among folders F and I are letters
        jr      nz,.i
        ld      a,'F'
.i:     cp      8
        jr      nz,.g
        ld      a,'I'
.g:     ld      b,a
        cp      5
        jp      z,play
        cp      10
        jp      z,k_back
        cp      9
        ld      a,(H_SEARCH)
        jp      z,go_fold
        ld      a,b
        cp      1
        jr      z,k_up
        cp      2
        jr      z,k_down
        cp      3
        jr      z,k_pgup
        cp      4
        jr      z,k_pgdn
        cp      6
        jp      z,k_view
        cp      7
        jp      z,k_fav
        cp      8
        jp      z,k_info
        cp      11
        jp      z,k_help
        cp      12
        jp      z,k_more
        cp      'A'
        jr      c,k_none
        cp      'Z'+1
        jr      c,k_letter
k_none: xor     a
        ret

; ---- movement
k_up:   ld      hl,(cur)
        ld      a,h
        or      l
        ret     z
        dec     hl
        jp      moved
k_down: ld      hl,(cur)
        inc     hl
        ld      de,(vcount)
        or      a
        sbc     hl,de
        jr      nc,k_none
        add     hl,de
        jp      moved
k_pgup: ld      hl,(top)                    ; the page and the cursor together
        ld      de,ROWS
        or      a
        sbc     hl,de
        jr      nc,.t
        ld      hl,0
.t:     ld      (top),hl
        ld      hl,(cur)
        or      a
        sbc     hl,de
        jp      nc,moved
        ld      hl,0
        jp      moved
k_pgdn: ld      hl,(vcount)
        ld      a,h
        or      l
        ret     z
        ld      hl,(top)
        ld      de,ROWS
        add     hl,de
        ld      (top),hl
        ld      hl,(cur)
        add     hl,de
        ld      de,(vcount)
        or      a
        sbc     hl,de
        add     hl,de
        jp      c,moved
        ex      de,hl                       ; past the end: the last one
        dec     hl
        jp      moved
;  a letter opens the letter folder of its name, here or beside this one; else it finds the first folder it begins
k_letter:
        ld      (klet),a
        ld      a,(view)
        cp      3
        ld      hl,CE+E_CHILD
        jr      z,.s
        or      a
        jp      nz,k_none
        ld      a,(CE+E_KEY)
        cp      4
        jp      c,k_none
        ld      hl,PE+E_CHILD
.s:     ld      c,(hl)
        inc     hl
        ld      b,(hl)
        push    bc
        call    load_table
        pop     bc
.n:     push    bc
        ld      a,c
        call    entry
        ld      d,(hl)
        ld      bc,E_KEY
        add     hl,bc
        ld      a,(hl)
        pop     bc
        ld      hl,klet
        cp      (hl)
        ld      a,c
        jr      z,go_fold
        ld      a,d
        and     $df                         ; (a small letter is as good)
        cp      (hl)
        jr      z,.at
        inc     c
        djnz    .n
        jp      k_none
.at:    ld      a,c
        ld      hl,CE+E_CHILD
        sub     (hl)
        ld      l,a
        ld      h,0
        jr      moved

; ---- folders
open_row:
        ld      a,(cur)
        ld      hl,CE+E_CHILD
        add     a,(hl)
go_fold:                                    ; A = a folder, from its first line
        ld      hl,(cur)                    ; (where a search that is given up goes back to)
        ld      (wascur),hl
        ld      hl,(top)
        ld      (wastop),hl
        ld      hl,fold
        ld      c,(hl)
        ld      hl,wasfold
        ld      (hl),c
        call    set_fold
        ld      hl,0
        ld      (cur),hl
        ld      (top),hl
        ld      a,(view)
        cp      4
        jp      nz,reload
        call    ask                         ; the search: asks first
        jr      c,.giveup
        call    search
        call    set_count
        jp      reload
.giveup:
        ld      a,(wasfold)
        call    set_fold
        ld      hl,(wascur)
        ld      (cur),hl
        ld      hl,(wastop)
        ld      (top),hl
        jp      reload
k_back: ld      a,(fold)                    ; to the one it is in, on its line; from the top, out
        or      a
        jp      z,quit
        push    af
        ld      a,(CE+E_PAR)
        call    set_fold
        pop     af
        ld      hl,CE+E_CHILD
        sub     (hl)
        ld      l,a
        ld      h,0
        ld      (cur),hl
        ld      l,h
        ld      (top),hl
        jp      reload
k_view: xor     a                           ; 0: the top
        jr      go_fold

; HL = the new cursor. What changed is drawn.
moved:  ld      de,(cur)
        ld      (cur),hl
        push    de
        call    fix_top
        ld      hl,(top)
        ld      de,(dtop)
        or      a
        sbc     hl,de
        pop     de
        jr      z,.two
        call    load_page
        call    draw_list
        jr      .p
.two:   ld      hl,(top)                    ; the page stays: the two rows
        ex      de,hl
        or      a
        sbc     hl,de
        ld      a,l
        call    draw_row
        ld      a,(cur)
        ld      hl,top
        sub     (hl)
        call    draw_row
.p:     call    draw_info
        xor     a
        ret

reload: call    fix_top
        call    load_page
redraw: call    draw_all
        xor     a
        ret

; ---- favourite on/off
k_fav:  call    cur_recno
        jr      c,.none
        ld      (tmp16),de
        ld      hl,FAV+2
        ld      bc,(FAV)
        call    find_word
        jr      c,.del
        ld      hl,(FAV)
        ld      de,MAXFAV
        or      a
        sbc     hl,de
        jr      nc,.none                    ; full
        ld      hl,(FAV)
        inc     hl
        ld      (FAV),hl
        add     hl,hl
        ld      de,FAV
        add     hl,de
        ld      de,(tmp16)
        ld      (hl),e
        inc     hl
        ld      (hl),d
        jr      .save
.none:  xor     a
        ret
.del:   ld      d,h                         ; HL -> the entry, BC = entries from it on
        ld      e,l
        inc     hl
        inc     hl
        dec     bc
        ld      a,b
        or      c
        jr      z,.dd
        sla     c
        rl      b
        ldir
.dd:    ld      hl,(FAV)
        dec     hl
        ld      (FAV),hl
.save:  ld      hl,FAV
        ld      de,p_fav
        call    save_list
        ld      a,(view)
        dec     a
        jr      z,.inview
        ld      a,(cur)
        ld      hl,top
        sub     (hl)
        call    draw_row
        jr      .none
.inview:
        call    set_count                   ; in the favourites the row goes
        ld      hl,(vcount)
        ld      de,(cur)
        or      a
        sbc     hl,de
        jp      nz,reload
        ld      a,d
        or      e
        jp      z,reload
        dec     de
        ld      (cur),de
        jp      reload

; DE among the BC words at HL: carry set, HL at it and BC the words from it on
is_fav: ld      hl,FAV+2
        ld      bc,(FAV)
find_word:
        ld      a,b
        or      c
        ret     z
.s:     ld      a,e
        cp      (hl)
        inc     hl
        jr      nz,.n
        ld      a,d
        cp      (hl)
        jr      nz,.n
        dec     hl
        scf
        ret
.n:     inc     hl
        dec     bc
        ld      a,b
        or      c
        jr      nz,.s
        ret

; =====================================================================================================================
; play / quit: write c:/tmp/smartgo.bas
play:   ld      bc,$7ffe                    ; SYMBOL SHIFT held, as in NextZXOS's Browser: the loader's options, even if saved
        in      a,(c)
        cpl
        and     2
        ld      (symb),a
        call    cur_recno
        jr      nc,.go
        xor     a
        ret
.go:    ld      (tmp16),de
        call    seek_rec
        ld      hl,CURREC
        ld      bc,256
        call    read_fh
        call    rec_front
        ld      hl,REC
        ld      de,p_rec
        call    save_list
        jr      handoff

k_more: ld      a,20                        ; mode 20: smartldr.bas looks for new games, or updates
        jr      quit.m
quit:   xor     a
.m:     ld      (CURREC+R_MODE),a
        xor     a
        ld      (CURREC+R_DIR),a
        ld      (CURREC+R_FILE),a
        jr      handoff

; put (tmp16) first in the recent list, dropping an older copy
rec_front:
        ld      de,(tmp16)
        ld      hl,REC+2
        ld      bc,(REC)
        push    bc
        call    find_word
        pop     hl                          ; HL: the count
        jr      nc,.new
        or      a
        sbc     hl,bc                       ; found: the ones before it move up
        jr      .mv
.new:   ld      a,l
        cp      MAXREC
        jr      c,.grow
        ld      l,MAXREC-1
        jr      .mv
.grow:  inc     hl
        ld      (REC),hl
        dec     hl
.mv:    add     hl,hl                       ; HL: bytes to move up by a word
        ld      b,h
        ld      c,l
        ld      a,b
        or      c
        jr      z,.put
        ld      de,REC+1
        add     hl,de                       ; the last byte of them
        ld      d,h
        ld      e,l
        inc     de
        inc     de
        lddr
.put:   ld      hl,(tmp16)
        ld      (REC+2),hl
        ret

; hand-off file: +3DOS header + variables m, d$, f$ and the end mark. A = 1.
handoff:
        ld      hl,OUTB
        ld      de,OUTB+1
        ld      bc,127
        ld      (hl),0
        ldir
        ld      de,OUTB+128
        ld      hl,h_m                      ; m: its letter, 0, 0, the value, 0, 0
        ld      bc,6
        ldir
        ld      a,(symb)
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        add     a,a
        add     a,a                         ; 2 becomes 128
        ld      hl,CURREC+R_MODE
        or      (hl)
        ld      (OUTB+131),a
        ld      a,(drive)
        ld      (h_drv),a
        ld      hl,OUTB+129+5
        ld      (hl),$44                    ; d$ = "<drive>:/" + the folder
        inc     hl
        push    hl
        inc     hl
        inc     hl
        ex      de,hl
        ld      hl,h_drv
        call    copy_z
        ld      hl,CURREC+R_DIR
        call    copy_z
        pop     hl
        call    set_len
        ld      a,$46                       ; f$ = the file
        ld      (de),a
        inc     de
        push    de
        inc     de
        inc     de
        ld      hl,CURREC+R_FILE
        call    copy_z
        pop     hl
        call    set_len
        ld      a,$80                       ; the end of the variables: MERGE stops here
        ld      (de),a
        inc     de
        ld      hl,-(OUTB+128)
        add     hl,de
        ld      (OUTB+16),hl                ; data length
        ld      de,128
        add     hl,de
        ld      (OUTB+11),hl                ; file length
        push    hl
        ld      hl,h_head
        ld      de,OUTB
        ld      bc,11
        ldir
        ld      a,$80                       ; no autostart; program length 0: variables alone
        ld      (OUTB+19),a
        ld      hl,OUTB                     ; checksum
        ld      b,127
        xor     a
.cs:    add     a,(hl)
        inc     hl
        djnz    .cs
        ld      (hl),a
        ld      hl,p_tmp                    ; (there already, as a rule)
        ld      a,'*'
        rst     $08
        defb    F_MKDIR
        call    remap
        ld      hl,p_go
        call    open_wr
        pop     bc
        jr      c,.bad
        ld      (fh),a
        ld      hl,OUTB
        call    write_fh
        push    af
        call    close_fh
        pop     af
        jr      c,.bad
        ld      a,1
        ret
.bad:   ld      hl,m_go
        jp      die

copy_z: ld      a,(hl)
        or      a
        ret     z
        ld      (de),a
        inc     hl
        inc     de
        jr      copy_z

; HL -> a length word that precedes text ending at DE
set_len:
        push    hl
        inc     hl
        inc     hl
        ld      b,h
        ld      c,l
        ld      h,d
        ld      l,e
        or      a
        sbc     hl,bc
        ld      b,h
        ld      c,l
        pop     hl
        ld      (hl),c
        inc     hl
        ld      (hl),b
        ret

; =====================================================================================================================
; Layer 2: 320 columns of 256 pixels, 32 columns to a page
; HL = x: its page at $C000, D = the column's high byte. Keeps HL, BC, E.
column: ld      a,l
        and     $e0
        or      h
        rlca
        rlca
        rlca
        ld      d,a
        ld      a,(pgl2)
        add     a,d
        nextreg $56,a
        ld      a,l
        and     31
        or      $c0
        ld      d,a
        ret

; HL = x, BC = width, D = y, E = height (0: 256), A = colour
fill:   ld      (fcol),a
        ld      a,d
        ld      (fy),a
.c:     push    de
        push    bc
        ld      b,e
        ld      a,(fy)
        ld      e,a
        call    column
        ld      a,(fcol)
.p:     ld      (de),a
        inc     e
        djnz    .p
        pop     bc
        pop     de
        inc     hl
        dec     bc
        ld      a,b
        or      c
        jr      nz,.c
        ret

cls:    ld      hl,0
        ld      bc,320
        ld      de,0
        xor     a
        jr      fill

; wait for the next frame: raster line 192 (gives up after a while)
frame:  ld      hl,0
.a:     ld      a,$1f
        call    rdreg
        cp      192
        jr      nz,.b
        dec     hl
        ld      a,h
        or      l
        jr      nz,.a
        ret
.b:     ld      hl,0
.c:     ld      a,$1f
        call    rdreg
        cp      192
        ret     z
        dec     hl
        ld      a,h
        or      l
        jr      nz,.c
        ret

; ---- text, each letter as wide as it is, at (tx),(ty) in (tcol), up to (tmax)
; A = letter -> A = its number, 0..95
glyph:  sub     32
        jr      c,.z
        cp      96
        ret     c
.z:     xor     a
        ret

; A = letter. Drawn and tx moved on; carry set, and nothing drawn, if it would pass tmax. Keeps HL, BC, DE.
putc:   push    hl
        push    de
        push    bc
        call    glyph
        ld      c,a
        ld      b,0
        ld      hl,WID
        add     hl,bc
        ld      a,(hl)                      ; its width
        ld      l,a
        ld      h,0
        ld      de,(tx)
        add     hl,de
        dec     hl                          ; (the gap may)
        push    hl
        ld      de,(tmax)
        sbc     hl,de                       ; (carry clear from the add)
        pop     hl
        jr      z,.in
        ccf
        jr      c,.x
.in:    inc     hl
        ld      de,(tx)
        ld      (tx),hl
        push    de                          ; the letter's columns: FONT + 8n
        ld      h,b
        ld      l,c
        add     hl,hl
        add     hl,hl
        add     hl,hl
        ld      de,FONT
        add     hl,de
        ex      de,hl
        pop     hl
        ld      b,a
.col:   ld      a,(de)
        inc     de
        or      a
        jr      z,.nx
        ld      c,a
        push    de
        ld      a,(ty)
        ld      e,a
        call    column
        ld      a,(tcol)
.px:    sla     c
        jr      nc,.o
        ld      (de),a
.o:     inc     e
        inc     c
        dec     c
        jr      nz,.px
        pop     de
.nx:    inc     hl
        djnz    .col
        or      a
.x:     pop     bc
        pop     de
        pop     hl
        ret

; HL = text to its NUL, or the letter that does not fit (carry set)
puts:   ld      a,(hl)
        or      a
        ret     z
        call    putc
        ret     c
        inc     hl
        jr      puts

; HL = text -> DE = its width, to a NUL. HL kept.
measure:
        push    hl
        ld      de,0
.m:     ld      a,(hl)
        inc     hl
        or      a
        jr      z,.e
        call    addwid
        jr      .m
.e:     pop     hl
        ret
addwid: push    hl                          ; DE += the width of A
        call    glyph
        ld      hl,WID
        add     a,l
        ld      l,a
        ld      a,(hl)
        add     a,e
        ld      e,a
        jr      nc,.n
        inc     d
.n:     pop     hl
        ret

; ---- text over several lines, words kept whole. HL = text; from (tx),(ty); lines start at (wx), end at (tmax), and
; none starts below (wlast): it stops there, or if (paged) asks for a key and goes on from the top.
; The descriptions have lines of 32 at most: a line end is a space where the next word would not have fitted.
wrap:   ld      (wsp),sp
        ld      (lstart),hl
.w:     ld      a,(hl)
        or      a
        ret     z
        cp      ' '
        jr      nz,.nsp
        inc     hl
        jr      .w
.nsp:   cp      13
        jr      nz,.ncr
        inc     hl
        jr      .w
.ncr:   cp      10
        jr      z,.lf
        push    hl                          ; the word's width
        ld      de,0
.m:     ld      a,(hl)
        inc     hl
        cp      33
        jr      c,.md
        call    addwid
        jr      .m
.md:    ld      hl,(tx)                     ; at a line's start it goes as it is
        ld      bc,(wx)
        or      a
        sbc     hl,bc
        jr      z,.dr
        ld      hl,(tx)
        ld      bc,4
        add     hl,bc
        ld      (tx),hl
        add     hl,de
        dec     hl
        ld      bc,(tmax)
        or      a
        sbc     hl,bc
        jr      c,.dr
        jr      z,.dr
        call    newline
.dr:    pop     hl
.d:     ld      a,(hl)
        cp      33
        jr      c,.w
        call    putc
        jr      nc,.dn
        call    newline                     ; a word wider than a line
        ld      a,(hl)
        call    putc
.dn:    inc     hl
        jr      .d
.lf:    inc     hl
        push    hl
        ld      de,(lstart)
        ld      (lstart),hl
        or      a
        sbc     hl,de                       ; the line's length + 1
        ex      de,hl
        pop     hl
        ld      a,(hl)
        cp      33
        jr      c,.hard                     ; an empty line after it, or the end
        push    hl
.nl:    ld      a,(hl)                      ; + the next word's
        inc     hl
        inc     e
        cp      33
        jr      nc,.nl
        dec     hl
        dec     hl
        ld      a,(hl)                      ; "By:" and the like begin a line
        pop     hl
        cp      ':'
        jr      z,.hard
        ld      a,e
        cp      34
        jp      nc,.w                       ; more than 32: the line was only full
.hard:  ld      a,(hl)
        or      a
        ret     z
        push    hl
        call    newline
        pop     hl
        jp      .w

newline:
        push    hl
        ld      hl,(wx)
        ld      (tx),hl
        ld      a,(ty)
        add     a,ROWH
        ld      (ty),a
        ld      hl,wlast
        cp      (hl)
        jr      z,.ok
        jr      c,.ok
        ld      a,(paged)
        or      a
        jr      nz,.pg
        ld      sp,(wsp)                    ; no more room: wrap returns
        ret
.pg:    push    de
        push    bc
        call    wait_page
        ld      hl,LSTX
        ld      bc,304
        ld      de,INFOY*256+(BOT-INFOY)
        xor     a
        call    fill
        ld      hl,LSTX
        ld      (tx),hl
        ld      a,INFOY
        ld      (ty),a
        ld      a,K_WHITE
        ld      (tcol),a
        pop     bc
        pop     de
.ok:    pop     hl
        ret

; HL = number, DE = buffer: its digits, a comma after the thousands. DE at the end.
decimal:
        xor     a
        ld      (decon),a
        ld      bc,10000
        call    .dig
        ld      bc,1000
        call    .dig
        ld      a,(decon)
        or      a
        jr      z,.h
        ld      a,','
        ld      (de),a
        inc     de
.h:     ld      bc,100
        call    .dig
        ld      bc,10
        call    .dig
        ld      a,l
        jr      .put
.dig:   ld      a,-1
        or      a
.s:     inc     a
        or      a
        sbc     hl,bc
        jr      nc,.s
        add     hl,bc
        or      a
        jr      nz,.on
        ld      a,(decon)
        or      a
        ret     z
        xor     a
.on:    ld      c,a
        ld      a,1
        ld      (decon),a
        ld      a,c
.put:   add     a,'0'
        ld      (de),a
        inc     de
        ret

; =====================================================================================================================
; the list and the panel
draw_all:
        call    cls
        call    draw_list
        jp      draw_info

draw_list:
        ld      hl,(top)
        ld      (dtop),hl
        xor     a
.r:     push    af
        call    draw_row
        pop     af
        inc     a
        cp      ROWS
        jr      c,.r
        ret

; A = a row. The whole title if it fits; else without its year, which the panel has; else cut, but for a side's name.
draw_row:
        ld      (rowi),a
        ld      l,a
        ld      h,0
        ld      de,(top)
        add     hl,de
        ld      (pos),hl
        ld      de,(cur)
        or      a
        sbc     hl,de
        ld      bc,K_WHITE*256+K_BLACK      ; B: letters, C: behind them
        jr      nz,.bg
        ld      hl,(vcount)
        ld      a,h
        or      l
        jr      z,.bg
        ld      bc,K_BLACK*256+K_YELLOW
.bg:    ld      a,b
        ld      (tcol),a
        ld      a,(rowi)
        ld      d,a
        add     a,a
        add     a,a
        add     a,d
        add     a,a
        add     a,LSTY
        ld      d,a
        inc     a
        ld      (ty),a
        ld      e,ROWH
        ld      a,c
        ld      hl,LSTX
        ld      bc,LSTW
        call    fill
        ld      hl,(pos)
        ld      de,(vcount)
        or      a
        sbc     hl,de
        ret     nc
        ld      hl,LSTX+LSTW-3
        ld      (tmax),hl
        ld      a,(view)
        cp      3
        jr      nz,.star
        ld      a,(rowi)                    ; a folder: how many are in it, at the right edge
        add     a,RECBUF>>8
        ld      h,a
        ld      l,R_FILE
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ld      a,d
        or      e
        jr      z,.t                        ; (none: nothing)
        ex      de,hl
        ld      de,tbuf
        call    decimal
        xor     a
        ld      (de),a
        ld      hl,tbuf
        call    measure
        ld      hl,(tmax)
        or      a
        sbc     hl,de
        inc     hl
        ld      (tx),hl
        push    hl
        ld      hl,tbuf
        call    puts
        pop     hl
        ld      de,-4
        add     hl,de
        ld      (tmax),hl
        jr      .t
.star:  ld      de,(pos)                    ; the star, at the right edge
        call    recno
        call    is_fav
        jr      nc,.t
        ld      hl,LSTX+LSTW-8
        ld      (tx),hl
        ld      a,(tcol)
        push    af
        or      a
        jr      z,.sc
        ld      a,K_YELLOW
        ld      (tcol),a
.sc:    ld      a,'*'
        call    putc
        pop     af
        ld      (tcol),a
        ld      hl,LSTX+LSTW-11
        ld      (tmax),hl
.t:     ld      hl,LSTX+2
        ld      (tx),hl
        ld      a,(rowi)
        add     a,RECBUF>>8
        ld      h,a
        ld      l,0
        ld      de,tbuf
        ld      bc,63
        ldir
        call    .fits
        jp      nc,.whole
        ld      hl,tbuf                     ; " (1987)" at the end?
        xor     a
.e:     cp      (hl)
        inc     hl
        jr      nz,.e
        ld      de,-8
        add     hl,de
        ld      a,l                         ; (never before the buffer: a title that wide is longer)
        push    hl
        ld      a,(hl)
        inc     hl
        cp      ' '
        jr      nz,.ny
        ld      a,(hl)
        cp      '('
        jr      nz,.ny
        ld      de,5
        add     hl,de
        ld      a,(hl)
        cp      ')'
.ny:    pop     hl
        jr      nz,.cut
        ld      (hl),0
        call    .fits
        jp      nc,.whole
.cut:   ld      hl,tbuf                     ; " - Side B" at the end, or Tape, Part, Disk? It is kept, and the name cut
        ld      de,0
.fd:    ld      a,(hl)
        or      a
        jr      z,.fe
        cp      '-'
        jr      nz,.fn
        ld      d,h
        ld      e,l
.fn:    inc     hl
        jr      .fd
.fe:    ld      a,d
        or      a
        jr      z,.plain
        ld      hl,6
        add     hl,de
        ld      a,(hl)
        cp      ' '
        jr      nz,.plain
        inc     de
        inc     de
        inc     de
        ld      a,(de)
        dec     de
        cp      'i'                         ; (the second letter will do)
        jr      z,.side
        cp      'a'
        jr      nz,.plain
.side:  push    de
        ex      de,hl
        call    measure
        ld      a,d
        or      a
        jr      nz,.long
        ld      a,e
        cp      84
        jr      nc,.long
        dec     hl
        dec     hl
        dec     hl
        ld      (hl),0
        ld      hl,(tmax)
        push    hl
        sbc     hl,de                       ; (no carry: tmax is far more)
        ld      de,-4
        add     hl,de
        ld      (tmax),hl
        call    .plain
        pop     hl
        ld      (tmax),hl
        ld      hl,(tx)
        ld      de,3
        add     hl,de
        ld      (tx),hl
        pop     hl
        jp      puts
.long:  pop     de
.plain: ld      hl,(tmax)
        ld      de,-6
        add     hl,de
        ld      (tmax),hl
        ld      hl,tbuf
        call    puts
        ld      hl,(tmax)
        ld      de,6
        add     hl,de
        ld      (tmax),hl
        ld      a,'.'
        call    putc
        ld      a,'.'
        jp      putc
.whole: ld      hl,tbuf
        jp      puts
.fits:  ld      hl,tbuf                     ; carry set if tbuf is too wide
        call    measure
        ld      hl,(tx)
        add     hl,de
        dec     hl
        ld      de,(tmax)
        ex      de,hl
        or      a
        sbc     hl,de
        ret

; the panel: under the picture, or the whole side for a game that has none
draw_info:
        ld      hl,(vcount)
        ld      a,h
        or      l
        jr      z,.side
        call    cur_ptr
        ld      l,R_SCR
        ld      a,(hl)
        or      a
.side:  ld      a,LSTY
        ld      de,LSTY*256+(BOT-LSTY)
        jr      z,.y
        ld      a,(infy)                    ; (from a whole side: all of it cleared)
        cp      IY0
        ld      a,IY0
        jr      nz,.y
        ld      de,(LSTY+PH)*256+(BOT-LSTY-PH)
.y:     ld      (infy),a
        ld      hl,PX
        ld      bc,PW
        xor     a
        call    fill
        ld      hl,PXR
        ld      (tmax),hl
        ld      hl,PX
        ld      (wx),hl
        ; ---- the view, where the cursor is in it, and the keys
        ld      (tx),hl
        ld      a,CNTY
        ld      (ty),a
        ld      a,K_CYAN
        ld      (tcol),a
        ld      hl,PX+92                    ; (room for the count)
        ld      (tmax),hl
        ld      a,(view)
        cp      4
        ld      hl,qbuf                     ; a search: what was asked
        jr      z,.lab
        ld      a,(CE+E_PAR)                ; the folder's name, after its parent's if it is a short one
        or      a
        jr      z,.own
        ld      a,(CE+3)
        or      a
        jr      nz,.own
        ld      hl,PE
        call    puts
        ld      hl,s_gt
        call    puts
.own:   ld      hl,CE
.lab:   call    puts
        ld      hl,PXR
        ld      (tmax),hl
        ld      de,tbuf
        ld      hl,(vcount)
        ld      a,h
        or      l
        jr      z,.n0
        ld      hl,(cur)
        inc     hl
.n0:    call    decimal
        ld      hl,s_of
        call    copy_z
        ld      hl,(vcount)
        call    decimal
        xor     a
        ld      (de),a
        ld      hl,tbuf                     ; at the right
        call    measure
        ld      hl,PXR+1
        or      a
        sbc     hl,de
        ld      (tx),hl
        ld      hl,tbuf
        call    puts
        ld      a,KEYY
        ld      (ty),a
        ld      a,K_DIM
        ld      (tcol),a
        ld      hl,PX
        ld      (tx),hl
        ld      a,(view)
        cp      3
        ld      hl,s_keys
        jr      nz,.k
        ld      hl,s_kfold
        ld      a,(fold)
        or      a
        jr      nz,.k
        ld      hl,s_ktop
.k:     call    puts
        ; ---- the title, whole, and how it loads
        ld      hl,PX
        ld      (tx),hl
        ld      a,(infy)
        ld      (ty),a
        ld      a,CNTY-ROWH-2
        ld      (wlast),a
        xor     a
        ld      (paged),a
        ld      a,K_YELLOW
        ld      (tcol),a
        ld      hl,(vcount)
        ld      a,h
        or      l
        jr      nz,.some
        ld      a,(view)
        cp      4
        ld      hl,s_none
        jr      nz,.nn
        ld      hl,s_nohit
.nn:    jp      wrap
.some:  call    cur_ptr
        push    hl
        call    wrap
        ld      a,(ty)
        add     a,ROWH
        ld      (ty),a
        ld      hl,PX
        ld      (tx),hl
        ld      a,K_GREY
        ld      (tcol),a
        ld      a,(view)
        cp      3
        jr      nz,.how
        pop     hl                          ; a folder: how many titles
        ld      l,R_FILE
        ld      e,(hl)
        inc     hl
        ld      d,(hl)
        ld      a,d
        or      e
        ret     z
        ex      de,hl
        ld      de,tbuf
        call    decimal
        ld      hl,s_titles
        call    copy_z
        xor     a
        ld      (de),a
        ld      hl,tbuf
        jp      puts
.how:   ld      hl,s_loads
        call    puts
        pop     hl
        ld      l,R_MODE
        ld      c,(hl)
        ld      hl,modes
.md:    ld      a,(hl)
        inc     hl
        or      a
        jr      z,.ms
        cp      c
        jr      z,.ms
.sk:    ld      a,(hl)
        inc     hl
        or      a
        jr      nz,.sk
        jr      .md
.ms:    call    puts
        ld      a,(ty)
        add     a,ROWH
        ld      (desy),a
        ret

; =====================================================================================================================
; the cursor has rested: the loading screen at 160x120, then the start of the description. Any key stops it.
draw_preview:
        ld      hl,(vcount)
        ld      a,h
        or      l
        ret     z
        call    cur_ptr
        ld      l,R_SCR
        ld      a,(hl)
        or      a
        jr      z,.desc                     ; none: the text has its place
        ld      de,p_scr
        ld      bc,s_scr
        call    open_part
        jr      nc,.pic
        call    no_prev
        jr      .desc
.pic:   ld      hl,SCRBUF
        ld      bc,6912
        call    read_fh
        call    close_fh
        call    draw_pic
        jp      c,awake                     ; a key: all of it again when the cursor rests
.desc:  call    load_desc
        ret     c
        ld      a,(desy)
        ld      (ty),a
        ld      hl,PX
        ld      (wx),hl
        ld      (tx),hl
        ld      hl,PXR
        ld      (tmax),hl
        ld      a,CNTY-ROWH-2
        ld      (wlast),a
        xor     a
        ld      (paged),a
        ld      a,K_GREY
        ld      (tcol),a
        ld      hl,TXT                      ; not its first line, the title, nor the year's
.t:     ld      a,(hl)
        or      a
        ret     z
        inc     hl
        cp      10
        jr      nz,.t
        push    hl
.y:     ld      a,(hl)
        or      a
        jr      z,.ny
        inc     hl
        cp      10
        jr      nz,.y
        ld      d,h                         ; the line after the genre's: four digits?
        ld      e,l
        ld      a,(hl)
        cp      '1'
        jr      c,.ny
        cp      '3'
        jr      nc,.ny
        ld      bc,4
        add     hl,bc
        ld      a,(hl)
        cp      10
        jr      nz,.ny
        inc     hl
        ld      bc,TXTMAX-300
        ldir
.ny:    pop     hl
        jp      wrap

; HL = an id in a record, DE = the folder, BC = the extension: opened to read, fh set; carry set if there is none
open_part:
        ld      a,(hl)
        or      a
        scf
        ret     z
        push    bc
        push    hl
        ex      de,hl
        ld      de,pathbuf
        call    copy_z
        pop     hl
        call    copy_z
        pop     hl
        call    copy_z
        xor     a
        ld      (de),a
        ld      hl,pathbuf
        call    open_rd
        ret     c
        ld      (fh),a
        ret

; the cursor's description at TXT; carry set if there is none
load_desc:
        call    cur_ptr
        ld      l,R_DESC
        ld      de,p_desc
        ld      bc,s_txt
        call    open_part
        ret     c
        ld      hl,TXT
        ld      bc,TXTMAX
        call    read_fh
        push    bc
        call    close_fh
        pop     bc
        ld      hl,TXT
        add     hl,bc
        ld      (hl),0
        or      a
        ret

no_prev:
        ld      hl,PX
        ld      bc,PW
        ld      de,LSTY*256+PH
        ld      a,K_BOX
        call    fill
        ld      hl,PXR
        ld      (tmax),hl
        ld      hl,PX+36
        ld      (tx),hl
        ld      a,LSTY+PH/2-4
        ld      (ty),a
        ld      a,K_GREY
        ld      (tcol),a
        ld      hl,s_nopic
        jp      puts

; SCRBUF at PX,LSTY, each cell of 8x8 as 5x5: a pixel is the mix of ink and paper it covers. Carry set if a key stopped it.
draw_pic:
        ld      a,$ff                       ; (no cell has flash and is looked up)
        ld      (lastat),a
        ld      hl,PX
        ld      (picx),hl
        xor     a
        ld      (cx),a
.cx:    xor     a
        ld      (cy),a
        ld      a,LSTY
        ld      (picy),a
.cy:    ld      a,(cy)                      ; the cell's attribute: $7800 + 32*cy + cx
        rrca
        rrca
        rrca
        ld      b,a
        and     3
        add     a,$78
        ld      h,a
        ld      a,b
        and     $e0
        ld      b,a
        ld      a,(cx)
        or      b
        ld      l,a
        ld      a,(hl)
        and     $7f
        ld      hl,lastat
        cp      (hl)
        jr      z,.same
        ld      (hl),a
        call    make_ctab
.same:  ld      a,(cy)                      ; its pixels: $6000 + (cy&$18)<<8 + (cy&7)<<5 + cx
        ld      b,a
        and     $18
        add     a,$60
        ld      d,a
        ld      a,b
        and     7
        rrca
        rrca
        rrca
        ld      e,a
        ld      a,(cx)
        or      e
        ld      e,a
        ld      (csrc),de
        ld      hl,(picx)
        ld      a,ILUT>>8
.i:     ld      (ipage),a                   ; ---- a column of the five
        push    hl
        ld      h,a
        ld      de,(csrc)
        ld      bc,vb
        DUP     8
        ld      a,(de)
        ld      l,a
        ld      a,(hl)
        ld      (bc),a
        inc     d
        inc     c
        EDUP
        pop     hl
        call    column                      ; D: where it goes
        push    hl
        ld      a,(picy)
        ld      e,a
        ld      h,ctab>>8
        ld      a,(vb+1)                    ; 5v0+3v1
        ld      c,a
        add     a,a
        add     a,c
        ld      c,a
        ld      a,(vb)
        call    .m5
        ld      a,(vb+1)                    ; 2v1+5v2+v3
        add     a,a
        ld      c,a
        ld      a,(vb+3)
        add     a,c
        ld      c,a
        ld      a,(vb+2)
        call    .m5
        ld      a,(vb+3)                    ; 4v3+4v4
        ld      c,a
        ld      a,(vb+4)
        add     a,c
        add     a,a
        add     a,a
        call    .put
        ld      a,(vb+6)                    ; v4+5v5+2v6
        add     a,a
        ld      c,a
        ld      a,(vb+4)
        add     a,c
        ld      c,a
        ld      a,(vb+5)
        call    .m5
        ld      a,(vb+6)                    ; 3v6+5v7
        ld      c,a
        add     a,a
        add     a,c
        ld      c,a
        ld      a,(vb+7)
        call    .m5
        pop     hl
        inc     hl
        ld      a,(ipage)
        inc     a
        cp      (ILUT>>8)+5
        jp      c,.i
        ld      a,(picy)
        add     a,5
        ld      (picy),a
        ld      a,(cy)
        inc     a
        ld      (cy),a
        cp      24
        jp      c,.cy
        ld      hl,(picx)
        ld      de,5
        add     hl,de
        ld      (picx),hl
        call    getkey
        or      a
        scf
        ret     nz
        ld      a,(cx)
        inc     a
        ld      (cx),a
        cp      32
        jp      c,.cx
        or      a
        ret
.m5:    ld      b,a                         ; 5A + C, of 64, to an eighth: the colour there
        add     a,a
        add     a,a
        add     a,b
        add     a,c
.put:   add     a,4
        rrca
        rrca
        rrca
        and     15
        add     a,ctab&255
        ld      l,a
        ld      a,(hl)
        ld      (de),a
        inc     e
        ret

; A = an attribute: ctab, its nine mixes from all paper to all ink, RRRGGGBB
make_ctab:
        ld      c,a                         ; C: attribute
        ld      hl,lv6
        bit     6,a
        jr      z,.v
        ld      hl,lv7
.v:     ld      (lvp),hl
        ld      de,ctab
        ld      b,0                         ; B: eighths of ink
.l:     push    de
        ld      d,$12                       ; red: ink bit 1, paper bit 4
        call    .ch
        rrca
        rrca
        rrca
        ld      e,a
        ld      d,$24                       ; green: bits 2 and 5
        call    .ch
        add     a,a
        add     a,a
        or      e
        ld      e,a
        ld      d,$09                       ; blue
        call    .ch
        rrca
        and     3
        or      e
        pop     de
        ld      (de),a
        inc     de
        inc     b
        ld      a,b
        cp      9
        jr      c,.l
        ret
.ch:    ld      a,c                         ; D: the channel's two bits -> A = 0..7
        and     d
        ret     z
        ld      hl,(lvp)
        cp      d
        ld      d,8                         ; both: full
        jr      z,.g
        and     7
        ld      d,b                         ; the ink alone
        jr      nz,.g
        ld      a,8                         ; the paper alone
        sub     b
        ld      d,a
.g:     ld      a,d
        add     a,l
        ld      l,a
        jr      nc,.nc
        inc     h
.nc:    ld      a,(hl)
        ret
lv6:    defb    0,1,2,2,3,4,5,5,6
lv7:    defb    0,1,2,3,4,4,5,6,7

; =====================================================================================================================
; keys. A: 0 none, 1 up, 2 down, 3 page up, 4 page down, 5 play or open, 6 the top, 7 favourite, 9 search, 8 info, 10 BREAK, 11 help, or a letter
getkey: ld      bc,$fefe                    ; CAPS SHIFT + SPACE = BREAK
        in      a,(c)
        cpl
        and     1
        ld      (caps),a
        jr      z,.nq
        ld      b,$7f
        in      a,(c)
        and     1
        jr      nz,.nq
        ld      a,10
        ret
.nq:    ld      hl,keytab
        ld      b,$fe
        ld      d,8
.row:   ld      c,$fe
        in      a,(c)
        cpl
        ld      e,a
        ld      c,5
.bit:   srl     e
        jr      nc,.nb
        ld      a,(hl)
        or      a
        jr      nz,.key
.nb:    inc     hl
        dec     c
        jr      nz,.bit
        rlc     b
        dec     d
        jr      nz,.row
        in      a,($1f)                     ; Kempston
        ld      b,a
        and     $e0
        jr      nz,.none
        bit     3,b
        ld      a,1
        ret     nz
        inc     a
        bit     2,b
        ret     nz
        inc     a
        bit     1,b
        ret     nz
        inc     a
        bit     0,b
        ret     nz
        inc     a
        bit     4,b
        ret     nz
.none:  xor     a
        ret
.key:   ld      hl,caps                     ; CAPS SHIFT and F or I: the letter
        bit     0,(hl)
        ret     z
        cp      7
        jr      z,.f
        cp      8
        ret     nz
        ld      a,'I'
        ret
.f:     ld      a,'F'
        ret

; every key and button up, for a frame or two; a button stuck down is not waited for beyond 5 seconds
all_up: ld      de,250
.w:     push    de
        call    frame
        xor     a
        in      a,($fe)
        cpl
        and     31
        ld      b,a
        call    getkey
        or      b
        pop     de
        ret     z
        dec     de
        ld      a,d
        or      e
        jr      nz,.w
        ret
wait_key:
        call    all_up
.w:     call    frame
        call    getkey
        or      a
        jr      z,.w
        jp      all_up

; =====================================================================================================================
; 9: a search. qbuf is asked for, the last one offered again; carry set if BREAK.
ask:    call    cls
        ld      hl,LSTX+2
        ld      (wx),hl
        ld      (tx),hl
        ld      hl,312
        ld      (tmax),hl
        ld      a,LSTY+1
        ld      (ty),a
        ld      a,K_CYAN
        ld      (tcol),a
        ld      hl,s_ask
        call    puts
        ld      hl,LSTX+2
        ld      (tx),hl
        ld      a,LSTY+42
        ld      (ty),a
        ld      a,BOT
        ld      (wlast),a
        xor     a
        ld      (paged),a
        ld      a,K_GREY
        ld      (tcol),a
        ld      hl,s_ask1
        call    wrap
        call    .show
        call    all_up
        xor     a
        ld      (lastkey),a
.l:     call    frame
        call    rawkey
        ld      hl,lastkey
        cp      (hl)
        jr      z,.l
        ld      (hl),a
        or      a
        jr      z,.l
        cp      27
        jr      z,.brk
        cp      13
        jr      z,.go
        ld      c,a
        ld      a,(qlen)
        ld      e,a
        ld      d,0
        ld      hl,qbuf
        add     hl,de
        ld      a,c
        cp      8
        jr      z,.del
        ld      a,e
        cp      QMAX
        jr      nc,.l
        ld      (hl),c
        inc     hl
        ld      (hl),0
        inc     a
        jr      .set
.del:   ld      a,e
        or      a
        jr      z,.l
        dec     hl
        ld      (hl),0
        dec     a
.set:   ld      (qlen),a
        call    .show
        jr      .l
.brk:   call    all_up
        ld      a,10                        ; (up again before it counts)
        ld      (lastkey),a
        scf
        ret
.go:    call    split
        ld      a,(terms)
        or      a
        jr      z,.l
        ld      a,5
        ld      (lastkey),a
        ld      hl,LSTX+2
        ld      (tx),hl
        ld      a,LSTY+30
        ld      (ty),a
        ld      a,K_CYAN
        ld      (tcol),a
        ld      hl,s_busy
        call    puts
        or      a
        ret
.show:  ld      hl,LSTX                     ; what is typed, and a cursor
        ld      bc,LSTW
        ld      de,(LSTY+14)*256+12
        ld      a,K_YELLOW
        call    fill
        ld      hl,LSTX+3
        ld      (tx),hl
        ld      a,LSTY+16
        ld      (ty),a
        xor     a
        ld      (tcol),a
        ld      hl,qbuf
        call    puts
        ld      a,'_'
        jp      putc

; qbuf's words -> terms, a 0 after each and another at the end
split:  ld      hl,qbuf
        ld      de,terms
        ld      c,0                         ; C: in a word
.l:     ld      a,(hl)
        inc     hl
        or      a
        jr      z,.end
        cp      ' '
        jr      z,.sp
        ld      (de),a
        inc     de
        ld      c,1
        jr      .l
.sp:    dec     c
        jr      nz,.no
        xor     a
        ld      (de),a
        inc     de
.no:    ld      c,0
        jr      .l
.end:   ld      (de),a
        dec     c
        ret     nz
        inc     de
        ld      (de),a
        ret

; terms -> the records whose titles have them all, at HITS, nhit of them
search: ld      hl,0
        ld      (nhit),hl
        ld      (srec),hl
        ld      de,(total)                  ; the index is after the last record
        call    seek_rec
        ld      a,(HDR+7)
        ld      b,a
.blk:   push    bc
        ld      hl,$6000
        ld      bc,6144
        call    read_fh
        ld      a,(pgh)
        nextreg $56,a
        ld      hl,$6000
.t:     ld      a,(hl)
        inc     a
        jr      z,.end
        ld      (tstart),hl
        ld      de,terms
.w:     ld      a,(de)
        or      a
        jr      z,.hit
        ld      c,a
        ld      hl,(tstart)
.f:     ld      a,(hl)                      ; the word's first letter
        cp      c
        jr      z,.try
        inc     hl
        or      a
        jr      nz,.f
        jr      .next                       ; (HL: past its 0)
.try:   push    hl
        push    de
.m:     inc     hl
        inc     de
        ld      a,(de)
        or      a
        jr      z,.yes
        cp      (hl)
        jr      z,.m
        pop     de
        pop     hl
        inc     hl
        jr      .f
.yes:   inc     de
        pop     hl
        pop     hl
        jr      .w
.hit:   ld      hl,(nhit)
        ld      de,MAXHIT
        or      a
        sbc     hl,de
        jr      nc,.full
        add     hl,de
        ex      de,hl
        ld      hl,HITS
        add     hl,de
        add     hl,de
        inc     de
        ld      (nhit),de
        ld      de,(srec)
        ld      (hl),e
        inc     hl
        ld      (hl),d
.full:  ld      hl,(tstart)
        xor     a
.z:     cp      (hl)
        inc     hl
        jr      nz,.z
.next:  ld      de,(srec)
        inc     de
        ld      (srec),de
        jr      .t
.end:   pop     bc
        djnz    .blk
        ret

; a key as typed: a capital letter, a digit, space, 13 ENTER, 8 DELETE, 27 BREAK; 0 none
rawkey: ld      bc,$fefe
        in      a,(c)
        cpl
        and     1
        ld      (caps),a
        ld      hl,rawtab
        ld      d,8
.row:   in      a,(c)
        cpl
        ld      e,5
.bit:   rrca
        jr      nc,.nb
        push    af
        ld      a,(hl)
        or      a
        jr      nz,.key
        pop     af
.nb:    inc     hl
        dec     e
        jr      nz,.bit
        rlc     b
        dec     d
        jr      nz,.row
        xor     a
        ret
.key:   pop     de
        ld      c,a
        ld      a,(caps)
        or      a
        ld      a,c
        ret     z
        cp      ' '
        ld      a,27
        ret     z
        ld      a,c
        cp      '0'
        ld      a,8
        ret     z
        ld      a,c
        cp      'A'
        ret     nc
        cp      13
        ret     z
        xor     a                           ; the cursor keys
        ret
rawtab: defb    0,"ZXCV","ASDFG","QWERT","12345","09876","POIUY",13,"LKJH",32,0,"MNB"

; =====================================================================================================================
; I: the whole description
INFOY           equ LSTY+16
k_info: call    cur_recno
        jp      c,k_none
        call    cls
        call    cur_ptr
        call    heading
        call    load_desc
        ld      hl,TXT
        jr      nc,.d
        ld      hl,s_nodesc
        jr      .d
; 1: the keys
k_help: call    cls
        ld      hl,s_help
        call    heading
        ld      hl,s_help1
k_info.d:
        call    wrap
        ld      hl,s_anykey
        call    foot
        call    wait_key
        jp      redraw

heading:                                    ; HL = the page's title; then ready for its text
        push    hl
        ld      hl,LSTX
        ld      (tx),hl
        ld      (wx),hl
        ld      hl,312
        ld      (tmax),hl
        ld      a,LSTY
        ld      (ty),a
        ld      a,K_YELLOW
        ld      (tcol),a
        pop     hl
        call    puts
        ld      hl,LSTX
        ld      (tx),hl
        ld      a,INFOY
        ld      (ty),a
        ld      a,K_WHITE
        ld      (tcol),a
        ld      a,KEYY-ROWH-2
        ld      (wlast),a
        ld      a,1
        ld      (paged),a
        ret

wait_page:
        ld      hl,s_more
        call    foot
        jp      wait_key

foot:   push    hl
        ld      a,KEYY
        ld      (ty),a
        ld      hl,LSTX
        ld      (tx),hl
        ld      a,K_CYAN
        ld      (tcol),a
        pop     hl
        jp      puts

; =====================================================================================================================
; .smartldr - : the main menu's item, in menu 0 of c:/nextzxos/enMenus.cfg, after NXC Games or else the Browser. The file
; as it was is kept once as enMenus.cfg.pre-smart; the new one is written whole beside it and then takes its name.
menu_job:
        ld      hl,p_cfg
        call    open_rd
        ld      hl,m_nomenu
        jp      c,die
        ld      (fh),a
        ld      hl,MENU
        ld      bc,8191
        call    read_fh
        push    bc
        call    close_fh
        pop     bc
        ld      (mlen),bc
        ld      hl,MENU
        add     hl,bc
        ld      (hl),0
        ld      a,b                         ; 8K or more, or nothing: left alone
        or      c
        jr      z,.nomenu
        inc     bc
        bit     5,b
        jr      nz,.nomenu
        ld      hl,MENU                     ; the "=0" line
.z:     ld      a,(hl)
        or      a
        jr      z,.nomenu
        cp      '='
        jr      nz,.zn
        inc     hl
        ld      a,(hl)
        cp      '0'
        jr      nz,.zn
        inc     hl
        ld      a,(hl)
        cp      14
        jr      c,.found
.zn:    call    next_line
        jr      .z
.nomenu:
        ld      hl,m_nomenu
        jp      die
.found: cp      13                          ; its line ending is the item's
        jr      nz,.lf
        ld      hl,s_eol
        ld      (hl),13
        inc     hl
        ld      (hl),10
        ld      a,2
        ld      (eoln),a
        ld      hl,MENU
.lf:    call    zero_line                   ; HL: the line after "=0", the title
        call    next_line
        ld      (mins),hl
        ld      c,0                         ; C: items
.it:    ld      a,(hl)
        or      a
        jr      z,.end
        cp      '='
        jr      z,.end
        cp      14
        jr      c,.nx                       ; an empty line
        inc     c
        ld      de,s_mine
        call    in_line
        jp      c,finish                    ; there already
        ld      de,s_old
        call    in_line
        jr      nc,.other
        ld      (mins),hl                   ; under its old name: this line is replaced
        call    next_line
        ld      (mrest),hl
        jr      .write
.other:
        ld      de,s_nxc
        call    in_line
        jr      c,.after
        ld      de,s_brow
        call    in_line
        jr      nc,.nx
.after: push    hl
        call    next_line
        ld      (mins),hl
        pop     hl
.nx:    call    next_line
        jr      .it
.end:   ld      a,c
        cp      10
        ld      hl,m_full
        jp      nc,die
        ld      hl,(mins)                   ; (a last line with no ending: nothing safe to add after)
        dec     hl
        ld      a,(hl)
        cp      10
        jr      nz,.nomenu
        ld      hl,(mins)
        ld      (mrest),hl
.write: ld      hl,p_bak                    ; the backup, once
        call    open_rd
        jr      c,.mk
        ld      (fh),a
        call    close_fh
        jr      .new
.mk:    ld      hl,p_bak
        call    open_wr
        jp      c,.wr
        ld      (fh),a
        ld      hl,MENU
        ld      bc,(mlen)
        call    write_fh
        push    af
        call    close_fh
        pop     af
        jr      nc,.new
        ld      hl,p_bak
        call    unlink
        jr      .wr
.new:   ld      hl,p_new
        call    open_wr
        jr      c,.wr
        ld      (fh),a
        ld      hl,(mins)                   ; before, the item, after
        ld      de,-MENU
        add     hl,de
        ld      b,h
        ld      c,l
        ld      hl,MENU
        call    write_fh
        jr      c,.bad
        ld      hl,s_item
        ld      bc,s_eol-s_item
        call    write_fh
        jr      c,.bad
        ld      hl,s_eol
        ld      a,(eoln)
        ld      c,a
        ld      b,0
        call    write_fh
        jr      c,.bad
        ld      hl,MENU
        ld      de,(mlen)
        add     hl,de
        ld      de,(mrest)
        or      a
        sbc     hl,de
        ld      b,h
        ld      c,l
        ex      de,hl
        call    write_fh
        jr      c,.bad
        call    close_fh
        ld      hl,p_cfg
        call    unlink
        jr      c,.bad2
        ld      hl,p_new
        ld      de,p_cfg
        ld      a,'*'
        rst     $08
        defb    F_RENAME
        call    remap
        jp      nc,finish
        jr      .wr
.bad:   call    close_fh
.bad2:  ld      hl,p_new
        call    unlink
.wr:    ld      hl,m_wr
        jp      die

unlink: ld      a,'*'
        rst     $08
        defb    F_UNLINK
        jp      remap

zero_line:                                  ; from MENU: the line after "=0"
        ld      hl,MENU
.l:     ld      a,(hl)
        cp      '='
        inc     hl
        jr      nz,.n
        ld      a,(hl)
        cp      '0'
        jr      nz,.n
        inc     hl
        ld      a,(hl)
        cp      14
        jr      c,next_line
.n:     call    next_line
        jr      .l

next_line:                                  ; HL: past the next line feed, or at the end's 0
        ld      a,(hl)
        or      a
        ret     z
        inc     hl
        cp      10
        jr      nz,next_line
        ret

; is the text DE in the line at HL? carry set if so. Keeps HL, BC.
in_line:
        push    hl
        push    bc
.s:     ld      a,(hl)
        cp      14
        jr      c,.no
        push    hl
        push    de
.c:     ld      a,(de)
        or      a
        jr      z,.yes
        cp      (hl)
        inc     hl
        inc     de
        jr      z,.c
        pop     de
        pop     hl
        inc     hl
        jr      .s
.yes:   pop     de
        pop     hl
        scf
        jr      .x
.no:    or      a
.x:     pop     bc
        pop     hl
        ret

; =====================================================================================================================
; data
keytab: defb    0,'Z','X','C','V'           ; $FE
        defb    'A','S','D',7,'G'           ; $FD  (F = favourite)
        defb    'Q','W','E','R','T'         ; $FB
        defb    11,12,0,0,3                 ; $F7  (1 = help, 2 = new games and updates, 5 = page up)
        defb    6,9,4,1,2                   ; $EF  (0 the top, 9 search, 8 page down, 7 up, 6 down)
        defb    'P','O',8,'U','Y'           ; $DF  (I = info)
        defb    5,'L','K','J','H'           ; $BF  (ENTER = play)
        defb    5,0,'M','N','B'             ; $7F  (SPACE = play)

p_font: defb    "c:/machines/next/enNextZX.rom",0
p_dat:  defb    "D:/smartldr/GAMES.DAT",0
p_fav:  defb    "D:/smartldr/FAVS.DAT",0
p_rec:  defb    "D:/smartldr/RECENTS.DAT",0
p_scr:  defb    "D:/smartldr/scr/",0
p_desc: defb    "D:/smartldr/desc/",0
p_tmp:  defb    "c:/tmp",0
p_go:   defb    "c:/tmp/smartgo.bas",0
p_cfg:  defb    "c:/nextzxos/enMenus.cfg",0
p_new:  defb    "c:/nextzxos/enMenus.cfg.new",0
p_bak:  defb    "c:/nextzxos/enMenus.cfg.pre-smart",0
s_scr:  defb    ".scr",0
s_txt:  defb    ".txt",0
h_head: defb    "PLUS3DOS",$1a,1,0
h_m:    defb    $6d,0,0,0,0,0
h_drv:  defb    "D:/",0

s_gt:           defb    " > ",0
s_titles:       defb    " titles",0
s_of:           defb    " of ",0
s_keys:         defb    "F fav  I info  9 find  1 help",0
s_kfold:        defb    "BREAK back  9 find  1 help",0
s_ktop:         defb    "9 find  1 help  2 new games",0
s_help:         defb    "Smart Loader: the keys",0
s_help1:        defb    "Arrows: move, or turn the page",10,"ENTER: open, or play",10,"BREAK: back a folder",10
                defb    "0: the first screen",10,"9: search all the titles",10,"2: look for new games, or update",10,"A to Z: jump to that letter",10,10
                defb    "In a list of games:",10,"F: favourite, or not",10,"I: all about the game",10
                defb    "SYM + ENTER: options",10,"CAPS + F or I: jump to it",10,10
                defb    "+3 disks with their own loader: NMI for options, D + NMI swaps sides.",10,10
                defb    "BREAK on the first screen leaves. A joystick moves, turns pages and plays.",0
s_none:         defb    "Nothing here yet",0
s_nohit:        defb    "Nothing found",0
s_ask:          defb    "Search for a title",0
s_ask1:         defb    "Type any part of the name, or several parts with spaces between.",10,10,"ENTER  search",10,"DELETE  rub out",10,"BREAK  back",0
s_busy:         defb    "Searching...",0
s_nopic:        defb    "No loading screen",0
s_loads:        defb    "Loads from ",0
modes:          defb    1,"tape (128K)",0
                defb    9,"tape",0
                defb    19,"tape (48K)",0
                defb    2,"tape image (Pi)",0
                defb    3,"disk",0
                defb    16,"a snapshot",0
                defb    15,"a NEX file",0
                defb    0,"an unknown file",0
s_anykey:       defb    "Press a key to go back",0
s_more:         defb    "Press a key for more",0
s_nodesc:       defb    "No description for this game.",0
s_mine:         defb    "smartldr.bas",0
s_old:          defb    "/zxdb.bas",0
s_nxc:          defb    ":b.nxc",0
s_brow:         defb    ":i10",0
s_item:         defb    'S_mart Loader:bload "c:/nextzxos/smartldr.bas"'
s_eol:          defb    10,0
eoln:           defb    1

; variables
savesp:         defw    0
errmsg:         defw    0
menujob:        defb    0
drive:          defb    'D'
npages:         defb    0
pages:          ds      13
pgh:            defb    0
nhit:           defw    0
srec:           defw    0
tstart:         defw    0
qlen:           defb    0
qbuf:           ds      QMAX+2
terms:          ds      QMAX+2
pgs:            defb    0
pgd:            defb    0
pgl2:           defb    0
oldregs:        ds      NREGS
fh:             defb    0
dath:           defb    $ff
total:          defw    0
vcount:         defw    0
cur:            defw    0
top:            defw    0
dtop:           defw    0
pos:            defw    0
view:           defb    0
fold:           defb    0
klet:           defb    0
wasfold:        defb    0
wascur:         defw    0
wastop:         defw    0
rowi:           defb    0
recp:           defw    0
rest:           defb    0
shown:          defb    0
lastkey:        defb    0
symb:   defb    0
hold:           defb    0
caps:           defb    0
decon:          defb    0
tmp16:          defw    0
tmpcnt:         defb    0
fcol:           defb    0
fy:             defb    0
tx:             defw    0
ty:             defb    0
tcol:           defb    0
tmax:           defw    0
wx:             defw    0
wlast:          defb    0
wsp:            defw    0
lstart:         defw    0
paged:          defb    0
desy:           defb    0
infy:           defb    0
picx:           defw    0
picy:           defb    0
cx:             defb    0
cy:             defb    0
csrc:           defw    0
ipage:          defb    0
lastat:         defb    0
lvp:            defw    0
mlen:           defw    0
mins:           defw    0
mrest:          defw    0
                ALIGN   16
ctab:           ds      16
vb:             ds      8
tbuf:           ds      64
pathbuf:        ds      64
codeend:
                ASSERT RECBUF+ROWS*256 <= HDR
                ASSERT (WID&255)+96 <= 256
                ASSERT PE+48 <= HDR+256
                ASSERT $ < $3e80
stacktop        equ     $4000
