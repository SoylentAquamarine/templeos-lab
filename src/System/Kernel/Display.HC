U0 GrSizeInit()
{//The drawing size: the one asked for in VIDEO.TXT (f[8],f[9], from the loader), else the UEFI
//screen's own; never larger than the screen, in whole 8x8 text cells, at most 1920x1200. The
//display driver enlarges a smaller picture to fill the screen (GrDisp.HC).
//640x480 for old BIOS (VGA) start, or when the loader sets mode bit 0 (VIDEO.TXT "scaled").
  U32 *f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+
	46*sizeof(CMemE820);
  I64 w,h;
  gr_width=640;
  gr_height=480;
  if (f[0]!='TEFI' || f[1]&1) return;
  w=f[4];
  h=f[5];
  if (f[8]>=640 && f[9]>=480 && f[8]<=w && f[9]<=h) {
    w=f[8];
    h=f[9];
  }
  w&=~7;
  h&=~7;
  if (w>1920) w=1920;
  if (h>1200) h=1200;
  if (w<640 || h<480) return;
  gr_width=w;
  gr_height=h;
}

#include "FontBoot"

U8 *raw_efi_fb=NULL,raw_efi_chars[4800];
I64 raw_efi_height=0,raw_efi_rows=0,raw_efi_top=0,raw_efi_pos=0;
Bool raw_efi_fixed=FALSE;
I64 raw_efi_state=0,raw_efi_pitch=0,raw_efi_s=1,raw_efi_x0=0,raw_efi_y0=0;

#include "BootInks"

//Shared with Adam by symbol lookup (stage one runs on an older kernel).
//Visible picture, recording enabled, address of the zero-terminated transcript.
I64 boot_screen[3]={0,0,0};
I64 sys_key_hold=0;	//1: a login screen is up, and no Ctrl-Alt-letter key does anything. Restarting still works.
			//2: a user without full rights is logged in. Not the debugger then.
			//In no header: Adam finds it by its name (WinMgr.HC, Once.HC), and a header would hide that
I64 boot_progress=0; //cnts.jiffies at the last start-up output
U8 *boot_revealed_by=NULL; //Code address that uncovered the text, for finding out why

U8 boot_palette[4]={LTGRAY,BLACK,BROWN,WHITE};

Bool BootEfi()
{//Did the UEFI loader leave a screen to draw on?
  U32 *f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+
	46*sizeof(CMemE820);
  return f[0]=='TEFI';
}

U0 BootVga()
{//Build one plane at a time in the raw console's scratch image.
  U8 *plane=text.raw_scrn_image,*msg="press a key to watch the start-up";
  I64 bit,i,j,n,pos,x,y,col=(80-StrLen(msg))/2;
  for (bit=0;bit<4;bit++) {
    MemSet(plane,0,38400);
    pos=0;
    for (i=0;i<sizeof(boot_inks);i++) {
      n=(boot_inks[i]&63)+1;
      if (boot_palette[boot_inks[i]>>6]&(1<<bit)) {
	for (j=0;j<n;j++) {
	  x=240+pos%160;
	  y=171+pos/160;
	  plane[y*80+x/8]|=128>>(x&7);
	  pos++;
	}
      } else
	pos+=n;
    }
    if (bit<3) {
      MemSet(plane,255,171*80);
      MemSet(plane+309*80,255,171*80);
      for (y=171;y<309;y++) {
	MemSet(plane+y*80,255,30);
	MemSet(plane+y*80+50,255,30);
      }
      for (i=0;msg[i];i++)
	for (j=0;j<16;j++)
	  plane[(444+j)*80+col+i]=~raw_efi_font[msg[i]*16+j];
    }
    OutU8(VGAP_IDX,VGAR_MAP_MASK);
    OutU8(VGAP_DATA,1<<bit);
    MemCpy(text.vga_alias,plane,38400);
  }
  OutU8(VGAP_DATA,15);
  MemSet(plane,0,38400);
}

