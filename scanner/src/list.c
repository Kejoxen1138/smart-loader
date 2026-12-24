/* The scanner: the folders and the order of the new list, and the list. SPDX-License-Identifier: MIT */
#include "scan.h"
/* ---- which folders the list has */
static const char *last(const char *p) { const char *s = p; for (; *p; p++) if (*p == '/') s = p + 1; return s; }
static u8 kidsof(u16 d, u16 *to, u8 max, u16 *count) {   /* the folders in d with games, by name; no more than max of them */
    u16 c = cnt(d)->child, n = 0; u8 k = 0, j; 
    for (; c != NONE && c < ndirs && dir1(c)->parent == d; c++) if (cnt(c)->total) { n++; if (k < max) { for (j = k; j && cmp(last(dir1(to[j - 1])->path), last(dir2(c)->path)) > 0; j--) to[j] = to[j - 1]; to[j] = c; k++; } }
    *count = n; return k;
}
static void section(u16 d) {                    /* a folder of a few big folders is those folders */
    u16 kids[8], n; u8 k, j, big = 0; Cnt *c = cnt(d); Sec *s; if (!c->total) return;
    if (!c->own && nsecs < MAXTOPS) { k = kidsof(d, kids, 8, &n); if (n <= 8) { for (j = 0; j < k; j++) { c = cnt(kids[j]); if (c->total > 300 && c->nd > 1) big = 1; } if (big) { for (j = 0; j < k; j++) section(kids[j]); return; } } }
    if (nsecs == MAXSECS) return; s = &secs[nsecs]; memset(s, 0, sizeof(Sec)); s->dir = d; s->total = cnt(d)->total; { Dir *e = dir1(d); e->sec = nsecs; } nsecs++;
}
static u8 bits(const u8 *m, u8 below) { u8 i, n = 0; for (i = 0; i < below; i++) if (m[i >> 3] & (1 << (i & 7))) n++; return n; }
static u16 subs[40];
static u8 oldpic(const char *name, const char *up, u8 deep, char *to) {     /* a folder's picture in the list there was */
    Fold *o; u8 i; if (hold == NOFILE || !nold) return 0;
    for (i = 1; i < oldfolds; i++) { o = (Fold *)(w2(pfold) + 256) + i; if (!o->pic[0] || strcmp(o->name, name)) continue; if ((o->parent != 0) != deep) continue;
        if (deep && strcmp(((Fold *)(w2(pfold) + 256) + o->parent)->name, up)) continue; memcpy(to, o->pic, 12); return 1; }
    return 0;
}
static u8 newfold(const char *name, u8 up, u8 key) { Fold *f; char nm[28], u[28], pic[12]; u8 has; strncpy(nm, name, 27); nm[27] = 0; strcpy(u, fold(up)->name);
    has = oldpic(nm, u, up != 0, pic); f = fold(nfolds); memset(f, 0, 48); strcpy(f->name, nm); f->parent = up; f->key = key; if (has) memcpy(f->pic, pic, 12); weak[nfolds] = 0; return nfolds++; }
