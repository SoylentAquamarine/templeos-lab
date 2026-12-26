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
(out/'DskNVMe.HC').write_bytes((Path(__file__).parent/'DskNVMe.HC').read_bytes())
files=['DskBlkDev','DskDrv','DskBlk','DskFmt','MakeBlkDev','DskAddDev','DskNVMe']
(out/'Stage.HC').write_text(''.join(f'Copy("T:/{n}.HC","C:/Kernel/BlkDev/{n}.HC.Z");\n' for n in files))

