"""Build changed files for the disposable TempleStorage IDE clone only."""
import sys
from pathlib import Path
base=Path(sys.argv[1])/'Kernel'/'BlkDev'
out=Path(sys.argv[2])
out.mkdir(exist_ok=True)
def patch(name,*edits):
    f=name+'.HC'
    s=(base/f).read_bytes().decode('latin1')
    for old,new in edits:
        assert s.count(old)==1,(name,old)
        s=s.replace(old,new)
    (out/f).write_bytes(s.encode('latin1'))

patch('DskBlkDev',('Bool BlkDevLock(','''#define BDT_NVME 6
Bool BlkDevLock('''),('bd->type<BDT_TYPES_NUM','bd->type<=BDT_NVME'),
('if (Let2BlkDevType(first_drv_let)!=type)',"if (Let2BlkDevType(first_drv_let)!=type && !(first_drv_let=='L' && type==BDT_NVME))"),
('switch (bd->type) {','''switch (bd->type) {
      case BDT_NVME:
        if (!bd->RAM_dsk) throw('BlkDev');
        res=TRUE;
        break;'''))
patch('DskDrv',('blkdev_text_attr[BDT_TYPES_NUM]','blkdev_text_attr[BDT_TYPES_NUM+1]'),('LTRED,LTBLUE};','LTRED,LTBLUE,LTCYAN};'))
# Keep the existing kernel ABI. For type 6 the unused RAM disk field
# points to a resident transport callback owned by Adam.
def dispatch(write):
    return f"""case BDT_NVME:
          if (!bd->RAM_dsk || blk<0 || cnt>bd->max_blk+1 || blk>bd->max_blk+1-cnt)
            throw('NvRange');
          nv_cb=bd->RAM_dsk;
          if (!(*nv_cb)(buf,blk,cnt,{write}))
            throw('NvIO');
          break;
        case BDT_RAM:"""
s=(base/'DskBlk.HC').read_text(encoding='latin1')
assert s.count('case BDT_RAM:')==2 and s.count('Bool res=TRUE,unlock;')==2
s=s.replace('Bool res=TRUE,unlock;', 'Bool res=TRUE,unlock;\n  Bool (*nv_cb)(U8 *buf,I64 blk,I64 cnt,Bool wr);')
a,b,c=s.split('case BDT_RAM:')
(out/'DskBlk.HC').write_text(a+dispatch('FALSE')+b+dispatch('TRUE')+c,encoding='latin1')
patch('DskFmt',('case BDT_ATA:',"case BDT_NVME: return type==FSt_FAT32;\n    case BDT_ATA:"),('if (dv->bd->type==BDT_ATA)', 'if (dv->bd->type==BDT_ATA || dv->bd->type==BDT_NVME)'))
patch('MakeBlkDev',('#include "DskAddDev"','#include "DskNVMe"\n#include "DskUsb"\n#include "DskAddDev"'))
patch('DskAddDev',('''    StreamPrint("#exe {Option(OPTf_WARN_PAREN,ON);}");
  };''','''    StreamPrint("#exe {Option(OPTf_WARN_PAREN,ON);}");
  };
  UsbMountAll; //First: the stick we booted from takes C and D
  if (sys_boot_blk!=3)
    NVKMountAll;'''))
import os
DIAG=os.environ.get('DIAG')=='1'

# ---- Real-hardware boot fixes (always applied) ----
# Every boot stage and the kernel's 16-bit stack lived just under 640 KB
# (0x96A00-0x97000). On real PCs that is BIOS memory (EBDA), used by legacy USB
# emulation, so INT 13h reads of the kernel from a USB stick could go wrong.
# Move them into free conventional memory, check every kernel block read, retry,
# and reset the DAP count that some BIOSes zero after an error.
UP=base.parent.parent
def fix(rel,edits,name=None):
    t=(UP/rel).read_text(encoding='latin1')
    for old,new in edits:
        assert t.count(old)==1,(rel,old)
        t=t.replace(old,new)
    (out/(name or Path(rel).name)).write_text(t,encoding='latin1')
