; Dot entry point: HL points to arguments. Keep NextZXOS's original stack.
.module crt0
.globl _program, _command_line, _exit_status, _errtext
.area _HEADER (ABS)
.org 0x2000
    ld (_command_line),hl
    push ix
    push iy
    call _program
    pop iy
    pop ix
    ld a,(_exit_status)
    or a
    ret z
    ld hl,#_errtext
    xor a
    scf
    ret
