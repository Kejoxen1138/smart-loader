; .smartscn - the part at $2000: takes pages, reads the rest of itself to $8000, runs it, gives everything back.
; SPDX-License-Identifier: MIT
.module crt0
.globl _program, _argp, _errmsg, _pages, _npages, _take_page, _tp, _p3, _p6, _p7, _savesp, _rom_out, _rom_ch, _remap, _unmap, _ovl
.area _HEADER (ABS)
.org 0x2000
    di
    ld de,#arg              ; (what it is given may be where our pages go)
    ld a,h
    or l
    jr z,8$
    ld bc,#8
    ldir
8$: ld hl,#arg
    ld (_argp),hl
    push ix
    push iy
    ld (topsp),sp
    ld hl,#-32              ; (a ROM call is made from below what is in use)
    add hl,sp
    ld (_savesp),hl
    xor a
    ld (_npages),a
    ld h,a
    ld l,a
    ld (_errmsg),hl
    ld hl,#old
    ld e,#0x53
1$: call rdreg
    ld (hl),a
    inc hl
    inc e
    ld a,e
    cp #0x58
    jr nz,1$
    ld e,#7
    call rdreg
    and #3
    ld (old7),a
    ld a,(old)
    ld (_p3),a
    ld a,(old+3)
    ld (_p6),a
    ld a,(old+4)
    ld (_p7),a
    .db 0xed,0x91,7,3       ; 28MHz
    ld b,#4
    ld hl,#_ovl
2$: push bc                 ; four pages of code
    push hl
    call _take_page
    pop hl
    pop bc
    ld a,(_tp)
    or a
    jr z,nomem
    ld (hl),a
    inc hl
    ld (_p3),a
    push bc
    push hl
    .db 0xed,0x92,0x53      ; nextreg $53,a
    rst 0x08
    .db 0x8d                ; M_GETHANDLE: this file, 8K of it read
    ld hl,#0x6000
    ld bc,#0x2000
    rst 0x08
    .db 0x9d
    pop hl
    pop bc
    djnz 2$
    ld a,(0x7fff)           ; the mark at its end
    cp #0x5a
    ld hl,#m_bad
    jr nz,quit
    ld a,(_ovl)
    .db 0xed,0x92,0x54
    ld a,(old)
    ld (_p3),a
    ld sp,#0x4000
    call _program
    ld sp,(topsp)
    jr done
nomem:
    ld hl,#_m_nomem
quit:
    ld (_errmsg),hl
done:
    di
    ld a,(old)
    .db 0xed,0x92,0x53
    ld a,(old+1)
    .db 0xed,0x92,0x54
    ld a,(old+2)
    .db 0xed,0x92,0x55
    ld a,(old+3)
    .db 0xed,0x92,0x56
    ld a,(old+4)
    .db 0xed,0x92,0x57
    ld hl,#_pages
4$: ld a,(_npages)
    or a
    jr z,5$
    dec a
    ld (_npages),a
    ld e,(hl)
    inc hl
    push hl
    ld hl,#3
    call idebank
    pop hl
    jr 4$
5$: ld a,(old7)
    .db 0xed,0x92,7
    pop iy
    pop ix
    ei
    ld hl,(_errmsg)
    ld a,h
    or l
    ret z
    xor a
    scf
    ret
rdreg:
    ld bc,#0x243b
    out (c),e
    inc b
    in a,(c)
    ret
; HL reason, E page -> E; carry set if it could. The first stack must be in use
idebank:
    push hl
    push de
    exx
    pop de
    pop hl
    exx
    ld de,#0x01bd
    ld c,#7
    rst 0x08
    .db 0x94
    ret
; _tp = a new page, or 0
_take_page::
    push ix
    ld (mysp),sp
    call _unmap
    ld sp,(_savesp)
    ld iy,#0x5c3a
    ld hl,#1
    call idebank
    di
    ld a,e
    jr c,6$
    xor a
6$: ld sp,(mysp)
    ld (_tp),a
    or a
    jr z,7$
    ld e,a
    ld a,(_npages)
    ld c,a
    ld b,#0
    inc a
    ld (_npages),a
    ld hl,#_pages
    add hl,bc
    ld (hl),e
7$: pop ix
    jp _remap
; BASIC's own pages, for the ROM; ours back
_unmap::
    ld a,(old)
    .db 0xed,0x92,0x53
    ld a,(old+3)
    .db 0xed,0x92,0x56
    ld a,(old+4)
    .db 0xed,0x92,0x57
    ret
_remap::
    ld a,(_p3)
    .db 0xed,0x92,0x53
    ld a,(_p6)
    .db 0xed,0x92,0x56
    ld a,(_p7)
    .db 0xed,0x92,0x57
    ret
; prints _rom_ch
_rom_out::
    push ix
    ld (mysp),sp
    call _unmap
    ld sp,(_savesp)
    ld iy,#0x5c3a
    ld a,(_rom_ch)
    rst 0x10
    di
    ld sp,(mysp)
    pop ix
    jp _remap
_m_nomem::
    .ascii "Not enough memor"
    .db 0xf9
m_bad:
    .ascii "SMARTSCN is cut shor"
    .db 0xf4
old:    .ds 5
arg:    .ds 9
old7:   .ds 1
mysp:   .ds 2
topsp:  .ds 2
_savesp:: .ds 2
.globl _crcadd, _crc, _tab0, _tab1, _tab2, _tab3
.area _DATA                 ; (at $2200, so each table is in a 256 of its own)
_tab0:: .ds 256
_tab1:: .ds 256
_tab2:: .ds 256
_tab3:: .ds 256
.area _CODE
_crcadd::                   ; A = a byte: into the CRC-32 in _crc
    ld hl,#_crc
    xor (hl)
    ld e,a
    ld d,#>_tab0
    inc hl
    ld a,(de)
    xor (hl)
    dec hl
    ld (hl),a
    inc hl
    inc hl
    inc d
    ld a,(de)
    xor (hl)
    dec hl
    ld (hl),a
    inc hl
    inc hl
    inc d
    ld a,(de)
    xor (hl)
    dec hl
    ld (hl),a
    inc hl
    inc d
    ld a,(de)
    ld (hl),a
    ret
