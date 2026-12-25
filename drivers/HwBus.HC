#help_index "Devices;PCI"
//Finds hardware and matches it to drivers. Built on the kernel's PCIReadU8/16/32.
//Names start with Hw because in TempleOS "Drv" already means a disk drive.
//Load into the Adam task, so that devices and drivers stay after a window closes.

#define HW_BUS_PCI	0
#define HW_BUS_ISA	1
#define HW_ANY		-1

extern class CHwDriver;

public class CHwDev
{//One device that was found.
  CHwDev *next,*last;
  I64	bus_type,bus,dev,fun,
	vendor,dev_id,		//PCI only
	base_code,sub_code,prog_if,rev,	//PCI only
	bar[6],			//PCI only. Raw values.
	io,irq,dma8,dma16;	//0 or -1 when unknown
  CHwDriver *driver;		//NULL if nothing claimed it
  I64	mac;			//Network cards: the card's own address
  U8	note[64];
};

public class CHwDriver
{//One driver. Leave a field at HW_ANY if it does not matter.
  CHwDriver *next,*last;
  U8	*name;
  I64	bus_type,vendor,dev_id,base_code,sub_code;
  //PCI: called for each match. ISA: called once with an empty device to fill in.
  //Return TRUE to claim the device.
  Bool	(*probe)(CHwDev *hw);
  //Sound cards also set these two after HwDriverAdd().
  Bool	(*snd_start)(CHwDev *hw);
  U0	(*snd_stop)(CHwDev *hw);
  //For the Hardware window, see HwWin.HC. Both may be left out.
  U0	(*status)(CHwDev *hw,U8 *st);
  U0	(*setup)(CHwDev *hw);
  //Network cards set these four.
  Bool	(*net_start)(CHwDev *hw);
  U0	(*net_stop)(CHwDev *hw);
  Bool	(*net_send)(CHwDev *hw,U8 *buf,I64 size);
  I64	(*net_recv)(CHwDev *hw,U8 *dst,I64 max);	//Size, 0 for none, -1 for thrown away
};

CHwDev hw_dev_head;
CHwDriver hw_driver_head;
QueInit(&hw_dev_head);
QueInit(&hw_driver_head);

public CHwDriver *HwDriverAdd(U8 *name,I64 bus_type,Bool (*probe)(CHwDev *hw),
	I64 vendor=HW_ANY,I64 dev_id=HW_ANY,
	I64 base_code=HW_ANY,I64 sub_code=HW_ANY)
{//Register a driver. It is used at the next HwScan().
  CHwDriver *d=CAlloc(sizeof(CHwDriver));
  d->name=name;
  d->bus_type=bus_type;
  d->probe=probe;
  d->vendor=vendor;
  d->dev_id=dev_id;
  d->base_code=base_code;
  d->sub_code=sub_code;
  QueIns(d,hw_driver_head.last);
  return d;
}

U0 HwIRQMask(I64 irq,Bool masked)
{//Turn one interrupt line off or on.
  I64 port=0x21;
  if (irq>=8) {
    port=0xA1;
    irq-=8;
  }
  if (masked)
    OutU8(port,InU8(port)|1<<irq);
  else
    OutU8(port,InU8(port)&~(1<<irq));
}

CHwDev *HwDevNew(I64 bus_type)
{
  CHwDev *hw=CAlloc(sizeof(CHwDev));
  hw->bus_type=bus_type;
  hw->irq=hw->dma8=hw->dma16=-1;
  return hw;
}

U0 HwDevsDel()
{
  CHwDev *hw=hw_dev_head.next,*hw1;
  while (hw!=&hw_dev_head) {
    hw1=hw->next;
    QueRem(hw);
    Free(hw);
    hw=hw1;
  }
}

U0 HwPCIFunAdd(I64 b,I64 d,I64 f)
{//Read one PCI function into the list.
  I64 i;
  CHwDev *hw=HwDevNew(HW_BUS_PCI);
  hw->bus=b;
  hw->dev=d;
  hw->fun=f;
  hw->vendor=PCIReadU16(b,d,f,0);
  hw->dev_id=PCIReadU16(b,d,f,2);
  hw->rev=PCIReadU8(b,d,f,8);
  hw->prog_if=PCIReadU8(b,d,f,9);
  hw->sub_code=PCIReadU8(b,d,f,0xA);
  hw->base_code=PCIReadU8(b,d,f,0xB);
  if (!(PCIReadU8(b,d,f,0xE)&0x7F)) {//Normal device, not a bridge
    for (i=0;i<6;i++)
      hw->bar[i]=PCIReadU32(b,d,f,0x10+i*4);
    for (i=0;i<6;i++)
      if (hw->bar[i]&1) {//First port range
	hw->io=hw->bar[i]&0xFFFC;
	break;
      }
    if (PCIReadU8(b,d,f,0x3D)) {//Uses an interrupt pin
      hw->irq=PCIReadU8(b,d,f,0x3C);
      if (hw->irq==0xFF)
	hw->irq=-1;
    }
  }
  QueIns(hw,hw_dev_head.last);
}

