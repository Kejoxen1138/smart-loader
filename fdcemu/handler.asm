; uPD765 emulator, runs from Multiface ROM (0000) with workspace in MF RAM (2000)
ROMPAGE equ 24
dstore  equ #2035
v_iy    equ #2037
polls   equ #2039
sides   equ #213B       ; set by installer
xmode   equ #2140       ; 0=read 1=write 2=format 3=scan
rtrk    equ #2141       ; read track in progress
rcnt    equ #2142
sidx    equ #2143
errs1   equ #2144
errs2   equ #2145
ncopy   equ #2146
wsize   equ #2147       ; 2 bytes
fneed   equ #2149
fgot    equ #214A
scanf   equ #214B       ; bit0 = differs, bit1 = condition failed
trkn    equ #214C       ; image track number (cylinder and head)
fleft   equ #2150       ; bytes the short path may still supply
fstart  equ #2152
faddr   equ #2154
fpage   equ #2156
fsret   equ #2158       ; return address of the status poll
fdret   equ #215A       ; return address of the data read
fdkind  equ #215C       ; 0 = INI, 1 = IN A,(C)
lret    equ #215D
lop     equ #215F
plain_n equ #2160
curside equ #2162       ; 0 = side A, 1 = side B
v_mmu7  equ #2163
noauto  equ #2164       ; 1 once the +3 menu has had its ENTER
ktab    equ #21B0       ; joystick keys, 6 a side: up down left right fire1 fire2
                        ; key number + 1, 0 = not set
under   equ #2170       ; screen bytes beneath the note (54)
s_af    equ #27FE       ; short path stack frame
s_hl    equ #27FA
fbuf    equ #2300       ; CHRN list while formatting
altdsk  equ #2900       ; 256 byte descriptor of the other side
v_sp    equ #2000
v_af    equ #2002
v_bc    equ #2004
v_de    equ #2006
v_hl    equ #2008
v_r     equ #200A
v_sel   equ #200B
v_spd   equ #200C
v_mmu   equ #200D
fphase   equ #200E       ; 0=command 1=execution 2=result
cmdn    equ #200F
cmd     equ #2010       ; 9 bytes
resn    equ #2019
resp    equ #201A
rbuf     equ #201C       ; 7 bytes
cyl     equ #2023
pend    equ #2024
idx     equ #2025       ; read ID rotation
weak    equ #2026
secr    equ #2027
dptr    equ #2028       ; 3 bytes
dleft   equ #202B
dpos    equ #202D
noisy   equ #202F       ; 2 bytes: offset from which data is unstable
st1     equ #2031
st2     equ #2032
ibase   equ #213C       ; first 8K page of the disk in the drive
ext     equ #213D
ntrk    equ #213E
trkoff  equ #2040       ; 84 x 3 bytes      (set by installer)
tib     equ #2200       ; copy of Track-Info block
stack   equ #2800

        org 0
        defs #66
nmi:    ld (v_sp),sp
        ld sp,stack
        push af
        ld a,r
        ld (v_r),a
        push bc
        push hl
        ld bc,#243B
        in a,(c)
        ld (v_sel),a
; ---- short path: polling and reading during a plain sector read ----
        ld a,(fphase)
        dec a
        jp nz,miss
        ld a,#02
        out (c),a
        inc b
        in a,(c)
        dec b
        and #10
        jp z,miss                   ; NMI button
        ld a,#C2
        out (c),a
        inc b
        in l,(c)
        dec b
        inc a
        out (c),a
        inc b
        in h,(c)
        dec b                       ; HL = return address
        ld a,#DA
        out (c),a
        inc b
        in a,(c)
        dec b
        dec a
        jr z,qstat
        dec a
        jp nz,miss
        ld a,(fdret)
        cp l
        jp nz,miss
        ld a,(fdret+1)
        cp h
        jp nz,miss
        ld a,(fdkind)
        or a
        jr nz,qd1
        ld a,(s_hl+1)               ; INI target must be in plain RAM
        cp #41
        jp c,miss
qd1:    ld hl,(fleft)
        ld a,h
        or l
        jp z,miss
        dec hl
        ld (fleft),hl
        ld a,#56
        out (c),a
        inc b
        in a,(c)
        ld (v_mmu),a
        ld a,(fpage)
        defb #ED,#92,#56
        ld hl,(faddr)
        ld b,(hl)
        inc hl
        ld (faddr),hl
        ld a,(v_mmu)
        defb #ED,#92,#56
        xor a
        ld (polls),a
        ld a,(fdkind)
        or a
        jr nz,qina
        ld hl,(s_hl)
        dec hl
        ld (hl),b
        jr qdone
qina:   ld a,b                      ; IN A,(C): value and flags
        or a
        push af
        pop hl
        ld a,(s_af)
        and 1
        or l
        ld l,a
        ld h,b
        ld (s_af),hl
        jr qdone
qstat:  ld a,(fsret)
        cp l
        jr nz,miss
        ld a,(fsret+1)
        cp h
        jr nz,miss
        ld hl,polls
        inc (hl)
        bit 7,(hl)
        jr nz,miss
        ld a,(s_af)
        and 1
        or #A4                      ; flags for IN of #F0
        ld l,a
        ld h,#F0
        ld (s_af),hl
qdone:  defb #ED,#91,#02,0
        ld bc,#243B
        ld a,(v_sel)
        out (c),a
        ld a,(v_r)
        ld b,a
        sub 14
        xor b
        and #7F
        xor b
        ld r,a
        pop hl
        pop bc
        pop af
        ld sp,(v_sp)
        retn
miss:   pop hl
        pop bc
; ---- full path ----
        ld (v_iy),iy
        ld (v_bc),bc
        ld (v_de),de
        ld (v_hl),hl
        pop hl
        ld (v_af),hl
        call sync
        ld a,(fphase)               ; mid-transfer the speed is ours
        or a
        jr nz,fast
        ld a,#07
        call rdreg
        and 3
        ld (v_spd),a