def lowloc(name,seg):
    return ('#define '+name+'\t((BOOT_RAM_LIMIT-\\\n\t\t\t\t(BOOT_STK_SIZE+MODULE_SIZE))>>4)',
            '#define '+name+'\t'+seg+' //Low memory, clear of the BIOS EBDA')
fix('Adam/Opt/Boot/BootMHD.HC',[lowloc('BOOT_HIGH_LOC_MHD','0x0060')])
fix('Adam/Opt/Boot/BootMHD2.HC',[lowloc('BOOT_HIGH_LOC_MHD2','0x0100'),
 ('BMHD2_PAGE:\t\tDU8\t0;\n','BMHD2_PAGE:\t\tDU8\t0;\nBMHD2_SEL:\t\tDU8\t0;\n'),
 ('\tAND\tEAX,7\n','\tAND\tEAX,7\n\tMOV\tU8 [BMHD2_SEL-BMHD2_START],AL\n'),
 # The menu digit rides in byte 0x41 (unused BPB byte) of the BootHD sector
 # just read, then in EBX to the kernel's sys_boot_blk. BIOS memory such as
 # 0000:04F0 is not safe on the HP.
 ('\tINT\t0x13\n\n\tPOP\tEBP\n','\tINT\t0x13\n\tMOV\tAX,U16 [BMHD2_DAP_BUF+2-BMHD2_START]\n\tMOV\tES,AX\n\tMOV\tAL,U8 [BMHD2_SEL-BMHD2_START]\n\tMOV\tU8 ES:[0x41],AL\n\n\tPOP\tEBP\n')])
fix('Adam/Opt/Boot/BootHD.HC',[lowloc('BOOT_HIGH_LOC_HD','0x0200'),
 ('BHD_BIOS_DRV_NUM: DU8\t0;\n','BHD_BIOS_DRV_NUM: DU8\t0;\nBHD_TRIES:\tDU8\t0;\n'),
 ('\tXOR\tEBX,EBX\n\tMOV\tEAX,BOOT_SRC_HARDDRV','\tXOR\tEBX,EBX\n\tMOV\tBL,U8 [0x41] //Boot menu choice, becomes sys_boot_blk\n\tMOV\tEAX,BOOT_SRC_HARDDRV'),
 ("""//READ BLK
	PUSH	ES	//Buf seg
	MOV	AX,ES
	MOV	U16 [BHD_DAP_BUF+2-BHD_START],AX //ES:0000
	MOV	SI,BHD_DAP-BHD_START //DS:SI=DAP
	MOV	AH,0x42
	MOV	DL,U8 [BHD_BIOS_DRV_NUM-BHD_START]
	INT	0x13

	POP	AX	//ES
""","""//READ BLK, checked, with retries
	MOV	U8 [BHD_TRIES-BHD_START],5
@@06:	PUSH	ES	//Buf seg
	MOV	AX,ES
	MOV	U16 [BHD_DAP_BUF+2-BHD_START],AX //ES:0000
	MOV	AX,1
	MOV	U16 [BHD_DAP+2-BHD_START],AX //Some BIOSes zero this on error
	MOV	SI,BHD_DAP-BHD_START //DS:SI=DAP
	MOV	AH,0x42
	MOV	DL,U8 [BHD_BIOS_DRV_NUM-BHD_START]
	INT	0x13
	POP	ES
	JNC	@@07
	XOR	AH,AH	//Reset the drive and try again
	MOV	DL,U8 [BHD_BIOS_DRV_NUM-BHD_START]
	INT	0x13
	DEC	U8 [BHD_TRIES-BHD_START]
	JNZ	@@06
	JMP	BHD_FAIL
@@07:	MOV	AX,ES
"""),
 ("""BHD_END::""","""BHD_FAIL: //Kernel read failed: steady low tone, halt.
	MOV	AL,0xB6
	OUT	0x43,AL
	XOR	AL,AL
	OUT	0x42,AL
	MOV	AL,0x10
	OUT	0x42,AL
	IN	AL,0x61
	OR	AL,3
	OUT	0x61,AL
@@20:	HLT
	JMP	@@20
BHD_END::""")])
fix('Adam/Opt/Boot/BootMHDIns.HC',[(r"""      j=0;
      if (FileFind(BOOT_DIR_OLDMBR_BIN_C,&de,FUF_JUST_FILES)) {
	Free(de.full_name);
	*_q++=Clus2Blk(dv,de.clus);
	CatPrint(menu_ptr,"0. Old Boot Record\n\r");
	j++;
      }

      ptr=buf;
      while (ch=*ptr++) {
	if ((p1=Let2Drv(ch,FALSE)) && (bd1=p1->bd) && bd1==bd) {
	  *_q=p1->drv_offset;
	  "Drive %C:%16X\n",Drv2Let(p1),*_q;
	  CatPrint(menu_ptr,"%d. Drive %C\n\r",j++,Drv2Let(p1));
	  _q++;
	}
      }
      CatPrint(menu_ptr,"\n\rSelection:");""",r"""      //1 and 2 boot C (desktop, command line), 3 boots D (safe mode kernel).
      //BootMHD2 passes the digit to the kernel as sys_boot_blk.
      _q[1]=Let2Drv('C')->drv_offset;
      _q[2]=_q[1];
      _q[3]=Let2Drv('D')->drv_offset;
      CatPrint(menu_ptr,"1. Standard desktop\n\r2. Command line\n\r"
	    "3. Safe mode\n\r\n\rSelection:");""")])
