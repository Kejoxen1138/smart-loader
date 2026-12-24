/* What the scanner needs from the machine. SPDX-License-Identifier: MIT */
#include <stdint.h>
#include <string.h>
typedef uint8_t u8; typedef uint16_t u16; typedef uint32_t u32;
#define NOFILE 255
#define RD 1
#define WR 0x0e
#define RW 3
#define PAGES 224
extern const char *argp, *errmsg;
extern u8 npages;
u8 newpage(void);                               /* a page, or 0 */
u8 *w1(u8 page); u8 *w2(u8 page);               /* the page, in window 1 or 2 */
u8 f_open(const char *p, u8 mode);
void f_close(u8 h);
u8 f_seek(u8 h, u32 at);                        /* 1: done */
u16 f_read(u8 h, void *to, u16 n);              /* bytes read; to is not in a window */
u8 f_write(u8 h, const void *from, u16 n);
u16 p_read(u8 h, u8 page, u16 at, u16 n);       /* the same, at a place in a page */
u8 p_write(u8 h, u8 page, u16 at, u16 n);
void f_unlink(const char *p); u8 f_rename(const char *a, const char *b); void f_mkdir(const char *p);
u8 d_open(const char *p); u8 d_read(u8 h, u8 *entry);       /* 1: an entry, 0: the end */
void overlay(u8 n);                             /* part n of the code comes to $A000 */
u8 *findlf(u8 *p, u16 n);                        /* the first line feed of n bytes, or 0 */
void putch(u8 c); u8 stopkey(void);
