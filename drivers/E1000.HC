#help_index "Devices;Network"
//E1000.HC - Intel PRO/1000 network card, as imitated by VirtualBox, QEMU and VMware.
//
//STATUS: recognises the card and reads its address. It CANNOT send or receive yet, on
//purpose: that waits until TCP/IP and the firewall are tested. See network/DESIGN.md.
//
//The card's controls are not ports but memory addresses, starting at the first address range
//(bar[0]). We use TempleOS's uncached view of memory, so every read really asks the card.
//Register names are from Intel's "PCI/PCI-X Family of Gigabit Ethernet Controllers
//Software Developer's Manual".

#define E1K_RAL	0x5400	//Card address, first 4 bytes
#define E1K_RAH	0x5404	//Card address, last 2 bytes. Bit 31: the address is valid.

U32 E1000Rd(CHwDev *hw,I64 num)
{//Read one register.
  return *(dev.uncached_alias+(hw->bar[0]&0xFFFFFFF0)+num)(U32 *);
}

Bool E1000Probe(CHwDev *hw)
{//Is this a card we can use? Reads only. Changes nothing on the card.
  I64 lo,hi;
  if (hw->bar[0]&1 || !(hw->bar[0]&0xFFFFFFF0))
    return FALSE;			//Not a memory range
  if (!(PCIReadU16(hw->bus,hw->dev,hw->fun,4)&2))
    return FALSE;			//The BIOS left its memory range switched off
  lo=E1000Rd(hw,E1K_RAL);
  hi=E1000Rd(hw,E1K_RAH);
  if (!(hi&0x80000000))
    return FALSE;			//The card doesn't know its own address
  StrPrint(hw->note,"%02X:%02X:%02X:%02X:%02X:%02X no send/receive yet",
	lo.u8[0],lo.u8[1],lo.u8[2],lo.u8[3],hi.u8[0],hi.u8[1]);
  return TRUE;
}

U0 E1000Init()
{
  HwDriverAdd("E1000",HW_BUS_PCI,&E1000Probe,0x8086,0x100E);	//82540EM: VirtualBox, QEMU
  HwDriverAdd("E1000",HW_BUS_PCI,&E1000Probe,0x8086,0x100F);	//82545EM: VMware
}
E1000Init;