Bool RawEfiInit()
{//Find the framebuffer the UEFI loader left after the E820 table.
  U32 *f;
  I64 w,h;
  if (raw_efi_state) return raw_efi_state==1;
  if (!dev.uncached_alias) return FALSE;
  raw_efi_state=2;
  f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+
	46*sizeof(CMemE820);
  if (f[0]!='TEFI') return FALSE;
  w=f[4]; raw_efi_height=h=f[5]; raw_efi_pitch=f[6]*4;
  if (w<gr_width || h<gr_height) return FALSE;
  raw_efi_s=w/640;
  if (!raw_efi_s) return FALSE;
  raw_efi_rows=h/(16*raw_efi_s);
  if (!raw_efi_rows || raw_efi_pitch<w*4) return FALSE;
  if (raw_efi_rows>60) raw_efi_rows=60;
  raw_efi_x0=(w-640*raw_efi_s)/2;
  raw_efi_y0=(h-raw_efi_rows*16*raw_efi_s)/2;
  MemSet(raw_efi_chars,CH_SPACE,4800);
//Newer Intel graphics have it above 4 GB, where the uncached alias ends
  raw_efi_fb=MmioMap(f[2]|f[3]<<32,raw_efi_pitch*h);
  if (!raw_efi_fb) return FALSE;
  if (!boot_screen[0]) MemSetU32(raw_efi_fb,0,raw_efi_pitch/4*h);
  raw_efi_state=1;
  return TRUE;
}

U0 RawEfiCell(I64 row,I64 col)
{//The same viewport applies to incremental writes and full redraws.
  I64 i,k,j,m,b,s=raw_efi_s;
  U32 v,*p;
  U8 *src;
  if (boot_screen[0]) return;
  if (row<raw_efi_top || row>=raw_efi_top+raw_efi_rows) return;
  src=raw_efi_font+raw_efi_chars[row*80+col]*16;
  row-=raw_efi_top;
  for (i=0;i<16;i++) {
    b=src[i];
    for (k=0;k<8;k++) {
      if (b&(0x80>>k))
	v=0xFFFFFF;
      else
	v=0;
      for (j=0;j<s;j++) {
	p=raw_efi_fb+(raw_efi_y0+(row*16+i)*s+j)*raw_efi_pitch+
	      (raw_efi_x0+(col*8+k)*s)*4;
	for (m=0;m<s;m++)
	  p[m]=v;
      }
    }
  }
}

U0 RawEfiAll()
{
  I64 r,c;
  for (r=raw_efi_top;r<raw_efi_top+raw_efi_rows;r++)
    for (c=0;c<80;c++)
      RawEfiCell(r,c);
}

//A bar below the start-up picture: how long this start has taken, of the time the last good one
//took. Only on the UEFI loader's screen.
I64 boot_bar_len=10*JIFFY_FREQ,boot_bar_x=0,boot_bar_y=0,boot_bar_s=0,boot_bar_done=0,boot_bar_format=1;
#define BOOT_BAR_W	240	//As wide as the picture
#define BOOT_BAR_H	5

U0 BootBarBox(I64 x,I64 n,U32 rgb)
{//Dots x to x+n-1 of the bar, before enlarging
  I64 i,s=boot_bar_s;
  if (!boot_bar_format) rgb=rgb&0xFF00|(rgb&0xFF)<<16|rgb>>16;
  for (i=0;i<BOOT_BAR_H*s;i++)
    MemSetU32(raw_efi_fb+(boot_bar_y+i)*raw_efi_pitch+(boot_bar_x+x*s)*4,rgb,n*s);
}

U0 BootBarInit(I64 w,I64 h,I64 format)
{//The same places as LdrSplashDraw in Boot/UEFI/LdrSplash.HC
  boot_bar_format=format;	//1: blue in the low byte, 0: red
  boot_bar_s=1;
  if (w>=800 && h>=800) boot_bar_s=2;
  boot_bar_x=(w-BOOT_BAR_W*boot_bar_s)/2;
  boot_bar_y=(h+207*boot_bar_s)/2+18*boot_bar_s;
  BootBarBox(0,BOOT_BAR_W,0xEADCC8);
}

U0 BootBarTick()
{//From the timer, a thousand times a second
  I64 n;
  if (!boot_bar_s || !boot_screen[0]) return;
  n=cnts.jiffies*BOOT_BAR_W/boot_bar_len;
  if (n>BOOT_BAR_W*95/100) n=BOOT_BAR_W*95/100;	//It waits there for the desktop
  if (n>boot_bar_done) {
    BootBarBox(boot_bar_done,n-boot_bar_done,0xC8622B);
    boot_bar_done=n;
  }
}

