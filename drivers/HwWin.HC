#help_index "Devices"
//HwWin.HC - the Hardware window: a picture of each device. Double-click one for its settings.
//
//  Hardware;		//Also in the Settings folder. A shows every chip.
//
//HOW TO ADD SETTINGS FOR A DEVICE: a driver may fill in two functions in its CHwDriver:
//  status	writes a short line under the picture, at most 14 characters
//  setup	runs on a double-click
//This file knows nothing about networks or sound. Those files hook themselves in.
//The window itself comes from settings/IconWin.HC.

#define HWW_MAX		32

Bool hww_all=FALSE;

public U0 HwCardPic(CDC *dc,I64 x,I64 y,I64 color)
{//A plug-in card, 64 by 40: metal strip, board, big chip, small parts, gold contacts.
  I64 i;
  IcwBox(dc,x+4,y+4,58,28,BLACK);
  IcwBox(dc,x+5,y+5,56,26,color);
  IcwBox(dc,x,y,5,40,DKGRAY);
  IcwBox(dc,x+1,y+1,3,38,WHITE);
  IcwBox(dc,x+28,y+10,16,14,BLACK);
  IcwBox(dc,x+30,y+12,3,2,LTGRAY);
  for (i=0;i<3;i++)
    IcwBox(dc,x+49,y+9+i*6,8,3,YELLOW);
  for (i=0;i<8;i++) {
    IcwBox(dc,x+18+i*5,y+32,3,6,BROWN);
    IcwBox(dc,x+18+i*5,y+32,2,5,YELLOW);
  }
}

public U0 HwNetPic(CDC *dc,I64 x,I64 y,Bool lights)
{//Network card: a socket with two lights
  I64 i;
  HwCardPic(dc,x,y,GREEN);
  IcwBox(dc,x+5,y+9,17,16,LTGRAY);
  IcwBox(dc,x+7,y+13,13,9,BLACK);
  for (i=0;i<4;i++)
    IcwBox(dc,x+9+i*3,y+13,1,3,YELLOW);
  if (lights) {
    IcwBox(dc,x+7,y+10,3,2,LTGREEN);
    IcwBox(dc,x+17,y+10,3,2,YELLOW);
  }
}

U0 HwwPic(CDC *dc,I64 x,I64 y,I64 data)
{
  CHwDev *hw=data;
  I64 i;
  switch (hw->base_code) {
    case 0x02:
      HwNetPic(dc,x,y,hw->driver!=NULL);
      break;
    case 0x04:				//Sound card: three round sockets
      HwCardPic(dc,x,y,BLUE);
      IcwBox(dc,x+5,y+8,8,6,LTGREEN);
      IcwBox(dc,x+5,y+16,8,6,LTRED);
      IcwBox(dc,x+5,y+24,8,6,LTCYAN);
      for (i=0;i<3;i++)
	IcwBox(dc,x+8,y+10+i*8,3,2,BLACK);
      break;
    case 0x01:				//Disk
      IcwBox(dc,x+8,y,48,40,BLACK);
      IcwBox(dc,x+9,y+1,46,38,LTGRAY);
      dc->color=DKGRAY;
      GrCircle(dc,x+28,y+18,15);
      GrCircle(dc,x+28,y+18,4);
      GrLine(dc,x+49,y+34,x+32,y+20);
      IcwBox(dc,x+46,y+31,6,6,DKGRAY);
      break;
    case 0x03:				//Screen
      IcwBox(dc,x+6,y,52,32,DKGRAY);
      IcwBox(dc,x+9,y+3,46,25,BLUE);
      IcwBox(dc,x+13,y+7,22,3,WHITE);
      IcwBox(dc,x+13,y+13,30,2,LTGRAY);
      IcwBox(dc,x+13,y+18,26,2,LTGRAY);
      IcwBox(dc,x+28,y+32,8,4,DKGRAY);
      IcwBox(dc,x+18,y+36,28,3,DKGRAY);
      break;
    default:				//A chip with legs
      for (i=0;i<6;i++)
	IcwBox(dc,x+15+i*6,y+3,3,34,DKGRAY);
      IcwBox(dc,x+11,y+7,42,26,BLACK);
      IcwBox(dc,x+14,y+10,4,3,LTGRAY);
  }
}

