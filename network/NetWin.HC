#help_index "Network"
//NetWin.HC - what a double-click on the network card in the Hardware window does.
//See drivers/HwWin.HC for how a device gets a picture and settings.

U0 NetCardStatus(CHwDev *hw,U8 *st)
{//The line under the picture, at most 14 characters
  if (!net.up || net.hw!=hw)
    StrCpy(st,"off");
  else if (net.ip)
    NetIPSt(st,net.ip);
  else
    StrCpy(st,"no address");
}

U0 NetCardSetup(CHwDev *hw)
{//The card's own menu. In TempleOS, ESC in a menu CHOOSES the marked line. So "Close" comes first
//and is marked at the start: ESC then does what people expect.
  I64 choice;
  Bool on;
  U8 st[16];
  CDoc *doc;
  do {
    on=net.up && net.hw==hw;
    doc=DocNew;
    DocPrint(doc,"$$PURPLE$$Network card$$FG$$\n\nCard     %s\n         %s\n",hw->driver->name,
	  hw->note);
    if (on) {
      DocPrint(doc,"State    $$GREEN$$on$$FG$$\n");
      if (net.ip) {
	DocPrint(doc,"Address  %s ",NetIPSt(st,net.ip));
	switch (net_cfg_src) {
	  case NSRC_DHCP:    DocPrint(doc,"(automatic)\n"); break;
	  case NSRC_PRIVATE: DocPrint(doc,"(private)\n"); break;
	  default:	     DocPrint(doc,"(fixed)\n");
	}
      } else
	DocPrint(doc,"Address  none\n");
      if (*net_cfg_msg)
	DocPrint(doc,"$$RED$$%s$$FG$$\n",net_cfg_msg);
      DocPrint(doc,"\n$$MU,\"Close\",LE=6$$\n$$MU,\"Turn off\",LE=1$$\n");
    } else
      DocPrint(doc,"State    off\n\n$$MU,\"Close\",LE=6$$\n$$MU,\"Turn on\",LE=2$$\n");
    DocPrint(doc,"$$MU,\"Address settings\",LE=3$$\n");
    if (on)
      DocPrint(doc,"$$MU,\"Get a new address\",LE=4$$\n$$MU,\"Test the connection\",LE=5$$\n");
    DocPrint(doc,"\nClick, or arrows and SPACE.\n");
    choice=PopUpMenu(doc);
    DocDel(doc);
    switch (choice) {
      case 1:
	NetDown;
	break;
      case 2:
	PopUp("\"Starting the network...\n\";NetUp;",Fs);
	break;
      case 3:
	NetSetup;
	break;
      case 4:
	PopUp("\"Asking for an address...\n\";NetRenew;",Fs);
	break;
      case 5:				//The gateway is the nearest machine that should answer
	if (net.gate)
	  PopUpPrint("NetPing(\"%s\");\"\n\";PressAKey;",NetIPSt(st,net.gate));
	else
	  PopUpOk("There is no gateway to test with.");
	break;
      default:
	choice=6;
    }
  } while (choice!=6);
}

CHwDev *NetFirstCard()
{//The card in use, or else the first one with a driver
  CHwDev *hw=hw_dev_head.next;
  if (net.up)
    return net.hw;
  while (hw!=&hw_dev_head) {
    if (hw->driver && hw->driver->net_start)
      return hw;
    hw=hw->next;
  }
  return NULL;
}

U0 NetSetPic(CDC *dc,I64 x,I64 y,I64)
{//For the Settings folder: three machines on one wire. Green when on.
  I64 i,c=DKGRAY;
  if (net.up && net.ip)
    c=GREEN;
  IcwBox(dc,x+10,y+20,44,3,c);
  IcwBox(dc,x+31,y+14,3,8,c);
  IcwBox(dc,x+10,y+20,3,6,c);
  IcwBox(dc,x+51,y+20,3,6,c);
  for (i=0;i<3;i++) {
    IcwBox(dc,x+i*21,y+((i+1)&1)*25,22,14,BLACK);
    IcwBox(dc,x+2+i*21,y+2+((i+1)&1)*25,18,10,LTCYAN);
  }
}

U0 NetSetStatus(U8 *st,I64)
{
  CHwDev *hw=NetFirstCard;
  if (hw)
    NetCardStatus(hw,st);
  else
    StrCpy(st,"no card");
}

U0 NetSetOpen(I64)
{
  CHwDev *hw=NetFirstCard;
  if (hw)
    NetCardSetup(hw);
  else
    PopUpOk("No network card with a driver.");
}

U0 NetWinInit()
{//Hook into every network driver.
  CHwDriver *d=hw_driver_head.next;
  while (d!=&hw_driver_head) {
    if (d->net_start) {
      d->status=&NetCardStatus;
      d->setup=&NetCardSetup;
    }
    d=d->next;
  }
  SettingAdd("Network","On and off, address, name servers",&NetSetPic,&NetSetOpen,&NetSetStatus);
}
NetWinInit;