U0 BootReveal()
{//Usable from the timer, keyboard and debugger without allocation or waiting on Adam.
  if (!boot_screen[0] || !LBtr(&boot_screen[0],0)) return;
  boot_revealed_by=Caller;
  if (raw_efi_state==1) {
    MemSetU32(raw_efi_fb,0,raw_efi_pitch*raw_efi_height/4);
    RawEfiAll;
  } else {
    OutU8(VGAP_IDX,VGAR_MAP_MASK);
    OutU8(VGAP_DATA,15);
    MemCpy(text.vga_alias,text.raw_scrn_image,38400);
  }
  LBts(&sys_semas[SEMA_FLUSH_VGA_IMAGE],0);
}

U0 BootScreenInit()
{
  U32 *f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+
	46*sizeof(CMemE820);
  if (sys_boot_blk==2 || sys_boot_blk==3 || !Bt(&sys_run_level,RLf_VGA)) return;
  boot_screen[2]=CAlloc(0x100001);
  boot_screen[1]=1;
  if (f[0]=='TEFI') {
    if (f[1]&4) {
      boot_screen[0]=1;
      if (RawEfiInit) BootBarInit(f[4],f[5],f[7]);
      else boot_screen[0]=0;
    }
  } else {
    BootVga;
    boot_screen[0]=1;
  }
}

U0 RawEfiPut(I64 ch)
{//The desktop can be wider than 80 columns. Wrap this console independently.
  I64 row,col,stop=80;
  Bool redraw=FALSE;
  Bool erase=ch==CH_BACKSPACE;
  if (erase) {
    if (raw_efi_pos) raw_efi_pos--;
    ch=CH_SPACE;
  } else if (ch=='\n' || ch=='\t') {
    if (ch=='\t') stop=8;
    do RawEfiPut(CH_SPACE);
    while (raw_efi_pos % stop);
    return;
  } else if (!Bt(char_bmp_displayable,ch))
    return;

  if (raw_efi_pos>=4800) {
    MemCpy(raw_efi_chars,raw_efi_chars+80,4720);
    MemSet(raw_efi_chars+4720,CH_SPACE,80);
    raw_efi_pos-=80;
    redraw=TRUE;
  }
  row=raw_efi_pos/80;
  col=raw_efi_pos%80;
  if (row<raw_efi_top) {
    raw_efi_top=row;
    redraw=TRUE;
  } else if (row>=raw_efi_top+raw_efi_rows) {
    raw_efi_top=row+1-raw_efi_rows;
    redraw=TRUE;
  }
  raw_efi_chars[raw_efi_pos]=ch;
  if (!erase) raw_efi_pos++;
  if (redraw)
    RawEfiAll;
  else
    RawEfiCell(row,col);
}

U0 RawImageChar(I64 ch)
{
  I64 i,row,col;
  U8 *ptr,*ptr1,*ptr2;
  //Old VGA memory is not on screen under the picture or with a UEFI framebuffer. Port and
  //memory writes to it are slow: in QEMU they made a UEFI start-up take a minute longer.
  Bool vga=!boot_screen[0] && raw_efi_state!=1;

  if (ch=='\t') {
    RawImageChar(CH_SPACE);
    while (text.raw_col & 7)
      RawImageChar(CH_SPACE);
  } else if (ch==CH_BACKSPACE) {
    text.raw_col--;
    RawImageChar(CH_SPACE);
    text.raw_col--;
  } else if (ch=='\n') {
    RawImageChar(CH_SPACE);
    while (text.raw_col % text.cols)
      RawImageChar(CH_SPACE);

  } else if (Bt(char_bmp_displayable,ch)) {
    row=text.raw_col/text.cols%text.rows;
    col=text.raw_col%text.cols;
    if (!Bt(&sys_run_level,RLf_VGA)) { //if text mode
      if (text.raw_flags&RWF_SCROLL && text.raw_col && !row && !col) {
	MemCpy(text.vga_text_alias,text.vga_text_alias+text.cols*2,
	      text.cols*(text.rows-1)*2);
	MemSet(text.vga_text_alias+text.cols*(text.rows-1)*2,0,text.cols*2);
	text.raw_col-=text.cols;
	row=text.rows-1;
      }
      ptr=text.vga_text_alias+(row*text.cols+col)*2;
      ptr[0]=ch;
      ptr[1]=BLACK<<4+WHITE;
    } else {
      if (vga) {
	OutU8(VGAP_IDX,VGAR_MAP_MASK);
	OutU8(VGAP_DATA,0x0F); //All planes -- WHITE
      }
      if (text.raw_flags&RWF_SCROLL && text.raw_col && !row && !col) {
//Scroll cached image
	MemCpy(text.raw_scrn_image,
	      text.raw_scrn_image+gr_width*FONT_HEIGHT>>3,
	      gr_width*(gr_height-FONT_HEIGHT)>>3);
	MemSet(text.raw_scrn_image+gr_width*(gr_height-FONT_HEIGHT)>>3,0,
	      gr_width*FONT_HEIGHT>>3);

	if (vga) MemCpy(text.vga_alias,text.raw_scrn_image,gr_width*gr_height>>3);
	text.raw_col-=text.cols;
	row=text.rows-1;
      }
      PUSHFD
      CLI
      ptr=ptr1=col+row*gr_width*FONT_HEIGHT>>3;
      ptr+=text.vga_alias;
      ptr1+=text.raw_scrn_image; //Write to cached image as well
      ptr2=&text.font[ch&255];
      for (i=0;i<FONT_HEIGHT;i++) {
	*ptr1=rev_bits_table[*ptr2++];
	if (vga) *ptr=*ptr1;
	ptr+=gr_width>>3;
	ptr1+=gr_width>>3;
      }
      if (raw_efi_fixed && raw_efi_state==1 && 0<=row<raw_efi_rows && 0<=col<80) {
	row+=raw_efi_top;
	raw_efi_chars[row*80+col]=ch;
	RawEfiCell(row,col);
      }
      POPFD
    }
    text.raw_col++;
  }
}

