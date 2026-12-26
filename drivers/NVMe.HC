#help_index "Devices;Storage"
//NVMe.HC - first-step PCI detection for NVM Express controllers.
//
//This stage deliberately does not enable the controller, touch its MMIO registers,
//or read/write the attached disk. It proves that the PCI scan can find the standard
//NVMe programming interface and records the controller's BARs for the next stage.
//The BAR values are configuration-space values, not yet validated or mapped.
//
//A full driver still needs controller reset and readiness timeouts, admin queues,
//Identify Controller/Namespace, I/O queues, DMA-safe buffers, block I/O, and a safe
//connection to TempleOS's existing disk and boot paths. Do not label this full support.

#define NVME_CLASS_STORAGE	0x01
#define NVME_SUBCLASS		0x08
#define NVME_PROGIF_IO		0x02

Bool NVMeProbe(CHwDev *hw)
{//The caller has already matched PCI mass-storage / non-volatile-memory class.
  //The programming interface separates NVMe I/O controllers from related devices.
  if (hw->prog_if!=NVME_PROGIF_IO)
    return FALSE;

  //No device memory is accessed here. In particular, do not set PCI memory decode,
  //bus mastering, or controller enable until the BAR and DMA design is reviewed.
  StrCpy(hw->note,"NVMe PCI match; BAR report only");
  return TRUE;
}

public U0 NVMeRep()
{//Show complete PCI BAR and decode details before any MMIO access.
  CHwDev *hw=hw_dev_head.next;
  I64 cmd;
  "$$PURPLE$$PCI address  ID        Class/Sub/PI  Command  Driver$$FG$$\n";
  while (hw!=&hw_dev_head) {
    if (hw->bus_type==HW_BUS_PCI && hw->base_code==NVME_CLASS_STORAGE) {
      cmd=PCIReadU16(hw->bus,hw->dev,hw->fun,4);
      "%02X:%02X.%d       %04X:%04X  %02X/%02X/%02X    %04X     ",
	 hw->bus,hw->dev,hw->fun,hw->vendor,hw->dev_id,hw->base_code,
	 hw->sub_code,hw->prog_if,cmd;
      if (hw->driver)
	 "%s\n",hw->driver->name;
      else
	 "unbound\n";
      "  BAR0 %08X BAR1 %08X BAR2 %08X\n",
	 hw->bar[0],hw->bar[1],hw->bar[2];
      "  BAR3 %08X BAR4 %08X BAR5 %08X\n",
	 hw->bar[3],hw->bar[4],hw->bar[5];
      "  Memory decode %d; bus mastering %d; report only\n",(cmd>>1)&1,(cmd>>2)&1;
    }
    hw=hw->next;
  }
}

U0 NVMeStatus(CHwDev *hw,U8 *st)
{//The Hardware window must not imply that block I/O works yet.
  StrCpy(st,"probe only");
}

U0 NVMeInit()
{
  CHwDriver *d=HwDriverAdd("NVMe (probe only)",HW_BUS_PCI,&NVMeProbe,
	HW_ANY,HW_ANY,NVME_CLASS_STORAGE,NVME_SUBCLASS);
  d->status=&NVMeStatus;
}
NVMeInit;
