; .fdcemu [-] sidea.dsk [sideb.dsk] [file.rom]
; With -, it starts only a disk that NextZXOS cannot load, one with a format of
; its own; for any other it does nothing, and BASIC goes on.
F_OPEN  equ #9A
F_CLOSE equ #9B
F_READ  equ #9D
ROMPAGE equ 24
IMGPAGE equ 32
BPAGE   equ 64
        org #2000
        ld a,h
        or l
        jp z,usage
opt:    ld a,(hl)
        inc hl
        cp ' '
        jr z,opt
        cp '-'
        jr nz,noopt
        ld (auto),a
        inc hl
noopt:  dec hl
        ld de,name1
        call word
        jp c,usage
        ld de,name2
        call word
        jr c,defr                   ; nothing more
        push hl
        ld hl,name2
        call isrom
        pop hl
        jr z,args                   ; second word was the ROM
        push hl
        ld hl,name2
        ld de,nameb
        ld bc,128
        ldir
        pop hl
        ld de,name2
        call word
        jr nc,args
defr:   ld hl,defrom
        ld de,name2
        ld bc,defend-defrom
        ldir
args:
        di
        ld a,#56
        call rdreg
        ld (oldmmu),a
        ei
        ld hl,name1
        ld d,IMGPAGE
        ld e,64
        call loadfile
        jr nc,read
        ld a,(auto)
        or a
        jp z,ferr
        xor a                       ; too big for us: NextZXOS's, then
        ret
read:   ld a,(auto)
        or a
        jr z,wanted
        push iy
        di
        ld a,IMGPAGE
        ld ix,vars
        call parse
        ccf
        call c,isown                ; carry: a format of its own
        ld a,(oldmmu)
        defb #ED,#92,#56
        pop iy
        ei
        ld a,0
        ret nc
wanted: ld a,(pages)
        cp 33
        jr nc,big                   ; one large image fills both slots
        ld a,(nameb)
        or a
        jr nz,loadb
        call guessb                 ; "...A.dsk" -> try "...B.dsk"
        jr c,noside
        ld hl,nameb
        ld d,BPAGE
        ld e,32
        call loadfile
        jr c,noside
        jr haveb
loadb:  ld hl,nameb
        ld d,BPAGE
        ld e,32
        call loadfile
        jp c,ferr
haveb:  ld a,1
        ld (twosides),a
        jr noside
big:    ld a,(nameb)
        or a
        jp nz,ferr
noside:
        ld hl,name2
        ld d,ROMPAGE
        ld e,8
        call loadfile
        jp c,ferr
        ld a,(pages)
        cp 8                        ; ROM file must be 64K
        jp nz,rerr
        di
        ld a,IMGPAGE
        ld ix,vars
        call parse
        jp c,derr
        ld a,(twosides)
        or a
        jr z,one
        ld a,BPAGE
        ld ix,vars+256
        call parse
        jp c,derr
one:
        ld hl,reloc
        ld de,#8000
        ld bc,relend-reloc
        ldir
        ld hl,vars
        ld de,varsbuf-reloc+#8000
        ld bc,512
        ldir
        ld hl,handler
        ld de,hbuf-reloc+#8000
        ld bc,hend-handler
        ldir
        jp #8000

; copy a filename (optionally quoted) from HL to DE. Carry = none
word:   ld a,(hl)
        cp ' '
        jr nz,w1
        inc hl
        jr word
w1:     call isend
        scf
        ret z
        ld c,' '                    ; terminator
        cp '"'
        jr nz,w2
        ld c,a
        inc hl
w2:     ld b,127
w3:     ld a,(hl)
        cp c
        jr z,w5
        or a
        jr z,w6
        cp 13
        jr z,w6
        cp ':'
        jr nz,w4
        ld a,c
        cp '"'                      ; ':' is part of a quoted path
        ld a,':'
        jr nz,w6
w4:     ld (de),a
        inc de
        inc hl
        djnz w3
        scf                         ; name too long
        ret
w5:     inc hl                      ; step over space or closing quote
w6:     xor a
        ld (de),a
        ret
isend:  or a
        ret z
        cp 13
        ret z
        cp ':'
        ret
