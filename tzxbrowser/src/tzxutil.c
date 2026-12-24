/* TZXBrowser core, for NextZXOS and host regression tests. No game code included.
 * Parses physical TZX block boundaries. Exports a byte-exact inclusive range.
 * NextZXOS backend uses raw esxDOS calls; host backend is used by tests.
 */
#include <stdint.h>
#include <stddef.h>
#include <string.h>
#ifdef HOST
#include <stdio.h>
#include <stdlib.h>
typedef FILE *File;
#define BAD_FILE NULL
#else
typedef uint8_t File;
#define BAD_FILE 255
extern File fs_open(const char *, uint8_t);
extern uint8_t fs_close(File);
extern uint8_t fs_size(File, uint32_t *);
extern uint8_t fs_read(File, uint32_t, uint8_t *, uint16_t);
extern uint8_t fs_write(File, const uint8_t *, uint16_t);
#endif
#define READ_MODE 1
#define NEW_MODE 6
#define REPLACE_MODE 14
#define RECORD_SIZE 32u
#define MAX_BLOCKS 9999u
#define MAX_PATH 256u
#define MAX_TAPE 0x7ffffffful
#define INDEX_PATH "C:/TZXBROW/INDEX.BIN"
#define PLAY_PATH "C:/TZXBROW/PLAY.TZX"

#ifdef HOST
static File fs_open(const char *p, uint8_t mode){ return fopen(p,mode==READ_MODE?"rb":mode==NEW_MODE?"wbx":"wb"); }
static uint8_t fs_close(File f){ return fclose(f)==0; }
static uint8_t fs_size(File f,uint32_t *n){ long p; if(fseek(f,0,SEEK_END)||(p=ftell(f))<0||(unsigned long)p>MAX_TAPE)return 0; *n=(uint32_t)p; return 1; }
static uint8_t fs_read(File f,uint32_t p,uint8_t *b,uint16_t n){ return fseek(f,(long)p,SEEK_SET)==0&&fread(b,1,n,f)==n; }
static uint8_t fs_write(File f,const uint8_t *b,uint16_t n){ return fwrite(b,1,n,f)==n; }
#endif

typedef struct { uint32_t start,end,payload,payload_size; uint8_t id,mark; char label[24]; } Block;
static uint8_t buf[256], header[10];
static Block b;
static const char *error;
static uint16_t u16(const uint8_t *p){return (uint16_t)p[0]+((uint16_t)p[1]<<8);}
static uint32_t u24(const uint8_t *p){return u16(p)+((uint32_t)p[2]<<16);}
static uint32_t u32(const uint8_t *p){return u24(p)+((uint32_t)p[3]<<24);}
static uint8_t fail(const char *s){error=s;return 0;}
/* SDCC 4.2 builds a 32-bit argument taken from b wrongly (its top byte is a copy
 * of the next one), which broke every tape with a header past 64K. Read a block's
 * payload with this: the position is copied to a plain variable first. */
static uint32_t at;
static uint8_t bounded(File f,uint32_t size,uint32_t p,uint8_t *dst,uint16_t n);
static uint8_t payload(File f,uint32_t size,uint8_t n){at=b.payload;return bounded(f,size,at,buf,n);}
static uint8_t bounded(File f,uint32_t size,uint32_t p,uint8_t *dst,uint16_t n){
    if(p>size||(uint32_t)n>size-p)return fail("Truncated TZX block");
    if(!fs_read(f,p,dst,n))return fail("SD read error");return 1;
}
static uint8_t read_header(File f,uint32_t size){
    if(!bounded(f,size,0,header,10))return 0;
    if(memcmp(header,"ZXTape!\032",8)!=0||header[8]!=1)return fail("Not a TZX v1 tape");return 1;
}
static void label(const char *s){ size_t n=strlen(s); if(n>23)n=23; memcpy(b.label,s,n); b.label[n]=0; }
static void text_label(const char *prefix,const uint8_t *src,uint8_t n){
    uint8_t i=0,k=0; while(prefix[i]&&i<23){b.label[i]=prefix[i];i++;}
    while(k<n&&i<23){uint8_t c=src[k++];b.label[i++]=(c>=32&&c<=126)?(char)c:'?';} b.label[i]=0;
}
static uint8_t identify_header(File f,uint32_t size,uint8_t fullbits){
    uint8_t i,x=0;
    /* Some tapes have a byte or more after the checksum. The ROM never reads it. */
    if(!fullbits||b.payload_size<19||b.payload_size>39)return 1;
    if(!payload(f,size,19))return 0;
    for(i=0;i<19;i++)x^=buf[i];
    if(x||buf[0]||buf[1]>3)return 1;
    switch(buf[1]){case 0:b.mark='P';text_label("BASIC ",buf+2,10);break;
      case 1:text_label("NUM ",buf+2,10);break; case 2:text_label("CHAR ",buf+2,10);break;
      default:text_label("CODE ",buf+2,10);break;}return 1;
}
/* Table encodes the documented TZX 1.20 body prefix and length field.
 * A length width of zero means fixed size. 0x13 and 0x26 have 2-byte
 * records; 0x33 has 3-byte records. The remainder use literal lengths. */
