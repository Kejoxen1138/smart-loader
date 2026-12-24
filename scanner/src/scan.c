/* .smartscn D: makes smartldr/GAMES.DAT for the card in drive D, on the Next. The same list as smartloader.py's, which says
 * more about why; docs/HOW-IT-WORKS.md has the file. Games already in the list keep all they have there.
 * SPDX-License-Identifier: MIT   Copyright (c) 2026 Kejoxen1138
 *
 * Tables are in 8K pages: a game has a key (16 bytes), an info (8) and a place in the order (2, twice while sorting).
 * Two windows show a page each: w1 and w2. A pointer into one is good until the next use of that window. */
#include "scan.h"
const char M_MEM[] = "Not enough memory: restart the Nex\xf4", M_WR[] = "Cannot write in smartldr: card full\xbf",
    M_NONE[] = "No games found on this driv\xe5", M_BRK[] = "Stopped: the list is as it wa\xf3", M_MANY[] = "Too many files or folder\xf3",
    M_READ[] = "Cannot read the car\xe4";
u8 pkey[128], pinf[64], pord[16], ptmp[16], pdir[64], pcnt[16], phash[72], pio, pbuf, pout, pidx, pfold;
u16 ngames, nold, nlive, nnew, ndirs, nbad, want;
u8 nsecs, ntops, npl, nfolds, nhash, tapmode, changed, nseq, oldfolds;
u16 tops[MAXTOPS]; Sec secs[MAXSECS]; u8 foldof[MAXFOLD + 1], weak[MAXFOLD];
u8 hold, htmp, hout, hidx;
u8 rec[256]; u8 ent[288]; char tb[232], nb[232], pt[90];
u8 crc[4], dcrc[4]; char drv; u8 extat; u8 kbuf[24], klet, kart, kth;

/* ---- screen */
void out(const char *s) { while (*s) putch(*s++); }
void at(u8 y, u8 x) { putch(22); putch(y); putch(x); }
void num(u16 n) { char b[6]; u8 i = 5; b[5] = 0; do { b[--i] = '0' + n % 10; n /= 10; } while (n); out(b + i); }
void line(u8 y, const char *s, u16 n) { at(y, 0); out(s); num(n); putch(' '); }

/* ---- pages and tables */
static u8 spare[72], nspare;                    /* pages used and done with */
void giveback(u8 p) { spare[nspare++] = p; }
u8 page(void) { u8 p = nspare ? spare[--nspare] : newpage(); if (!p) errmsg = M_MEM; return p; }
u8 *keyof(u16 i) { return w1(pkey[i >> 9]) + ((i & 511) << 4); }
Info *inf(u16 i) { return (Info *)(w2(pinf[i >> 10]) + ((i & 1023) << 3)); }
u16 oget(u8 *t, u16 i) { return *(u16 *)(w2(t[i >> 12]) + ((i & 4095) << 1)); }
void oput(u8 *t, u16 i, u16 v) { *(u16 *)(w2(t[i >> 12]) + ((i & 4095) << 1)) = v; }
Dir *dir1(u16 i) { return (Dir *)(w1(pdir[i >> 7]) + ((i & 127) << 6)); }
Dir *dir2(u16 i) { return (Dir *)(w2(pdir[i >> 7]) + ((i & 127) << 6)); }
Cnt *cnt(u16 i) { return (Cnt *)(w2(pcnt[i >> 9]) + ((i & 511) << 4)); }

u8 low(u8 c) { return c >= 'A' && c <= 'Z' ? c + 32 : c; }
u8 alnum(u8 c) { return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); }
u8 word(u8 c) { return alnum(c) || c == '_'; }
u8 blank(u8 c) { return c == ' ' || (c >= 9 && c <= 13); }
u8 same(const char *a, const char *b) { while (low(*a) == low(*b)) { if (!*a) return 1; a++; b++; } return 0; }
u8 begins(const char *s, const char *lower) { while (*lower) if (low(*s++) != *lower++) return 0; return 1; }
int8_t cmp(const char *a, const char *b) { u8 x, y; do { x = low(*a++); y = low(*b++); if (x != y) return x < y ? -1 : 1; } while (x); return 0; }