; load file HL into 8K pages D.., at most E pages
loadfile:
        push de
        ld a,'*'
        ld b,1
        rst 8
        defb F_OPEN
        pop de
        ret c
        ld (handle),a
        xor a
        ld (pages),a
lf:     ld a,d
        defb #ED,#92,#56
        push de
        ld a,(handle)
        ld hl,#C000
        ld bc,#2000
        rst 8
        defb F_READ
        pop de
        jr c,lfx
        ld a,b
        or c
        jr z,lfok
        ld hl,pages
        inc (hl)
        inc d
        dec e
        jr nz,lf
        ld a,(handle)               ; anything left over?
        ld hl,onebyte
        ld bc,1
        rst 8
        defb F_READ
        jr c,lfx
        ld a,b
        or c
        scf
        jr nz,lfx
lfok:   or a
lfx:    push af
        ld a,(handle)
        rst 8
        defb F_CLOSE
        ld a,(oldmmu)
        defb #ED,#92,#56
        pop af
        ret
rdreg:  ld bc,#243B
        out (c),a
        inc b
        in a,(c)
        ret
; Z if the name at HL ends in "rom"
isrom:  ld a,(hl)
        inc hl
        or a
        jr nz,isrom
        ld de,-4
        add hl,de
        ld a,(hl)
        or #20
        cp 'r'
        ret nz
        inc hl
        ld a,(hl)
        or #20
        cp 'o'
        ret nz
        inc hl
        ld a,(hl)
        or #20
        cp 'm'
        ret
guessb: ld hl,name1
        ld de,nameb
        ld bc,128
        ldir
        ld hl,nameb
gb:     ld a,(hl)
        inc hl
        or a
        jr nz,gb
        ld de,-6                    ; the letter before ".dsk"
        add hl,de
        ld a,(hl)
        or #20
        cp 'a'
        scf
        ret nz
        inc (hl)
        or a
        ret