static u8 plan(void) {
    u16 i, d, n; u8 s, k, j, m, more = 255; Sec *x; Info *f;
    for (i = ndirs; i--; ) { Cnt *c = cnt(i); u16 t, q, p; c->total += c->own; if (c->own) c->nd++; t = c->total; q = c->nd; p = dir1(i)->parent; if (p != NONE) { c = cnt(p); c->total += t; c->nd += q; } }
    for (s = 0; s < ntops; s++) section(tops[s]); if (!nsecs) { errmsg = M_NONE; return 0; }
    for (i = 0; i < ndirs; i++) { Dir *e = dir1(i); u16 p = e->parent; if (e->sec != 255 || p == NONE) continue; { Dir *g = dir2(p); e->sec = g->sec; if (g->sec != 255) e->sub = secs[g->sec].dir == p ? i : g->sub; } }
    for (i = 0; i < ngames; i++) { f = inf(i); if (!(f->flags & SEEN)) continue; k = f->let; d = f->dir; s = dir1(d)->sec; if (s != 255) secs[s].mask[k >> 3] |= 1 << (k & 7); }
    for (s = 0, x = secs; s < nsecs; s++, x++) {
        kidsof(x->dir, subs, 0, &n); m = bits(x->mask, 27); d = cnt(x->dir)->own; x->kind = PLAIN;
        if (!n) { if (d > 200) x->kind = LETTERS; }
        else if (n > 40 || (u32)x->total < 3UL * n) { if (x->total > 60) x->kind = LETTERS; }
        else { u8 un = d != 0; k = kidsof(x->dir, subs, 40, &n); if (d) for (j = 0; j < k; j++) if (!strcmp(last(dir1(subs[j])->path), "Unsorted")) un = 0; x->kind = SUBS; x->kids = n + un; }
        if (x->kind == LETTERS) x->kids = m;
    }
    npl = nsecs;
    while (npl > 40) { u16 low16 = NONE; k = 255; for (s = 0; s < nsecs; s++) if (!secs[s].more && (k == 255 || secs[s].total < low16)) { low16 = secs[s].total; k = s; } secs[k].more = 1; if (more == 255) more = 1; else npl--; }
    for (;;) { u16 t = 4 + npl; k = 0; j = 0; for (s = 0; s < nsecs; s++) if (!secs[s].more) { t += secs[s].kids; if (secs[s].kids > k) { k = secs[s].kids; j = s; } } if (t <= MAXFOLD) break; m = bits(secs[j].mask, 27); if (m < k) { secs[j].kind = LETTERS; secs[j].kids = m; } else { secs[j].kind = PLAIN; secs[j].kids = 0; } }
    /* the folders, and the order the games come in: nseq counts lists of games */
    memset(w1(pbuf), 0, 4096); { Fold *o; o = (Fold *)(w2(pfold) + 256); (void)o; }
    nfolds = 1; strcpy(fold(0)->name, "Smart Loader"); { Fold *r = fold(0); r->child = 1; r->nch = npl + 3; }
    for (s = 0; s < nsecs; s++) if (!secs[s].more) { char nm[58]; strcpy(nm, last(dir2(secs[s].dir)->path)); secs[s].base = newfold(nm, 0, 4); }
    m = 0; if (more == 1) m = newfold("More", 0, 4);
    newfold("Favourites", 0, 1); newfold("Recently played", 0, 2); newfold("Search", 0, 3); nseq = 0;
    for (s = 0; s < nsecs; s++) { x = &secs[s]; if (x->more) continue; { u8 up = x->base, q = nseq, un; Fold *g; char nm[58];
        if (x->kind == PLAIN) { foldof[nseq++] = up; }
        else { g = fold(up); g->count = x->total; g->child = nfolds; g->nch = x->kids;
            if (x->kind == LETTERS) { for (j = 0; j < 27; j++) if (x->mask[j >> 3] & (1 << (j & 7))) { nm[0] = 'A' - 1 + j; nm[1] = 0; if (!j) strcpy(nm, "0-9"); foldof[nseq++] = newfold(nm, up, j ? 'A' - 1 + j : '#'); } }
            else { k = kidsof(x->dir, subs, 40, &n); un = k != x->kids; for (j = 0; j <= k; j++) {
                    if (un && (j == k || cmp("Unsorted", last(dir2(subs[j])->path)) < 0)) { dir1(x->dir)->seq = nseq; foldof[nseq++] = newfold("Unsorted", up, 4); un = 0; }
                    if (j == k) break; strcpy(nm, last(dir2(subs[j])->path)); dir1(subs[j])->seq = nseq; if (cnt(x->dir)->own && !strcmp(nm, "Unsorted")) dir1(x->dir)->seq = nseq;
                    { u8 c = nm[0] & 0xdf; foldof[nseq++] = newfold(nm, up, !strcmp(nm, "0-9") ? '#' : !nm[1] && c >= 'A' && c <= 'Z' ? c : 4); } } } }
        x->base = q; } }
    if (more == 1) { for (s = 0; s < nsecs; s++) if (secs[s].more) { secs[s].kind = PLAIN; secs[s].base = nseq; } foldof[nseq++] = m; }
    return 1;
}
static u8 place(void) {                         /* each game's list; and The Hobbit by its H only in the folder H */
    u16 i, d; u8 s, q, l, fl; Dir *e;
    for (i = 0; i < ngames; i++) { Info *f = inf(i); fl = f->flags; if (!(fl & SEEN)) { f->seq = 255; continue; } d = f->dir; l = f->let; e = dir1(d); s = e->sec; q = secs[s].base;
        if (secs[s].kind == LETTERS) q += bits(secs[s].mask, l); else if (secs[s].kind == SUBS) q = e->sub == NONE || d == secs[s].dir ? dir1(secs[s].dir)->seq : dir1(e->sub)->seq;
        inf(i)->seq = q; if (fl & ART) { Fold *g = fold(foldof[q]); if (g->name[1] || (g->name[0] & 0xdf) != 'A' - 1 + l || !l) { if (!getrec(i)) return 0; makekey((char *)rec, keyof(i)); inf(i)->flags &= ~ART; } } }
    return 1;
}