# Upstream bug: the top of mapped space is only rounded when 1 GB pages are used
# (that code is commented out), so with 2 MB pages and an E820 map that does not
# end on a 2 MB boundary (HP: 0x25F340000) the uncached alias, placed just below
# the top, is misaligned and every uncached access (VGA, HPET, LAPIC, xHCI,
# NVMe) lands 1.25 MB off. Always round up to 1 GB.
fix('Kernel/Mem/PageTables.HC',[
 ('\tBT\tU32 [MEM_PAGE_SIZE],30 //Round-up to 1Gig boundary?\n\tJNC\t@@10\n\tADD\tEAX,0x3FFFFFFF\n',
  '//Always round up to 1Gig: the uncached alias below the top must be page aligned.\n\tADD\tEAX,0x3FFFFFFF\n')])
fix('Kernel/SerialDev/Mouse.HC',[
 ('U0 KbdMsHndlr(Bool poll_kbd,Bool poll_ms)\n{\n','U0 (*usb_poll_fp)()=NULL; //Set by DskUsb\nU0 KbdMsHndlr(Bool poll_kbd,Bool poll_ms)\n{\n  if (usb_poll_fp) (*usb_poll_fp)();\n'),
 ('    if (poll_kbd)\n','    if (poll_kbd && InU8(KBD_CTRL)!=0xFF) //No 8042 once USB is ours\n'),
 # MsHardRst always reports success, so with no 8042 (status reads 0xFF)
 # this loop spun forever with interrupts off.
 ('    if (poll_ms && ms_hard.installed && !ms_hard.irqs_working) {\n',
  '    if (poll_ms && ms_hard.installed && !ms_hard.irqs_working &&\n\t  InU8(KBD_CTRL)!=0xFF) {\n')])
