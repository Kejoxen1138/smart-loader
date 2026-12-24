/* The scanner: the list there is, and what is on the card. SPDX-License-Identifier: MIT */
#include "scan.h"
static const u8 MODE[] = { 9, 2, 3, 15, 16, 16 };
static const char *const PART[] = { "side", "part", "tape", "disk", "disc" };
static u8 part(const char *s) { u8 i; for (i = 0; i < 5; i++) if (begins(s, PART[i])) return 1; return 0; }
static void squeeze(char *s) {                  /* _ is a space, and one space for many, none at the ends */
    char *o = s, *b = s; u8 c; while ((c = *s++)) { if (c == '_') c = ' '; if (blank(c)) { if (o == b || o[-1] == ' ') continue; c = ' '; } *o++ = c; }
    if (o > b && o[-1] == ' ') o--; *o = 0;
}
static u8 within(const char *h, const char *n) { u8 l = strlen(n), i; for (; *h; h++) { for (i = 0; i < l && low(h[i]) == low(n[i]); i++) ; if (i == l) return 1; } return !l; }
static char pb[120];
static void addpart(const char *s, u8 n, u8 nl) { if (n > 110) n = 110; memcpy(pb, s, n); pb[n] = 0; { char *q; for (q = pb; *q; q++) if (blank(*q)) *q = ' '; }
    { char *o = pb, *p = pb; while (*p) { if (*p == ' ' && (o == pb || o[-1] == ' ')) { p++; continue; } *o++ = *p++; } if (o > pb && o[-1] == ' ') o--; *o = 0; }
    { char c = tb[nl]; u8 in; tb[nl] = 0; in = within(tb, pb); tb[nl] = c; if (!in && strlen(tb) + strlen(pb) < 220) { strcat(tb, " - "); strcat(tb, pb); } } }