fast:
        defb #ED,#91,#07,3          ; 28MHz while we work
        ld a,#56
        call rdreg
        ld (v_mmu),a
        ld a,#02
        call rdreg
        bit 4,a
        jp z,button                 ; not an I/O trap: NMI button
        ld a,#DA
        call rdreg
        cp 1
        jr z,rstat
        cp 2
        jr z,rdata
        cp 3
        jp nz,done
        ld a,#D9
        call rdreg
        call wdata
        jp done
rstat:  ld a,(fphase)
        ld b,#80
        or a
        jr z,give
        ld b,#F0
        dec a
        jr nz,notex
        ld a,(xmode)
        or a
        jr z,isrd
        ld b,#B0                    ; CPU -> controller
isrd:   ld hl,polls                 ; polled but never served = overrun
        inc (hl)
        bit 7,(hl)
        jr z,give
        ld a,#10
        ld (st1),a
        ld a,(st2)
        and #40
        ld (st2),a
        call fin1
        ld b,#D0
        jr give
notex:
        ld b,#D0
give:   ld a,b
        call patch
        ld a,(lop)
        cp #78
        jr nz,done
        ld hl,(lret)
        ld (fsret),hl
        jr done
rdata:  ld a,(fphase)
        cp 1
        jr z,rexec
        cp 2
        ld a,#FF
        jr nz,rd2
        ld hl,(resp)
        ld a,(hl)
        inc hl
        ld (resp),hl
        ld hl,resn
        dec (hl)
        jr nz,rd2
        ld hl,fphase
        ld (hl),0
rd2:    call patch
        jr done
rexec:  ld a,(xmode)
        or a
        ld a,#FF
        jr nz,rd2
        xor a
        ld (polls),a
        call nextbyte
        call patch
        ld a,(lop)
        ld b,0
        cp #A2
        jr z,learn
        inc b
        cp #78
        jr nz,done
learn:  ld a,b
        ld (fdkind),a
        ld hl,(lret)
        ld (fdret),hl
done:   ld a,(noauto)
        or a
        call z,autokey
        defb #ED,#91,#02,0          ; clear trap
exit:   call arm
        ld a,(fphase)               ; stay at 28MHz until the command ends
        or a
        ld a,3
        jr nz,spd
        ld a,(v_spd)
spd:    defb #ED,#92,#07
        ld bc,#243B
        ld a,(v_sel)
        out (c),a
        ld a,(v_r)                  ; hide our effect on R
        ld b,a
        sub 21
        xor b
        and #7F
        xor b
        ld r,a
        ld iy,(v_iy)
        ld bc,(v_bc)
        ld de,(v_de)
        ld hl,(v_af)
        push hl
        ld hl,(v_hl)
        pop af
        ld sp,(v_sp)
        retn                        ; also pages the Multiface out

; NMI button: options panel, or with D held swap sides and say which one is
; now in the drive
button: ld bc,#FDFE                 ; D held down?
        in a,(c)
        bit 2,a
        jr nz,menu
        call swapd
        call note
        call letgo
        jp exit

; ---- options panel ----
; The screen is kept in page 24 and the characters come from page 31: both
; hold the installer's copy of the +3 ROM, which is finished with.
menu:   ld a,#57
        call rdreg
        ld (v_mmu7),a
        ld a,#69
        call rdreg
        bit 6,a                     ; shadow screen on display?
        ld a,10
        jr z,mn1
        ld a,14
mn1:    defb #ED,#92,#56
        defb #ED,#91,#57,ROMPAGE
        ld hl,#C000
        ld de,#E000
        ld bc,6912
        ldir
        defb #ED,#91,#57,ROMPAGE+7
        ld hl,#C082                 ; row 4, column 2
        ld de,panel
        ld b,16
mn2:    push bc
        push hl
        call text
        pop hl
        call nxrow
        pop bc
        djnz mn2
        ld hl,#D882                 ; attributes
        ld c,16
mn3:    ld b,28
mn4:    ld (hl),#47
        inc l
        djnz mn4
        ld de,4
        add hl,de
        dec c
        jr nz,mn3
        call letgo
mshow:  ld hl,#C0F3                 ; column 19: disk
        ld de,tside
        ld a,(curside)
        call item
        ld hl,#C813                 ; speed
        ld de,tspeed
        ld a,(v_spd)
        call item
        call joy1
        ld hl,#C833
        ld de,tjoy
        call item
        call joy2
        ld hl,#C853
        ld de,tjoy
        call item
        ld hl,#C8C7
        ld iy,ktab
        call keys
        ld hl,#C8E7
        call keys
mkey:   ld bc,#BFFE                 ; ENTER, L, K
        in a,(c)
        rrca
        jr nc,mout
        rrca
        jp nc,mleft
        rrca
        jp nc,mkeys
        ld b,#FD                    ; S, D
        in a,(c)
        bit 1,a
        jr z,mspd
        bit 2,a
        jr z,mdisk
        ld b,#FB                    ; Q, R
        in a,(c)
        bit 0,a
        jp z,mquit
        bit 3,a
        jp z,mright
        ld b,#7F                    ; SPACE
        in a,(c)
        rrca
        jr c,mkey
mout:   call letgo
        defb #ED,#91,#57,ROMPAGE
        ld hl,#E000
        ld de,#C000
        ld bc,6912
        ldir
        ld a,(v_mmu7)
        defb #ED,#92,#57
        ld a,(v_mmu)
        defb #ED,#92,#56
        jp exit
mdisk:  call swapd
        jp mnext
mspd:   ld a,(v_spd)
        inc a
        and 3
        ld (v_spd),a
        jp mnext
