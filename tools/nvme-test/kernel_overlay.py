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
patch('MakeBlkDev',('#include "DskAddDev"','#include "DskNVMe"\n#include "DskAddDev"'))
patch('DskAddDev',('''    StreamPrint("#exe {Option(OPTf_WARN_PAREN,ON);}");
  };''','''    StreamPrint("#exe {Option(OPTf_WARN_PAREN,ON);}");
  };
  NVKMountAll;'''))
import os
DIAG=os.environ.get('DIAG')=='1'
if DIAG:
    t=(out/'DskAddDev.HC').read_text(encoding='latin1')
    t=t.replace('  NVKMountAll;\n','  DiagBeeps(7);\n  if (NVKMountAll)\n    DiagBeeps(8);\n  else\n    DiagBeeps(1,220,1500);\n',1)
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
    k=(base.parent/'KStart16.HC').read_text(encoding='latin1')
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
# Upstream bug: on machines with more than 4 GB, BlkPoolsInit gives the code heap
# 16 MB..2 GB as one block without checking E820. Real PCs (HP EliteDesk 705 G4) have
# ACPI/reserved holes and end low RAM at 1.5 GB, so the kernel writes into non-RAM and
# dies in LoadKernel. Build the code heap from E820 usable ranges instead.
bp=(base.parent/'Mem'/'BlkPool.HC').read_text(encoding='latin1')
old_bp="""  i=code_heap_limit-SYS_16MEG_AREA_LIMIT; //See $LK,"RLf_16MEG_SYS_CODE_BP",A="FF:::/Kernel/Mem/PageTables.HC,RLf_16MEG_SYS_CODE_BP"$
  BlkPoolAdd(sys_code_bp,SYS_16MEG_AREA_LIMIT,i>>MEM_PAG_BITS);
  mem_heap_limit=i+SYS_16MEG_AREA_LIMIT-1;
"""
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
files=['DskBlkDev','DskDrv','DskBlk','DskFmt','MakeBlkDev','DskAddDev','DskNVMe']
stage=''.join(f'Copy("T:/{n}.HC","%C:/Kernel/BlkDev/{n}.HC.Z");\n' for n in files)
stage+='Copy("T:/BlkPool.HC","%C:/Kernel/Mem/BlkPool.HC.Z");\n'
if DIAG: stage+='Copy("T:/KMain.HC","%C:/Kernel/KMain.HC.Z");\nCopy("T:/KStart16.HC","%C:/Kernel/KStart16.HC.Z");\n'
for d in 'CD':
    (out/f'Stage{d}.HC').write_text(stage.replace('%C',d))