typedef struct { uint8_t id,prefix,off,width,scale,mark; const char *name; } Spec;
static const Spec specs[]={
 {0x10,4,2,2,1,' ',"ROM data"},{0x11,18,15,3,1,' ',"Turbo data"},
 {0x12,4,0,0,1,' ',"Pure tone"},{0x13,1,0,1,2,' ',"Pulse sequence"},
 {0x14,10,7,3,1,' ',"Pure data"},{0x15,8,5,3,1,' ',"Direct recording"},
 {0x16,4,0,4,1,' ',"C64 data"},{0x17,4,0,4,1,' ',"C64 turbo"},
 {0x18,4,0,4,1,' ',"CSW recording"},{0x19,4,0,4,1,' ',"Generalized data"},
 {0x20,2,0,0,1,' ',"Pause"},{0x21,1,0,1,1,'G',"Group"},
 {0x22,0,0,0,1,' ',"Group end"},{0x23,2,0,0,1,'!',"Jump"},
 {0x24,2,0,0,1,'!',"Loop start"},{0x25,0,0,0,1,'!',"Loop end"},
 {0x26,2,0,2,2,'!',"Call sequence"},{0x27,0,0,0,1,'!',"Return from call"},
 {0x28,2,0,2,1,'!',"Select block"},{0x2a,4,0,4,1,'S',"Stop in 48K"},
 {0x2b,4,0,4,1,' ',"Signal level"},{0x30,1,0,1,1,'T',"Text"},
 {0x31,2,1,1,1,'T',"Message"},{0x32,2,0,2,1,' ',"Archive metadata"},
 {0x33,1,0,1,3,' ',"Hardware info"},{0x34,8,0,0,1,' ',"Emulation info"},
 {0x35,20,16,4,1,' ',"Custom metadata"},{0x40,4,1,3,1,'!',"Snapshot"},
 {0x4b,4,0,4,1,' ',"Kansas City data"},{0x5a,9,0,0,1,' ',"Tape glue"}
};
static uint8_t block_at(File f,uint32_t size,uint32_t p){
    const Spec *s; uint8_t i,w,bits=8; uint32_t n=0,body=p+1;
    if(!bounded(f,size,p,buf,1))return 0;
    b.id=buf[0];b.start=p;
    for(i=0;i<sizeof specs/sizeof specs[0];i++)if(specs[i].id==b.id)break;
    if(i==sizeof specs/sizeof specs[0])return fail("Unknown TZX block ID");
    s=&specs[i];b.mark=s->mark;label(s->name);
    if(s->prefix&&!bounded(f,size,body,buf,s->prefix))return 0;
    w=s->width;
    if(w==1)n=buf[s->off];else if(w==2)n=u16(buf+s->off);else if(w==3)n=u24(buf+s->off);else if(w==4)n=u32(buf+s->off);
    if(s->scale==2)n+=n;else if(s->scale==3)n+=n+n;
    if(s->prefix>size-body||n>size-body-s->prefix)return fail("Truncated or bad length");
    b.payload=body+s->prefix;b.payload_size=n;b.end=b.payload+n;
    if(b.id==0x11)bits=buf[12];
    if(b.id==0x20&&!u16(buf)){b.mark='S';label("STOP TAPE");}
    if((b.id==0x10||b.id==0x11)&&!identify_header(f,size,bits==8))return 0;
    if((b.id==0x21||b.id==0x30||b.id==0x31)&&n){uint8_t k=n>23?23:(uint8_t)n;
      if(!payload(f,size,k))return 0;
      text_label(b.id==0x21?"GROUP ":b.id==0x30?"TEXT ":"MSG ",buf,k);}
    return 1;
}
static void record(uint16_t idx){
    uint8_t k=5,i; uint16_t n=idx; memset(buf,' ',RECORD_SIZE);
    do{buf[--k]=(uint8_t)('0'+n%10);n/=10;}while(k);
    buf[6]=b.mark; for(i=0;b.label[i]&&i<23;i++)buf[8+i]=(uint8_t)b.label[i];
    /* Last byte remains space; no line breaks or control chars. */
}
/* First pass validates all boundaries and flow. For slices we deliberately
 * refuse jumps/calls/selects/snapshots in the slice (relative control-flow
 * semantics can depend on other blocks). Complete balanced loops are allowed. */
