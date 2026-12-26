#include "T:/HwBus"
#include "T:/NVMe"

U0 NvCompare(CHwDev *hw)
{//Only configuration-space reads. No BAR sizing writes.
  I64 b=hw->bus,d=hw->dev,f=hw->fun,i,off,x,y,cmd,lo,hi;
  Bool same=TRUE;
  cmd=PCIReadU16(b,d,f,4);
  lo=PCIReadU32(b,d,f,0x10);
  hi=PCIReadU32(b,d,f,0x14);
  "%02X:%02X.%d %04X:%04X CMD=%04X\n",b,d,f,hw->vendor,hw->dev_id,cmd;
  "BAR OFF SCANNED  DIRECT   REPEAT\n";
  for (i=0;i<6;i++) {
    off=0x10+(4*i);
    x=PCIReadU32(b,d,f,off);
    y=PCIReadU32(b,d,f,off);
    "%d   %02X  %08X %08X %08X\n",i,off,hw->bar[i],x,y;
    if (x!=hw->bar[i] || x!=y)
      same=FALSE;
  }
  "Port=%04X MEM=%d MASTER=%d\n",hw->io,(cmd>>1)&1,(cmd>>2)&1;
  if (!same || lo!=hw->bar[0] || hi!=hw->bar[1] ||
      cmd!=PCIReadU16(b,d,f,4) ||
      hw->vendor!=PCIReadU16(b,d,f,0) ||
      hw->dev_id!=PCIReadU16(b,d,f,2)) {
    "STOP: PCI mismatch\n";
    return;
  }
  if ((lo&7)!=0 && (lo&7)!=4) {
    "STOP: BAR0 not 32/64-bit memory\n";
    return;
  }
  if (!(lo&4))
    hi=0;
  if (!hi && !(lo&0xFFFFFFF0)) {
    "STOP: unassigned BAR0\n";
    return;
  }
  "BAR0 %d-bit %08X:%08X\n",32+((lo&4)<<3),hi,lo&0xFFFFFFF0;
  if (!(cmd&2))
    "STOP: memory decoding off\n";
  else
    "PCI agrees. MMIO untested.\n";
}

U0 NvCheck()
{
  CHwDev *hw;
  I64 count=0;
  HwScan;
  DocClear;
  hw=hw_dev_head.next;
  while (hw!=&hw_dev_head) {
    if (hw->bus_type==HW_BUS_PCI && hw->base_code==1 &&
        hw->sub_code==8 && hw->prog_if==2) {
      NvCompare(hw);
      count++;
    }
    hw=hw->next;
  }
  "NVMe functions: %d\n",count;
}
NvCheck;
