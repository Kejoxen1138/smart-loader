/* NextZXOS calls for the scanner. RST 8 and a byte; HL for pointers in a dot command. Files are read and written at
 * $6000 or in our own 8K, and the windows are mapped again after each call. SPDX-License-Identifier: MIT */
#include "sys.h"
const char *argp, *errmsg;
u8 pages[PAGES], npages, tp, ovl[4], p3, p6, p7, rom_ch;
static u8 io_a, io_b, io_f, io_err; static u16 io_n, io_hl, io_de, io_bc;
extern void take_page(void); extern void rom_out(void); extern void remap(void);
/* A, HL, DE, BC in and out; the call's number is put in place */
static void call8(void) __naked { __asm
    push ix
    ld iy,#0x5c3a
    ld a,(_io_f)
    ld (10$),a
    ld hl,(_io_hl)
    ld de,(_io_de)
    ld bc,(_io_bc)
    ld a,(_io_a)
    rst 0x08
10$: .db 0
    di
    ld (_io_a),a
    ld (_io_bc),bc
    ld a,#0
    rla
    ld (_io_err),a
    call _remap
    pop ix
    ret
__endasm; }
u8 newpage(void) { if (npages >= PAGES) return 0; take_page(); return tp; }
u8 *w1(u8 p) { if (p != p6) { p6 = p; __asm__("ld a,(_p6)\n .db 0xed,0x92,0x56"); } return (u8 *)0xc000; }
u8 *w2(u8 p) { if (p != p7) { p7 = p; __asm__("ld a,(_p7)\n .db 0xed,0x92,0x57"); } return (u8 *)0xe000; }
static void at3(u8 p) { if (p != p3) { p3 = p; __asm__("ld a,(_p3)\n .db 0xed,0x92,0x53"); } }
static void path(const char *p) { io_a = '*'; io_hl = (u16)p; }
u8 f_open(const char *p, u8 m) { path(p); io_bc = (u16)m << 8; io_f = 0x9a; call8(); return io_err ? NOFILE : io_a; }
void f_close(u8 h) { if (h == NOFILE) return; io_a = h; io_f = 0x9b; call8(); }
u8 f_seek(u8 h, u32 at) { io_a = h; io_de = (u16)at; io_bc = (u16)(at >> 16); io_hl = 0; io_f = 0x9f; call8(); return !io_err; }
u16 f_read(u8 h, void *to, u16 n) { io_a = h; io_hl = (u16)to; io_bc = n; io_f = 0x9d; call8(); return io_err ? 0 : io_bc; }
u8 f_write(u8 h, const void *from, u16 n) { io_a = h; io_hl = (u16)from; io_bc = n; io_f = 0x9e; call8(); return !io_err && io_bc == n; }
u16 p_read(u8 h, u8 page, u16 at, u16 n) { at3(page); return f_read(h, (u8 *)0x6000 + at, n); }
u8 p_write(u8 h, u8 page, u16 at, u16 n) { at3(page); return f_write(h, (u8 *)0x6000 + at, n); }
void f_unlink(const char *p) { path(p); io_f = 0xad; call8(); }
u8 f_rename(const char *a, const char *b) { path(a); io_de = (u16)b; io_f = 0xb0; call8(); return !io_err; }
void f_mkdir(const char *p) { path(p); io_f = 0xaa; call8(); }
u8 d_open(const char *p) { path(p); io_bc = 0x1000; io_f = 0xa3; call8(); return io_err ? NOFILE : io_a; }
u8 d_read(u8 h, u8 *e) { io_a = h; io_hl = (u16)e; io_f = 0xa4; call8(); return !io_err && io_a; }
void putch(u8 c) { rom_ch = c; rom_out(); }
u8 stopkey(void) __naked { __asm
    ld a,#0xfe
    in a,(0xfe)
    ld l,a
    ld a,#0x7f
    in a,(0xfe)
    or l
    cpl
    and #1
    ret
__endasm; }
static u8 ov;
void overlay(u8 n) { ov = ovl[n]; __asm__("ld a,(_ov)\n .db 0xed,0x92,0x55"); }
u8 *findlf(u8 *p, u16 n) __naked { p; n; __asm      ; HL, DE; the answer in DE
    ld b,d
    ld c,e
    ld de,#0
    ld a,b
    or c
    ret z
    ld a,#10
    cpir
    ret nz
    dec hl
    ex de,hl
    ret
__endasm; }