static uint8_t scan(File in,uint32_t size,uint16_t first,uint16_t last,
    uint16_t *count,uint32_t *from,uint32_t *to,uint8_t *restricted){
    uint32_t p=10; uint16_t k=0,depth=0; uint8_t risk=0;
    *count=0;*from=0;*to=0;*restricted=0;
    if(!read_header(in,size))return 0;
    while(p<size){
        if(++k>MAX_BLOCKS)return fail("Too many TZX blocks");
        if(!block_at(in,size,p))return 0;
        if(k==first){*from=p;if(depth)risk=1;}
        if(b.id==0x24){if(depth==65535)return fail("Loop nesting too deep");depth++;}
        if(b.id==0x25){if(!depth)return fail("Unmatched loop end");depth--;}
        if(first&&k>=first&&(last==0||k<=last)){
            if(b.id==0x23||b.id==0x26||b.id==0x27||b.id==0x28||b.id==0x40)risk=1;
            *to=b.end;
            if(last&&k==last&&depth)risk=1;
        }
        p=b.end;
    }
    if(depth)return fail("Unclosed TZX loop");
    if(!k)return fail("Empty TZX tape");
    *count=k;
    if(first&&(first>k||(last&&last>k)||(last&&last<first)))return fail("Invalid block range");
    *restricted=risk;return 1;
}
/* A STOP ends a program only if another BASIC program is what follows. If more
 * data does, it is a multiload's pause before its next level. */
static uint8_t check_stop(File in,uint32_t size){
    uint32_t p=b.end,start=b.start; uint8_t more=0;
    while(p<size){
        if(!block_at(in,size,p))return 0;
        if((b.id>=0x10&&b.id<=0x19)||b.id==0x4b){more=b.mark!='P';break;}
        p=b.end;
    }
    if(!block_at(in,size,start))return 0;
    if(more){b.mark=' ';label("Pause for more data");}
    return 1;
}
static uint8_t make_index(File in,uint32_t size,const char *outpath){
    File out; uint32_t p=10,from,to;uint16_t k=0,count;uint8_t risk,ok=1;
    if(!scan(in,size,0,0,&count,&from,&to,&risk))return 0;
    out=fs_open(outpath,REPLACE_MODE);if(out==BAD_FILE)return fail("Cannot create index");
    while(p<size){if(!block_at(in,size,p)){ok=0;break;}if(b.mark=='S'&&b.id==0x20&&!check_stop(in,size)){ok=0;break;}record(++k);if(!fs_write(out,buf,RECORD_SIZE)){ok=fail("Index write failed");break;}p=b.end;}
    if(!fs_close(out)&&ok)ok=fail("Index close failed");return ok;
}
static uint8_t cut(File in,uint32_t size,uint16_t first,uint16_t last,const char *outpath,uint8_t replace){
    uint32_t from,to,p;uint16_t count,amount;uint8_t risk,ok=1;File out;
    if(!first)return fail("Block must be >= 1");
    if(!scan(in,size,first,last,&count,&from,&to,&risk))return 0;
    if(risk&&(first!=1||(last&&last!=count)))return fail("Range has TZX control flow");
    /* Default is create-new. The explicit r mode may replace its own scratch. */
    out=fs_open(outpath,replace?REPLACE_MODE:NEW_MODE);if(out==BAD_FILE)return fail("Cannot create output tape");
    if(!fs_write(out,header,10))ok=fail("Output header failed");
    for(p=from;ok&&p<to;p+=amount){amount=(to-p>sizeof buf)?sizeof buf:(uint16_t)(to-p);
      if(!fs_read(in,p,buf,amount)||!fs_write(out,buf,amount))ok=fail("Tape copy failed");}
    if(!fs_close(out)&&ok)ok=fail("Output close failed");return ok;
}
static uint8_t run(const char *mode,const char *inpath,uint16_t start,uint16_t end,const char *outpath){
    uint32_t size;File in;uint8_t ok;
    error="Unknown failure";in=fs_open(inpath,READ_MODE);if(in==BAD_FILE)return fail("Cannot open source tape");
    if(!fs_size(in,&size)||size>MAX_TAPE)ok=fail("Cannot read tape size");
    else if(mode[0]=='i')ok=make_index(in,size,outpath);else ok=cut(in,size,start,end,outpath,mode[0]=='r');
    if(!fs_close(in)&&ok)ok=fail("Input close failed");return ok;
}
#ifdef HOST
static uint8_t host_num(const char *p,uint16_t *n){uint16_t v=0;if(!*p)return 0;while(*p){if(*p<'0'||*p>'9'||v>999)return 0;v=v*10+*p++-'0';}*n=v;return 1;}
int main(int argc,char **argv){uint8_t ok;uint16_t a,z;
    if(argc==4&&!strcmp(argv[1],"index"))ok=run("i",argv[2],0,0,argv[3]);
    else if(argc==6&&!strcmp(argv[1],"cut")&&host_num(argv[3],&a)&&host_num(argv[4],&z))ok=run("c",argv[2],a,z,argv[5]);
    else {fprintf(stderr,"Usage: tzxutil index input.tzx index.bin OR tzxutil cut input.tzx first last out.tzx\n");return 2;}
    if(!ok){fprintf(stderr,"%s\n",error);return 1;}return 0;}
