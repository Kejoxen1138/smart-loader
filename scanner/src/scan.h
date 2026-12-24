/* What the scanner's parts share. SPDX-License-Identifier: MIT */
#include "sys.h"
#define MAXDIRS 8192
#define MAXTOPS 100
#define MAXSECS 208
#define MAXFOLD 80
#define NONE 0xffff
#define HID 0xfffe
typedef struct { u16 idx, dir; u8 let, seq, flags, th; } Info;
enum { NEW = 1, SEEN = 2, MARK = 4, ART = 8, TAPE = 16, WANT = 32, TWIN = 64, SAMEBASE = 128 };
typedef struct { char path[58]; u16 parent, sub; u8 sec, seq; } Dir;
typedef struct { u16 own, total, nd, child, beside, x[3]; } Cnt;
typedef struct { u16 dir, total; u8 kind, kids, more, base; u8 mask[4]; } Sec;
enum { PLAIN, LETTERS, SUBS };
typedef struct { u8 crc[4]; u16 idx; } Slot;
typedef struct { char name[28], pic[12]; u16 first, count; u8 child, nch, parent, key; } Fold;
enum { R_SCR = 63, R_DESC = 75, R_MODE = 87, R_DIR = 88, R_FILE = 146, R_LOOK = 255 };

extern const char M_MEM[], M_WR[], M_NONE[], M_BRK[], M_MANY[], M_READ[];
extern u8 pkey[128], pinf[64], pord[16], ptmp[16], pdir[64], pcnt[16], phash[72], pio, pbuf, pout, pidx, pfold;
extern u16 ngames, nold, nlive, nnew, ndirs, nbad, want;
extern u8 nsecs, ntops, npl, nfolds, nhash, tapmode, changed, nseq, oldfolds;
extern u16 tops[MAXTOPS]; extern Sec secs[MAXSECS]; extern u8 foldof[MAXFOLD + 1], weak[MAXFOLD];
extern u8 hold, htmp, hout, hidx;
extern u8 rec[256]; extern u8 ent[288]; extern char tb[232], nb[232], pt[90];
extern u8 crc[4], dcrc[4]; extern char drv; extern u8 extat; extern u8 kbuf[24], klet, kart, kth;
void out(const char *s);
void at(u8 y, u8 x);
void num(u16 n);
void line(u8 y, const char *s, u16 n);
extern u8 tab0[256], tab1[256], tab2[256], tab3[256]; void crcadd(u8 c); void giveback(u8 p);
u8 page(void);
u8 *keyof(u16 i);
Info *inf(u16 i);
u16 oget(u8 *t, u16 i);
void oput(u8 *t, u16 i, u16 v);
Dir *dir1(u16 i);
Dir *dir2(u16 i);
Cnt *cnt(u16 i);
u8 low(u8 c);
u8 alnum(u8 c);
u8 word(u8 c);
u8 blank(u8 c);
u8 same(const char *a, const char *b);
u8 begins(const char *s, const char *lower);
int8_t cmp(const char *a, const char *b);
void crcinit(void);
void crcstr(const char *s);
void crcnew(void);
Slot *slot(void);
void slotput(u16 idx);
u8 kind(const char *f);
u8 article(const char *t);
void makekey(const char *t, u8 *to);
void about(const char *t);
u8 addgame(u16 idx, u8 flags);
const char *home(const char *f);
Fold *fold(u8 i);
u8 getrec(u16 i);
void cover(u8 f, const char *pic, u8 tape);
/* the parts that take turns at $A000 */
u8 readold(void); void readhidden(void); u8 readtops(void); u8 walk(void);    /* 1: read.c */
u8 makelist(void);                              /* 2: list.c */
u8 writelist(void); void pictures(void);                          /* 3: pics.c */