U8 *HwwName(CHwDev *hw)
{
  switch (hw->base_code) {
    case 0x01: return "Disk";
    case 0x02: return "Network card";
    case 0x03: return "Screen";
    case 0x04: return "Sound card";
    case 0x06: return "Bridge";
    case 0x0C: return "USB";
  }
  if (hw->bus_type==HW_BUS_ISA)
    return "Sound card";		//The only kind of ISA card we know
  return "System";
}

U0 HwwStatus(U8 *st,I64 data)
{
  CHwDev *hw=data;
  if (hw->driver) {
    StrCpy(st,"works");
    if (hw->driver->status)
      (*hw->driver->status)(hw,st);
  } else if (hw->base_code==1 || hw->base_code==3)
    StrCpy(st,"built in");		//TempleOS itself handles these
  else
    StrCpy(st,"not used");
}

U0 HwInfo(CHwDev *hw)
{//Plain facts, for devices without settings
  U8 *st;
  if (hw->bus_type==HW_BUS_PCI)
    st=MStrPrint("%s\n\nMaker %04X, model %04X\nPlace %02X:%02X.%d\n%s\n",HwwName(hw),
	  hw->vendor,hw->dev_id,hw->bus,hw->dev,hw->fun,hw->note);
  else
    st=MStrPrint("%s\n\n%s\n",HwwName(hw),hw->note);
  PopUpOk(st);
  Free(st);
}

U0 HwwOpen(I64 data)
{
  CHwDev *hw=data;
  if (hw->driver && hw->driver->setup)
    (*hw->driver->setup)(hw);
  else
    HwInfo(hw);
}

U0 HwwFill(CIconWin *w)
{//Which devices to show. Bridges and system chips only on request: there is nothing to set.
  CHwDev *hw=hw_dev_head.next;
  CIcon *c;
  I64 n=0;
  w->num=0;				//The window manager may draw while we work
  while (hw!=&hw_dev_head) {
    if (n<HWW_MAX && (hww_all || hw->driver || (hw->base_code!=6 && hw->base_code!=8))) {
      c=&w->icons[n++];
      c->name=HwwName(hw);
      c->info=hw->note;
      c->pic=&HwwPic;
      c->status=&HwwStatus;
      c->open=&HwwOpen;
      c->data=hw;
      if (!hww_all && hw->base_code==2)
	w->sel=n-1;			//Begin at the network card
    }
    hw=hw->next;
  }
  if (w->sel>=n)
    w->sel=0;
  w->num=n;
}

Bool HwwKey(CIconWin *w,I64 ch)
{
  if (ch=='a' || ch=='A') {
    hww_all=!hww_all;
    HwwFill(w);
    return TRUE;
  }
  return FALSE;
}

public U0 Hardware()
{//Show the devices. Uses this window until ESC.
  CIconWin w;
  MemSet(&w,0,sizeof(CIconWin));
  w.title="Hardware";
  w.icons=CAlloc(sizeof(CIcon)*HWW_MAX);
  w.key=&HwwKey;
  hww_all=FALSE;
  HwwFill(&w);
  IconWinRun(&w);
  Free(w.icons);
}

U0 HwSetPic(CDC *dc,I64 x,I64 y,I64)
{//For the Settings folder: a computer
  IcwBox(dc,x+2,y+1,40,28,DKGRAY);
  IcwBox(dc,x+5,y+4,34,21,CYAN);
  IcwBox(dc,x+8,y+7,14,2,WHITE);
  IcwBox(dc,x+8,y+11,22,2,WHITE);
  IcwBox(dc,x+18,y+29,8,5,DKGRAY);
  IcwBox(dc,x+10,y+34,24,3,DKGRAY);
  IcwBox(dc,x+46,y+1,16,37,BLACK);
  IcwBox(dc,x+47,y+2,14,35,LTGRAY);
  IcwBox(dc,x+49,y+5,10,3,DKGRAY);
  IcwBox(dc,x+49,y+10,10,3,DKGRAY);
  IcwBox(dc,x+52,y+28,4,4,LTGREEN);
}

U0 HwSetOpen(I64)
{
  Hardware;
}
SettingAdd("Hardware","Everything inside this computer",&HwSetPic,&HwSetOpen);