#else
/* No standard CRT. crt0.s sets command_line from HL and calls program. */
const char *command_line;
uint8_t exit_status;
char errtext[48];
static char path[MAX_PATH],tok[16];
static const char *arg;
static uint8_t parse_word(char *dst,uint16_t cap){
    uint16_t n=0;uint8_t quote=0,c;
    while(*arg==' ')arg++;
    if(*arg=='"'){quote=1;arg++;}
    while((c=(uint8_t)*arg)!=0&&c!=13&&(quote?c!='"':c!=' '&&c!=':')){
        if(n+1>=cap)return 0;dst[n++]=(char)c;arg++;}
    if(quote){if(*arg!='"')return 0;arg++;}dst[n]=0;return n!=0;
}
static uint8_t number(uint16_t *result){uint16_t n=0;uint8_t i=0,c;if(!parse_word(tok,sizeof tok))return 0;while((c=tok[i++])){if(c<'0'||c>'9'||n>999)return 0;n=n*10+c-'0';}*result=n;return 1;}
/* Reject aliases and relative components. Scratch folder uses an 8.3 name,
 * so selecting it with a short-name alias cannot bypass the check. */
static uint8_t valid_source(const char *p){
    const char *q,*s="TZXBROW/";uint8_t x,y;
    x=(uint8_t)p[0];if(x>='a'&&x<='z')x-=32;
    if(x<'A'||x>'Z'||p[1]!=':'||p[2]!='/')return 0;
    for(q=p+3;*q;q++){
        if(*q=='\\'||*q==':'||(*q=='/'&&(q==p+3||q[-1]=='/')))return 0;
        if(*q=='.'&&(q==p+3||q[-1]=='/')&&(q[1]=='/'||q[1]==0||(q[1]=='.'&&(q[2]=='/'||q[2]==0))))return 0;
    }
    if(q==p+3||q[-1]=='/')return 0;
    if(x!='C')return 1;
    q=p+3;while(*s){y=(uint8_t)*q++;if(y>='a'&&y<='z')y-=32;if(y!=(uint8_t)*s++)return 1;}
    return 0;
}
void program(void){uint16_t a=0,z=0;uint8_t mode,ok=0,i;const char *msg;
    exit_status=1;error="Syntax: i path OR c/r first last path";
    if(command_line){arg=command_line;if(parse_word(tok,sizeof tok)){
        mode=(uint8_t)tok[0];if(tok[1]==0&&(mode=='i'||mode=='c'||mode=='r')&&
        (mode=='i'||(number(&a)&&number(&z)))&&parse_word(path,sizeof path)){
            while(*arg==' ')arg++;
            if(*arg&&*arg!=13)error="Unexpected command arguments";
            else if(!valid_source(path))error="Use full path outside C:/TZXBROW";
            else if(mode=='i')ok=run("i",path,0,0,INDEX_PATH);
            else ok=run(mode=='r'?"r":"c",path,a,z,PLAY_PATH);
        }
    }}
    if(ok){exit_status=0;return;}
    msg=error;for(i=0;i<sizeof errtext-1&&msg[i];i++)errtext[i]=msg[i];
    if(!i){errtext[0]='?';i=1;}errtext[i-1]|=(char)0x80;errtext[i]=0;
}
#endif