U0 HwPCIScan()
{//Each PCI read briefly leaves 64-bit mode, so ask for functions 1-7 only when
//function 0 says the device has them.
  I64 b,d,f,n,timeout=32*2;
  for (b=0;b<sys_pci_busses;b++)
    for (d=0;d<32;d++) {
      if (PCIReadU16(b,d,0,0)!=0xFFFF) {
	timeout=32*2;
	if (PCIReadU8(b,d,0,0xE)&0x80)
	  n=8;
	else
	  n=1;
	for (f=0;f<n;f++)
	  if (!f || PCIReadU16(b,d,f,0)!=0xFFFF)
	    HwPCIFunAdd(b,d,f);
      } else if (sys_pci_busses==256 && --timeout<=0)
	return;
    }
}

Bool HwMatch(I64 want,I64 have)
{
  return want==HW_ANY || want==have;
}

public I64 HwScan()
{//Find all devices and give each one to the first driver that claims it.
//Returns the number of devices with a driver.
  I64 res=0;
  CHwDev *hw;
  CHwDriver *d;
  HwDevsDel;
  HwPCIScan;
  hw=hw_dev_head.next;
  while (hw!=&hw_dev_head) {
    d=hw_driver_head.next;
    while (d!=&hw_driver_head) {
      if (d->bus_type==HW_BUS_PCI &&
	    HwMatch(d->vendor,hw->vendor) && HwMatch(d->dev_id,hw->dev_id) &&
	    HwMatch(d->base_code,hw->base_code) &&
	    HwMatch(d->sub_code,hw->sub_code) && (*d->probe)(hw)) {
	hw->driver=d;
	res++;
	break;
      }
      d=d->next;
    }
    hw=hw->next;
  }

  //Old ISA cards can't be listed. Each driver has to look for its own card.
  d=hw_driver_head.next;
  while (d!=&hw_driver_head) {
    if (d->bus_type==HW_BUS_ISA) {
      hw=HwDevNew(HW_BUS_ISA);
      if ((*d->probe)(hw)) {
	hw->driver=d;
	QueIns(hw,hw_dev_head.last);
	res++;
      } else
	Free(hw);
    }
    d=d->next;
  }
  return res;
}

public CHwDev *HwFind(U8 *driver_name)
{//Find the first device that uses this driver, or NULL.
  CHwDev *hw=hw_dev_head.next;
  while (hw!=&hw_dev_head) {
    if (hw->driver && !StrCmp(hw->driver->name,driver_name))
      return hw;
    hw=hw->next;
  }
  return NULL;
}

U8 *HwClassName(I64 base_code)
{
  switch (base_code) {
    case 0x01: return "Disk";
    case 0x02: return "Net";
    case 0x03: return "Video";
    case 0x04: return "Sound";
    case 0x06: return "Bridge";
    case 0x08: return "System";
    case 0x0C: return "USB";
    default:   return "Other";
  }
}

public U0 HwRep()
{//Report devices and their drivers. Fits a half-width window.
  CHwDev *hw=hw_dev_head.next;
  "$$PURPLE$$Address ID        Kind   Port IQ Driver$$FG$$\n";
  while (hw!=&hw_dev_head) {
    if (hw->bus_type==HW_BUS_PCI)
      "%02X:%02X.%d %04X:%04X %-6ts ",hw->bus,hw->dev,hw->fun,
	    hw->vendor,hw->dev_id,HwClassName(hw->base_code);
    else
      "%-7ts %-9ts %-6ts ","ISA","-","Card";
    if (hw->io)
      "%04X ",hw->io;
    else
      "%-4ts ","-";
    if (hw->irq>=0)
      "%2d ",hw->irq;
    else
      " - ";
    if (hw->driver)
      "$$GREEN$$%s$$FG$$\n  %s\n",hw->driver->name,hw->note;
    else
      "-\n";
    hw=hw->next;
  }
}