; A = first page of an image, IX = 256 byte descriptor. Carry = unsupported
parse:  push ix
        pop hl
        ld de,#FC
        add hl,de                   ; HL -> page, extended flag, tracks
        ld (hl),a
        inc hl
        defb #ED,#92,#56
        ld a,(#C000)
        cp 'E'
        ld a,1
        jr z,isext
        ld a,(#C000)
        cp 'M'
        scf
        ret nz
        xor a
isext:  ld (hl),a
        ld (isx),a
        inc hl
        push hl
        ld de,-3                    ; descriptor byte #FB = sides
        add hl,de
        ld a,(#C031)
        ld (hl),a
        pop hl
        dec a
        cp 2
        ccf
        ret c                       ; 1 or 2 sides
        ld a,(#C030)
        cp 85
        ccf
        ret c
        ld b,a
        ld a,(#C031)
        dec a
        ld a,b
        jr z,count
        add a,a
count:  cp 84                       ; table holds 83 tracks
        ccf
        ret c
        ld (hl),a
        ld b,a
        ld iy,#C034
        ld hl,256                   ; C:HL = offset of track
        ld c,0
tl:     ld a,(isx)
        or a
        jr z,tstd
        ld d,(iy+0)
        ld e,0
        inc iy
        jr tgo
tstd:   ld de,(#C032)
tgo:    ld a,d
        or e
        jr nz,tfmt
        ld (ix+0),a
        ld (ix+1),a
        ld (ix+2),a
        jr tnext
tfmt:   ld (ix+0),l
        ld (ix+1),h
        ld (ix+2),c
        add hl,de
        jr nc,tnext
        inc c
tnext:  inc ix
        inc ix
        inc ix
        djnz tl
        or a
        ret
; Carry if the image at vars has a track that is not nine 512 byte sectors, or
; has deleted data marks
isown:  ld ix,vars
        ld a,(vars+#FE)
        ld b,a
io1:    ld l,0
        ld a,(ix+1)
        ld h,a
        or (ix+2)
        jr z,io4                    ; no such track
        ld c,(ix+2)
        ld a,h
        rlca
        rlca
        rlca
        and 7
        sla c
        sla c
        sla c
        or c
        add a,IMGPAGE
        defb #ED,#92,#56
        ld a,h
        and #1F
        or #C0
        ld h,a
        ld l,#15                    ; sectors
        ld a,(hl)
        cp 9
        scf
        ret nz
        ld c,a
        ld l,#1B                    ; first sector's size code
io2:    ld a,(hl)
        cp 2
        scf
        ret nz
        inc l
        inc l
        bit 6,(hl)                  ; ST2: deleted data
        scf
        ret nz
        ld a,l
        add a,6
        ld l,a
        dec c
        jr nz,io2
io4:    inc ix
        inc ix
        inc ix
        djnz io1
        or a
        ret
usage:  ld hl,m1
        jr print
ferr:   ld hl,m2
        jr print
rerr:   ld hl,m3
        jr print
derr:   ld a,(oldmmu)
        defb #ED,#92,#56
        ld iy,#5C3A
        ld hl,m4
print:  ei
pr:     ld a,(hl)
        or a
        ret z                       ; A=0, carry clear: back to BASIC
        rst #10
        inc hl
        jr pr
m1:     defb ".fdcemu [-] a.dsk [b.dsk] [rom]",13,0
defrom: defb "c:/machines/next/plus3.rom",0
defend:
m2:     defb "Can't read file or too big",13,0
m3:     defb "ROM file must be 64K",13,0
m4:     defb "Unsupported DSK",13,0
handle: defb 0
auto:   defb 0
pages:  defb 0
oldmmu: defb 0
name1:  defs 128
name2:  defs 128
nameb:  defs 128
twosides: defb 0
isx:    defb 0
onebyte: defb 0
vars:   defs 512

; ---- runs at #8000: no return from here ----
reloc:
        di
        ld sp,#BF00
        xor a
        out (#E3),a                 ; page divMMC out
        ld a,#83
        ld bc,#243B
        out (c),a
        inc b
        in a,(c)
        and #FE                     ; disable divMMC
        defb #ED,#92,#83
        defb #ED,#91,#07,3
        ld bc,#7FFD
        ld a,#10
        out (c),a
        defb #ED,#91,#03,7          ; config mode
        ld d,ROMPAGE
        ld e,0                      ; SRAM bank
roml:   ld a,e
        defb #ED,#92,#04
        ld a,d
        defb #ED,#92,#56
        inc a
        defb #ED,#92,#57
        ld hl,#C000
        push de
        ld de,0
        ld bc,#4000
        ldir
        pop de
        inc d
        inc d
        inc e
        ld a,e
        cp 4
        jr nz,roml
        defb #ED,#91,#04,5          ; Multiface ROM + RAM
        ld hl,0
        ld de,1
        ld bc,#3FFF
        ld (hl),0
        ldir
        ld hl,hbuf-reloc+#8000
        ld de,0
        ld bc,hend-handler
        ldir
        ld hl,varsbuf-reloc+#8000
        ld de,#2040
        ld bc,256
        ldir
        ld de,#2900
        ld bc,256
        ldir
        defb #ED,#91,#03,#B3        ; leave config mode as a +3
        ld bc,#1FFD
        xor a
        out (c),a
        ld bc,#7FFD
        out (c),a                   ; ROM 0, RAM page 0
        defb #ED,#91,#8C,0          ; no alternate ROM
        ld a,#08
        ld bc,#243B
        out (c),a
        inc b
        in a,(c)
        and #BF                     ; RAM contention on, as on a +3
        defb #ED,#92,#08
        ld a,#05
        dec b
        out (c),a
        inc b
        in a,(c)
        and #FB                     ; 50Hz
        defb #ED,#92,#05
        defb #ED,#91,#15,0          ; sprites off
        defb #ED,#91,#69,0          ; layer 2 off
        defb #ED,#91,#6B,0          ; tilemap off
        ld a,#06
        ld bc,#243B
        out (c),a
        inc b
        in a,(c)
        or 8                        ; allow Multiface NMI
        defb #ED,#92,#06
        defb #ED,#91,#C0,8          ; stackless NMI
        defb #ED,#91,#D8,1          ; trap +3 FDC ports
        defb #ED,#91,#07,0          ; 3.5MHz
        im 0
        xor a
        ld i,a
        jp 0                        ; start the +3: choose "Loader"
varsbuf: equ $
hbuf:    equ varsbuf+512
relend:
handler: incbin "handler.bin"
hend:
