/* The scanner: the new list, written. And ictures: the first 6912 byte block of a tape, or the screen in a snapshot; and descriptions. SPDX-License-Identifier: MIT */
#include "scan.h"
/* ---- the new list */
static u8 blocks; static u16 fill;
static u8 idxend(void) { w1(pidx)[fill++] = 255; memset(w1(pidx) + fill, 0, 6144 - fill); blocks++; fill = 0; return p_write(hidx, pidx, 0, 6144); }
u8 writelist(void) {
    u16 p, g, blk = NONE, k, n; u8 l, c, j; Info *f; u8 fl, q; char *t; static char a[24];
    hout = f_open(home("GAMES.NEW"), WR); hidx = f_open(home("SEARCH.TMP"), WR); if (hout == NOFILE || hidx == NOFILE) { errmsg = M_WR; return 0; }
    memset(w1(pout), 0, 4096); if (!p_write(hout, pout, 0, 4096)) { errmsg = M_WR; return 0; } blocks = 0; fill = 0;
    for (p = 0; p < nlive; p++) {
        if (!(p & 255)) { line(8, "Writing ", p); out("of "); num(nlive); out("   "); if (stopkey()) { errmsg = M_BRK; return 0; } }
        g = oget(pord, p); f = inf(g); fl = f->flags; q = foldof[f->seq]; k = f->idx;
        if (fl & NEW) { if (!getrec(g)) return 0; }
        else { if (k >> 5 != blk) { blk = k >> 5; if (!f_seek(hold, 4096 + ((u32)blk << 13)) || p_read(hold, pio, 0, 8192) < 256) { errmsg = M_READ; return 0; } } memcpy(rec, w1(pio) + ((k & 31) << 8), 256); }
        memcpy(w1(pout) + ((p & 31) << 8), rec, 256); if ((p & 31) == 31 && !p_write(hout, pout, 0, 8192)) { errmsg = M_WR; return 0; }
        { Fold *o = fold(q); if (!o->count) o->first = p; o->count++; } if (rec[R_SCR]) cover(q, (char *)rec + R_SCR, fl & TAPE);
        for (t = (char *)rec, j = 0; (c = *t); t++) if (alnum(c)) rec[j++] = c >= 'a' ? c - 32 : c; rec[j++] = 0;
        if (fill + j > 6143 && !idxend()) { errmsg = M_WR; return 0; } memcpy(w1(pidx) + fill, rec, j); fill += j;
    }
    l = nlive & 31; if ((l && !p_write(hout, pout, 0, (u16)l << 8)) || !idxend()) { errmsg = M_WR; return 0; }
    f_close(hidx); hidx = f_open(home("SEARCH.TMP"), RD); if (hidx == NOFILE) { errmsg = M_READ; return 0; }
    for (j = 0; j < blocks; j++) if (p_read(hidx, pio, 0, 6144) != 6144 || !p_write(hout, pio, 0, 6144)) { errmsg = M_WR; return 0; }
    { u8 *h = w1(pbuf); memcpy(h, "ZXG3", 4); h[4] = (u8)nlive; h[5] = nlive >> 8; h[6] = nfolds; h[7] = blocks; h[8] = npl + 3; }
    if (!f_seek(hout, 0) || !p_write(hout, pbuf, 0, 4096)) { errmsg = M_WR; return 0; } f_close(hout); hout = NOFILE;
    f_close(hidx); hidx = NOFILE; f_unlink(home("SEARCH.TMP")); if (hold != NOFILE) { f_close(hold); hold = NOFILE; f_unlink(home("GAMES.DAT")); }
    strcpy(a, home("GAMES.NEW")); if (!f_rename(a, home("GAMES.DAT"))) { errmsg = M_WR; return 0; }
    for (j = 0; j < 2; j++) {                   /* favourites and recently played: the same games' new numbers */
        const char *nm = j ? "RECENTS.DAT" : "FAVS.DAT"; u8 h = f_open(home(nm), RD); u16 c, o = 0; if (h == NOFILE) continue; n = p_read(h, pio, 0, 2048); f_close(h); if (n < 2) continue;
        c = *(u16 *)w1(pio); if (c > n / 2 - 1) c = n / 2 - 1; for (k = 0; k < c; k++) ((u16 *)w1(pio))[1024 + k] = NONE;
        for (p = 0; p < nlive; p++) { g = oget(pord, p); if (g >= nold || !(inf(g)->flags & MARK)) continue; for (k = 1; k <= c; k++) if (((u16 *)w1(pio))[k] == g) ((u16 *)w1(pio))[1023 + k] = p; }
        for (k = 0; k < c; k++) { p = ((u16 *)w1(pio))[1024 + k]; if (p != NONE) ((u16 *)w1(pio))[++o] = p; } *(u16 *)w1(pio) = o;
        h = f_open(home(nm), WR); if (h != NOFILE) { p_write(h, pio, 0, (o + 1) * 2); f_close(h); }
    }
    return 1;
}