/* ---- CRC-32, a byte at a time, in four bytes */
void crcinit(void) {
    u16 i = 0; u8 k; u32 c;
    do { c = i; for (k = 0; k < 8; k++) c = c & 1 ? (c >> 1) ^ 0xedb88320UL : c >> 1;
         tab0[i] = (u8)c; tab1[i] = (u8)(c >> 8); tab2[i] = (u8)(c >> 16); tab3[i] = (u8)(c >> 24); } while (++i < 256);
}
void crcstr(const char *s) { while (*s) crcadd(low(*s++)); }
void crcnew(void) { memset(crc, 255, 4); }

/* ---- which files are known: a slot for each path's CRC */
Slot *slot(void) {                       /* the one for crc, or the free one it would have; 0: that page is full */
    u8 *p = w1(phash[(u16)(crc[2] | crc[3] << 8) % nhash]); u16 i = (u16)(crc[0] | crc[1] << 8) % 1365, n = 1365; Slot *s = (Slot *)p + i;
    while (n--) { if (s->idx == NONE || !memcmp(s->crc, crc, 4)) return s; if (++i == 1365) { i = 0; s = (Slot *)p; } else s++; }
    return 0;
}
void slotput(u16 idx) { Slot *s = slot(); if (s) { memcpy(s->crc, crc, 4); s->idx = idx; } }

/* ---- names */
const char *const EXT[] = { "tap", "tzx", "dsk", "nex", "z80", "sna" };
                                        /* where the last . is */
u8 kind(const char *f) {                 /* 1.. as in EXT, 0 other; 7 .scr, 8 .txt */
    const char *p = f, *d = 0; u8 i; while (*p) { if (*p == '.') d = p; p++; }
    if (!d) return 0; extat = d - f; for (i = 0; i < 6; i++) if (same(d + 1, EXT[i])) return i + 1;
    return same(d + 1, "scr") ? 7 : same(d + 1, "txt") ? 8 : 0;
}
const char *const ARTS[] = { "the ", "a ", "an ", "el ", "la ", "los ", "las ", "le ", "les ", "il ", "lo ", "der ", "die ", "das ", "un ", "una " };
u8 article(const char *t) { u8 i; for (i = 0; i < 16; i++) if (begins(t, ARTS[i])) return strlen(ARTS[i]); return 0; }
/* a title's key: 24 letters and digits, three to two bytes, high byte first */
void makekey(const char *t, u8 *to) {
    u8 i = 0, c; u16 v; const char *s = t;
    while (i < 24 && (c = low(*s))) { s++; if (c >= '0' && c <= '9') kbuf[i++] = c - '0' + 1; else if (c >= 'a' && c <= 'z') kbuf[i++] = c - 'a' + 11; }
    while (i < 24) kbuf[i++] = 0;
    for (i = 0; i < 24; i += 3) { v = kbuf[i] * 37 + kbuf[i + 1]; v = v * 37 + kbuf[i + 2]; *to++ = v >> 8; *to++ = (u8)v; }
}
void about(const char *t) {              /* its letter, article and hash */
    u8 h = 0, c; const char *s; kart = article(t); klet = 0;
    for (s = t + kart; *s; s++) if (alnum(*s)) { c = low(*s); if (c >= 'a') klet = c - 'a' + 1; break; }
    for (s = t; (c = low(*s)); s++) h = (h << 3 | h >> 5) + c; kth = h;
}

/* ---- games */
u8 addgame(u16 idx, u8 flags) {          /* rec's, at ngames */
    u16 i = ngames; Info *f; u8 m = rec[R_MODE];
    if (i >= 65000U) { errmsg = M_MANY; return 0; }
    if (!(i & 511) && !(pkey[i >> 9] = page())) return 0;
    if (!(i & 1023) && !(pinf[i >> 10] = page())) return 0;
    about((char *)rec); makekey((char *)rec + kart, keyof(i));
    if (kart) flags |= ART; if (m != 3 && m != 15 && m != 16) flags |= TAPE; if (rec[R_LOOK]) { flags |= WANT; }
    f = inf(i); f->idx = idx; f->dir = NONE; f->let = klet; f->seq = 0; f->flags = flags; f->th = kth; ngames++; return 1;
}
const char *home(const char *f) { static char b[40]; b[0] = drv; strcpy(b + 1, ":/smartldr/"); strcat(b, f); return b; }