# UEFI framebuffer (tools/uefi/loader.c leaves a CEfiFb after the E820 table):
# keep the 16-color palette in software and draw gr.dc2 into the 32-bit
# framebuffer (integer scaled, centered) instead of VGA planes.
fix('Adam/Gr/GrPalette.HC',[
 ('U0 GrPaletteIndicesSet()\n{','''//UEFI framebuffer, left by the UEFI loader after the kernel E820 table.
class CEfiFb
{
  U32 sig,mode;
  U8 *fb;
  U32 width,height,pitch,format;
};
public CEfiFb *efi_fb=NULL;
public U8 *efi_fb_base=NULL,*efi_cache=NULL;
public I64 efi_scale=1,efi_x0=0,efi_y0=0;
U32 efi_pal[COLORS_NUM];
CBGR48 efi_bgr[COLORS_NUM];

extern U8 *MmioMap(I64 phys,I64 size); //Kernel, DskNVMe.HC

U0 EfiFbInit()
{
  CEfiFb *f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+
	46*sizeof(CMemE820);
  I64 sx,sy;
  if (f->sig!='TEFI' || f->width<GR_WIDTH || f->height<GR_HEIGHT) return;
  sx=f->width/GR_WIDTH;
  sy=f->height/GR_HEIGHT;
  efi_scale=sx;
  if (sy<efi_scale) efi_scale=sy;
  efi_x0=(f->width-GR_WIDTH*efi_scale)/2;
  efi_y0=(f->height-GR_HEIGHT*efi_scale)/2;
  efi_fb_base=MmioMap(f->fb(I64),f->pitch*f->height*4);
  if (!efi_fb_base) return;
  efi_cache=MAlloc(GR_WIDTH*GR_HEIGHT);
  MemSet(efi_cache,0xFF,GR_WIDTH*GR_HEIGHT);
  MemSetU32(efi_fb_base,0,f->pitch*f->height);
  efi_fb=f;
}
EfiFbInit;

U0 GrPaletteIndicesSet()
{
  if (efi_fb) return;'''),
 ('''public U0 GrPaletteColorSet(I64 color_num,CBGR48 bgr48)
{//VGA has 6-bits for blue, for green, and for red.
''','''public U0 GrPaletteColorSet(I64 color_num,CBGR48 bgr48)
{//VGA has 6-bits for blue, for green, and for red.
  I64 r,g,b;
  if (efi_fb) {
    color_num&=COLORS_NUM-1;
    efi_bgr[color_num]=bgr48;
    r=bgr48.r>>8; g=bgr48.g>>8; b=bgr48.b>>8;
    if (efi_fb->format)
      efi_pal[color_num]=b|g<<8|r<<16;
    else
      efi_pal[color_num]=r|g<<8|b<<16;
    MemSet(efi_cache,0xFF,GR_WIDTH*GR_HEIGHT);
    return;
  }
'''),
 ('''  CBGR48 res=0;
  if (!Bt(&sys_run_level,RLf_VGA)) return 0;''','''  CBGR48 res=0;
  if (efi_fb) return efi_bgr[color_num&(COLORS_NUM-1)];
  if (!Bt(&sys_run_level,RLf_VGA)) return 0;''')])
fix('Adam/Gr/GrScrn.HC',[
 ('U0 GrUpdateVGAGraphics()\n{//Update Graphic Card\n','''U0 GrUpdateEfiFb()
{//UEFI: 8-bit gr.dc2 -> 32-bit framebuffer, changed pixels only.
  I64 x,y,i,j,s=efi_scale,pitch=efi_fb->pitch*4,c;
  U8 *src,*cache=efi_cache,*row;
  U32 v,*p;
  if (LBtr(&sys_semas[SEMA_FLUSH_VGA_IMAGE],0))
    MemSet(cache,0xFF,GR_WIDTH*GR_HEIGHT);
  for (y=0;y<GR_HEIGHT;y++) {
    src=gr.dc2->body+y*gr.dc2->width_internal;
    row=efi_fb_base+(efi_y0+y*s)*pitch+efi_x0*4;
    for (x=0;x<GR_WIDTH;x++) {
      c=*src++&(COLORS_NUM-1);
      if (*cache!=c) {
	*cache=c;
	v=efi_pal[c];
	if (s==1)
	  *(row+x*4)(U32 *)=v;
	else
	  for (j=0;j<s;j++) {
	    p=row+j*pitch+x*s*4;
	    for (i=0;i<s;i++)
	      p[i]=v;
	  }
      }
      cache++;
    }
  }
}

U0 GrUpdateVGAGraphics()
{//Update Graphic Card
'''),
 ('''    DCBlotColor4(gr.dc1->body,gr.dc2->body,gr.dc_cache->body,
	  gr.dc2->height*gr.dc2->width_internal>>3);
    GrUpdateVGAGraphics;''','''    if (efi_fb)
      GrUpdateEfiFb;
    else {
      DCBlotColor4(gr.dc1->body,gr.dc2->body,gr.dc_cache->body,
	    gr.dc2->height*gr.dc2->width_internal>>3);
      GrUpdateVGAGraphics;
    }''')])