static u8 hf; static u8 tz[24];
static u8 grab(u32 a) { return f_seek(hf, a) && p_read(hf, pio, 0, 6912) == 6912; }
static u8 unpack(u32 a, u16 left) {             /* .z80 run lengths, to pio */
    u16 o = 0, n = 0, i = 0; u8 c, st = 0, r = 0; if (!f_seek(hf, a)) return 0;
    while (o < 6912) {
        if (i == n) { n = left < 256 ? left : 256; if (!n || !(n = f_read(hf, ent, n))) return 0; left -= n; i = 0; } c = ent[i++];
        if (st == 2) { r = c; st = 3; } else if (st == 3) { while (r-- && o < 6912) w1(pio)[o++] = c; st = 0; }
        else if (c == 0xed) { if (st == 1) st = 2; else st = 1; } else { if (st == 1) { w1(pio)[o++] = 0xed; if (o == 6912) break; } st = 0; w1(pio)[o++] = c; }
    }
    return 1;
}
static u8 screenof(u8 k) {
    u32 a = 0, n; u16 h, b; u8 w, i; const u8 *s; static const u8 T[] = { 0x10,4,2,2,1, 0x11,18,15,3,1, 0x12,4,0,0,0, 0x13,1,0,1,2, 0x14,10,7,3,1, 0x15,8,5,3,1, 0x16,4,0,4,1, 0x17,4,0,4,1, 0x18,4,0,4,1,
        0x19,4,0,4,1, 0x20,2,0,0,0, 0x21,1,0,1,1, 0x22,0,0,0,0, 0x23,2,0,0,0, 0x24,2,0,0,0, 0x25,0,0,0,0, 0x26,2,0,2,2, 0x27,0,0,0,0, 0x28,2,0,2,1, 0x2a,4,0,4,1, 0x2b,4,0,4,1, 0x30,1,0,1,1, 0x31,2,1,1,1,
        0x32,2,0,2,1, 0x33,1,0,1,3, 0x34,8,0,0,0, 0x35,20,16,4,1, 0x40,4,1,3,1, 0x4b,4,0,4,1, 0x5a,9,0,0,0, 0 };
    if (k == 1) for (h = 0; h < 10000; h++) { if (!f_seek(hf, a) || f_read(hf, tz, 2) != 2) return 0; b = tz[0] | tz[1] << 8; if (b >= 6912 && b <= 6914) return grab(a + 2 + (b > 6912)); a += b; a += 2; if (!(h & 15) && stopkey()) return 0; }
    if (k == 2) { if (f_read(hf, tz, 10) != 10 || memcmp(tz, "ZXTape!\x1a", 8)) return 0; a = 10;
        for (h = 0; h < 20000; h++) { if (!f_seek(hf, a)) return 0; memset(tz, 0, 24); if (!f_read(hf, tz, 21)) return 0; for (s = T; *s && *s != tz[0]; s += 5) ; if (!*s) return 0; if (!(h & 15) && stopkey()) return 0;
            n = 0; for (w = s[3], i = s[2] + w; w--; i--) { n <<= 8; n |= tz[i]; } if (s[4] == 2) n += n; if (s[4] == 3) { u32 z = n; n += n; n += z; } a += 1; a += s[1];
            if ((tz[0] == 0x10 || tz[0] == 0x11 || tz[0] == 0x14) && n >= 6912 && n <= 6914) { if (n > 6912) a++; return grab(a); } a += n; } }
    if (k == 6) { if (!f_seek(hf, 49178UL) || f_read(hf, tz, 1) != 1) return 0; return grab(27); }
    if (k == 5) { if (f_read(hf, ent, 32) < 31) return 0; if (ent[6] | ent[7]) return ent[12] != 255 && ent[12] & 32 ? unpack(30, NONE) : grab(30);
        a = 32 + (ent[30] | ent[31] << 8); for (h = 0; h < 40; h++) { if (!f_seek(hf, a) || f_read(hf, tz, 3) != 3) return 0; b = tz[0] | tz[1] << 8; a += 3; if (tz[2] == 8) return b == NONE ? grab(a) : unpack(a, b); a += b == NONE ? 16384 : b; } }
    return 0;
}
static const char HEX[] = "0123456789abcdef";
static u8 store(const char *kd, const char *ex, u16 n, u8 field) {   /* n bytes of pio, under a name made from what is in them */
    u16 i; u8 *p = w1(pio), s = 0, h; char *q; crcnew(); for (i = 0; i < n; i++) { u8 c = p[i]; crcadd(c); s = (s << 1 | s >> 7) + c; } crc[0] ^= (u8)n;
    memset(rec + field, 0, 12); q = (char *)rec + field; *q++ = HEX[s >> 4]; *q++ = HEX[s & 15]; *q++ = 0;
    strcpy(pt, home(kd)); f_mkdir(pt); strcat(pt, "/"); strcat(pt, (char *)rec + field); f_mkdir(pt); q[-1] = '/'; for (i = 0; i < 4; i++) { *q++ = HEX[crc[i] >> 4]; *q++ = HEX[crc[i] & 15]; }
    strcat(pt, (char *)rec + field + 2); strcat(pt, ex); h = f_open(pt, WR); if (h == NOFILE || !p_write(h, pio, 0, n)) { f_close(h); f_unlink(pt); memset(rec + field, 0, 12); return 0; } f_close(h); return 1;
}
static u8 gamefile(const char *ex) {            /* rec's file, or the one beside it */
    static char b[176]; u8 l; b[0] = drv; b[1] = ':'; b[2] = '/'; strcpy(b + 3, (char *)rec + R_DIR); strcat(b, "/"); l = strlen(b); strcat(b, (char *)rec + R_FILE); if (ex) { kind((char *)rec + R_FILE); strcpy(b + l + extat, ex); }
    hf = f_open(b, RD); return hf != NOFILE;
}
static u8 good(void) { u16 i, n = 0; u8 *p = w1(pio); for (i = 0; i < 6144; i++) if (*p++) if (++n > 200) return 1; return 0; }
static void look(u8 beside) {                   /* rec's picture and description */
    u8 k = kind((char *)rec + R_FILE), ok = 0; u16 n, i, o; u8 c, *p;
    if (!rec[R_SCR]) {
        if (beside & 1 && gamefile(".scr")) { ok = p_read(hf, pio, 0, 6913) == 6912; f_close(hf); }
        if (!ok && k != 3 && k != 4 && gamefile(0)) { ok = screenof(k) && good(); f_close(hf); }
        if (ok) store("scr", ".scr", 6912, R_SCR);
    }
    if (!rec[R_DESC] && beside & 2 && gamefile(".txt")) {
        n = p_read(hf, pio, 0, 5900); f_close(hf); p = w1(pio);
        for (i = o = 0; i < n; i++) { c = p[i]; if (c == 13) { if (i + 1 < n && p[i + 1] == 10) continue; c = 10; } if (c >= 0x80) { if (c < 0xc0) continue; c = '?'; } if (!o && blank(c)) continue; p[o++] = c; }
        while (o && blank(p[o - 1])) o--; if (o) store("desc", ".txt", o, R_DESC);
    }
}
void pictures(void) {                    /* the list is whole already: each game is filled in at its place */
    u16 p, g, n = 0, got = 0; u8 h = f_open(home("GAMES.DAT"), RW), i, d; if (h == NOFILE) return;
    if (p_read(h, pbuf, 0, 4096) != 4096) { f_close(h); return; } if (!changed) memset(weak, 0, MAXFOLD); nfolds = w1(pbuf)[6];
    at(8, 0); out("Pictures, from the new games.\rBREAK stops: the rest can wait.\r");
    for (p = 0; p < nlive; p++) {
        g = changed ? oget(pord, p) : p; { Info *f = inf(g); if (!(f->flags & WANT)) continue; d = (u8)cnt(f->dir)->beside; }
        if (!(n & 3)) { line(11, "", n); out("of "); num(want); out(", with a picture: "); num(got); } n++; if (stopkey()) break;
        if (!f_seek(h, 4096 + ((u32)p << 8)) || f_read(h, rec, 256) != 256) break; look(d); if (stopkey()) break; rec[R_LOOK] = 0;
        if (!f_seek(h, 4096 + ((u32)p << 8)) || !f_write(h, rec, 256)) break;
        if (rec[R_SCR]) { got++; for (i = 1; i < nfolds; i++) { Fold *o = fold(i); if (!o->nch && o->count && p >= o->first && p - o->first < o->count) { cover(i, (char *)rec + R_SCR, inf(g)->flags & TAPE); break; } } }
    }
    line(11, "", n); out("of "); num(want); out(", with a picture: "); num(got);
    if (f_seek(h, 0)) p_write(h, pbuf, 0, 4096); f_close(h);
}