U0 RawPutChar(I64 ch)
{/*For RAW output during boot and in debugger.

See $LK,"GrUpdateTextFG",A="MN:GrUpdateTextFG"$ for
the normal scrn text output routine.

See also $LK,"GrUpdateScrn",A="MN:GrUpdateScrn"$().
*/
  if (!(text.raw_flags&RWF_SHOW_DOLLAR)) {
    if (ch=='$$') {
      if (text.raw_flags&RWF_IN_DOLLAR) {
	text.raw_flags&=~RWF_IN_DOLLAR;
	if (!(text.raw_flags & RWF_LAST_DOLLAR)) {
	  text.raw_flags&=~RWF_LAST_DOLLAR;
	  return;
	}
      } else {
	text.raw_flags|=RWF_IN_DOLLAR|RWF_LAST_DOLLAR;
	return;
      }
    }
    text.raw_flags&=~RWF_LAST_DOLLAR;
    if (text.raw_flags&RWF_IN_DOLLAR)
      return;
  }
  if (Bt(&sys_run_level,RLf_VGA)) {
    PUSHFD
    CLI
    if (RawEfiInit && !raw_efi_fixed) RawEfiPut(ch);
    POPFD
  }
  RawImageChar(ch);
}

U0 VGAFlush()
{//Flush winmgr vga cache, so updates whole scrn.
  LBts(&sys_semas[SEMA_FLUSH_VGA_IMAGE],0);
}

U0 WinDerivedValsUpdate(CTask *task)
{//Those things calculated from other variables.
  if (!task) task=Fs;
  //Assert: This is called with TASKf_TASK_LOCK set
  PUSHFD
  CLI
  task->win_width =task->win_right-task->win_left+1;
  task->win_height=task->win_bottom-task->win_top+1;
  task->pix_left	=FONT_WIDTH*task->win_left;
  task->pix_right	=FONT_WIDTH*(task->win_right+1)-1;
  task->pix_width	=task->pix_right-task->pix_left+1;
  task->pix_top		=FONT_HEIGHT*task->win_top;
  task->pix_bottom	=FONT_HEIGHT*(task->win_bottom+1)-1;
  task->pix_height	=task->pix_bottom-task->pix_top+1;
  POPFD
}

Bool WinInside(I64 x,I64 y,CTask *task=NULL,I64 border=0)
{//Is pixel (x,y) inside task's win? Border to FONT_WIDTH.
  if (!task) task=Fs;
  if (TaskValidate(task) && Bt(&task->display_flags,DISPLAYf_SHOW)) {
    if (Bt(&task->display_flags,DISPLAYf_NO_BORDER))
      border=0;
    if (task->pix_left-border<=x<=task->pix_right+border &&
	  task->pix_top-border<=y<=task->pix_bottom+border)
      return TRUE;
  }
  return FALSE;
}
