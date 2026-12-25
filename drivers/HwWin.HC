#help_index "Devices"
//HwWin.HC - the Hardware window: a picture of each device. Double-click one for its settings.
//
//  Hardware;		//Arrows and ENTER work too. A shows every chip. ESC closes.
//
//HOW TO ADD SETTINGS FOR A DEVICE: a driver may fill in two functions in its CHwDriver:
//  status	writes a short line under the picture, at most 14 characters
//  setup	runs on a double-click
//This file knows nothing about networks or sound. Those files hook themselves in.

#define HWW_W		120	//One device takes this much room
#define HWW_H		84
#define HWW_TOP		26
#define HWW_MAX		32

CHwDev *hww_dev[HWW_MAX];
I64 hww_num=0,hww_sel=0,hww_cols=2;	//hww_cols follows the window width
Bool hww_all=FALSE;

U0 HwwBox(CDC *dc,I64 x,I64 y,I64 w,I64 h,I64 color)
{
  dc->color=color;
  GrRect(dc,x,y,w,h);
}

U0 HwwCard(CDC *dc,I64 x,I64 y,I64 color)
{//A plug-in card, 64 by 40: metal strip, board, big chip, small parts, gold contacts.
  I64 i;
  HwwBox(dc,x+4,y+4,58,28,BLACK);
  HwwBox(dc,x+5,y+5,56,26,color);
  HwwBox(dc,x,y,5,40,DKGRAY);
  HwwBox(dc,x+1,y+1,3,38,WHITE);
  HwwBox(dc,x+28,y+10,16,14,BLACK);
  HwwBox(dc,x+30,y+12,3,2,LTGRAY);
  for (i=0;i<3;i++)
    HwwBox(dc,x+49,y+9+i*6,8,3,YELLOW);
  for (i=0;i<8;i++)
    HwwBox(dc,x+18+i*5,y+32,3,6,YELLOW);
}