# UEFI: boot messages and the debugger draw 1-bit text into
# text.raw_scrn_image and the VGA planes; mirror each cell into the UEFI
# framebuffer so crash screens can be read without VGA.
fix('Kernel/Display.HC',[
 ('U0 RawPutChar(I64 ch)\n{','''U8 *raw_efi_fb=NULL;
I64 raw_efi_state=0,raw_efi_pitch=0,raw_efi_s=1,raw_efi_x0=0,raw_efi_y0=0;

Bool RawEfiInit()
{//Find the framebuffer the UEFI loader left after the E820 table.
  U32 *f;
  I64 w,h,sy;
  if (raw_efi_state) return raw_efi_state==1;
  if (!dev.uncached_alias) return FALSE;
  raw_efi_state=2;
  f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+
	46*sizeof(CMemE820);
  if (f[0]!='TEFI') return FALSE;
  w=f[4]; h=f[5]; raw_efi_pitch=f[6]*4;
  if (w<GR_WIDTH || h<GR_HEIGHT || f[3] || f[2]+raw_efi_pitch*h>0x100000000)
    return FALSE;
  raw_efi_s=w/GR_WIDTH;
  sy=h/GR_HEIGHT;
  if (sy<raw_efi_s) raw_efi_s=sy;
  raw_efi_x0=(w-GR_WIDTH*raw_efi_s)/2;
  raw_efi_y0=(h-GR_HEIGHT*raw_efi_s)/2;
  raw_efi_fb=dev.uncached_alias+f[2];
  MemSetU32(raw_efi_fb,0,raw_efi_pitch/4*h);
  raw_efi_state=1;
  return TRUE;
}

U0 RawEfiCell(I64 row,I64 col)
{//One 8x8 cell of text.raw_scrn_image -> framebuffer, white on black.
  I64 i,k,j,m,b,s=raw_efi_s;
  U32 v,*p;
  U8 *src=text.raw_scrn_image+col+row*FONT_HEIGHT*(GR_WIDTH/8);
  for (i=0;i<FONT_HEIGHT;i++) {
    b=src[i*(GR_WIDTH/8)];
    for (k=0;k<8;k++) {
      if (b&(0x80>>k))
	v=0xFFFFFF;
      else
	v=0;
      for (j=0;j<s;j++) {
	p=raw_efi_fb+(raw_efi_y0+(row*FONT_HEIGHT+i)*s+j)*raw_efi_pitch+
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
  for (r=0;r<GR_HEIGHT/FONT_HEIGHT;r++)
    for (c=0;c<GR_WIDTH/8;c++)
      RawEfiCell(r,c);
}

U0 RawPutChar(I64 ch)
{'''),
 ('''	MemCpy(text.vga_alias,text.raw_scrn_image,GR_WIDTH*GR_HEIGHT>>3);
	text.raw_col-=text.cols;''','''	MemCpy(text.vga_alias,text.raw_scrn_image,GR_WIDTH*GR_HEIGHT>>3);
	if (RawEfiInit) RawEfiAll;
	text.raw_col-=text.cols;'''),
 ('''	ptr1+=GR_WIDTH>>3;
      }
      POPFD''','''	ptr1+=GR_WIDTH>>3;
      }
      if (RawEfiInit) RawEfiCell(row,col);
      POPFD''')])