/* ---- the order */
static u8 ka[17], kb[17];
static void load(u8 *k, u16 g) { k[0] = inf(g)->seq; memcpy(k + 1, keyof(g), 16); }
static u8 after(void) { return memcmp(ka, kb, 17) > 0; }     /* is ka after kb? (the same: as they were) */
static u8 sort(void) {
    u16 n = nlive, a, b, i, j, o; u16 ga, gb; u32 w, m, e;
    for (w = 1; w < n; w <<= 1) {
        if (w >= 64) { at(8, 0); out("Sorting "); num((u16)w); }
        for (a = 0; ; ) {
            m = a + w; if (m >= n) break; e = m + w; if (e > n) e = n; b = (u16)m;
            load(ka, oget(pord, b - 1)); load(kb, oget(pord, b));
            if (after()) {
                i = a; j = b; o = a; ga = oget(pord, i); gb = oget(pord, j); load(ka, ga); load(kb, gb);
                for (;;) {
                    if (after()) { oput(ptmp, o++, gb); if (++j == (u16)e) { while (i < b) { ga = oget(pord, i++); oput(ptmp, o++, ga); } break; } gb = oget(pord, j); load(kb, gb); }
                    else { oput(ptmp, o++, ga); if (++i == b) break; ga = oget(pord, i); load(ka, ga); }
                }                               /* (what is left of the second is in its place) */
                for (i = a; i < o; i++) { ga = oget(ptmp, i); oput(pord, i, ga); }
            }
            if (e == n) break; a = (u16)e;
        }
        if (stopkey()) { errmsg = M_BRK; return 0; }
    }
    return 1;
}
static u8 order(void) {
    u16 i, k = 0; for (i = 0; i < nlive; i += 4096) { if (!(pord[i >> 12] = page()) || !(ptmp[i >> 12] = page())) return 0; if (i > 61439U) break; }
    for (i = 0; i < ngames; i++) if (inf(i)->flags & SEEN) oput(pord, k++, i);
    return sort();
}
/* two of a name in a folder: all of the file's own name tells them apart */
static u8 twins(void) {
    u16 a, b, x, y, g, h; u8 any = 0, th, fl, r; u16 d; static char t1[63], b1[112]; u8 e1;
    for (a = 0; a < nlive; a = b) {
        load(ka, oget(pord, a)); r = inf(oget(pord, a))->flags & NEW;
        for (b = a + 1; b < nlive; b++) { g = oget(pord, b); load(kb, g); if (memcmp(ka, kb, 17)) break; if (inf(g)->flags & NEW) r = 1; }
        if (b == a + 1 || !r) continue; r = 0;
        for (x = a; x < b; x++) { Info *f; g = oget(pord, x); f = inf(g); if (!(f->flags & NEW)) continue; d = f->dir; th = f->th; fl = 0; 
            for (y = a; y < b; y++) { if (y == x) continue; h = oget(pord, y); f = inf(h); if (f->dir != d || f->th != th) continue;
                if (!fl) { if (!getrec(g)) return 0; strcpy(t1, (char *)rec); strcpy(b1, (char *)rec + R_FILE); kind(b1); e1 = extat; b1[e1] = 0; }
                if (!getrec(h)) return 0; if (!same(t1, (char *)rec)) { if (!fl) fl = 1; continue; } fl |= TWIN; kind((char *)rec + R_FILE); rec[R_FILE + extat] = 0; if (same(b1, (char *)rec + R_FILE)) fl |= SAMEBASE; }
            if (fl & TWIN) { inf(g)->flags |= fl & (TWIN | SAMEBASE); r = 1; } }
        if (!r) continue; any = 1;
        for (x = a; x < b; x++) { g = oget(pord, x); fl = inf(g)->flags; if (!(fl & TWIN)) continue; if (!getrec(g)) return 0; strcpy(nb, (char *)rec + R_FILE); kind(nb); e1 = extat;
            { u8 l = fl & SAMEBASE ? 56 : 62; if (l > e1) l = e1; memset(rec, 0, 63); memcpy(rec, nb, l); if (fl & SAMEBASE) { rec[l] = ' '; rec[l + 1] = '['; for (r = 0; nb[e1 + 1 + r]; r++) rec[l + 2 + r] = low(nb[e1 + 1 + r]); rec[l + 2 + r] = ']'; } }
            about((char *)rec); makekey((char *)rec + (fl & ART ? kart : 0), keyof(g)); if (!f_seek(htmp, (u32)inf(g)->idx << 8) || !f_write(htmp, rec, 63)) { errmsg = M_WR; return 0; } inf(g)->flags &= ~(TWIN | SAMEBASE); }
    }
    return any ? sort() : 1;
}

u8 makelist(void) { return plan() && place() && order() && twins(); }