/* nb: a name without its ending -> tb: 'Jetpac (1983)(Ultimate)[a]' is Jetpac (1983) */
static void title(void) {
    char *p = pt, *o, *y = 0, *e; u8 nl; static char t[232];
    for (p = nb, o = t; *p; p++) { if (*p == '[' && (e = strchr(p, ']'))) { *o++ = ' '; p = e; } else *o++ = *p; } *o = 0;
    for (p = t; *p && !y; p++) if (*p == '(' && ((p[1] == '1' && p[2] == '9') || (p[1] == '2' && p[2] == '0')) && ((p[3] >= '0' && p[3] <= '9') || p[3] == 'x')
        && ((p[4] >= '0' && p[4] <= '9') || p[4] == 'x') && !word(p[5]) && strchr(p, ')')) { y = p; break; }
    if (!y) { strcpy(tb, t); squeeze(tb); if (!*tb) strcpy(tb, nb); return; }
    memcpy(tb, t, y - t); tb[y - t] = 0; squeeze(tb);
    { u8 l = strlen(tb); while (l && (tb[l - 1] == ' ' || tb[l - 1] == '-')) tb[--l] = 0; for (o = tb; *o == ' ' || *o == '-'; ) o++; if (o != tb) memmove(tb, o, strlen(o) + 1); }
    if (!*tb) strcpy(tb, nb);
    nl = strlen(tb); { u8 l = nl; tb[l++] = ' '; tb[l++] = '('; memcpy(tb + l, y + 1, 4); l += 4; tb[l++] = ')'; tb[l] = 0; }
    for (p = t; *p; ) {
        if (*p == '(' && part(p + 1) && !word(p[5]) && (e = strchr(p, ')'))) { addpart(p + 1, e - p - 1, nl); p = e + 1; continue; }
        if (*p == '-' || *p == ',') {
            e = p + 1; while (blank(*e)) e++;
            if (part(e) && e[4] == ' ' && word(e[5])) {
                char *s = e; e += 5; while (word(*e)) e++;
                if (begins(e, " of ") && word(e[4])) { e += 4; while (word(*e)) e++; }
                addpart(s, e - s, nl); p = e; continue;
            }
        }
        p++;
    }
}
static u8 tagged(const char *n) {               /* is the number n, or nK, a word in a () or [] of nb? */
    const char *p = nb, *q; u8 l = strlen(n), in = 0;
    for (; *p; p++) {
        if (!in) { if (*p == '(' || *p == '[') { for (q = p + 1; *q && *q != ')' && *q != ']'; q++) ; if (*q) in = 1; } }
        else if (*p == ')' || *p == ']') in = 0;
        else if (!word(p[-1]) && begins(p, n)) { q = p + l; if (low(*q) == 'k') q++; if (!word(*q)) return 1; }
    }
    return 0;
}
u8 readold(void) {                       /* the list there is */
    u8 h, i; u16 n, k; u8 lastdir[58]; 
    hold = f_open(home("GAMES.DAT"), RD);
    if (hold == NOFILE) {                       /* it stopped between the two: the new one is whole */
        h = f_open(home("GAMES.NEW"), RD); if (h != NOFILE) { n = f_read(h, ent, 4); f_close(h); if (n == 4 && !memcmp(ent, "ZXG3", 4)) { static char a[24]; strcpy(a, home("GAMES.NEW")); f_rename(a, home("GAMES.DAT")); hold = f_open(home("GAMES.DAT"), RD); } }
    }
    nold = 0; if (hold != NOFILE) { if (f_read(hold, ent, 256) == 256 && !memcmp(ent, "ZXG3", 4)) nold = ent[4] | ent[5] << 8; else { f_close(hold); hold = NOFILE; } }
    nhash = (nold + 500) / 1200 + 1; for (i = 0; i < nhash; i++) { if (!(phash[i] = page())) return 0; memset(w1(phash[i]), 255, 8192); }
    if (hold == NOFILE) return 1;
    p_read(hold, pfold, 0, 3840); lastdir[0] = 0;
    for (k = 0; k < nold; k++) {
        if (!(k & 31)) { if (p_read(hold, pio, 0, 8192) < 256) { errmsg = M_READ; return 0; } if (!(k & 511)) line(3, "In the list: ", k); if (stopkey()) { errmsg = M_BRK; return 0; } }
        memcpy(rec, w2(pio) + ((k & 31) << 8), 256); if (!addgame(k, 0)) return 0;
        if (strcmp((char *)lastdir, (char *)rec + R_DIR)) { strcpy((char *)lastdir, (char *)rec + R_DIR); crcnew(); crcstr((char *)lastdir); crcadd('/'); memcpy(dcrc, crc, 4); }
        memcpy(crc, dcrc, 4); crcstr((char *)rec + R_FILE); slotput(k);
    }
    line(3, "In the list: ", nold);
    for (i = 0; i < 2; i++) {                   /* favourites and recently played */
        h = f_open(home(i ? "RECENTS.DAT" : "FAVS.DAT"), RD); if (h == NOFILE) continue;
        n = p_read(h, pio, 0, 2048); f_close(h); if (n < 2) continue; { u16 c = *(u16 *)w1(pio); if (c > n / 2 - 1) c = n / 2 - 1;
        for (n = 1; n <= c; n++) { k = ((u16 *)w1(pio))[n]; if (k < nold) inf(k)->flags |= MARK; } }
    }
    return 1;
}
void readhidden(void) {                         /* details.tsv: the paths whose fifth column says hide */
    u16 n = 0, k, at; u8 h = f_open(home("details.tsv"), RD), t; u8 *p, *e, *q; if (h == NOFILE) return;
    for (;;) {
        k = p_read(h, pbuf, n, 8190 - n); p = w1(pbuf); n += k; if (!k) { if (!n) break; p[n++] = 10; } at = 0;
        while ((e = findlf(p + at, n - at))) {
            q = p + at; at = (u16)(e - p) + 1; if (e > q && e[-1] == 13) e--; if ((u16)(e - q) < 9 || e[-5] != 9 || memcmp(e - 4, "hide", 4)) continue;
            for (t = 0; q < e; q++) if (*q == 9) t++; if (t != 4) continue;
            for (q = e; q > p && q[-1] != 10; q--) ; crcnew(); for (; *q != 9; q++) crcadd(low(*q)); slotput(HID); p = w1(pbuf);
        }
        if (!k) break; if (!at) n = 0; else { memmove(p, p + at, n - at); n -= at; }
    }
    f_close(h);
}