# PCI config space through ports 0xCF8/0xCFC (mechanism #1) instead of the
# PCI BIOS: UEFI boots have no BIOS32 service directory, and every PC since
# the 90s supports the ports.
t=(UP/'Kernel/PCIBIOS.HC').read_text(encoding='latin1')
a=t.index('U8 PCIReadU8(I64 bus,I64 dev,I64 fun,I64 rg)')
assert t.endswith('  return res;\n}\n') or t.rstrip().endswith('}')
t=t[:a]+'''U8 PCIReadU8(I64 bus,I64 dev,I64 fun,I64 rg)
{//Read U8 in PCI configspace at bus,dev,fun,reg.
  I64 res;
  PUSHFD
  CLI
  OutU32(0xCF8,0x80000000|bus<<16|dev<<11|fun<<8|rg&0xFC);
  res=InU8(0xCFC+rg&3);
  POPFD
  return res;
}

U16 PCIReadU16(I64 bus,I64 dev,I64 fun,I64 rg)
{//Read U16 in PCI configspace at bus,dev,fun,reg.
  I64 res;
  PUSHFD
  CLI
  OutU32(0xCF8,0x80000000|bus<<16|dev<<11|fun<<8|rg&0xFC);
  res=InU16(0xCFC+rg&2);
  POPFD
  return res;
}

U32 PCIReadU32(I64 bus,I64 dev,I64 fun,I64 rg)
{//Read U32 in PCI configspace at bus,dev,fun,reg.
  I64 res;
  PUSHFD
  CLI
  OutU32(0xCF8,0x80000000|bus<<16|dev<<11|fun<<8|rg&0xFC);
  res=InU32(0xCFC);
  POPFD
  return res;
}

U0 PCIWriteU8(I64 bus,I64 dev,I64 fun,I64 rg,I64 val)
{//Write U8 in PCI configspace at bus,dev,fun,reg.
  PUSHFD
  CLI
  OutU32(0xCF8,0x80000000|bus<<16|dev<<11|fun<<8|rg&0xFC);
  OutU8(0xCFC+rg&3,val);
  POPFD
}

U0 PCIWriteU16(I64 bus,I64 dev,I64 fun,I64 rg,I64 val)
{//Write U16 in PCI configspace at bus,dev,fun,reg.
  PUSHFD
  CLI
  OutU32(0xCF8,0x80000000|bus<<16|dev<<11|fun<<8|rg&0xFC);
  OutU16(0xCFC+rg&2,val);
  POPFD
}

U0 PCIWriteU32(I64 bus,I64 dev,I64 fun,I64 rg,I64 val)
{//Write U32 in PCI configspace at bus,dev,fun,reg.
  PUSHFD
  CLI
  OutU32(0xCF8,0x80000000|bus<<16|dev<<11|fun<<8|rg&0xFC);
  OutU32(0xCFC,val);
  POPFD
}

I64 PCIClassFind(I64 class_code,I64 n)
{/*Find bus,dev,fun of Nth class_code dev.

class_code is low three bytes
n is index starting at zero
Return: -1 not found
else bus,dev,fun.
*/
  I64 b,d,f,funs;
  for (b=0;b<256;b++)
    for (d=0;d<32;d++)
      if (PCIReadU16(b,d,0,0)!=0xFFFF) {
	if (PCIReadU8(b,d,0,0x0E)&0x80)
	  funs=8;
	else
	  funs=1;
	for (f=0;f<funs;f++)
	  if (PCIReadU16(b,d,f,0)!=0xFFFF &&
		PCIReadU32(b,d,f,8)>>8==class_code&0xFFFFFF) {
	    if (!n--)
	      return b<<16+d<<8+f;
	  }
      }
  return -1;
}
'''
(out/'PCIBIOS.HC').write_text(t,encoding='latin1')
fix('Kernel/KStart16.HC',[
 ('\tMOV\tAX,(BOOT_RAM_LIMIT-BOOT_STK_SIZE)/16\n','\tMOV\tAX,0x0300 //Stack in low memory, clear of the BIOS EBDA\n')])