Fold *fold(u8 i) { return (Fold *)(w1(pbuf) + 256) + i; }
u8 getrec(u16 i) {                       /* game i's record in rec; 0: it cannot be read */
    Info *f = inf(i); u16 k = f->idx; u8 h = f->flags & NEW ? htmp : hold; if (!f_seek(h, ((u32)k << 8) + (h == hold ? 4096 : 0)) || f_read(h, rec, 256) != 256) { errmsg = M_READ; return 0; } return 1;
}
void cover(u8 f, const char *pic, u8 tape) {     /* a folder's picture is its first tape's, else its first game's */
    Fold *g = fold(f); u8 up = g->parent; if (!g->pic[0] || (weak[f] && tape)) { memcpy(g->pic, pic, 12); weak[f] = !tape; }
    if (up) { g = fold(up); if (!g->pic[0] || (weak[up] && tape)) { memcpy(g->pic, pic, 12); weak[up] = !tape; } }
}
u8 all(void) {
    if (!(pio = page()) || !(pbuf = page()) || !(pout = page()) || !(pidx = page()) || !(pfold = page())) return 0;
    crcinit(); f_mkdir(home("")); { char *q = (char *)home(""); q[strlen(q) - 1] = 0; f_mkdir(q); }
    overlay(1); if (!readold()) return 0; oldfolds = nold ? w1(pfold)[6] : 0; readhidden(); htmp = f_open(home("NEWGAMES.TMP"), WR); if (htmp == NOFILE) { errmsg = M_WR; return 0; }
    if (!readtops() || !walk()) return 0; f_close(htmp); htmp = NOFILE; if (!nlive) { errmsg = M_NONE; return 0; }
    changed = nnew || nlive != nold;
    if (changed) { htmp = f_open(home("NEWGAMES.TMP"), RW); if (htmp == NOFILE) { errmsg = M_READ; return 0; } while (nhash) giveback(phash[--nhash]); overlay(2); if (!makelist()) return 0; overlay(3); if (!writelist()) return 0; f_close(htmp); htmp = NOFILE; }
    else { f_close(hold); hold = NOFILE; }
    return 1;
}
void program(void) {
    const char *p = argp; u8 c = 0; hold = htmp = hout = hidx = NOFILE; ngames = nold = nlive = nnew = ndirs = nbad = want = 0; nsecs = ntops = npl = nfolds = nspare = 0; drv = 'D';
    if (p) while (*p == ' ') p++; if (p) c = *p & 0xdf; if (c >= 'A' && c <= 'Z') drv = c;
    at(1, 0); out("Looking for games on "); putch(drv); out(":\rBREAK stops: nothing is changed.");
    if (!all()) { while (stopkey()) ; f_close(hold); f_close(htmp); f_close(hout); f_close(hidx); if (hout != NOFILE) f_unlink(home("GAMES.NEW")); if (hidx != NOFILE) f_unlink(home("SEARCH.TMP")); f_unlink(home("NEWGAMES.TMP")); at(13, 0);
        if (errmsg == M_BRK && nold) { out("Stopped: the list is as it was.\r"); errmsg = 0; return; }
        { static char m[40]; u8 i = 0; do m[i] = errmsg[i]; while (!(m[i++] & 0x80)); errmsg = m; } return; }   /* (this code is gone when it is read) */
    f_unlink(home("NEWGAMES.TMP")); if (want) { overlay(3); pictures(); }
    at(13, 0); num(nlive); out(" games: "); num(nnew); out(" new, "); num(nold - (nlive - nnew)); out(" gone.\r"); if (nbad) { num(nbad); out(" left out: names too long, or\rwith letters it cannot show.\r"); }
}
