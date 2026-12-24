/* The scanner's machine, on a computer, for the tests: SMARTSCN-host CARDFOLDER. SPDX-License-Identifier: MIT */
#include "sys.h"
#include <stdio.h>
#include <stdlib.h>
#include <dirent.h>
#include <unistd.h>
#include <sys/stat.h>
const char *argp, *errmsg; u8 npages; static u8 *pg[PAGES + 1]; static FILE *fh[16]; static DIR *dh; static const char *root; static char pb[2][999], dp[999];
extern void program(void); u8 tab0[256], tab1[256], tab2[256], tab3[256]; extern u8 crc[4];
void crcadd(u8 c) { u8 i = crc[0] ^ c; crc[0] = crc[1] ^ tab0[i]; crc[1] = crc[2] ^ tab1[i]; crc[2] = crc[3] ^ tab2[i]; crc[3] = tab3[i]; }
static const char *P(const char *p, int i) { snprintf(pb[i], 999, "%s/%s", root, p + 3); return pb[i]; }
u8 newpage(void) { int lim = getenv("PAGES") ? atoi(getenv("PAGES")) : PAGES; if (npages >= lim) return 0; pg[++npages] = malloc(8192); memset(pg[npages], 0xa5, 8192); return npages; }
u8 *w1(u8 p) { return pg[p]; } u8 *w2(u8 p) { return pg[p]; }
u8 f_open(const char *p, u8 m) { int i = 1; while (fh[i]) i++; struct stat s; if (m != WR && (stat(P(p, 0), &s) || S_ISDIR(s.st_mode))) return NOFILE; fh[i] = fopen(P(p, 0), m == RD ? "rb" : m == WR ? "wb" : "r+b"); return fh[i] ? i : NOFILE; }
void f_close(u8 h) { if (h && h != NOFILE) { fclose(fh[h]); fh[h] = 0; } }
u8 f_seek(u8 h, u32 a) { return !fseek(fh[h], a, 0); }
u16 f_read(u8 h, void *t, u16 n) { return fread(t, 1, n, fh[h]); }
u8 f_write(u8 h, const void *t, u16 n) { return fwrite(t, 1, n, fh[h]) == n; }
u16 p_read(u8 h, u8 p, u16 a, u16 n) { if (a + n > 8192) abort(); return f_read(h, pg[p] + a, n); }
u8 p_write(u8 h, u8 p, u16 a, u16 n) { if (a + n > 8192) abort(); return f_write(h, pg[p] + a, n); }
void f_unlink(const char *p) { unlink(P(p, 0)); } u8 f_rename(const char *a, const char *b) { return !rename(P(a, 0), P(b, 1)); } void f_mkdir(const char *p) { mkdir(P(p, 0), 0777); }
u8 d_open(const char *p) { strcpy(dp, P(p, 0)); dh = opendir(dp); return dh ? 0 : NOFILE; }
u8 d_read(u8 h, u8 *e) { struct dirent *d = readdir(dh); (void)h; if (!d) { closedir(dh); return 0; } struct stat s; char q[2000]; snprintf(q, 2000, "%s/%s", dp, d->d_name); stat(q, &s); e[0] = S_ISDIR(s.st_mode) ? 16 : 0; strncpy((char *)e + 1, d->d_name, 260); return 1; }
void overlay(u8 n) { (void)n; }
u8 *findlf(u8 *p, u16 n) { return memchr(p, 10, n); }
void putch(u8 c) { if (getenv("SHOW")) putchar(c == 13 ? 10 : c); } u8 stopkey(void) { return 0; }
int main(int c, char **v) { (void)c; root = v[1]; argp = "D"; program(); if (errmsg) { for (const u8 *p = (const u8 *)errmsg; ; p++) { putchar(*p & 127); if (*p & 128) break; } puts(""); return 1; } return 0; }