if DIAG:
    t=(out/'DskAddDev.HC').read_text(encoding='latin1')
    old='  if (sys_boot_blk!=3)\n    NVKMountAll;\n'
    assert t.count(old)==1
    t=t.replace(old,'  if (sys_boot_blk!=3) {\n    DiagBeeps(7);\n    if (NVKMountAll)\n      DiagBeeps(8);\n    else\n      DiagBeeps(1,220,1500);\n  }\n',1)
    (out/'DskAddDev.HC').write_text(t,encoding='latin1')
    k=(base.parent/'KMain.HC').read_text(encoding='latin1')
    for old,new in [('  SysGlblsInit;\n','  DiagBeeps(1);\n  SysGlblsInit;\n'),
                    ('  UncachedAliasAlloc;\n','  UncachedAliasAlloc;\n  DiagBeeps(2);\n'),
                    ('  LoadKernel;\n  SysGrInit;\n','  LoadKernel;\n  DiagBeeps(1,1760);\n  SysGrInit;\n  DiagBeeps(3);\n'),
                    ('    MemSet(text.vga_text_alias,0,','    DiagBeeps(2,1760);\n    MemSet(text.vga_text_alias,0,'),
                    ('    MemSet(text.vga_alias,0,','    DiagBeeps(2,1760);\n    MemSet(text.vga_alias,0,'),
                    ('    text.raw_scrn_image=CAlloc(','    DiagBeeps(3,1760);\n    text.raw_scrn_image=CAlloc('),
                    ('  IntInit1;\n','  IntInit1;\n  DiagBeeps(4);\n'),
                    ('  IntsInit;\n','  IntsInit;\n  DiagBeeps(5);\n'),
                    ('  BlkDevsInitAll;\n','  DiagBeeps(6);\n  BlkDevsInitAll;\n'),
                    ('  LBts(&sys_run_level,RLf_BLKDEV);\n','  LBts(&sys_run_level,RLf_BLKDEV);\n  DiagBeeps(9);\n'),
                    ('  KbdMsInit;\n','  DiagBeeps(10);\n  KbdMsInit;\n')]:
        assert k.count(old)==1,old; k=k.replace(old,new)
    (out/'KMain.HC').write_text(k,encoding='latin1')
    k=(out/'KStart16.HC').read_text(encoding='latin1')
    old='@@40:\n\tCLI\n'
    assert k.count(old)==1
    tone=('@@40:\n//DIAG: one long tone means the kernel 16-bit start ran.\n'
      '\tMOV\tAL,0xB6\n\tOUT\t0x43,AL\n\tMOV\tAL,0x4C\n\tOUT\t0x42,AL\n\tMOV\tAL,0x05\n\tOUT\t0x42,AL\n'
      '\tIN\tAL,0x61\n\tOR\tAL,3\n\tOUT\t0x61,AL\n\tMOV\tECX,700000\n'
      '@@91:\tIN\tAL,0x80\n\tDEC\tECX\n\tJNZ\t@@91\n'
      '\tIN\tAL,0x61\n\tAND\tAL,0xFC\n\tOUT\t0x61,AL\n\tMOV\tECX,700000\n'
      '@@92:\tIN\tAL,0x80\n\tDEC\tECX\n\tJNZ\t@@92\n\tCLI\n')
    k=k.replace(old,tone)
    (out/'KStart16.HC').write_text(k,encoding='latin1')