U0 HwwPic(CDC *dc,I64 x,I64 y,CHwDev *hw)
{//Picture, 64 by 40
  I64 i;
  Bool works=hw->driver!=NULL;
  switch (hw->base_code) {
    case 0x02:				//Network card: a socket with two lights
      HwwCard(dc,x,y,GREEN);
      HwwBox(dc,x+5,y+9,17,16,LTGRAY);
      HwwBox(dc,x+7,y+13,13,9,BLACK);
      for (i=0;i<4;i++)
	HwwBox(dc,x+9+i*3,y+13,1,3,YELLOW);
      if (works) {
	HwwBox(dc,x+7,y+10,3,2,LTGREEN);
	HwwBox(dc,x+17,y+10,3,2,YELLOW);
      }
      break;
    case 0x04:				//Sound card: three round sockets
      HwwCard(dc,x,y,BLUE);
      HwwBox(dc,x+5,y+8,8,6,LTGREEN);
      HwwBox(dc,x+5,y+16,8,6,LTRED);
      HwwBox(dc,x+5,y+24,8,6,LTCYAN);
      for (i=0;i<3;i++)
	HwwBox(dc,x+8,y+10+i*8,3,2,BLACK);
      break;
    case 0x01:				//Disk
      HwwBox(dc,x+8,y,48,40,BLACK);
      HwwBox(dc,x+9,y+1,46,38,LTGRAY);
      dc->color=DKGRAY;
      GrCircle(dc,x+28,y+18,15);
      GrCircle(dc,x+28,y+18,4);
      GrLine(dc,x+49,y+34,x+32,y+20);
      HwwBox(dc,x+46,y+31,6,6,DKGRAY);
      break;
    case 0x03:				//Screen
      HwwBox(dc,x+6,y,52,32,DKGRAY);
      HwwBox(dc,x+9,y+3,46,25,BLUE);
      HwwBox(dc,x+13,y+7,22,3,WHITE);
      HwwBox(dc,x+13,y+13,30,2,LTGRAY);
      HwwBox(dc,x+13,y+18,26,2,LTGRAY);
      HwwBox(dc,x+28,y+32,8,4,DKGRAY);
      HwwBox(dc,x+18,y+36,28,3,DKGRAY);
      break;
    default:				//A chip with legs
      for (i=0;i<6;i++)
	HwwBox(dc,x+15+i*6,y+3,3,34,DKGRAY);
      HwwBox(dc,x+11,y+7,42,26,BLACK);
      HwwBox(dc,x+14,y+10,4,3,LTGRAY);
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

U0 HwwText(CDC *dc,I64 x,I64 y,U8 *st)
{//Centered below a picture
  GrPrint(dc,x+(HWW_W-StrLen(st)*FONT_WIDTH)/2,y,"%s",st);
}

U0 HwwDraw(CTask *task,CDC *dc)
{
  I64 i,x,y;
  U8 st[64];
  CHwDev *hw;
  hww_cols=MaxI64(1,task->pix_width/HWW_W);
  HwwBox(dc,0,0,task->pix_width,task->pix_height,LTGRAY);
  dc->color=BLACK;
  GrPrint(dc,8,8,"Double-click a device for its settings");
  for (i=0;i<hww_num;i++) {
    hw=hww_dev[i];
    x=(i%hww_cols)*HWW_W;
    y=HWW_TOP+(i/hww_cols)*HWW_H;
    if (i==hww_sel) {
      HwwBox(dc,x+3,y,HWW_W-6,HWW_H-4,BLUE);
      HwwBox(dc,x+5,y+2,HWW_W-10,HWW_H-8,WHITE);
    }
    HwwPic(dc,x+(HWW_W-64)/2,y+8,hw);
    dc->color=BLACK;
    HwwText(dc,x,y+54,HwwName(hw));
    if (hw->driver) {
      StrCpy(st,"works");
      if (hw->driver->status)
	(*hw->driver->status)(hw,st);
      dc->color=GREEN;
    } else {
      if (hw->base_code==1 || hw->base_code==3)
	StrCpy(st,"built in");		//TempleOS itself handles these
      else
	StrCpy(st,"not used");
      dc->color=DKGRAY;
    }
    HwwText(dc,x,y+66,st);
  }
}

U0 HwwFill()
{//Which devices to show. Bridges and system chips only on request: there is nothing to set.
  CHwDev *hw=hw_dev_head.next;
  hww_num=0;
  while (hw!=&hw_dev_head) {
    if (hww_num<HWW_MAX && (hww_all || hw->driver || (hw->base_code!=6 && hw->base_code!=8)))
      hww_dev[hww_num++]=hw;
    hw=hw->next;
  }
  if (hww_sel>=hww_num)
    hww_sel=0;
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

U0 HwwOpen()
{//Double-click or ENTER
  CHwDev *hw;
  if (hww_num) {
    hw=hww_dev[hww_sel];
    if (hw->driver && hw->driver->setup)
      (*hw->driver->setup)(hw);
    else
      HwInfo(hw);
  }
}

public U0 Hardware()
{//Show the devices. Uses this window until ESC.
  I64 a1,a2,msg,sc,i;
  Bool quit=FALSE;
  hww_all=FALSE;
  hww_sel=0;
  HwwFill;
  for (i=0;i<hww_num;i++)		//Begin at the network card
    if (hww_dev[i]->base_code==2)
      hww_sel=i;
  SettingsPush;
  AutoComplete;
  DocCursor;
  DocClear;
  Fs->draw_it=&HwwDraw;
  try {
    while (!quit) {
      msg=GetMsg(&a1,&a2,1<<MSG_KEY_DOWN|1<<MSG_MS_L_DOWN|1<<MSG_MS_L_D_DOWN);
      switch (msg) {
	case MSG_MS_L_DOWN:
	case MSG_MS_L_D_DOWN:
	  i=-1;
	  if (a2>=HWW_TOP && 0<=a1<hww_cols*HWW_W)
	    i=(a2-HWW_TOP)/HWW_H*hww_cols+a1/HWW_W;
	  if (0<=i<hww_num) {
	    hww_sel=i;
	    if (msg==MSG_MS_L_D_DOWN) {
	      HwwOpen;
	      FlushMsgs;
	    }
	  }
	  break;
	case MSG_KEY_DOWN:
	  sc=a2.u8[0];
	  switch (a1) {
	    case CH_ESC:
	    case CH_SHIFT_ESC:
	      quit=TRUE;
	      break;
	    case '\n':
	      HwwOpen;
	      break;
	    case 'a':
	    case 'A':
	      hww_all=!hww_all;
	      HwwFill;
	      break;
	    case 0:
	      i=hww_sel;
	      if (sc==SC_CURSOR_RIGHT)
		i++;
	      else if (sc==SC_CURSOR_LEFT)
		i--;
	      else if (sc==SC_CURSOR_DOWN)
		i+=hww_cols;
	      else if (sc==SC_CURSOR_UP)
		i-=hww_cols;
	      if (0<=i<hww_num)
		hww_sel=i;
	      break;
	  }
	  break;
      }
    }
  } catch
    Fs->catch_except=TRUE;		//CTRL-ALT-C also closes it
  SettingsPop;
}
