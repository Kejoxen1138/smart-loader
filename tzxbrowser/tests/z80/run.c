/* Runs the built TZXUTIL on a Z80 core with NextZXOS file calls faked:
 * run TZXUTIL tape.tzx out.bin ["r first last"]   (Z80 core: superzazu/z80, MIT) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "z80.h"
static uint8_t m[65536];static z80 z;static FILE*fh[4];
static uint8_t rd(void*u,uint16_t a){return m[a];}static void wr(void*u,uint16_t a,uint8_t v){m[a]=v;}
static uint8_t in(z80*c,uint8_t p){return 255;}static void out(z80*c,uint8_t p,uint8_t v){}
int main(int c,char**v){ /* util tape index */
 z80_init(&z);z.read_byte=rd;z.write_byte=wr;z.port_in=in;z.port_out=out;
 FILE*f=fopen(v[1],"rb");fread(m+0x2000,1,8192,f);fclose(f);
 sprintf((char*)m+0x9000,"%s \"D:/x/y.tzx\"\r",c>4?v[4]:"i");z.h=0x90;z.l=0;z.pc=0x2000;z.sp=0x8000;m[0x8000]=0;m[0x8001]=0;long pos=0;int n=0;
 while(z.pc){ if(z.pc==8){uint16_t r=m[z.sp]|m[z.sp+1]<<8;int fn=m[r];uint16_t hl=z.h<<8|z.l,bc=z.b<<8|z.c,de=z.d<<8|z.e;z.sp+=2;z.pc=r+1;z.cf=0;int a=z.a;n++;
   z.d=z.e=0x55;z.h=z.l=0xaa;
   if(fn==0x9a){int w=z.b&14;int k=w?2:1;fh[k]=fopen(w?v[3]:v[2],w?"wb":"rb");z.a=k;z.b=z.c=0x33;}
   else if(fn==0x9b)fclose(fh[a]);
   else if(fn==0xa1){fseek(fh[a],0,2);long s=ftell(fh[a]);memset(m+hl,0,7);for(int i=0;i<4;i++)m[hl+7+i]=s>>8*i;}
   else if(fn==0x9f){fseek(fh[a],(long)bc<<16|de,0);z.b=z.c=0x44;}
   else if(fn==0x9d){int k=fread(m+hl,1,bc,fh[a]);z.b=k>>8;z.c=k;}
   else if(fn==0x9e){fwrite(m+hl,1,bc,fh[a]);}
   else{printf("fn %02x\n",fn);return 1;}
   continue;}
  z80_step(&z);}
 if(z.cf){printf("ERROR: ");for(uint16_t p=z.h<<8|z.l;;p++){putchar(m[p]&127);if(m[p]&128)break;}puts("");}else printf("ok, %d calls\n",n);
}