/* ---- the card's folders */
const char SYSTEM[] = "apps\0bin\0dot\0docs\0extras\0home\0machines\0nextzxos\0nxc\0nxc-install\0rpi\0src\0sys\0tmp\0tools\0tzxbrow\0tzxtest\0system volume information\0smartldr\0";
u16 adddir(u16 parent, const char *path) {
    u16 i = ndirs; Dir *d; Cnt *c; if (i >= MAXDIRS) { errmsg = M_MANY; return NONE; }
    if (!(i & 127) && !(pdir[i >> 7] = page())) return NONE;
    if (!(i & 511) && !(pcnt[i >> 9] = page())) return NONE;
    d = dir1(i); strcpy(d->path, path); d->parent = parent; d->sub = NONE; d->sec = 255; d->seq = 0;
    c = cnt(i); memset(c, 0, 16); c->child = NONE; if (parent != NONE) { c = cnt(parent); if (c->child == NONE) c->child = i; }
    ndirs++; return i;
}
u8 addtop(const char *p) { u16 i; if (ntops == MAXTOPS) { nbad++; return 1; } i = adddir(NONE, p); if (i == NONE) return 0; tops[ntops++] = i; return 1; }
u8 readtops(void) {
    u8 h, i, j; u16 n; char *p, *q;
    tapmode = 9; h = f_open(home("settings.json"), RD);
    if (h != NOFILE) {
        n = p_read(h, pbuf, 0, 8191); f_close(h); p = (char *)w1(pbuf); p[n] = 0;
        if ((q = strstr(p, "\"tap\""))) { for (q += 5; *q && *q != '"'; q++) ; if (q[1] == '4') tapmode = 19; if (q[1] == '1') tapmode = 1; }
        if ((q = strstr(p, "\"folders\""))) { u16 a = q - p + 9; for (;;) { p = (char *)w1(pbuf); while (p[a] && p[a] != '"' && p[a] != ']') a++; if (p[a] != '"') break; a++;
            for (i = 0; p[a] && p[a] != '"'; a++) if (i < 57) pt[i++] = p[a]; pt[i] = 0; a++; if (i && !strchr(pt, '\\')) { nb[0] = drv; nb[1] = ':'; nb[2] = '/'; strcpy(nb + 3, pt); if ((h = d_open(nb)) != NOFILE) { f_close(h); if (!addtop(pt)) return 0; } } } }
        if (ntops) return 1;
    }
    nb[0] = drv; nb[1] = ':'; nb[2] = '/'; nb[3] = 0; h = d_open(nb); if (h == NOFILE) { errmsg = M_READ; return 0; }
    while (d_read(h, ent)) {
        p = (char *)ent + 1; if (!(ent[0] & 16) || *p == '.' || *p == '_' || *p == '$') continue;
        for (q = (char *)SYSTEM; *q; q += strlen(q) + 1) if (same(p, q)) break; if (*q) continue;
        for (q = p; *q; q++) if ((u8)*q > 126 || (u8)*q < 32) break; if (*q || q - p > 57) { nbad++; continue; }
        if (!addtop(p)) return 0;
    }
    f_close(h);
    for (i = 1; i < ntops; i++) for (j = i; j && cmp(dir1(tops[j - 1])->path, dir2(tops[j])->path) > 0; j--) { n = tops[j]; tops[j] = tops[j - 1]; tops[j - 1] = n; }
    return 1;
}
u8 tmpn;                                 /* new games in the page pout, for NEWGAMES.TMP */
u8 flush(void) { u8 ok = !tmpn || p_write(htmp, pout, 0, (u16)tmpn << 8); tmpn = 0; if (!ok) errmsg = M_WR; return ok; }
u8 walk(void) {
    tmpn = 0;
    u16 d, i; u8 h, k, l; char *p, *q; Slot *s; u8 dl;
    for (d = 0; d < ndirs; d++) {
        strcpy(pt + 3, dir1(d)->path); pt[0] = drv; pt[1] = ':'; pt[2] = '/'; dl = strlen(pt + 3); h = d_open(pt); if (h == NOFILE) { nbad++; continue; }
        crcnew(); crcstr(pt + 3); crcadd('/'); memcpy(dcrc, crc, 4);
        if (!(d & 7)) { line(4, "Folders: ", d); line(5, "Games: ", nlive); line(6, "New: ", nnew); }
        while (d_read(h, ent)) {
            p = (char *)ent + 1;
            if (ent[0] & 16) {
                if (*p == '.' || *p == '_' || *p == '$') continue;
                for (q = p; *q; q++) if ((u8)*q > 126 || (u8)*q < 32) break; l = q - p; if (*q || q - p > 57 || dl + 1 + l > 57) { nbad++; continue; }
                pt[3 + dl] = '/'; strcpy(pt + 4 + dl, p); i = adddir(d, pt + 3); pt[3 + dl] = 0; if (i == NONE) return 0; continue;
            }
            if (*p == '.' || !(k = kind(p))) continue;
            if (k > 6) { cnt(d)->beside |= k - 6; continue; }
            for (q = p; *q; q++) if ((u8)*q > 126 || (u8)*q < 32) break; if (*q || q - p > 109) { nbad++; continue; }
            memcpy(crc, dcrc, 4); crcstr(p); s = slot(); i = s ? s->idx : NONE; if (i == HID) continue;
            if (i == NONE) {
                memset(rec, 0, 256); strcpy((char *)rec + R_DIR, pt + 3); strcpy((char *)rec + R_FILE, p); memcpy(nb, p, extat); nb[extat] = 0;
                rec[R_MODE] = MODE[k - 1]; if (k == 1) rec[R_MODE] = tagged("128") ? 1 : tagged("16") || tagged("48") ? 19 : tapmode;
                rec[R_LOOK] = 1; title(); memcpy(rec, tb, strlen(tb) > 62 ? 62 : strlen(tb)); i = ngames; 
                if (!addgame(nnew, NEW)) return 0; about(tb); inf(i)->th = kth;
                memcpy(w2(pout) + ((u16)tmpn << 8), rec, 256); if (++tmpn == 32 && !flush()) return 0; nnew++;
                if (!(nnew & 31)) line(6, "New: ", nnew);
            }
            { Info *f = inf(i); if (f->flags & SEEN) continue; f->flags |= SEEN; f->dir = d; if (f->flags & WANT) want++; } nlive++; cnt(d)->own++;
            if (!(nlive & 31)) { if (!(nlive & 255)) line(5, "Games: ", nlive); if (stopkey()) { errmsg = M_BRK; f_close(h); return 0; } }
        }
        f_close(h);
    }
    line(4, "Folders: ", ndirs); line(5, "Games: ", nlive); line(6, "New: ", nnew); return flush();
}

