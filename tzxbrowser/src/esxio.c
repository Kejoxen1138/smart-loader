/* NextZXOS dot-command calling convention: RST 8 + hook byte uses HL (not IX)
 * for pointers and L for IXL. AF,BC,DE,HL may be clobbered. See NextZXOS API.
 * The glue uses globals to isolate SDCC calling conventions from ESXDOS. */
#include <stdint.h>
#define BAD_FILE 255
uint8_t io_handle,io_mode,io_error;
uint16_t io_count;
uint32_t io_pos;
const char *io_path;
uint8_t *io_ptr;
static uint8_t statbuf[11];
static void open_raw(void) __naked { __asm
    ld a,#0x2a
    ld hl,(_io_path)
    ld b,a
    ld a,(_io_mode)
    ld b,a
    ld a,#0x2a
    rst 0x08
    .db 0x9a
    jr c,00001$
    ld (_io_handle),a
    xor a
    ld (_io_error),a
    ret
00001$:
    ld (_io_error),a
    ret
__endasm; }
static void close_raw(void) __naked { __asm
    ld a,(_io_handle)
    rst 0x08
    .db 0x9b
    jr c,00002$
    xor a
00002$:
    ld (_io_error),a
    ret
__endasm; }
static void stat_raw(void) __naked { __asm
    ld a,(_io_handle)
    ld hl,(_io_ptr)
    rst 0x08
    .db 0xa1
    jr c,00003$
    xor a
00003$:
    ld (_io_error),a
    ret
__endasm; }
static void seek_raw(void) __naked { __asm
    ld a,(_io_handle)
    ld de,(_io_pos)
    ld bc,(_io_pos+2)
    ld hl,#0
    rst 0x08
    .db 0x9f
    jr c,00004$
    xor a
00004$:
    ld (_io_error),a
    ret
__endasm; }
static void read_raw(void) __naked { __asm
    ld a,(_io_handle)
    ld bc,(_io_count)
    ld hl,(_io_ptr)
    rst 0x08
    .db 0x9d
    ld (_io_count),bc
    jr c,00005$
    xor a
00005$:
    ld (_io_error),a
    ret
__endasm; }
static void write_raw(void) __naked { __asm
    ld a,(_io_handle)
    ld bc,(_io_count)
    ld hl,(_io_ptr)
    rst 0x08
    .db 0x9e
    ld (_io_count),bc
    jr c,00006$
    xor a
00006$:
    ld (_io_error),a
    ret
__endasm; }
uint8_t fs_open(const char *p,uint8_t mode){io_path=p;io_mode=mode;open_raw();return io_error?BAD_FILE:io_handle;}
uint8_t fs_close(uint8_t h){io_handle=h;close_raw();return io_error==0;}
uint8_t fs_size(uint8_t h,uint32_t *n){io_handle=h;io_ptr=statbuf;stat_raw();if(io_error)return 0;*n=(uint32_t)statbuf[7]|((uint32_t)statbuf[8]<<8)|((uint32_t)statbuf[9]<<16)|((uint32_t)statbuf[10]<<24);return 1;}
uint8_t fs_read(uint8_t h,uint32_t p,uint8_t *dst,uint16_t n){io_handle=h;io_pos=p;seek_raw();if(io_error)return 0;io_ptr=dst;io_count=n;read_raw();return io_error==0&&io_count==n;}
uint8_t fs_write(uint8_t h,const uint8_t *src,uint16_t n){io_handle=h;io_ptr=(uint8_t *)src;io_count=n;write_raw();return io_error==0&&io_count==n;}
