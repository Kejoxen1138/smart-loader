/* SMARTSCN on a Z80 (superzazu/z80, MIT), with NextZXOS's file and page calls and the Next's MMU faked: scan-z80 SMARTSCN CARDFOLDER
 * SPDX-License-Identifier: MIT */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dirent.h>
#include <unistd.h>
#include <sys/stat.h>
#include "../tzxbrowser/tests/z80/z80.h"
static uint8_t pm[224][8192], mm[8], taken[224], sel, dotp[8192], romp[8192]; static z80 z; static FILE *fh[16]; static DIR *dh; static const char *root; static char dp[999], out[1 << 20]; static int no; static long calls[256]; static unsigned long hist[224][65536]; static int prof, low = 0x4000;
static uint8_t rd(void *u, uint16_t a) { return a < 0x2000 ? romp[a] : a < 0x4000 ? dotp[a - 0x2000] : pm[mm[a >> 13]][a & 8191]; }
static void wr(void *u, uint16_t a, uint8_t v) { if (a < 0x2000) { printf("write at %04x from %04x\n", a, z.pc); exit(9); } if (a < 0x4000) dotp[a - 0x2000] = v; else pm[mm[a >> 13]][a & 8191] = v; }
static uint8_t in(z80 *c, uint8_t p) { return p == 0x3b && c->b == 0x25 ? sel >= 0x50 && sel < 0x58 ? mm[sel - 0x50] : 3 : 255; }
static void reg(int r, int v) { if (r >= 0x52 && r < 0x58) { if (v >= 224) { printf("page %d\n", v); exit(9); } mm[r - 0x50] = v; } }
static void po(z80 *c, uint8_t p, uint8_t v) { if (p == 0x3b) { if (c->b == 0x24) sel = v; else reg(sel, v); } }
static void path(char *b, int a) { char t[600]; int i = 0; while ((t[i] = rd(0, a + i))) i++; sprintf(b, "%s/%s", root, t + 3); }
#define DIE(...) { printf(__VA_ARGS__); exit(9); }
int main(int c, char **v) {
    char a[2000], b[2000]; struct stat s; int k, i; z80_init(&z); z.read_byte = rd; z.write_byte = wr; z.port_in = in; z.port_out = po; root = v[2];
    FILE *self = fopen(v[1], "rb"); k = fread(dotp, 1, 8192, self); fh[15] = self; for (i = 0; i < 8; i++) mm[i] = (int[]){255, 255, 10, 11, 4, 5, 0, 1}[i]; for (i = 0; i < 24; i++) taken[i] = 1;
    int lim = getenv("PAGES") ? atoi(getenv("PAGES")) : 224; for (i = 24; i < 224; i++) memset(pm[i], 0xa5, 8192); uint8_t was[6]; memcpy(was, mm + 2, 6);
    pm[4][0x100] = 'D'; pm[4][0x101] = 13; z.h = 0x81; z.l = 0; z.sp = 0xff40; wr(0, 0xff40, 0); wr(0, 0xff41, 0); z.pc = 0x2000; unsigned long long n = 0; prof = !!getenv("PROF");
    while (z.pc) { n++;
        if (z.pc == 0x10) { if (memcmp(was, mm + 2, 2) || mm[6] != 0 || mm[7] != 1 || z.sp < 0x4000) DIE("print with the wrong pages, sp %04x\n", z.sp); if (no < (1 << 20) - 1) out[no++] = z.a; z.pc = rd(0, z.sp) | rd(0, z.sp + 1) << 8; z.sp += 2; z.a = z.b = z.c = z.d = z.e = z.h = z.l = 0x77; continue; }
        if (z.pc == 8) { uint16_t r = rd(0, z.sp) | rd(0, z.sp + 1) << 8, hl = z.h << 8 | z.l, bc = z.b << 8 | z.c, de = z.d << 8 | z.e; int fn = rd(0, r), A = z.a; z.sp += 2; z.pc = r + 1; z.cf = 0; calls[fn]++; z.d = z.e = 0x55; z.h = z.l = 0xaa; z.b = z.c = 0x33;
            if (fn == 0x9a) { path(a, hl); int m = bc >> 8; for (k = 1; fh[k]; k++) ; if (k > 8) DIE("handles\n"); if (m != 14 && (stat(a, &s) || S_ISDIR(s.st_mode))) z.cf = 1, z.a = 5; else { fh[k] = fopen(a, m == 1 ? "rb" : m == 14 ? "wb" : m == 3 ? "r+b" : "?"); if (!fh[k]) DIE("open %s %d\n", a, m); z.a = k; } }
            else if (fn == 0x9b) { if (A == 14) { if (dh) closedir(dh); dh = 0; } else { if (A > 13 || !fh[A]) DIE("close %d\n", A); fclose(fh[A]); fh[A] = 0; } }
            else if (fn == 0x9f) { if ((hl & 255)) DIE("seek mode\n"); fseek(fh[A], (long)bc << 16 | de, 0); }
            else if (fn == 0x9d) { static uint8_t t[65536]; k = fread(t, 1, bc, fh[A]); for (i = 0; i < k; i++) wr(0, hl + i, t[i]); z.b = k >> 8; z.c = k; }
            else if (fn == 0x9e) { for (i = 0; i < bc; i++) fputc(rd(0, hl + i), fh[A]); z.b = bc >> 8; z.c = bc; }
            else if (fn == 0xad) { path(a, hl); z.cf = !!unlink(a); } else if (fn == 0xb0) { path(a, hl); path(b, de); z.cf = !!rename(a, b); } else if (fn == 0xaa) { path(a, hl); z.cf = !!mkdir(a, 0777); }
            else if (fn == 0xa3) { path(dp, hl); if (dh) DIE("two folders\n"); dh = opendir(dp); z.cf = !dh; z.a = 14; if ((bc >> 8) != 16) DIE("dir mode\n"); }
            else if (fn == 0xa4) { struct dirent *d = readdir(dh); z.a = 0; if (d) { sprintf(b, "%s/%s", dp, d->d_name); stat(b, &s); wr(0, hl, S_ISDIR(s.st_mode) ? 16 : 32); for (i = 0; ; i++) { wr(0, hl + 1 + i, d->d_name[i]); if (!d->d_name[i]) break; } for (int q = 1; q <= 8; q++) wr(0, hl + 1 + i + q, 0xee); z.a = 1; } }
            else if (fn == 0x8d) z.a = 15;
            else if (fn == 0x94) { uint16_t h2 = z.h_ << 8 | z.l_, d2 = z.e_; if (de != 0x1bd || (bc & 255) != 7 || z.sp < 0x4000) DIE("p3dos %04x sp %04x\n", de, z.sp); z.cf = 1; if (h2 == 1) { for (k = lim - 1; k >= 0 && taken[k]; k--) ; if (k < 0) z.cf = 0; else { taken[k] = 1; z.e = k; } } else if (h2 == 3) { if (!taken[d2]) DIE("free\n"); taken[d2] = 0; } else DIE("bank %d\n", h2); }
            else DIE("call %02x\n", fn);
            continue; }
        if (rd(0, z.pc) == 0xed && (rd(0, z.pc + 1) & 0xfe) == 0x92) { if (rd(0, z.pc + 1) == 0x93) DIE("93\n"); reg(rd(0, z.pc + 2), z.a); z.pc += 3; z.cyc += 17; continue; }
        if (rd(0, z.pc) == 0xed && rd(0, z.pc + 1) == 0x91) { reg(rd(0, z.pc + 2), rd(0, z.pc + 3)); z.pc += 4; z.cyc += 20; continue; }
        if (z.sp < low && z.sp >= 0x3000) low = z.sp; if (prof) { unsigned long c0 = z.cyc; int q = z.pc; int o = q >= 0xa000 && q < 0xc000 ? mm[5] : 0; z80_step(&z); hist[o][q] += z.cyc - c0; } else z80_step(&z);
    }
    if (prof) { FILE *h = fopen(getenv("PROF"), "w"); for (int o = 0; o < 224; o++) for (i = 0; i < 65536; i++) if (hist[o][i]) fprintf(h, "%d %x %lu\n", o, i, hist[o][i]); fclose(h); }
    for (i = 24; i < lim; i++) if (taken[i]) DIE("page %d kept\n", i); if (memcmp(was, mm + 2, 6)) DIE("paging\n"); if (z.sp != 0xff42) DIE("sp %04x\n", z.sp); for (i = 1; i < 9; i++) if (fh[i]) DIE("file %d left open\n", i);
    if (getenv("SHOW")) { for (i = 0; i < no; i++) if (out[i] == 22) { printf("\n[%d] ", out[i + 1]); i += 2; } else putchar(out[i] == 13 ? 10 : out[i]); printf("\nstack to %04x, %.1f s at 28 MHz, the card apart; %ld opens %ld reads %ld seeks %ld writes %ld entries\n", low, z.cyc / 28e6, calls[0x9a], calls[0x9d], calls[0x9f], calls[0x9e], calls[0xa4]); }
    if (z.cf) { for (uint16_t p = z.h << 8 | z.l;; p++) { putchar(rd(0, p) & 127); if (rd(0, p) & 128) break; } puts(""); return 1; } return 0;
}