(out/'DskNVMe.HC').write_bytes((Path(__file__).parent/'DskNVMe.HC').read_bytes())
(out/'DskUsb.HC').write_bytes((Path(__file__).parent/'DskUsb.HC').read_bytes())
# Upstream bug: on machines with more than 4 GB, BlkPoolsInit gives the code heap
# 16 MB..2 GB as one block without checking E820. Real PCs (HP EliteDesk 705 G4) have
# ACPI/reserved holes and end low RAM at 1.5 GB, so the kernel writes into non-RAM and
# dies in LoadKernel. Build the code heap from E820 usable ranges instead.
bp=(base.parent/'Mem'/'BlkPool.HC').read_text(encoding='latin1')
old_bp="""  i=code_heap_limit-SYS_16MEG_AREA_LIMIT; //See $LK,"RLf_16MEG_SYS_CODE_BP",A="FF:::/Kernel/Mem/PageTables.HC,RLf_16MEG_SYS_CODE_BP"$
  BlkPoolAdd(sys_code_bp,SYS_16MEG_AREA_LIMIT,i>>MEM_PAG_BITS);
  mem_heap_limit=i+SYS_16MEG_AREA_LIMIT-1;
"""
cap_old="""  total=BIOSTotalMem;
"""
cap_new="""  total=BIOSTotalMem;
  //Use only the one usable E820 range that holds 16 MB, capped:
  //128 MB in safe mode, 512 MB otherwise. Real PCs have holes above it.
  for (i=0;m20[i].type;i++)
    if (m20[i].type==1 && m20[i].base<=SYS_16MEG_AREA_LIMIT &&
	  m20[i].base+m20[i].len>SYS_16MEG_AREA_LIMIT &&
	  m20[i].base+m20[i].len<total)
      total=m20[i].base+m20[i].len;
  if (sys_boot_blk==3) {
    if (total>0x8000000) total=0x8000000;
  } else if (total>0x20000000)
    total=0x20000000;
"""
assert bp.count(cap_old)==1
bp=bp.replace(cap_old,cap_new)
new_bp="""  mem_heap_limit=code_heap_limit-1;
  if (!m20->type)
    BlkPoolAdd(sys_code_bp,SYS_16MEG_AREA_LIMIT,
	  (code_heap_limit-SYS_16MEG_AREA_LIMIT)>>MEM_PAG_BITS);
  else
    for (i=0;m20[i].type;i++)
      if (m20[i].type==1) {//E820 usable only
	lo=m20[i].base;
	hi=m20[i].base+m20[i].len;
	if (lo<SYS_16MEG_AREA_LIMIT) lo=SYS_16MEG_AREA_LIMIT;
	if (hi>code_heap_limit) hi=code_heap_limit;
	lo=(lo+MEM_PAG_SIZE-1)&~(MEM_PAG_SIZE-1);
	hi&=~(MEM_PAG_SIZE-1);
	if (lo<hi)
	  BlkPoolAdd(sys_code_bp,lo,(hi-lo)>>MEM_PAG_BITS);
      }
"""
assert bp.count(old_bp)==1
(out/'BlkPool.HC').write_text(bp.replace(old_bp,new_bp),encoding='latin1')
files=['DskBlkDev','DskDrv','DskBlk','DskFmt','MakeBlkDev','DskAddDev','DskNVMe','DskUsb']
# HP fix: an application core takes a General Protection fault right after
# "MultiCore Start" (MP trampoline sits at 0x97000, which the HP E820 marks
# reserved). Run single-core until the trampoline is moved.
km=out/'KMain.HC'
k=(km if km.exists() else base.parent/'KMain.HC').read_text(encoding='latin1')
old='    if (!kernel_cfg->opts[CFG_NO_MP])\n'
assert k.count(old)==1
k=k.replace(old,'    if (0) //HP: single-core, see kernel_overlay.py\n',1)
km.write_text(k,encoding='latin1')
stage=''.join(f'Copy("T:/{n}.HC","%C:/Kernel/BlkDev/{n}.HC.Z");\n' for n in files)
stage+='Copy("T:/BlkPool.HC","%C:/Kernel/Mem/BlkPool.HC.Z");\n'
stage+='Copy("T:/PageTables.HC","%C:/Kernel/Mem/PageTables.HC.Z");\n'
stage+='Copy("T:/KStart16.HC","%C:/Kernel/KStart16.HC.Z");\n'
stage+='Copy("T:/Mouse.HC","%C:/Kernel/SerialDev/Mouse.HC.Z");\n'
stage+='Copy("T:/GrPalette.HC","%C:/Adam/Gr/GrPalette.HC.Z");\n'
stage+='Copy("T:/GrScrn.HC","%C:/Adam/Gr/GrScrn.HC.Z");\n'
stage+='Copy("T:/Display.HC","%C:/Kernel/Display.HC.Z");\n'
stage+='Copy("T:/PCIBIOS.HC","%C:/Kernel/PCIBIOS.HC.Z");\n'
stage+=''.join(f'Copy("T:/{n}.HC","%C:/Adam/Opt/Boot/{n}.HC.Z");\n' for n in ['BootMHD','BootMHD2','BootHD','BootMHDIns'])
stage+='Copy("T:/KMain.HC","%C:/Kernel/KMain.HC.Z");\n'
for d in 'CD':
    (out/f'Stage{d}.HC').write_text(stage.replace('%C',d))