; The +3 checks its drives (03, 04) just before its menu: leave ENTER waiting
; there, as if typed, so that it goes straight to Loader. Once only.
autokey: ld a,(cmd)
        and #1F
        ret z
        cp 3
        ret z
        cp 4
        jr nz,ak1
        ld a,13
        ld (#5C08),a                ; LAST K
        ld hl,#5C3B
        set 5,(hl)                  ; FLAGS: new key
        ret
ak1:    ld a,1
        ld (noauto),a
        ret
; quit: a hard reset reloads NextZXOS from the SD card
mquit:  call letgo
        ld de,tquit
        call ask
        call getkey
        cp #2D                      ; Y
        jp nz,mkend
        defb #ED,#91,#02,2
        jr $
; define the keys for one joystick
mkeys:  call letgo
        ld de,twhich
        call ask
mk1:    call getkey
        dec a
        cp #30                      ; ENTER: changed my mind
        jp z,mkend
        cp #31                      ; L
        ld c,0
        jr z,mk2
        cp #13                      ; R
        jr nz,mk1
        ld c,1
mk2:    push bc
        ld iy,ktab
        ld de,6
        dec c
        jr nz,mk3
        add iy,de
mk3:    ld de,task
        ld b,6
mk4:    push bc
        call ask                    ; leaves DE at the next question
        push de
        call getkey
        ld (iy+0),a
        inc iy
        pop de
        pop bc
        djnz mk4
        ld bc,-6
        add iy,bc
        pop bc
        push bc
        defb #ED,#91,#28,#80        ; hardware joystick key map
        ld a,c
        add a,a
        add a,a
        add a,a
        add a,a
        defb #ED,#92,#29
        ld a,(iy+3)                 ; right, left, down, up, fire 1, fire 2
        call setkey
        ld a,(iy+2)
        call setkey
        ld a,(iy+1)
        call setkey
        ld a,(iy+0)
        call setkey
        ld a,(iy+4)
        call setkey
        ld a,(iy+5)
        call setkey
        ld b,6                      ; other pad buttons: no key
mk5:    ld a,8
        call setkey
        djnz mk5
        pop de                      ; and turn that joystick to Keys
        ld a,5
        call rdreg
        dec e
        jr z,mk6
        or #C8
        jr mk7
mk6:    or #32
mk7:    defb #ED,#92,#05
mkend:  ld de,task0
        call ask
        jp mnext
setkey: dec a
        defb #ED,#92,#2B
        ret
ask:    ld hl,#C862
        jp text
; wait for a new key: A = row * 8 + bit + 1
getkey: ld bc,#FEFE
        ld d,0
gk1:    in a,(c)
        cpl
        and #1F
        jr nz,gk2
        ld a,d
        add a,8
        ld d,a
        rlc b
        jr c,gk1
        jr getkey
gk2:    inc d
        rrca
        jr nc,gk2
        push de
        call letgo
        pop af
        ret
; show six keys from IY at screen HL
keys:   ld b,6
ks1:    push bc
        push hl
        ld a,(iy+0)
        inc iy
        ld e,a
        ld d,0
        ld hl,tkeys
        add hl,de
        ld a,(hl)
        ld de,tspec
        cp 5
        jr nc,ks2
        pop hl
        push hl
        call item
        jr ks3
ks2:    pop hl
        push hl
        call char
        ld de,tspec+20              ; two spaces
        call text
ks3:    pop hl
        ld de,4
        add hl,de
        pop bc
        djnz ks1
        ret
mleft:  call joy1
        inc a
        ld e,a                      ; mode bits 1,0 -> 7,6 and bit 2 -> 3
        rrca
        rrca
        and #C0
        ld d,a
        ld a,e
        add a,a
        and #08
        or d
        ld d,a
        ld e,#37
        jr mjoy
mright: call joy2
        inc a
        ld e,a                      ; mode bits 1,0 -> 5,4 and bit 2 -> 1
        add a,a
        add a,a
        add a,a
        add a,a
        and #30
        ld d,a
        ld a,e
        rrca
        and #02
        or d
        ld d,a
        ld e,#CD
mjoy:   ld a,5
        call rdreg
        and e
        or d
        defb #ED,#92,#05
mnext:  call letgo
        jp mshow
joy1:   ld a,5
        call rdreg
        ld e,a
        rlca
        rlca
        and 3
        ld d,a
        ld a,e
        rrca
        and 4
        or d
        ret
joy2:   ld a,5
        call rdreg
        ld e,a
        rrca
        rrca
        rrca
        rrca
        and 3
        ld d,a
        ld a,e
        add a,a
        and 4
        or d
        ret
; print string A of the list at DE
item:   or a
        jr z,text
        ld b,a
it1:    ld a,(de)
        inc de
        or a
        jr nz,it1
        djnz it1
; print the string at DE to screen HL, leaving DE after it
text:   ld a,(de)
        inc de
        or a
        ret z
        push de
        call char
        pop de
        jr text
char:   push hl
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,#FC00
        add hl,de                   ; character set in slot 7
        ex de,hl
        pop hl
        push hl
        ld b,8
tx1:    ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz tx1
        pop hl
        inc l
        ret
; next character row
nxrow:   ld a,l
        add a,32
        ld l,a
        ret nc
        ld a,h
        add a,8
        ld h,a
        ret
; wait until every key is up, steadily
letgo:  ld de,#3000              ; about 25ms
lg1:    xor a
        in a,(#FE)
        cpl
        and #1F
        jr nz,letgo
        dec de
        ld a,d
        or e
        jr nz,lg1
        ret
panel:  defb "                            ",0
        defb "  OPTIONS                   ",0
        defb "                            ",0
        defb "  D  Disk side              ",0
        defb "  S  Speed                  ",0
        defb "  L  Left joy               ",0
        defb "  R  Right joy              ",0
task0:  defb "  K  Set joystick keys      ",0
        defb "                            ",0
        defb "     Up  Dn  Lt  Rt  F1  F2 ",0
        defb "  L                         ",0
        defb "  R                         ",0
        defb "                            ",0
        defb "  ENTER  Back to the game   ",0
        defb "  Q      Quit to NextZXOS   ",0
        defb "                            ",0
tquit:  defb "  Quit? Y or N              ",0
twhich: defb "  Which joystick? L or R    ",0
task:   defb "  Press a key for UP        ",0
        defb "  Press a key for DOWN      ",0
        defb "  Press a key for LEFT      ",0
        defb "  Press a key for RIGHT     ",0
        defb "  Press a key for FIRE 1    ",0
        defb "  Press a key for FIRE 2    ",0
; keys in the order of the keyboard rows; 0-4 are the names below
tkeys:  defb 0
        defb 1,"ZXCV",0,0,0,"ASDFG",0,0,0,"QWERT",0,0,0,"12345",0,0,0
        defb "09876",0,0,0,"POIUY",0,0,0,2,"LKJH",0,0,0,3,4,"MNB"
tspec:  defb "-  ",0,"Cap",0,"Ent",0,"Spc",0,"Sym",0
        defb "  ",0
tside:  defb "A",0,"B",0
tspeed: defb "3.5MHz",0,"7MHz  ",0,"14MHz ",0,"28MHz ",0
tjoy:   defb "Sinclair 2",0,"Kempston 1",0,"Cursor    ",0,"Sinclair 1",0
        defb "Kempston 2",0,"MD pad 1  ",0,"MD pad 2  ",0,"Keys      ",0
swapd:  ld a,(altdsk+#FE)           ; no second disk?
        or a
        ret z
        ld hl,#2040
        ld de,altdsk
        ld b,0
swap:   ld c,(hl)
        ld a,(de)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz swap
        xor a
        ld (cmdn),a
        ld (idx),a
        ld (fphase),a               ; only a real swap aborts a command
        ld hl,curside
        ld a,(hl)
        xor 1
        ld (hl),a
        ret

; show "SIDE x" mid screen for about a second, then put the screen back
note:   ld a,#69
        call rdreg
        bit 6,a                     ; shadow screen on display?
        ld a,10                     ; bank 5
        jr z,nt1
        ld a,14                     ; bank 7
nt1:    defb #ED,#92,#56
        ld hl,#C86D                 ; row 11, column 13
        ld de,under
        ld b,8
nt2:    push bc
        push hl
        ld bc,6
        ldir
        pop hl
        pop bc
        inc h
        djnz nt2
        ld hl,#D96D                 ; attributes
        ld bc,6
        ldir
        ld hl,font                  ; "SIDE " then A or B
        ld de,#C86D
        ld b,5
nt3:    call glyph
        djnz nt3
        ld a,(curside)
        or a
        jr z,nt4
        ld hl,font+48
nt4:    call glyph
        ld hl,#D96D
        ld b,6
nt5:    ld (hl),#47                 ; bright white on black
        inc hl
        djnz nt5
        ld d,16
nt6:    ld bc,0
nt7:    dec bc
        ld a,b
        or c
        jr nz,nt7
        dec d
        jr nz,nt6
        ld hl,under
        ld de,#C86D
        ld b,8
nt8:    push bc
        push de
        ld bc,6
        ldir
        pop de
        pop bc
        inc d
        djnz nt8
        ld de,#D96D
        ld bc,6
        ldir
        ld a,(v_mmu)
        defb #ED,#92,#56
        ret
; draw the 8 byte glyph at HL to screen DE; move both on
glyph:  push de
        ld c,8
gl1:    ld a,(hl)
        ld (de),a
        inc hl
        inc d
        dec c
        jr nz,gl1
        pop de
        inc de
        ret
font:   defb #00,#3C,#40,#3C,#02,#42,#3C,#00     ; S
        defb #00,#3E,#08,#08,#08,#08,#3E,#00     ; I
        defb #00,#78,#44,#42,#42,#44,#78,#00     ; D
        defb #00,#7E,#40,#7C,#40,#40,#7E,#00     ; E
        defb #00,#00,#00,#00,#00,#00,#00,#00     ; space
        defb #00,#3C,#42,#42,#7E,#42,#42,#00     ; A
        defb #00,#7C,#42,#7C,#42,#42,#7C,#00     ; B

; account for bytes supplied by the short path
sync:   ld hl,(fstart)
        ld de,(fleft)
        or a
        sbc hl,de
        ld de,0
        ld (fstart),de
        ld (fleft),de
        ret z
        ex de,hl                    ; DE = bytes used
        ld hl,(dpos)
        add hl,de
        ld (dpos),hl
        ld hl,(dleft)
        or a
        sbc hl,de
        ld (dleft),hl
        ld hl,(dptr)
        add hl,de
        ld (dptr),hl
        ret nc
        ld hl,dptr+2
        inc (hl)
        ret
; prepare the short path for the next bytes, if the sector is a plain one
arm:    ld a,(fphase)
        dec a
        jr nz,disarm
        ld a,(xmode)
        or a
        jr nz,disarm
        ld hl,(noisy)               ; plain data ends at the lower of
        ld de,(dstore)              ; "unstable from" and "stored up to"
        or a
        sbc hl,de
        add hl,de
        jr nc,arm0
        ex de,hl
arm0:   ld hl,(dpos)
        ex de,hl
        or a
        sbc hl,de                   ; HL = plain bytes remaining
        jr c,disarm
        jr z,disarm
        ld (plain_n),hl
        ld hl,(dptr)
        ld a,h
        rlca
        rlca
        rlca
        and 7
        ld b,a
        ld a,(dptr+2)
        add a,a
        add a,a
        add a,a
        or b
        ld b,a
        ld a,(ibase)
        add a,b
        ld (fpage),a
        ld a,h
        and #1F
        or #C0
        ld h,a
        ld (faddr),hl
        ex de,hl
        ld hl,#E000
        or a
        sbc hl,de                   ; HL = room left in this page
        ld de,(dleft)
        dec de                      ; last byte goes the long way
        push hl
        or a
        sbc hl,de
        pop hl
        jr c,arm1
        ex de,hl
arm1:   ld de,(plain_n)
        push hl
        or a
        sbc hl,de
        pop hl
        jr c,arm2
        ex de,hl
arm2:   ld (fleft),hl
        ld (fstart),hl
        ret
disarm: ld hl,0
        ld (fsret),hl
        ld (fdret),hl
        ld (fleft),hl
        ld (fstart),hl
        ret

rdreg:  ld bc,#243B
        out (c),a
        inc b
        in a,(c)
        ret

; give A to whichever IN instruction was trapped
patch:  ld e,a
        xor a
        ld (lop),a
        ld a,#C2
        call rdreg
        ld l,a
        ld a,#C3
        call rdreg
        ld h,a                      ; HL = return address
        push hl
        dec hl
        call codeb
        ld d,a                      ; second opcode byte
        dec hl
        call codeb
        pop hl
        cp #ED
        jr z,isED
        cp #DB                      ; IN A,(n)
        jp z,setA
        call codeb                  ; INIR/INDR still repeating
        cp #ED
        ret nz
        inc hl
        call codeb
        ld d,a
isED:   ld (lret),hl
        ld a,d
        ld (lop),a
        and #E7
        cp #A2                      ; INI IND INIR INDR
        jr z,block
        ld a,d
        and #C7
        cp #40                      ; IN r,(C)
        ret nz
        ld a,e                      ; set S,Z,P; H=N=0; keep C
        or a
        push af
        pop bc
        ld a,(v_af)
        and 1
        or c
        ld (v_af),a
        ld a,d
        rrca
        rrca
        rrca
        and 7
        cp 6
        ret z
        cp 7
        jr z,setA
        ld hl,regtab
        add a,l
        ld l,a
        ld a,(hl)
        ld l,a
        ld h,#20
        ld (hl),e
        ret
setA:   ld a,e
        ld (v_af+1),a
        ret
block:  ld hl,(v_hl)
        bit 3,d
        jr nz,down
        dec hl
        jr store
down:   inc hl
store:  ld a,h
        cp #40
        jr c,lowst
        ld (hl),e
        ret
lowst:  ld a,#8E                    ; only all-RAM modes are writable
        call rdreg
        bit 2,a
        ret z
        call maplow
        ld (hl),e
        jr unmap
; A = byte the Z80 sees at HL (the Multiface hides 0000-3FFF)
codeb:  ld a,h
        cp #40
        jr nc,direct
        push hl
        push bc
        call maplow
        ld b,(hl)
        call unmap
        ld a,b
        pop bc
        pop hl
        ret
direct: ld a,(hl)
        ret
; map whatever is behind low address HL at C000, adjust HL
maplow: ld a,#8E
        call rdreg
        bit 2,a
        jr z,isrom
        and 3                       ; all-RAM: bank 0 or 4 at the bottom
        ld a,0
        jr z,half
        ld a,8
        jr half
isrom:  and 3
        add a,a
        add a,ROMPAGE
half:   bit 5,h
        jr z,map1
        inc a
map1:   defb #ED,#92,#56
        ld a,h
        and #1F
        or #C0
        ld h,a
        ret
unmap:  ld a,(v_mmu)
        defb #ED,#92,#56
        ret
regtab: defb 5,4,7,6,9,8            ; low bytes of B C D E H L

; A = byte at image offset C:HL
peek:   push hl
        push bc
        ld a,h
        rlca
        rlca
        rlca
        and 7
        ld b,a
        ld a,c
        add a,a
        add a,a
        add a,a
        or b
        ld b,a
        ld a,(ibase)
        add a,b
        defb #ED,#92,#56
        ld a,h
        and #1F
        or #C0
        ld h,a
        ld b,(hl)
        ld a,(v_mmu)
        defb #ED,#92,#56
        ld a,b
        pop bc
        pop hl
        ret

; command bytes
wdata:  ld e,a
        ld a,(fphase)
        or a
        jr z,cmdbyte
        dec a
        jp z,execw
        ret
cmdbyte:
        ld a,(cmdn)
        ld c,a
        ld b,0
        ld hl,cmd
        add hl,bc
        ld (hl),e
        inc a
        ld (cmdn),a
        ld b,a
        ld a,(cmd)
        and #1F
        ld e,a
        ld d,0
        ld hl,lens
        add hl,de
        ld a,b
        cp (hl)
        ret c
        xor a
        ld (cmdn),a
        ld a,e
        cp 3
        ret z                       ; specify
        cp 4
        jr z,drvst
        cp 7
        jr z,recal
        cp 8
        jp z,sint
        cp 15
        jr z,seek
        ld hl,xmode
        ld (hl),0
        inc hl
        ld (hl),0                   ; rtrk
        cp 2
        jp z,rdtrk
        cp 6
        jp z,read
        cp 12
        jp z,read
        cp 10
        jp z,readid
        cp 5
        jp z,write
        cp 9
        jp z,write
        cp 13
        jp z,format
        cp #11
        jp z,scan
        cp #19
        jp z,scan
        cp #1D
        jp z,scan
invalid:ld a,#80
res1:   ld (rbuf),a
        ld a,1
        jr result
lens:   defb 1,1,9,3,2,9,9,2,1,9,2,1,9,6,1,3
        defb 1,9,1,1,1,1,1,1,1,9,1,1,1,9,1,1
drvst:  ld a,(cyl)
        or a
        ld a,#20
        jr nz,res1
        ld a,#30
        jr res1
recal:  xor a
        jr moved
seek:   ld a,(cmd+2)
moved:  ld (cyl),a
        ld a,1
        ld (pend),a
        ret
sint:   ld hl,pend
        ld a,(hl)
        or a
        jr z,invalid
        ld (hl),0
        ld a,#20
        ld (rbuf),a
        ld a,(cyl)
        ld (rbuf+1),a
        ld a,2
result: ld (resn),a
        ld hl,rbuf
        ld (resp),hl
        ld a,2
        ld (fphase),a
        ret
; seven byte result: A=ST0, ST1/ST2 from variables, C H R N from HL
res7:   call head
        ld de,rbuf
        ld (de),a
        inc de
        ld a,(st1)
        ld (de),a
        inc de
        ld a,(st2)
        ld (de),a
        inc de
        ld bc,4
        ldir
        ld a,7
        jr result
; ST0 also says which head the command was for: +3DOS checks it on side 1
head:   ld b,a
        ld a,(cmd+1)
        and 4
        or b
        ret
wprot:  ld a,2
        ld (st1),a
        xor a
        ld (st2),a
        ld a,#40
        ld hl,cmd+2
        jr res7

; copy Track-Info for current cylinder to tib. Carry = unformatted
loadtib:ld a,(sides)
        cp 2
        ld a,(cyl)
        jr nz,onesd
        cp 64
        ccf
        ret c
        add a,a
        ld b,a
        ld a,(cmd+1)
        rrca
        rrca
        and 1
        or b
onesd:  ld (trkn),a
        ld hl,ntrk
        cp (hl)
        ccf
        ret c
        call trkbase
        ld a,c
        or h
        or l
        scf
        ret z
        ld de,tib
tloop:     call peek
        ld (de),a
        inc hl
        ld a,h
        or l
        jr nz,tloop2
        inc c
tloop2:    inc de
        ld a,d
        cp (tib/256)+1
        jr nz,tloop
        or a
        ret
trkbase:ld a,(trkn)
        ld e,a
        ld d,0
        ld hl,trkoff
        add hl,de
        add hl,de
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld c,(hl)
        ex de,hl
        ret
notrk:  ld a,1
        jr fail
nosec:  ld a,4
fail:   ld (st1),a
        xor a
        ld (st2),a
        ld a,#40
        ld hl,cmd+2
        jp res7

readid: call loadtib
        jr c,notrk
        ld a,(idx)
        ld hl,tib+21
        cp (hl)
        jr c,rid1
        xor a
rid1:   ld c,a
        inc a
        ld (idx),a
        ld a,c
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,tib+24
        add hl,de
        xor a
        ld (st1),a
        ld (st2),a
        jp res7

read:   call loadtib
        jr c,notrk
        ld a,(cmd+4)
        ld (secr),a
; find sector secr and start its transfer
start:  ld a,(tib+21)
        or a
        jr z,nosec
        ld b,a
        ld iy,tib+24
        call trkbase
        inc h                       ; skip 256 byte header
        jr nz,find
        inc c
find:   ld a,(cmd+2)
        cp (iy+0)
        jr nz,nxt
        ld a,(secr)
        cp (iy+2)
        jr nz,nxt
        ld a,(cmd+5)
        cp (iy+3)
        jr nz,nxt
        ld a,(sides)
        cp 2
        jr nz,found
        ld a,(cmd+3)
        cp (iy+1)
        jr z,found
nxt:    call stored
        add hl,de
        jr nc,nx2
        inc c
nx2:    ld de,8
        add iy,de
        djnz find
        jp nosec
; DE = bytes this sector occupies in the image
stored: ld a,(ext)
        or a
        jr z,std
        ld e,(iy+6)
        ld d,(iy+7)
        ret
std:    ld a,(tib+20)
size:   and 7
        ld de,128
        ret z
sz:     sla e
        rl d
        dec a
        jr nz,sz
        ret
found:  ld a,(xmode)
        cp 1
        jp z,wfound
        ld a,(iy+4)
        and #20
        ld (st1),a
        ld a,(iy+5)
        and #20
        ld (st2),a
        ld a,(iy+5)                 ; deleted mark vs. command type
        and #40
        ld b,a
        ld a,(cmd)
        and #1F
        cp 12
        ld a,b
        jr nz,cm1
        xor #40
cm1:    or a
        jr z,cm2
        ld a,(cmd)                  ; SK set: skip it
        and #20
        jp nz,advance
        ld a,(st2)
        or #40
        ld (st2),a
cm2:    push hl
        push bc
        ld a,(cmd+5)
        call size                   ; DE = nominal size
        ld h,d
        ld l,e
        ld (dleft),de
        ld a,#FF
        ld (noisy+1),a
        ld (noisy),a
        ld (dstore),a
        ld (dstore+1),a
        ld hl,weak
        inc (hl)
        call stored                 ; DE = stored length
        ld hl,(dleft)
        or a
        sbc hl,de
        jr z,plain
        jr c,copies
        ld (dstore),de              ; short sector: pad to full size
plain:  pop bc
        pop hl
        ld a,(st2)
        and #20
        jr z,go
        ld a,(cmd+5)
        cp 6                        ; 8K sectors hold real data
        jr nc,go
        push hl
        ld hl,(dleft)
        srl h
        rr l
        ld a,(cmd+5)
        cp 2
        jr nz,nz336
        ld hl,336                   ; 512 byte weak sector: stable up to here
nz336: ld (noisy),hl
        pop hl
        jr go
copies: ld hl,(dleft)               ; several copies stored: rotate
        ld b,0
cn:     ld a,d
        or e
        jr z,cdone
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        jr c,cdone
        inc b
        jr cn
cdone:  ld a,(weak)
md:     sub b
        jr nc,md
        add a,b
        ld e,a                      ; copy number
        ld a,e
        pop bc
        pop hl
        or a
        jr z,go
        ld de,(dleft)
adc1:   add hl,de
        jr nc,ad2
        inc c
ad2:    dec a
        jr nz,adc1
go:     xor a
        ld (polls),a
        ld (scanf),a
        ld (dptr),hl
        ld a,c
        ld (dptr+2),a
        ld hl,0
        ld (dpos),hl
        ld a,1
        ld (fphase),a
        ret

nextbyte:
        ld hl,(dpos)
        ld bc,(dstore)
        or a
        sbc hl,bc
        ld e,0
        jr nc,nb1
        ld hl,(dptr)
        ld a,(dptr+2)
        ld c,a
        call peek
        ld e,a
        inc hl
        ld (dptr),hl
        ld a,h
        or l
        jr nz,nb1
        ld hl,dptr+2
        inc (hl)
nb1:    ld hl,(dpos)
        ld bc,(noisy)
        or a
        sbc hl,bc
        jr c,nb2
        ld a,(weak)
        add a,l
        rrca
        xor e
        ld e,a
nb2:    ld hl,(dpos)
        inc hl
        ld (dpos),hl
        ld hl,(dleft)
        dec hl
        ld (dleft),hl
        ld a,h
        or l
        jr nz,nb3
        push de
        call endsec
        pop de
nb3:    ld a,e
        ret
endsec: ld a,(rtrk)
        or a
        jp nz,rtadv
        ld a,(st2)
        or a
        jr nz,finish                ; CRC error or control mark
advance:ld a,(secr)
        ld hl,cmd+6
        cp (hl)
        jr z,eoc
        inc a
        ld (secr),a
        jp start
eoc:    ld a,#80
        ld (st1),a
finish: ld a,(st1)
        or a
        jr nz,fin1
        ld a,#80
        ld (st1),a
fin1:   ld hl,cmd+2
        ld de,rbuf+3
        ld bc,4
        ldir
        ld a,(secr)
        ld (rbuf+5),a
        ld a,#40
        call head
        ld (rbuf),a
        ld a,(st1)
        ld (rbuf+1),a
        ld a,(st2)
        ld (rbuf+2),a
        ld a,7
        jp result

; ---- writing: changes live in the RAM copy of the image ----
write:  ld a,1
        ld (xmode),a
        jp read
scan:   ld a,3
        ld (xmode),a
        jp read
; A = byte to store at image offset C:HL (preserves BC, HL)
poke:   push hl
        push bc
        ld e,a
        ld a,h
        rlca
        rlca
        rlca
        and 7
        ld b,a
        ld a,c
        add a,a
        add a,a
        add a,a
        or b
        ld b,a
        ld a,(ibase)
        add a,b
        defb #ED,#92,#56
        ld a,h
        and #1F
        or #C0
        ld h,a
        ld (hl),e
        ld a,(v_mmu)
        defb #ED,#92,#56
        ld a,e
        pop bc
        pop hl
        ret
; sector IY found, data at C:HL
wfound: push hl
        push bc
        ld (iy+4),0                 ; rewriting clears errors
        ld a,(cmd)
        and #1F
        cp 9
        ld a,0
        jr nz,wf1
        ld a,#40                    ; write deleted data
wf1:    ld (iy+5),a
        call trkbase
        push iy
        pop de
        ld d,0                      ; E = offset of entry in Track-Info
        ld a,e
        add a,4
        ld e,a
        add hl,de
        jr nc,wf2
        inc c
wf2:    ld a,(iy+4)
        call poke
        inc hl
        ld a,(iy+5)
        call poke
        pop bc
        pop hl
        ld (dptr),hl
        ld a,c
        ld (dptr+2),a
        ld a,(cmd+5)
        call size
        ld (dleft),de
        ld (wsize),de
        ld a,#FF
        ld (dstore),a
        ld (dstore+1),a
        ld a,1
        ld (ncopy),a
        call stored                 ; DE = bytes in the image
        ld hl,(wsize)
        or a
        sbc hl,de
        jr z,wgo
        jr c,wmany
        ld (dstore),de              ; short sector: drop the excess
        jr wgo
wmany:  ld hl,(wsize)               ; weak copies: write them all
        ld b,0
wm1:    ld a,d
        or e
        jr z,wm2
        ex de,hl
        or a
        sbc hl,de
        ex de,hl
        jr c,wm2
        inc b
        jr wm1
wm2:    ld a,b
        ld (ncopy),a
wgo:    xor a
        ld (polls),a
        ld (st1),a
        ld (st2),a
        ld l,a
        ld h,a
        ld (dpos),hl
        inc a
        ld (fphase),a
        ret

; byte E from the CPU during execution
execw:  xor a
        ld (polls),a
        ld a,(xmode)
        cp 1
        jr z,wbyte
        cp 2
        jp z,fbyte
        cp 3
        jp z,sbyte
        ret
wbyte:  ld hl,(dpos)
        ld bc,(dstore)
        or a
        sbc hl,bc
        jr nc,wskip
        ld hl,(dptr)
        ld a,(dptr+2)
        ld c,a
        ld a,(ncopy)
        ld b,a
wc:     ld a,e
        call poke
        ld a,e
        push de
        ld de,(wsize)
        add hl,de
        pop de
        jr nc,wc2
        inc c
wc2:    djnz wc
wskip:  call step
        ret nz
        jp advance
; move on one byte; Z when the sector is complete
step:   ld hl,dptr
        inc (hl)
        jr nz,st_a
        inc hl
        inc (hl)
        jr nz,st_a
        inc hl
        inc (hl)
st_a:   ld hl,(dpos)
        inc hl
        ld (dpos),hl
        ld hl,(dleft)
        dec hl
        ld (dleft),hl
        ld a,h
        or l
        ret

; ---- scan: compare the disk with bytes from the CPU ----
sbyte:  push de
        ld d,0
        ld hl,(dpos)
        ld bc,(dstore)
        or a
        sbc hl,bc
        jr nc,sb1
        ld hl,(dptr)
        ld a,(dptr+2)
        ld c,a
        call peek
        ld d,a
sb1:    ld a,d
        pop hl                      ; L = CPU byte
        ld e,l
        cp #FF
        jr z,sbok
        ld b,a                      ; B = disk byte
        ld a,e
        cp #FF
        jr z,sbok
        ld a,b
        cp e
        jr z,sbok
        ld hl,scanf
        set 0,(hl)
        ld a,(cmd)
        and #1F
        cp #11
        jr z,sbno
        cp #19
        ld a,b
        jr nz,sbhi
        cp e                        ; low or equal
        jr c,sbok
        jr sbno
sbhi:   cp e                        ; high or equal
        jr nc,sbok
sbno:   ld hl,scanf
        set 1,(hl)
sbok:   call step
        ret nz
        ld a,(scanf)
        bit 1,a
        jr nz,smiss
        bit 0,a
        ld a,0
        jr nz,shit
        ld a,8                      ; equal hit
shit:   ld hl,st2
        or (hl)
        ld (hl),a
        xor a
        ld (st1),a
        jr sres
smiss:  ld a,(cmd+8)                ; STP
        ld hl,secr
        add a,(hl)
        ld hl,cmd+6
        cp (hl)
        jr z,snext
        jr nc,sfail
snext:  ld (secr),a
        jp start
sfail:  ld a,4                      ; scan not satisfied
        ld (st2),a
        ld a,#80
        ld (st1),a
        ld a,#40
        jr sres2
sres:   xor a
sres2:  ld b,a
        ld a,(secr)
        ld (cmd+4),a
        ld a,b
        ld hl,cmd+2
        jp res7

; ---- read track: sectors in the order they lie on the disk ----
rdtrk:  call loadtib
        jp c,notrk
        ld a,1
        ld (rtrk),a
        xor a
        ld (sidx),a
        ld (errs1),a
        ld (errs2),a
        ld a,(cmd+4)
        ld (secr),a
        ld a,(cmd+6)                ; EOT = number of sectors
        ld (rcnt),a
rtnext: ld a,(rcnt)
        or a
        jp z,rtend
        ld a,(sidx)
        ld hl,tib+21
        cp (hl)
        jp nc,rtend
        ld iy,tib+24
        call trkbase
        inc h
        jr nz,rt1
        inc c
rt1:    ld a,(sidx)
        or a
        jr z,rt3
        ld b,a
rt2:    call stored
        add hl,de
        jr nc,rt2a
        inc c
rt2a:   ld de,8
        add iy,de
        djnz rt2
rt3:    ld a,(cmd+2)
        cp (iy+0)
        jr nz,rtnd
        ld a,(secr)
        cp (iy+2)
        jr nz,rtnd
        ld a,(cmd+5)
        cp (iy+3)
        jr z,rt4
rtnd:   ld a,(errs1)
        or 4                        ; ID did not match
        ld (errs1),a
rt4:    ld a,(iy+4)
        and #20
        ld de,errs1
        ex de,hl
        or (hl)
        ld (hl),a
        ex de,hl
        ld a,(iy+5)
        and #60
        ld de,errs2
        ex de,hl
        or (hl)
        ld (hl),a
        ex de,hl
        ld a,(iy+5)
        and #20
        ld (st2),a
        jp cm2
rtadv:  ld hl,sidx
        inc (hl)
        ld hl,secr
        inc (hl)
        ld hl,rcnt
        dec (hl)
        jp rtnext
rtend:  ld a,(errs1)
        or #80
        ld (st1),a
        ld a,(errs2)
        ld (st2),a
        jp fin1

; ---- format: may only reuse the space the track already has ----
format: call loadtib
        jp c,wprot
        ld a,(cmd+3)                ; sectors per track
        or a
        jp z,wprot
        cp 30
        jp nc,wprot
        add a,a
        add a,a
        ld (fneed),a
        xor a
        ld (fgot),a
        ld (polls),a
        ld a,2
        ld (xmode),a
        dec a
        ld (fphase),a
        ret
fbyte:  ld a,(fgot)
        ld l,a
        ld h,fbuf/256
        ld (hl),e
        inc a
        ld (fgot),a
        ld hl,fneed
        cp (hl)
        ret nz
        ld a,(cmd+2)                ; N
        call size
        ld (wsize),de
        ld a,(cmd+3)
        ld b,a
        ld hl,0
        ld c,0
fm1:    add hl,de
        jr nc,fm2
        inc c
fm2:    djnz fm1
        ld a,c
        or a
        jp nz,wprot
        ld (dleft),hl               ; total data bytes
        ld a,(ext)                  ; DE = size of this track's block
        or a
        jr z,fstd
        ld a,(trkn)
        add a,#34
        ld l,a
        ld h,0
        ld c,h
        call peek
        ld d,a
        ld e,0
        jr fchk
fstd:   ld hl,#32
        ld c,0
        call peek
        ld e,a
        inc hl
        call peek
        ld d,a
fchk:   ld hl,(dleft)
        inc h                       ; plus the header
        jp z,wprot
        ex de,hl
        or a
        sbc hl,de
        jp c,wprot                  ; new layout does not fit
        ld a,(cmd+2)
        ld (tib+20),a
        ld a,(cmd+3)
        ld (tib+21),a
        ld b,a
        ld a,(cmd+4)
        ld (tib+22),a
        ld a,(cmd+5)
        ld (tib+23),a
        ld hl,tib+24
        ld de,fbuf
fm3:    ex de,hl
        push bc
        ld bc,4
        ldir                        ; C H R N
        pop bc
        ex de,hl
        ld (hl),0
        inc hl
        ld (hl),0
        inc hl
        push de
        ld de,(wsize)
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        pop de
        djnz fm3
        call trkbase
        ld de,tib
fm4:    ld a,(de)
        push de
        call poke
        pop de
        call inc24
        inc de
        ld a,d
        cp (tib/256)+1
        jr nz,fm4
        ld de,(dleft)
fm5:    ld a,(cmd+5)                ; filler byte
        push de
        call poke
        pop de
        call inc24
        dec de
        ld a,d
        or e
        jr nz,fm5
        xor a
        ld (st1),a
        ld (st2),a
        ld a,(fneed)
        sub 4
        ld l,a
        ld h,fbuf/256
        xor a
        jp res7
inc24:  inc hl
        ld a,h
        or l
        ret nz
        inc c
        ret
