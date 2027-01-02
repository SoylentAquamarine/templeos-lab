U8 * cdLines[111]={
"CalicOS is a 64-bit operating system for recreational","programming. It is based on TempleOS 5.03, written by Terry A.","Davis and released into the public domain. CalicOS keeps","what made TempleOS special -- one language everywhere, a","whole system small enough to read -- and adds what it needs to","run on today's computers and networks.","","Specifications","Based on TempleOS 5.03. The version: Control Panel > About","Processor x86_64 (64-bit Intel or AMD), one or more cores","Memory 512 MB or more","Language Calico C (based on HolyC): the command line, the",
"programs and the system itself are all Calico C, compiled to","native x86_64 code","Starting UEFI or BIOS. Boot menu: desktop, Command Prompt,","two safe modes, plain 640x480 screen","Screen With UEFI full colour, up to 1920 by 1200. With BIOS","640x480 with 16 colours","Disks SATA (AHCI), NVMe, IDE, USB sticks, SD cards,","MegaRAID, LSI, BusLogic, VMware pvscsi, virtio","File systems FAT and RedSea; reads ISO, UDF, ext, HFS+","USB USB 1.1, 2 and 3: keyboards, mice, tablets and memory","sticks, also behind hubs. Sticks can be plugged in and pulled","out while running",
"Network Intel (8255x, E1000 family, 82576, I350, I210), Realtek","RTL8139 and RTL8168, NE2000, DEC Tulip, NVIDIA nForce,","AMD PCnet, VMware vmxnet3, virtio. Automatic addresses,","name lookups, ping, TCP, a firewall","Remote use SSH server written in Calico C, key-only login","Sound Sound Blaster 16, Ensoniq AudioPCI, AC97, Intel HD","Audio, virtio sound","Messages A system log for drivers and services: Start > System","> Messages","Tested on HP EliteDesk 705 G4 (NVMe), MacBook Pro 2009,","VirtualBox, QEMU","",
"What it is like","","CalicOS is small, so you can read and change any part of it.","Games and most programs run apart from the system: if one","crashes, the rest goes on, and it asks before it uses the network","or your folders. The system itself and what you type in a","terminal have full access. A mistake there can stop it, and you","restart in seconds.","","The command line feeds straight into the Calico C compiler,","line by line. There is no separate shell language: Dir; lists files,","Ed(\"file.HC\"); edits one, and #include \"file\" loads and runs a",
"program. Statements outside functions run at once, so a","program is simply a file whose last line calls its main function.","","Everything is compiled to native code when it is loaded.","Starting up compiles much of the system from source, which","takes a few seconds. There are no object files and normally no","executables.","","Tasks, processes and threads are the same thing: a task. Each","task can have one window, and tasks can have child tasks with","windows. The Adam task is the parent of all tasks; what is","declared in Adam is visible to every program.",
"","Using it","","The desktop has a Start menu (the cat at the bottom left), a","taskbar with a clock, and My Computer and the Recycle Bin.","Double-click one, or move with the arrow keys and press","Enter. Tap Windows or Command for Start. Esc closes it.","","Start > Control Panel holds the settings: mouse, keyboard, date","and time, display, sound, network and firewall. Start > System","shows the task manager, the system log, processors and drives,","memory and USB devices.",
"","In a terminal:","Left-click a file name in a Dir; listing to edit it; right-click to run it.","F5 runs the file you are editing; Esc saves and closes; Shift-Esc","closes without saving.","Ctrl-m opens your Personal Menu.","F1 opens help.","Ctrl-t shows the formatting commands in a document.","Ctrl-r draws or edits a picture in a document.","Ctrl-d opens the file manager.","Alt-m maximises a window; Alt-v and Alt-h tile windows.","Ctrl-Alt-t opens a new terminal; Ctrl-Alt-n goes to the next",
"window; Ctrl-Alt-x closes one.","","Find() searches files, and can replace text across many files.","While browsing code, the AutoComplete window looks things","up as you type; Ctrl-Shift-F1 jumps to where a name is defined,","and Shift-Esc goes back.","","Files and folders","/Home your own files and start-up scripts. Back it up with","CopyTree().","/Programs programs, each in its own folder","/Games games",
"/System the system: kernel, compiler, Adam, drivers, network,","settings, help","/etc settings files","","File names ending in .Z are compressed and uncompressed","automatically. If a file isn't found, the name with or without .Z is","tried, and then the parent folders.","","Where to go next","","Help & Index, Demo Index, Calico C, and the CalicOS Guide.","Look in /Programs and /Games for ideas.",
"","CalicOS is free software in the public domain, like TempleOS.","Website: soylentaquamarine.github.io/CalicOS"};
#define CD_LINES 111
// Classic desktop for CalicOS. Run in a fresh terminal.
#include "::/System/Desktop/UsbTray"
I64 cdPick=0;		//In CalicOS Tools
//The icons at the left. Everything else is in the Start menu.
#define CD_ICONS	2
I64 cdIcon=-1;		//The chosen one, -1 none
U8 *cdIconNames[CD_ICONS]={"My Computer","Recycle Bin"};
Bool cdBinLook=TRUE;	//Count what is in the bins: at the start, and when a stick comes or goes
Bool cdFramed=FALSE,cdPressed=FALSE;
Bool cdMenu=FALSE,cdShow=FALSE;
Bool cdTop=FALSE;	//The open panel is in front of the windows (see CDPanelAt)
I64 cdBarMs=0;	//Taskbar: 1 the button went down on an empty part of it, 2 it is being dragged
U8 *cdNames[7]={"Command Prompt","Files","Games","Music","Manual","System","Menu"};
U8 *cdInfo[7]={"Commands for files and programs","Browse local drives","Browse game sources","Open Calico Music","Read the welcome guide","View system resources","Personal Menu"};

Bool cdRead=FALSE;
I64 cdLine=0;
//An icon for each drive on a USB stick, below the others while the stick is in
#define CD_DRVS	6
#define CD_TBH	40	//The taskbar's height: DESK_BAR_ROWS
#define CD_TBSW	112	//and its width at the left or right: DESK_BAR_COLS
I64 CDDeskX()
{//The icons keep clear of the taskbar
  if (desk_side==2) return CD_TBSW;
  return 0;
}
I64 CDDeskY()
{
  if (desk_side==1) return CD_TBH;
  return 0;
}
//The desktop's icons go down the left side: My Computer, the Recycle Bin, then a USB drive each.
//15 pixels stay free above and beside them (Steve, 31 Dec 2026). Full: another column.
#define CD_FREE	15
#define CD_STEP	66	//From one icon to the next
#define CD_SPOTW	108	//The name's box
I64 CDSpots()
{//How many fit below each other, above a taskbar at the bottom
  return MaxI64(CD_ICONS,(GR_HEIGHT-CD_TBH-CD_FREE)/CD_STEP);
}
I64 CDSpotX(I64 n) {return CDDeskX+CD_FREE+n/CDSpots()*(CD_SPOTW+4);}
I64 CDSpotY(I64 n) {return CDDeskY+CD_FREE+n%CDSpots()*CD_STEP;}
U8 cdDrvLet[CD_DRVS];
I64 cdDrvN=0,cdDrvPick=-1;	//How many; the chosen one, or -1
I64 CDSpotAt(I64 x,I64 y)
{//The icon at (x,y): 0 to CD_ICONS-1, then the USB drives. -1: none
  I64 n;
  for (n=0;n<CD_ICONS+cdDrvN;n++)
    if (0<=x-CDSpotX(n)<CD_SPOTW && 0<=y-CDSpotY(n)<58) return n;
  return -1;
}

U0 CDBox(CDC *d,I64 x,I64 y,I64 w,I64 h,I64 c)
{//c: one of the 16 colours or a theme colour, Adam/Gr/GrTheme.HC
  ThRect(d,x,y,w,h,c);
}

I64 CDWidth(U8 *s)
{
  return GrSmoothLen(s);
}

U0 CDLabel(CDC *d,I64 x,I64 y,U8 *s,I64 c,Bool bold=TRUE)
{//The lettering itself is in Adam/Gr/GrFont.HC.
  GrSmooth(d,x,y,s,c,bold);
}

U0 CDPanel(CDC *d,I64 x,I64 y,I64 w,I64 h,Bool down=FALSE)
{
  if (down) {
    CDBox(d,x,y,w,h,TH_LIGHT);
    CDBox(d,x,y,w-1,h-1,TH_SHADOW);
  } else {
    CDBox(d,x,y,w,h,TH_FRAME);
    CDBox(d,x,y,w-1,h-1,TH_LIGHT);
    CDBox(d,x+1,y+1,w-2,h-2,TH_SHADOW);
  }
  CDBox(d,x+2-down,y+2-down,w-4+2*down,h-4+2*down,TH_BUTTON);
}

#define CDI_EDGE	0x4A535E	//Outline of the gray machines
#define CDI_TOP		0xF4F7FA	//Their shading
#define CDI_BOTTOM	0xAAB4C0

U0 CDScreen(CDC *d,I64 x,I64 y,U32 top,U32 bottom)
{//A monitor on its foot, 36 x 32.
  GrShadeBox(d,x,y,36,26,CDI_TOP,CDI_BOTTOM,CDI_EDGE);
  GrShadeBox(d,x+4,y+4,28,18,top,bottom,0x20262E);
  Gr32VGrad(d,x+13,y+26,10,3,0x8A94A0,0x6A7480);
  GrShadeBox(d,x+7,y+29,22,4,CDI_TOP,CDI_BOTTOM,CDI_EDGE);
}

U0 CDIcon32(CDC *d,I64 x,I64 y,I64 n)
{//The same icons in full colour.
  I64 i;
  switch (n) {
    case 0:
      CDScreen(d,x,y,0x2A3440,0x0A0E14);
      d->color=LTGREEN;
      GrPrint(d,x+7,y+8,">_");
      break;
    case 1:
      GrIconFolder(d,x,y+3);
      break;
    case 2:
      GrShadeBox(d,x,y+5,36,24,CDI_TOP,CDI_BOTTOM,CDI_EDGE);
      Gr32VGrad(d,x+4,y+15,13,5,0x4A535E,0x20262E);
      Gr32VGrad(d,x+8,y+11,5,13,0x4A535E,0x20262E);
      GrShadeBox(d,x+19,y+16,7,7,0x7FB2FF,0x1D4FC0,0x12307A);
      GrShadeBox(d,x+26,y+11,7,7,0xFF9A8C,0xC8261A,0x7A120A);
      break;
    case 3:
      GrShadeBox(d,x+10,y+2,22,6,0x5A7CC8,0x24408C,0x182A5C);
      for (i=0;i<2;i++) {
	Gr32VGrad(d,x+10+i*18,y+7,4,18,0x24408C,0x182A5C);
	GrShadeBox(d,x+2+i*18,y+24,12,8,0x8FD8FF,0x2E7FD0,0x182A5C);
      }
      break;
    case 4:
      GrShadeBox(d,x+5,y,26,33,0xFFFFFF,0xDFE6EE,0x4A535E);
      Gr32VGrad(d,x+6,y+1,5,31,0x5C92F0,0x1B3F9A);
      Gr32Rect(d,x+14,y+6,13,2,0x2F62B8);
      for (i=1;i<5;i++) Gr32Rect(d,x+14,y+6+i*5,13,2,0x9AA6B4);
      break;
    case 5:
      GrShadeBox(d,x,y,36,32,CDI_TOP,CDI_BOTTOM,CDI_EDGE);
      for (i=0;i<3;i++) {
	Gr32Rect(d,x+5,y+7+i*8,26,1,0x4A535E);
	Gr32Rect(d,x+5,y+8+i*8,26,1,0xFFFFFF);
	GrShadeBox(d,x+7+i*8,y+4+i*8,7,8,0x7FB2FF,0x1D4FC0,0x12307A);
      }
      break;
    case 6:
      GrShadeBox(d,x,y,36,32,0xFFFFFF,0xDFE6EE,CDI_EDGE);
      Gr32HGrad(d,x+1,y+1,34,7,0x1B3F9A,0x5C92F0);
      for (i=0;i<3;i++) {
	GrShadeBox(d,x+5,y+11+i*6,5,5,0x8FD8FF,0x2E7FD0,0x182A5C);
	Gr32Rect(d,x+13,y+13+i*6,18,2,0x5C6670);
      }
      break;
    case 7:
      CDScreen(d,x,y,0x8FD8FF,0x1D6FC0);
      break;
    case 8:
      CDScreen(d,x,y,0x2A3440,0x0A0E14);
      GrShadeBox(d,x+14,y+8,8,10,0xFF9A8C,0xC8261A,0x7A120A);
      break;
    case 9:
      GrShadeBox(d,x+11,y,14,11,CDI_TOP,CDI_BOTTOM,CDI_EDGE);
      Gr32Rect(d,x+14,y+4,3,3,0x20262E);
      Gr32Rect(d,x+19,y+4,3,3,0x20262E);
      GrShadeBox(d,x+7,y+10,22,23,0x5C92F0,0x1B3F9A,0x12307A);
      GrShadeBox(d,x+11,y+16,14,11,0xFFFFFF,0xDFE6EE,0x12307A);
      break;
  }
}

U0 CDBinIcon(CDC *d,I64 x,I64 y,Bool full)
{//A bin with ribs, 26 wide and 32 high; full: paper looks out of it.
  I64 i;
  if (full) {
    CDBox(d,x+8,y,9,10,BLACK);
    CDBox(d,x+9,y+1,7,9,WHITE);
    CDBox(d,x+16,y+2,10,8,BLACK);
    CDBox(d,x+17,y+3,8,7,YELLOW);
  }
  for (i=0;i<24;i++) {//Narrower at the bottom
    CDBox(d,x+5+i/8,y+9+i,26-i/8*2,1,BLACK);
    CDBox(d,x+6+i/8,y+9+i,24-i/8*2,1,LTGRAY);
    CDBox(d,x+7+i/8,y+9+i,3,1,WHITE);
    CDBox(d,x+27-i/8,y+9+i,2,1,DKGRAY);
  }
  for (i=0;i<3;i++) CDBox(d,x+13+i*5,y+13,2,17,DKGRAY);
  CDBox(d,x+7,y+32,22,1,BLACK);
  CDBox(d,x+3,y+7,30,4,BLACK);
  CDBox(d,x+4,y+8,28,2,WHITE);
}

U0 CDIcon(CDC *d,I64 x,I64 y,I64 n)
{
  I64 i;
  if (n==10) {
    CDBinIcon(d,x,y,bin_count>0);
    return;
  }
  if (Gr32On) {
    CDIcon32(d,x,y,n);
    return;
  }
  switch (n) {
    case 0:
      CDPanel(d,x,y,36,26);
      CDBox(d,x+4,y+4,28,18,BLACK);
      d->color=LTGREEN;
      GrPrint(d,x+7,y+8,">_");
      CDBox(d,x+10,y+26,16,4,DKGRAY);
      CDBox(d,x+5,y+30,26,2,WHITE);
      break;
    case 1:
      CDBox(d,x,y+3,16,8,BROWN);
      CDBox(d,x,y+8,36,23,BLACK);
      CDBox(d,x+1,y+8,34,21,YELLOW);
      CDBox(d,x+3,y+11,30,13,WHITE);
      CDBox(d,x+1,y+15,34,14,BROWN);
      CDBox(d,x+1,y+16,33,12,YELLOW);
      break;
    case 2:
      CDPanel(d,x,y+5,36,24);
      CDBox(d,x+4,y+15,13,5,BLACK);
      CDBox(d,x+8,y+11,5,13,BLACK);
      CDBox(d,x+20,y+17,5,5,BLUE);
      CDBox(d,x+27,y+12,5,5,RED);
      break;
    case 3:
      CDBox(d,x+10,y+2,22,6,BLACK);
      for (i=0;i<2;i++) {
        CDBox(d,x+10+i*18,y+4,4,24,BLACK);
        CDBox(d,x+2+i*18,y+24,12,7,BLACK);
        CDBox(d,x+3+i*18,y+24,8,4,LTCYAN);
      }
      break;
    case 4:
      CDBox(d,x+5,y,26,33,BLACK);
      CDBox(d,x+6,y+1,23,30,WHITE);
      CDBox(d,x+6,y+1,4,30,BLUE);
      for (i=0;i<4;i++) CDBox(d,x+13,y+6+i*5,13,2,DKGRAY);
      break;
    case 6:
      CDPanel(d,x,y,36,32);
      CDBox(d,x+3,y+3,30,6,BLUE);
      for (i=0;i<3;i++) {
        CDBox(d,x+5,y+12+i*6,4,4,CYAN);
        CDBox(d,x+12,y+13+i*6,18,2,BLACK);
      }
      break;
    case 7:
    case 8:
      CDPanel(d,x+2,y,32,26);
      CDBox(d,x+6,y+4,24,18,BLACK);
      if (n==7) CDBox(d,x+7,y+5,22,16,CYAN);
      else CDBox(d,x+15,y+9,6,8,LTRED);
      CDBox(d,x+12,y+26,12,3,DKGRAY);
      CDBox(d,x+7,y+29,22,3,LTGRAY);
      break;
    case 9:	//USB stick
      CDPanel(d,x+11,y,14,10);
      CDBox(d,x+14,y+4,3,3,BLACK);
      CDBox(d,x+19,y+4,3,3,BLACK);
      CDBox(d,x+7,y+10,22,23,BLACK);
      CDBox(d,x+8,y+11,20,21,BLUE);
      CDBox(d,x+8,y+11,2,21,LTBLUE);
      CDBox(d,x+12,y+17,12,9,WHITE);
      break;
    case 5:
      CDPanel(d,x,y,36,32);
      for (i=0;i<3;i++) {
        CDBox(d,x+5,y+7+i*8,26,2,BLACK);
        CDPanel(d,x+7+i*8,y+4+i*8,7,8);
      }
      break;
  }
}

// Five-pixel corner profile, drawn without a mask.
U0 CDRound(CDC *d,I64 x,I64 y,I64 w,I64 h,I64 c)
{
  CDBox(d,x+4,y,w-8,h,c);
  CDBox(d,x+2,y+1,w-4,h-2,c);
  CDBox(d,x+1,y+2,w-2,h-4,c);
  CDBox(d,x,y+4,w,h-8,c);
}

// Taskbar, Windows 95 size (docs/WINDOW-STYLE.md): a 30-pixel bar, 24-pixel buttons 3 from
// its edges. Everything below uses these, never numbers of its own.
//It can be at any side (desk_side, see WinAreaTop in Adam/Gr/GrInitB.HC). At the left or right it is
//a column: Start on top, the windows' buttons under each other, the clock at the bottom.
I64 CDBarX()
{
  if (desk_side==3) return GR_WIDTH-CD_TBSW;
  return 0;
}
I64 CDBarY()
{
  if (!desk_side) return GR_HEIGHT-CD_TBH;
  return 0;
}
I64 CDBarW()
{
  if (desk_side>=2) return CD_TBSW;
  return GR_WIDTH;
}
I64 CDBarH()
{
  if (desk_side>=2) return GR_HEIGHT;
  return CD_TBH;
}
Bool CDOnBar(I64 x,I64 y)
{
  return CDBarX<=x<CDBarX+CDBarW && CDBarY<=y<CDBarY+CDBarH;
}
#define CD_TBB	(CDBarY+8)		//Top of the Start button
#define CD_SBX	(CDBarX+3)
I64 CDBtnW(I64 w)
{//A button's width: w along the bar, all of it in a column
  if (desk_side>=2) return CD_TBSW-6;
  return w;
}
#define CD_SBW	(CDBtnW(82))
#define CD_TTW	(CDBtnW(176))	//Task button: only while CalicOS Tools is open

//The Start button's cat: a calico head from branding/calico-cats.png, k black, o brown, w white.
U8 *cdCat[17]={
  ".k................k.",
  ".kk..............kk.",
  ".kok............kkk.",
  ".kook..........kkkk.",
  ".kowok........kkwkk.",
  ".kowwokkkkkkkkkwwkk.",
  "kooooowwwwwwwwkkkkkk",
  "koooowwwwwwwwwwkkkkk",
  "kooowkkwwwwwwkkwkkkk",
  "koowwkkwwwwwwkkwwkkk",
  "kwwwwwwwwwwwwwwwwwwk",
  "kwwwwwwwwoowwwwwwwwk",
  "kwwwwwwwwkkwwwwwwwwk",
  ".kwwwwwwkwwkwwwwwwk.",
  "..kwwwwwwwwwwwwwwk..",
  "...kkwwwwwwwwwwkk...",
  ".....kkkkkkkkkk....."};

U0 CDCat(CDC *d,I64 x,I64 y)
{
  I64 i,j;
  U8 c;
  for (j=0;j<17;j++)
    for (i=0;i<20;i++) {
      c=cdCat[j][i];
      if (c!='.') {
	if (c=='k') d->color=BLACK;
	else if (c=='o') d->color=BROWN;
	else d->color=WHITE;
	GrPlot(d,x+i,y+j);
      }
    }
}

U0 CDRPanel(CDC *d,I64 x,I64 y,I64 w,I64 h,Bool down=FALSE)
{//CDPanel with the slightly rounded corners of CDRound: the Start button.
  if (down) {
    CDRound(d,x,y,w,h,TH_LIGHT);
    CDRound(d,x,y,w-1,h-1,TH_FRAME);
    CDRound(d,x+1,y+1,w-2,h-2,TH_BUTTON);
    CDRound(d,x+1,y+1,w-3,h-3,TH_SHADOW);
    CDRound(d,x+2,y+2,w-4,h-4,TH_BUTTON);
  } else {
    CDRound(d,x,y,w,h,TH_FRAME);
    CDRound(d,x,y,w-1,h-1,TH_LIGHT);
    CDRound(d,x+1,y+1,w-2,h-2,TH_SHADOW);
    CDRound(d,x+1,y+1,w-3,h-3,TH_BUTTON);
  }
}

U8 cdClockTxt[16];
U8 *CDClockStr()
{//12-hour time without seconds, as Windows 95 showed it: "1:06 AM". Midnight is 12 AM.
  CDateStruct ds;
  I64 h;
  U8 *ap="AM";
  Date2Struct(&ds,Now);
  h=ds.hour;
  if (h>=12) ap="PM";
  h%=12;
  if (!h) h=12;
  StrPrint(cdClockTxt,"%d:%02d %s",h,ds.min,ap);
  return cdClockTxt;
}

//Taskbar buttons, one for each window with the standard frame (src/System/Adam/WinMgr.HC), shown or
//minimised. A click shows the window again and puts it in front.
#define CD_TB_N	3
#define CD_TBW	(CDBtnW(88))
I64 CDTTX()
{
  if (desk_side>=2) return CD_SBX;
  return CD_SBX+CD_SBW+6;
}
I64 CDTTY()
{
  if (desk_side>=2) return CD_TBB+32;
  return CD_TBB;
}
I64 CDBtnX(I64 j)
{//The programs move over for the task button
  if (desk_side>=2) return CD_SBX;
  return CDTTX+cdShow*(CD_TTW+6)+j*(CD_TBW+4);
}
I64 CDBtnY(I64 j)
{
  if (desk_side>=2) return CDTTY+(cdShow+j)*28;
  return CD_TBB;
}
Bool CDBtnAt(I64 j,I64 x,I64 y)
{
  return CDBtnX(j)<=x<CDBtnX(j)+CD_TBW && CDBtnY(j)<=y<CDBtnY(j)+24;
}
CTask *cdTasks[CD_TB_N];

U0 CDTaskBtns(CDC *d)
{
  I64 j=0,n;
  CTask *task=sys_winmgr_task->next_task;
  U8 buf[16];
  MemSet(cdTasks,0,sizeof(cdTasks));
  while (task!=sys_winmgr_task && j<CD_TB_N) {
    if (TaskValidate(task) && task!=Fs && task!=adam_task && !Bt(&task->display_flags,DISPLAYf_NO_BORDER) &&
	  (Bt(&task->display_flags,DISPLAYf_SHOW) || WinFrameMinimised(task)) && !WinDocked(task))
      cdTasks[j++]=task;
    task=task->next_task;
  }
  for (j=0;j<CD_TB_N;j++)
    if (task=cdTasks[j]) {
      CDPanel(d,CDBtnX(j),CDBtnY(j),CD_TBW,24,task==sys_focus_task);
      n=MinI64(15,GrSmoothFit(task->task_title,CD_TBW-10,FALSE));	//What fits the button
      MemCpy(buf,task->task_title,n);
      buf[n]=0;
      CDLabel(d,CDBtnX(j)+6,CDBtnY(j)+4,buf,TH_BUTTON_TEXT,FALSE);
    }
}

U8 cdDateTxt[16];
U8 *CDDateStr()
{//As in the US and on Windows: "12/30/2026"
  CDateStruct ds;
  Date2Struct(&ds,Now);
  StrPrint(cdDateTxt,"%d/%d/%d",ds.mon,ds.day_of_mon,ds.year);
  return cdDateTxt;
}

I64 CDClockW()
{//The clock box, as wide as "12:59 PM" or the longest date needs
  return MaxI64(CDWidth("12:59 PM"),GrSmallLen("12/30/2026"))+16;
}

I64 CDClockX()
{
  if (desk_side>=2) return CDBarX+(CD_TBSW-CDClockW)/2;
  return GR_WIDTH-3-CDClockW;
}
I64 CDClockY()
{
  if (desk_side>=2) return GR_HEIGHT-37;
  return CDBarY+3;
}

U0 CDClock(CDC *d)
{//The time and below it the date, at the end of the taskbar. Local time: the clock is set in
//the time zone chosen in Settings (NetTime.HC). A click opens Date and time.
  I64 w=CDClockW,x=CDClockX,y=CDClockY;
  U8 *t=CDClockStr();
  CDPanel(d,x,y,w,34,TRUE);
  CDLabel(d,x+(w-CDWidth(t))/2,y+3,t,TH_BUTTON_TEXT);
  t=CDDateStr;
  GrSmall(d,x+(w-GrSmallLen(t))/2,y+18,t,TH_BUTTON_TEXT);
}

Bool pmOpen=FALSE;
I64 pmTab=0,pmItem=0;
U8 *pmTabs[4]={"Essentials","Explore","Games","Code"};
U8 *pmTitle[24]={
  "Welcome","Help index","Demo index","Applications","Home files","Original menu",
  "Graphics","Sound","Documents","Lectures","Games folder","Examples",
  "Titanium","Black Diamond","Flap Bat","Varoom","Flat Tops","Bomber Golf",
  "Kernel","Compiler","Adam","Assembly","Multicore","Startup file"};
U8 *pmSub[24]={
  "Read the guide","Look up commands","Browse examples","Installed programs","Your workspace","Classic Ctrl+M view",
  "Drawing & animation","Music & effects","DolDoc samples","Programming lessons","All game sources","Browse all demos",
  "Take flight","Mountain slopes","Dodge obstacles","Motor racing","Naval strategy","Aerial challenge",
  "System internals","Calico C toolchain","Desktop services","Low-level demos","Parallel examples","View StartOS.HC"};
U8 *pmPath[24]={
  "Welcome","HelpIndex","DemoIndex","::/Programs","~","",
  "::/Programs/Examples/Graphics","::/Programs/Examples/Snd","::/Programs/Examples/DolDoc","::/Programs/Examples/Lectures","::/Games","::/Programs/Examples",
  "::/Games/Titanium/Run","::/Games/BlackDiamond.HC","::/Games/FlapBat.HC",
  "::/Games/Varoom.HC","::/Games/FlatTops.HC","::/Games/BomberGolf.HC",
  "::/System/Kernel","::/System/Compiler","::/System/Adam","::/Programs/Examples/Asm","::/Programs/Examples/MultiCore","::/StartOS.HC"};
U8 pmIcon[24]={4,4,4,1,1,6,1,3,4,4,2,1,2,2,2,2,2,2,1,1,1,0,0,4};

U0 PMDraw(CDC *d)
{
  I64 i,x,y,k,c;
  for (i=0;i<4;i++) {
    x=140+116*i;
    if (pmTab==i) {
      CDRound(d,x,84,112,30,TH_SELECT);
      c=TH_SELECT_TEXT;
    } else c=TH_WINDOW_TEXT;
    CDLabel(d,x+56-CDWidth(pmTabs[i])/2,91,pmTabs[i],c);
  }
  CDBox(d,142,121,460,1,TH_SHADOW);
  for (i=0;i<6;i++) {
    k=pmTab*6+i;
    x=141+i%2*234;
    y=132+i/2*81;
    CDRound(d,x,y,226,73,TH_SHADOW);
    CDRound(d,x+1,y+1,224,71,TH_WINDOW);
    CDIcon(d,x+10,y+20,pmIcon[k]);
    if (pmItem==i) {
      CDRound(d,x+52,y+9,166,26,TH_SELECT);
      c=TH_SELECT_TEXT;
    } else c=TH_WINDOW_TEXT;
    CDLabel(d,x+58,y+14,pmTitle[k],c);
    CDLabel(d,x+58,y+41,pmSub[k],TH_WINDOW_TEXT,FALSE);
  }
  CDLabel(d,142,384,"Tab: category     Arrows: select     Enter: open     Esc: back",TH_BUTTON_TEXT,FALSE);
}

U0 CDErr(U8 *what)
{//Something the desktop started failed: say so in the system log (Start > System > Messages),
//not on the desktop.
  SysLog("Desktop: %s failed, error %c at %P\n",what,Fs->except_ch,Fs->except_callers[0]);
  Fs->catch_except=TRUE;
}

U0 CDSaveErr()
{//In a catch. A disk that can't be written doesn't end the desktop: the change holds until the next start.
//StartUp/DiskWatch.HC tells the user
  if (Fs->except_ch=='NvIO' || Fs->except_ch=='BlkDev') {
    LogPut(LP_FILES,LL_ERROR,"The desktop couldn't save a setting");
    Fs->catch_except=TRUE;
  }
}

U0 CDTraySave(I64 i)
{
  if (tray[i].save)
    try
      (*tray[i].save)();
    catch
      CDSaveErr;
}

U8 *cdTitle=NULL;
I64 cdWinN=0;

U0 CDOpen(U8 *cmd,U8 *title=NULL)
{//Start cmd in a standard window of its own (a new task): the desktop doesn't wait for it,
//so the rest of the desktop stays usable. The window has a border, so it gets the standard
//frame, and scroll bars; it closes when cmd ends.
  I64 k=cdWinN++%5*2;
  U8 *look;
  cdTop=FALSE;
  if (!title) title=cdTitle;
  if (!title) title=cdNames[cdPick];
  if (!StrNCmp(cmd,"Type(",5)) look=WinNewLook;	//Text to read. Programs keep their own look.
  else if (StrNCmp(cmd,"#include",8) && StrNCmp(cmd,"R3App",5)) look=StrNew("WinTallNew;");	//Lists and reports
  else look=StrNew("");
  try
    User("WinBorder(ON);WinSize(%d,%d,%d,%d);Fs->title_src=TTS_LOCKED_CONST;%s"
	  "StrCpy(Fs->task_title,\"%$$Q\");DocClear;%s;Exit;\n",
	  15+k,73+k,8+k,44+k,look,title,cmd);
  catch
    CDErr(cmd);
  Free(look);
}

U0 PMRun()
{
  I64 k=pmTab*6+pmItem;
  U8 *p=pmPath[k];
  CTask *t;
  U8 *c;
  if (k==5) {
    t=User;
    TaskMsg(t,0,MSG_KEY_DOWN,CH_CTRLM,0x43200000432,0);
  } else if (pmTab==2) {
    c=ProgStart(p);	//In ring 3, if it can
    try
      User("%sExit;\n",c);
    catch
      CDErr(p);
    Free(c);
  } else {
    if (k<3)
      c=MStrPrint("Type(\"::/System/Help/%s.DD\");DocTop;View",p);
    else if (k==23)
      c=StrNew("Type(\"::/StartOS.HC\");DocTop;View");
    else
      c=MStrPrint("Cd(\"%$$Q\");FileMgr",p);
    CDOpen(c,pmTitle[k]);
    Free(c);
  }
}

U0 PMInput(I64 msg,I64 x,I64 y)
{
  if (msg==MSG_KEY_DOWN) {
    if (x==CH_ESC || x==CH_SHIFT_ESC) pmOpen=FALSE;
    if (x=='\t') {
      pmTab=(pmTab+1)%4;
      pmItem=0;
    }
    if (y.u8[0]==SC_CURSOR_UP) pmItem=(pmItem+4)%6;
    if (y.u8[0]==SC_CURSOR_DOWN) pmItem=(pmItem+2)%6;
    if (y.u8[0]==SC_CURSOR_LEFT) pmItem=(pmItem+5)%6;
    if (y.u8[0]==SC_CURSOR_RIGHT) pmItem=(pmItem+1)%6;
    if (x=='\n' || x==13) PMRun;
  } else if (591<=x<614 && 46<=y<67) pmOpen=FALSE;
  else if (140<=x<604 && 84<=y<114) {
    pmTab=(x-140)/116;
    pmItem=0;
  } else if (141<=x<601 && 132<=y<367 &&
             (x-141)%234<226 && (y-132)%81<73) {
    pmItem=(y-132)/81*2+(x-141)/234;
    PMRun;
  }
}

//The taskbar sits at the bottom of the screen, whatever its size (video step 3).
//The windows keep their 640x480 places until the desktop step (docs/VIDEO.md, step 8).


//================ Start menu, laid out like Windows 95's: a banner down the left, big icons,
//submenus that open to the right, and Shut Down at the bottom.
#define SM_W	206
#define SM_ROW	40
#define SM_N	7
#define SM_H	(SM_N*SM_ROW+8+6)
#define SM_SROW	25
#define SM_SW	232
U8 *smNames[SM_N]={"Programs","Development","Control Panel","System","Help","Command Prompt",
  "Shut Down..."};
U8 smIcons[SM_N]={1,6,5,7,4,0,8};
#define SM_PROG_N	17
U8 *smProg[SM_PROG_N]={"Command Prompt","Files","Games","Solitaire","Minesweeper","Music player","Calico Music","Budget","Time clock","Vocabulary quiz",
  "Logic designer","Bridge builder","Ship builder","3D model maker","Eyes","Welcome guide",
  "CalicOS Tools window"};
U8 *smProgCmd[SM_PROG_N]={"!prompt","Explorer;","Cd(\"::/Games\");FileMgr;",
  "R3App(\"::/Games/Solitaire/Run.HC\");","R3App(\"::/Games/Minesweeper/Run.HC\");",
  "R3App(\"::/Programs/MusicPlayer/Run.HC\");","R3App(\"::/Programs/CalicoMusic/Run.HC\");","#include \"::/Programs/Budget/Run\";",
  "R3App(\"::/Programs/TimeClock/Run.HC\");","#include \"::/Programs/Vocabulary/Run\";",
  "R3App(\"::/Programs/Logic/Run.HC\");","R3App(\"::/Programs/Span/Run.HC\");",
  "R3App(\"::/Programs/Strut/Run.HC\");","#include \"::/Programs/GrModels/Run\";","R3App(\"::/Programs/Eyes/Run.HC\");",
  "!read","!tools"};
#define SM_DEV_N	10
U8 *smDev[SM_DEV_N]={"Development window","Calico C Shell","Kernel source","Compiler source","Adam source","Demos","Assembly demos",
  "Multicore demos","Startup file","Personal Menu"};
U8 *smDevCmd[SM_DEV_N]={"!dev","!user","Cd(\"::/System/Kernel\");FileMgr;","Cd(\"::/System/Compiler\");FileMgr;",
  "Cd(\"::/System/Adam\");FileMgr;","Cd(\"::/Programs/Examples\");FileMgr;","Cd(\"::/Programs/Examples/Asm\");FileMgr;",
  "Cd(\"::/Programs/Examples/MultiCore\");FileMgr;","Type(\"::/StartOS.HC\");DocTop;View;","!pm"};
#define SM_SYS_N	10
U8 *smSys[SM_SYS_N]={"Task manager","Messages","Processors and drives","Memory","USB devices","Start-up log",
  "Network status","Packet viewer","Install CalicOS","Calico C Shell, full rights"};
U8 *smSysCmd[SM_SYS_N]={"TaskMgr;","!console","RpComputer;",
  "RpMemory;","RpUsb;","Type(\"::/Logs/BootLog.TXT\");ViewOnly;",
  "NetRep;ConnRep;ViewOnly;","PacketView;","#include \"::/System/Install/Install\";View;","!full"};
I64 smHi=-1,smSub=-1,smSubHi=-1,smMx=-1,smMy=-1;
Bool cdShut=FALSE,cdOff=FALSE,cdQuit=FALSE;
I64 sdSel=0;

//The Start menu opens away from the taskbar's edge
I64 SMTop()
{
  if (!desk_side) return CDBarY-SM_H;
  if (desk_side==1) return CD_TBH;
  return 2;
}
I64 SMBot()
{
  if (!desk_side) return CDBarY;
  return GR_HEIGHT;
}
I64 SMX()
{//Added to every x of the menu
  if (desk_side==2) return CD_TBSW;
  if (desk_side==3) return GR_WIDTH-CD_TBSW-SM_W-4;
  return 0;
}
I64 SMSubX()
{
  if (desk_side==3) return SMX+5-SM_SW;	//No room at the right
  return SMX+SM_W-1;
}
I64 SMItemY(I64 i) {return SMTop+3+i*SM_ROW+(i==SM_N-1)*8;}
I64 SMCount(I64 m)
{
  switch (m) {
    case 0: return SM_PROG_N;
    case 1: return SM_DEV_N;
    case 2: return set_icon_num+1;
    case 3: return SM_SYS_N;
  }
  return 0;
}
U8 *SMName(I64 m,I64 i)
{
  switch (m) {
    case 0: return smProg[i];
    case 1: return smDev[i];
    case 2: if (!i) return "All settings"; return set_icons[i-1].name;
    case 3: return smSys[i];
  }
  return "";
}
I64 SMSubY()
{
  I64 y=SMItemY(smSub)-3,h=SMCount(smSub)*SM_SROW+6;
  if (y+h>SMBot) y=SMBot-h;
  if (y<0) y=0;
  return y;
}
I64 SMAt(I64 x,I64 y,I64 *_sub)
{//Top item under (x,y), or with *_sub set, a submenu item. -1 if none.
  I64 i,sy;
  *_sub=-1;
  if (smSub>=0) {
    sy=SMSubY;
    if (SMSubX<=x<SMSubX+SM_SW && sy+3<=y<sy+3+SMCount(smSub)*SM_SROW) {
      *_sub=(y-sy-3)/SM_SROW;
      return smSub;
    }
  }
  if (SMX+2<=x<SMX+2+SM_W)
    for (i=0;i<SM_N;i++)
      if (SMItemY(i)<=y<SMItemY(i)+SM_ROW)
	return i;
  return -1;
}

U0 SMArrow(CDC *d,I64 x,I64 y,I64 c)
{
  I64 k;
  for (k=0;k<4;k++) CDBox(d,x+k,y+k,1,7-2*k,c);
}

U0 SMDraw(CDC *d)
{
  I64 i,j,y,t=SMTop,n,c,sub,x=SMX;
  U8 *banner="CalicOS";
  if (ms.pos.x!=smMx || ms.pos.y!=smMy) {	//Hovering opens a submenu, as in Windows 95
    smMx=ms.pos.x; smMy=ms.pos.y;
    i=SMAt(smMx,smMy,&sub);
    if (sub>=0)
      smSubHi=sub;
    else if (i>=0) {
      smHi=i;
      if (i<4) {
	if (smSub!=i) {smSub=i; smSubHi=-1;}
      } else
	smSub=-1;
    }
  }
  CDPanel(d,x+2,t,SM_W,SM_H);
  CDBox(d,x+4,t+2,SM_W-4,SM_H-4,TH_MENU);
  CDBox(d,x+5,t+3,24,SM_H-6,TH_SHADOW);
  d->color=ThC(TH_LIGHT);
  n=StrLen(banner);
  for (j=0;j<n;j++)
    GrPrint(d,x+13,t+SM_H-14-(n-1-j)*11,"%c",banner[j]);
  for (i=0;i<SM_N;i++) {
    y=SMItemY(i);
    c=TH_MENU_TEXT;
    if (i==smHi) {CDBox(d,x+31,y,SM_W-32,SM_ROW,TH_SELECT); c=TH_SELECT_TEXT;}
    CDIcon(d,x+36,y+4,smIcons[i]);
    CDLabel(d,x+80,y+12,smNames[i],c,FALSE);
    if (i<4) SMArrow(d,x+SM_W-14,y+16,c);
  }
  CDBox(d,x+32,SMItemY(SM_N-1)-5,SM_W-34,1,TH_SHADOW);
  CDBox(d,x+32,SMItemY(SM_N-1)-4,SM_W-34,1,TH_LIGHT);
  if (smSub>=0) {
    y=SMSubY; n=SMCount(smSub);
    x=SMSubX;
    CDPanel(d,x,y,SM_SW,n*SM_SROW+6);
    CDBox(d,x+2,y+2,SM_SW-4,n*SM_SROW+2,TH_MENU);
    for (j=0;j<n;j++) {
      c=TH_MENU_TEXT;
      if (j==smSubHi) {CDBox(d,x+3,y+3+j*SM_SROW,SM_SW-6,SM_SROW,TH_SELECT); c=TH_SELECT_TEXT;}
      CDLabel(d,x+15,y+8+j*SM_SROW,SMName(smSub,j),c,FALSE);
    }
  }
}

U8 *sdOpt[3]={"Shut down the computer","Restart the computer",
  "Close the desktop, use Calico C Shell"};
U0 SDDraw(CDC *d)
{//"Shut Down CalicOS", as in Windows 95
  I64 i,x=(GR_WIDTH-380)/2,y=(GR_HEIGHT-CD_TBH-210)/2;
  CDPanel(d,x,y,380,210);
  CDBox(d,x+3,y+3,374,22,TH_TITLE);
  CDLabel(d,x+9,y+6,"Shut Down CalicOS",TH_TITLE_TEXT);
  CDIcon(d,x+16,y+40,8);
  CDLabel(d,x+66,y+40,"Are you sure you want to:",TH_BUTTON_TEXT,FALSE);
  for (i=0;i<3;i++) {
    CDBox(d,x+66,y+72+i*26,13,13,TH_SHADOW);
    CDBox(d,x+67,y+73+i*26,11,11,TH_WINDOW);
    if (i==sdSel) CDBox(d,x+70,y+76+i*26,5,5,TH_WINDOW_TEXT);
    CDLabel(d,x+88,y+69+i*26,sdOpt[i],TH_BUTTON_TEXT,FALSE);
  }
  CDPanel(d,x+104,y+166,80,28);
  CDLabel(d,x+132,y+172,"Yes",TH_BUTTON_TEXT,FALSE);
  CDPanel(d,x+196,y+166,80,28);
  CDLabel(d,x+227,y+172,"No",TH_BUTTON_TEXT,FALSE);
}

//The desktop's own panels (CalicOS Tools, the Personal Menu, the guide) are drawn by the desktop.
//Opened or clicked, a panel comes in front of the windows and gets the keys; a click elsewhere
//or a window it opens puts it back behind them.

Bool CDPanelAt(I64 x,I64 y)
{
  if (cdFramed || cdRead || pmOpen) return 120<=x<628 && 38<=y<409;
  return cdShow && 164<=x<586 && 81<=y<347;
}

Bool CDTopHit(I64 x,I64 y)
{//The Start menu and Shut Down take every click until they close
  return cdOff || cdMenu || cdShut || tray_open>=0 || cdBarMs==2 || cdTop && CDPanelAt(x,y);
}

Bool CDTopKeys(Bool toggle)
{
  if (toggle && !cdOff && !cdShut) {
    tray_open=-1;
    cdMenu=!cdMenu;
    smHi=-1; smSub=-1; smSubHi=-1;
    smMx=ms.pos.x; smMy=ms.pos.y;
  }
  return cdOff || cdMenu || cdShut || tray_open>=0 || cdTop && (cdFramed || cdRead || pmOpen || cdShow);
}

#define MSG_DESK_CLICK	14	//(x,y). Next after WinMgr.HC's MSG_WIN_CONTEXT
I64 cdUps=0;		//ms_l_ups when last looked at

//================================ The small icons beside the clock (Settings/Tray.HC)

I64 cdTrayPtr=-1,cdTrayZ=0,cdTraySave=-1;	//Icon under the pointer; the wheel; whose save() to call
F64 cdTraySince=0;
Bool cdTrayMs=FALSE;		//The button went down in the panel and is still down
Bool cdTrayWas=FALSE;		//The same, until that click is dealt with: letting go belongs to it

U0 CDTrayXY(I64 k,I64 *_x,I64 *_y)
{//Where the picture of icon k is: left of the clock, or in rows of four above it
  I64 i,n=0;
  if (desk_side<2) {
    *_x=TrayLeft(k,CDClockX-4)+3;
    *_y=CDBarY+12;
  } else {
    for (i=0;i<k;i++)
      if (TrayThere(i)) n++;
    *_x=CDBarX+CD_TBSW-8-(n%4+1)*TRAY_W+3;
    *_y=CDClockY-22-n/4*24;
  }
}

I64 CDTrayAt(I64 px,I64 py)
{//The icon there, or -1
  I64 i,x,y;
  for (i=0;i<tray_num;i++)
    if (TrayThere(i)) {
      CDTrayXY(i,&x,&y);
      if (x-3<=px<x-3+TRAY_W && y-4<=py<y+20) return i;
    }
  return -1;
}

U0 CDTrayPanelXY(I64 *_x,I64 *_y)
{
  CTrayIcon *t=&tray[tray_open];
  I64 x,y;
  CDTrayXY(tray_open,&x,&y);
  x=MinI64(x-3+TRAY_W/2-t->pw/2,GR_WIDTH-t->pw-2);
  y=MinI64(y,GR_HEIGHT-t->ph-2);
  switch (desk_side) {
    case 0: y=CDBarY-t->ph-2; break;
    case 1: y=CD_TBH+2; break;
    case 2: x=CD_TBSW+2; break;
    case 3: x=CDBarX-t->pw-2; break;
  }
  *_x=x;
  *_y=y;
}

Bool CDTrayIn(I64 x,I64 y)
{//In the open panel?
  I64 px,py;
  if (tray_open<0) return FALSE;
  CDTrayPanelXY(&px,&py);
  return px<=x<px+tray[tray_open].pw && py<=y<py+tray[tray_open].ph;
}

U0 CDTrayDraw(CDC *d)
{//The icons, on the taskbar
  I64 i,x,y,on=-1;
  for (i=0;i<tray_num;i++)
    if (TrayThere(i)) {
      CDTrayXY(i,&x,&y);
      (*tray[i].pic)(d,x,y);
    }
  if (!cdMenu && !cdShut) on=CDTrayAt(ms.pos.x,ms.pos.y);
  if (on>=0 && on==cdTrayPtr && ms.pos.z!=cdTrayZ && tray[on].wheel) {
    (*tray[on].wheel)(ms.pos.z-cdTrayZ);
    cdTraySave=on;
    TaskMsg(wmTopTask,0,MSG_KEY_DOWN,0,0,0);	//Wakes the desktop's task
  }
  if (on!=cdTrayPtr) cdTraySince=tS;
  cdTrayPtr=on;
  cdTrayZ=ms.pos.z;
}

U0 CDTrayTop(CDC *d)
{//The open panel, or the line about the icon the pointer rests on
  I64 x,y,w;
  U8 st[64];
  CTrayIcon *t;
  if (tray_open>=0 && !TrayThere(tray_open)) tray_open=-1;
  if (tray_open>=0) {
    t=&tray[tray_open];
    CDTrayPanelXY(&x,&y);
    if (!ms.lb) cdTrayMs=FALSE;
    else if (cdTrayMs) (*t->panel_ms)(ms.pos.x-x,ms.pos.y-y,FALSE);
    else if (CDTrayIn(ms.pos.x,ms.pos.y)) {
      cdTrayMs=cdTrayWas=TRUE;
      (*t->panel_ms)(ms.pos.x-x,ms.pos.y-y,TRUE);
    }
    CDPanel(d,x,y,t->pw,t->ph);
    (*t->panel_draw)(d,x,y);
  } else if (cdTrayPtr>=0 && tS-cdTraySince>0.7 && TrayThere(cdTrayPtr) && tray[cdTrayPtr].tip) {
    *st=0;
    (*tray[cdTrayPtr].tip)(st);
    w=GrSmoothLen(st,FALSE)+10;
    x=MinI64(ms.pos.x,GR_WIDTH-w-2);
    y=MinI64(ms.pos.y,GR_HEIGHT-21);
    switch (desk_side) {
      case 0: y=CDBarY-22; break;
      case 1: y=CD_TBH+22; break;	//Clear of the pointer
      case 2: x=CD_TBSW+2; break;
      case 3: x=CDBarX-w-2; break;
    }
    CDBox(d,x,y,w,19,BLACK);
    CDBox(d,x+1,y+1,w-2,17,WHITE);
    CDLabel(d,x+5,y+2,st,BLACK,FALSE);
  }
}

//================================ Dragging the taskbar to another side

I64 cdBarNew=0,cdBarSave=-1;	//Where it would go; to be kept by the desktop's task
Bool cdBarLb=FALSE;	//The button at the last look

Bool CDBarFree(I64 x,I64 y)
{//An empty part of the taskbar?
  I64 j;
  if (!CDOnBar(x,y) || CDTrayAt(x,y)>=0) return FALSE;
  if (CD_SBX<=x<CD_SBX+CD_SBW && CD_TBB<=y<CD_TBB+24) return FALSE;
  if (CDClockX<=x<CDClockX+CDClockW && CDClockY<=y<CDClockY+34) return FALSE;
  if (cdShow && CDTTX<=x<CDTTX+CD_TTW && CDTTY<=y<CDTTY+24) return FALSE;
  for (j=0;j<CD_TB_N;j++)
    if (cdTasks[j] && CDBtnAt(j,x,y)) return FALSE;
  return TRUE;
}

U0 CDBarDrag()
{//Called 30 times a second. Letting go: CDClickThrough
  I64 x=ms.pos.x,y=ms.pos.y,l,r,t,b;
  if (!ms.lb) {
    if (cdBarMs==1) cdBarMs=0;
  } else if (!cdBarLb && !bar_lock && !cdMenu && !cdShut && !cdOff && tray_open<0 && CDBarFree(x,y))
    cdBarMs=1;
  cdBarLb=ms.lb;
  if (cdBarMs==1 && !CDOnBar(x,y)) cdBarMs=2;
  if (cdBarMs==2) {//The nearest side, in thousandths of the screen
    l=x*1000/GR_WIDTH; r=1000-l;
    t=y*1000/GR_HEIGHT; b=1000-t;
    cdBarNew=0;
    if (t<b) {
      cdBarNew=1;
      b=t;
    }
    if (l<b) {
      cdBarNew=2;
      b=l;
    }
    if (r<b) cdBarNew=3;
  }
}

U0 CDBarGhost(CDC *d)
{//An outline of where it would go
  I64 x=0,y=0,w=GR_WIDTH,h=GR_HEIGHT;
  if (cdBarMs!=2) return;
  if (cdBarNew<2) h=CD_TBH;
  else w=CD_TBSW;
  if (!cdBarNew) y=GR_HEIGHT-h;
  if (cdBarNew==3) x=GR_WIDTH-w;
  CDBox(d,x,y,w,3,BLACK);
  CDBox(d,x,y+h-3,w,3,BLACK);
  CDBox(d,x,y,3,h,BLACK);
  CDBox(d,x+w-3,y,3,h,BLACK);
  CDBox(d,x+1,y+1,w-2,1,WHITE);
  CDBox(d,x+1,y+h-2,w-2,1,WHITE);
  CDBox(d,x+1,y+1,1,h-2,WHITE);
  CDBox(d,x+w-2,y+1,1,h-2,WHITE);
}

U0 CDClickThrough(CTask *task)
{//Clicks on a part of the desktop that no window covers (icons, Start, taskbar) go to the
//desktop here, whichever window has the focus: the window manager sends them only to that one.
//The driver counts the clicks, so the second of two quick ones isn't lost between two frames.
//(Called 30 times a second.)
  I64 cx=ms.pos.x/FONT_WIDTH,cy=ms.pos.y/FONT_HEIGHT,n=ms_l_ups-cdUps;
  Bool mine;
  cdUps+=n;
  if (!n) return;
  if (cdBarMs==2) {//The taskbar was dropped: not a click on what is there
    cdBarMs=0;
    cdBarSave=cdBarNew;
    ms.left_dbl_time=0;
    TaskMsg(task,0,MSG_KEY_DOWN,0,0,0);	//Wakes the desktop's task
    return;
  }
  mine=CDTopHit(ms.pos.x,ms.pos.y) || 0<=cx<TEXT_COLS && 0<=cy<TEXT_ROWS &&
	gr.win_z_buf[cy*TEXT_COLS+cx]==task->win_z_num;
  if (!mine || !CDOnBar(ms.pos.x,ms.pos.y))
    cdTop=mine && CDPanelAt(ms.pos.x,ms.pos.y);
  if (mine) {
    //The window manager waits ms.dbl_time before it sends this click, or a double click, to the
    //window with the focus. By then that can be the window this click opened: drop it.
    if (!ms.lb) ms.left_dbl_time=0;
    while (n--)
      TaskMsg(task,0,MSG_DESK_CLICK,ms.pos.x,ms.pos.y,0);
  }
}

U0 CDOpenT(U8 *title,U8 *cmd)
{
  cdTitle=title;
  CDOpen(cmd);
  cdTitle=NULL;
}

F64 cdTrayLast=-1;
U0 CDTrayClick(I64 i)
{//A click on icon i: its panel, or its page. The second of a double-click: its page.
  if (tS-cdTrayLast<0.5 || !tray[i].pw) {
    cdTrayLast=-1;
    tray_open=-1;
    if (tray[i].cmd) CDOpenT(tray[i].title,tray[i].cmd);
    else CDTraySave(i);
  } else {
    cdTrayLast=tS;
    if (tray_open==i) tray_open=-1;
    else {
      cdTrayMs=FALSE;
      tray_open=i;
    }
  }
}

U0 CDDrvScan()
{//Which drive letters are on the USB stick now
  I64 i,n=0,l=UsbLet;
  CDrv *dv;
  CBlkDev *bd;
  if (l && !UsbEjected(l)) {
    bd=blkdev.let_to_drv[l-'A']->bd;
    for (i=0;i<DRVS_NUM && n<CD_DRVS;i++) {
      dv=blkdev.let_to_drv[i];
      if (dv->dv_signature==DRV_SIGNATURE_VAL && dv->bd==bd)
        cdDrvLet[n++]='A'+i;
    }
  }
  if (n!=cdDrvN) {//Its bin comes or goes with a stick. The desktop's task looks, not the screen's.
    cdBinLook=TRUE;
    TaskMsg(wmTopTask,0,MSG_KEY_DOWN,0,0,0);
  }
  cdDrvN=n;
  if (cdDrvPick>=n) cdDrvPick=n-1;
}

U0 CDDrvOpen(I64 i)
{
  U8 *cmd,*title;
  if (0<=i<cdDrvN) {
    cmd=MStrPrint("Cd(\"%C:/\");Explorer;",cdDrvLet[i]);
    title=MStrPrint("USB drive %C:",cdDrvLet[i]);
    CDOpenT(title,cmd);
    Free(title);
    Free(cmd);
  }
}

U0 CDName(CDC *d,I64 x,I64 y,U8 *s,Bool chosen)
{//The name below an icon, centred on x.
  x-=CDWidth(s)/2;
  if (chosen) GrSmooth(d,x,y,s,TH_SELECT_TEXT);
  else GrSmooth(d,x,y,s,ThDeskInk,,ThDeskInk(TRUE));
}

U0 CDDrvDraw(CDC *d)
{
  I64 i,x,y;
  U8 name[8];
  CDDrvScan;
  for (i=0;i<cdDrvN;i++) {
    x=CDSpotX(CD_ICONS+i);
    y=CDSpotY(CD_ICONS+i);
    StrPrint(name,"USB %C:",cdDrvLet[i]);
    CDIcon(d,x+36,y,9);
    if (i==cdDrvPick) CDBox(d,x,y+36,CD_SPOTW,20,TH_SELECT);
    CDName(d,x+54,y+39,name,i==cdDrvPick);
  }
}

U0 CDPanels(CTask *task,CDC *d)
{
  I64 i,y;
  if (cdFramed || cdRead || pmOpen) {
    CDRound(d,124,42,504,367,TH_FRAME);
    CDRound(d,120,38,504,367,TH_LIGHT);
    CDRound(d,122,40,502,365,TH_SHADOW);
    CDRound(d,122,40,500,363,TH_BUTTON);
    CDRound(d,125,43,494,27,TH_TITLE);
    if (pmOpen && cdFramed) CDLabel(d,136,49,pmTitle[pmTab*6+pmItem],TH_TITLE_TEXT);
    else if (pmOpen) CDLabel(d,136,49,"Personal Menu",TH_TITLE_TEXT);
    else if (cdTitle) CDLabel(d,136,49,cdTitle,TH_TITLE_TEXT);
    else CDLabel(d,136,49,cdNames[cdPick],TH_TITLE_TEXT);
    CDPanel(d,591,46,23,21,cdPressed);
    CDLabel(d,597,49,"X",TH_BUTTON_TEXT);
    CDPanel(d,130,74,484,308,TRUE);
    CDBox(d,132,76,480,304,TH_WINDOW);
    if (pmOpen && !cdFramed) PMDraw(d);
    else if (cdRead) {
      CDLabel(d,145,85,"Welcome to CalicOS",TH_WINDOW_TEXT);
      CDBox(d,145,106,452,1,TH_SHADOW);
      for (i=0;i<12 && i+cdLine<CD_LINES;i++)
        CDLabel(d,145,113+i*22,cdLines[cdLine+i],TH_WINDOW_TEXT,FALSE);
      CDLabel(d,136,385,"Arrows: scroll   Enter: original   Esc: close",TH_BUTTON_TEXT,FALSE);
    } else {
    CDLabel(d,136,385,"CalicOS  /",TH_BUTTON_TEXT,FALSE);
    if (pmOpen) CDLabel(d,210,385,pmTabs[pmTab],TH_BUTTON_TEXT,FALSE);
    else if (cdTitle) CDLabel(d,210,385,cdTitle,TH_BUTTON_TEXT,FALSE);
    else CDLabel(d,210,385,cdInfo[cdPick],TH_BUTTON_TEXT,FALSE);
    CDLabel(d,534,385,"Esc: close",TH_BUTTON_TEXT,FALSE);
    }
    if (cdFramed && ms.lb)
      cdPressed=591<=ms.pos.x<614 && 46<=ms.pos.y<67;
    else if (cdPressed) {
      cdPressed=FALSE;
      if (591<=ms.pos.x<614 && 46<=ms.pos.y<67 && TaskValidate(task->popup_task))
        TaskMsg(task->popup_task,0,MSG_KEY_DOWN,CH_ESC,0,0);
    }
  } else if (cdShow) {
    CDRound(d,168,85,418,262,TH_FRAME);
    CDRound(d,164,81,418,262,TH_SHADOW);
    CDRound(d,164,81,416,260,TH_LIGHT);
    CDRound(d,166,83,414,258,TH_BUTTON);
    CDRound(d,168,85,410,24,TH_TITLE);
    CDLabel(d,176,90,"CalicOS Tools",TH_TITLE_TEXT);
    CDPanel(d,551,87,23,20);
    CDBox(d,556,101,12,2,TH_BUTTON_TEXT);
    CDPanel(d,174,119,398,186,TRUE);
    CDBox(d,176,121,394,182,TH_WINDOW);
    for (i=0;i<6;i++) {
      y=122+i*30;
      if (i==cdPick) CDBox(d,177,y,392,29,TH_SELECT);
      CDLabel(d,186,y+7,cdNames[i],TH_WINDOW_TEXT+(i==cdPick)*(TH_SELECT_TEXT-TH_WINDOW_TEXT));
      CDLabel(d,304,y+7,cdInfo[i],TH_WINDOW_TEXT+(i==cdPick)*(TH_SELECT_TEXT-TH_WINDOW_TEXT),FALSE);
    }
    CDLabel(d,180,314,"Enter: open    Space: Start    Esc: close",TH_BUTTON_TEXT,FALSE);
  }
}

U0 CDTopDraw(CDC *d)
{//In front of all the windows
  Bool lift;
  if (cdOff) {
    CDBox(d,0,0,GR_WIDTH,GR_HEIGHT,BLACK);
    CDLabel(d,(GR_WIDTH-CDWidth("It's now safe to turn off"))/2,GR_HEIGHT/2-24,
	  "It's now safe to turn off",BROWN);
    CDLabel(d,(GR_WIDTH-CDWidth("your computer."))/2,GR_HEIGHT/2+4,"your computer.",BROWN);
    return;
  }
  cat_lift=FALSE;
  lift=FALSE;
  if (cdMenu && !desk_side)	//In an assignment both sides of && would run
    lift=CatLift(SMX,SMX+SM_W-8,SMTop);
  if (!lift) CatDraw(d);
  if (cdTop) CDPanels(wmTopTask,d);
  if (cdMenu) SMDraw(d);
  if (lift) CatDraw(d);
  if (cdShut) SDDraw(d);
  if (!cdMenu && !cdShut) CDTrayTop(d);
  CDBarGhost(d);
}

U0 CDDraw(CTask *task,CDC *d)
{
  I64 i,y,x,w=CDBarW,h=CDBarH;
  CDBarDrag;
  if (wmCtxOpen) cdUps=ms_l_ups;
  else CDClickThrough(task);
  if (cdOff) return;	//CDTopDraw covers everything
  CDBox(d,0,0,GR_WIDTH,GR_HEIGHT,TH_DESKTOP);
  ThPattern(d,0,0,GR_WIDTH,GR_HEIGHT);
  for (i=0;i<CD_ICONS;i++) {
    x=CDSpotX(i);
    y=CDSpotY(i);
    if (!i) CDIcon(d,x+36,y,7);	//A monitor
    else CDIcon(d,x+36,y,10);
    if (i==cdIcon && cdDrvPick<0) CDBox(d,x,y+36,CD_SPOTW,20,TH_SELECT);
    CDName(d,x+54,y+39,cdIconNames[i],i==cdIcon && cdDrvPick<0);
  }
  CDDrvDraw(d);
  if (!cdTop) CDPanels(task,d);
  // The taskbar: Start, the task button and the clock share a 24px face in the 30px bar.
  CDPanel(d,CDBarX,CDBarY,w,h);
  CDBox(d,CDBarX,CDBarY+1,w,1,TH_LIGHT);
  CDRPanel(d,CD_SBX,CD_TBB,CD_SBW,24,cdMenu);
  CDCat(d,CD_SBX+7,CD_TBB+4);
  CDLabel(d,CD_SBX+31,CD_TBB+4,"Start",TH_BUTTON_TEXT);
  if (cdShow) {
    CDPanel(d,CDTTX,CDTTY,CD_TTW,24,cdTop);
    CDLabel(d,CDTTX+4,CDTTY+4,"CalicOS Tools",TH_BUTTON_TEXT);
  }
  CDTaskBtns(d);
  CDTrayDraw(d);
  CDClock(d);
  desktop_drawn=TRUE;
  BootDesktopReady;
}

U0 CDTerm()
{//The Calico C Shell in a standard window that leaves the desktop icons free.
  I64 k=cdWinN++%5*2;
  U8 *look=WinNewLook;
  cdTop=FALSE;
  try
    User("WinBorder(ON);WinSize(%d,%d,%d,%d);Fs->title_src=TTS_LOCKED_CONST;"
	  "StrCpy(Fs->task_title,\"Calico C Shell\");%sWinTabs;"
	  "DocClear;Type(\"::/System/Help/Start.DD\");Dir;TermStart;\n",15+k,71+k,4+k,47+k,look);
  catch
    CDErr("Calico C Shell");
  Free(look);
}

U0 CDPrompt()
{//The Command Prompt (System/Prompt). It is looked up: the desktop starts also when it couldn't be
//compiled, and then the shell opens instead
  CHashFun *f=HashFind("CmdPrompt",adam_task->hash_table,HTT_FUN);
  U0 (*fp)();
  cdTop=FALSE;
  if (f && (fp=f->exe_addr))
    (*fp)();
  else
    CDTerm;
}

U0 CDLaunch()
{
  cdMenu=FALSE;
  switch (cdPick) {
    case 6: pmOpen=TRUE; cdTop=TRUE; break;
    case 0: CDPrompt; break;
    case 1: CDOpen("Explorer;"); break;
    case 2: CDOpen("Cd(\"::/Games\");FileMgr;"); break;
    case 3: CDOpen("R3App(\"::/Programs/CalicoMusic/Run.HC\");"); break;
    case 4: cdLine=0; cdRead=TRUE; cdTop=TRUE; break;
    case 5: CDOpen("RpComputer;"); break;
  }
}

U0 CDIconOpen()
{
  cdMenu=FALSE;
  switch (cdIcon) {
    case 0: CDOpenT("My Computer","Explorer(\"My Computer\");"); break;
    case 1: CDOpenT("Recycle Bin","Explorer(\"Recycle Bin\");"); break;
  }
}

U0 SMRun(I64 m,I64 i)
{//Start menu: top item m (0-3 have submenus, then item i), else top item m alone.
  U8 *cmd,*t;
  cdMenu=FALSE; smSub=-1; smSubHi=-1;
  if (m==2) {
    if (!i)
      CDOpenT("Control Panel","Settings;");
    else {
      t=MStrPrint("(*set_icons[%d].open)(set_icons[%d].data);",i-1,i-1);
      CDOpenT(set_icons[i-1].name,t);
      Free(t);
    }
    return;
  }
  switch (m) {
    case 0: cmd=smProgCmd[i]; t=smProg[i]; break;
    case 1: cmd=smDevCmd[i]; t=smDev[i]; break;
    case 3: cmd=smSysCmd[i]; t=smSys[i]; break;
    case 4: CDOpenT("Help","Type(\"::/System/Help/Guide.DD\");DocTop;View;"); return;
    case 5: CDPrompt; return;
    case 6: cdShut=TRUE; sdSel=0; return;
    default: return;
  }
  if (!StrCmp(cmd,"!user")) CDTerm;
  else if (!StrCmp(cmd,"!prompt")) CDPrompt;
  else if (!StrCmp(cmd,"!full")) {cdTop=FALSE; TermFull;}
  else if (!StrCmp(cmd,"!read")) {cdLine=0; cdRead=TRUE; cdTop=TRUE;}
  else if (!StrCmp(cmd,"!console")) Console;
  else if (!StrCmp(cmd,"!dev")) {cdTop=FALSE; Develop;}
  else if (!StrCmp(cmd,"!tools")) {cdShow=TRUE; cdTop=TRUE;}
  else if (!StrCmp(cmd,"!pm")) {pmOpen=TRUE; cdTop=TRUE;}
  else CDOpenT(t,cmd);
}

U0 SDDo()
{
  cdShut=FALSE;
  switch (sdSel) {
    case 0: ShutDown(SD_OFF,-1,"the Start menu"); break;	//Adam/ShutDown.HC. It comes back when cancelled
    case 1: ShutDown(SD_RESTART,-1,"the Start menu"); break;
    case 2: cdQuit=TRUE; break;
  }
}

U0 SDInput(I64 msg,I64 x,I64 y)
{
  I64 x0=(GR_WIDTH-380)/2,y0=(GR_HEIGHT-CD_TBH-210)/2;
  if (msg==MSG_KEY_DOWN) {
    if (x==CH_ESC || x==CH_SHIFT_ESC) cdShut=FALSE;
    else if (x=='\n' || x==13) SDDo;
    else if (y.u8[0]==SC_CURSOR_UP) sdSel=(sdSel+2)%3;
    else if (y.u8[0]==SC_CURSOR_DOWN) sdSel=(sdSel+1)%3;
  } else {
    if (x0+60<=x<x0+370 && y0+68<=y<y0+146) sdSel=(y-y0-68)/26;
    else if (x0+104<=x<x0+184 && y0+166<=y<y0+194) SDDo;
    else if (x0+196<=x<x0+276 && y0+166<=y<y0+194) cdShut=FALSE;
  }
}

U0 SMInput(I64 msg,I64 x,I64 y)
{
  I64 i,sub,n;
  if (msg==MSG_KEY_DOWN) {
    if (x==CH_ESC || x==CH_SHIFT_ESC || x==CH_SPACE) {
      if (smSubHi>=0 && x!=CH_SPACE) {smSubHi=-1; smSub=-1;}	//Back from a submenu first
      else cdMenu=FALSE;
    } else if (x=='\n' || x==13) {
      if (smSub>=0 && smSubHi>=0) SMRun(smSub,smSubHi);
      else if (0<=smHi<4) {smSub=smHi; smSubHi=0;}
      else if (smHi>=4) SMRun(smHi,0);
    } else if (y.u8[0]==SC_CURSOR_RIGHT) {
      if (0<=smHi<4) {smSub=smHi; smSubHi=0;}
    } else if (y.u8[0]==SC_CURSOR_LEFT) {
      smSubHi=-1; smSub=-1;
    } else if (y.u8[0]==SC_CURSOR_UP || y.u8[0]==SC_CURSOR_DOWN) {
      if (smSub>=0 && smSubHi>=0) {
	n=SMCount(smSub);
	if (y.u8[0]==SC_CURSOR_UP) smSubHi=(smSubHi+n-1)%n;
	else smSubHi=(smSubHi+1)%n;
      } else {
	if (smHi<0) smHi=0;
	else if (y.u8[0]==SC_CURSOR_UP) smHi=(smHi+SM_N-1)%SM_N;
	else smHi=(smHi+1)%SM_N;
	smSub=-1;
      }
    }
    return;
  }
  i=SMAt(x,y,&sub);
  if (sub>=0) SMRun(i,sub);
  else if (0<=i<4) {smHi=i; smSub=i;}
  else if (i>=4) SMRun(i,0);
  else {cdMenu=FALSE; smSub=-1;}
}

#define CD_CTX_DRV	16	//Context menu on a USB drive icon: this plus its number
I64 CDContextHit(I64 x,I64 y,CTask **button)
{//-1 is the background. Leave open panels and other controls alone.
  I64 i;
  if (cdOff || cdShut || cdMenu || CDPanelAt(x,y)) return -2;
  if (CDOnBar(x,y)) {
    for (i=0;i<CD_TB_N;i++)
      if (CDBtnAt(i,x,y)) *button=cdTasks[i];
    return -2;
  }
  i=CDSpotAt(x,y);
  if (i>=CD_ICONS) return CD_CTX_DRV+i-CD_ICONS;
  return i;
}

U0 CDContextRun(I64 icon,I64 item)
{
  if (icon>=0) {
    if (icon>=CD_CTX_DRV) cdDrvPick=icon-CD_CTX_DRV;
    else {
      cdIcon=icon;
      cdDrvPick=-1;
    }
    if (!item && cdDrvPick>=0) CDDrvOpen(cdDrvPick);
    else if (!item) CDIconOpen;
    else CDOpenT("Context menus","Type(\"::/System/Help/ContextMenus.DD\");DocTop;View;");
  } else if (!item) CDPrompt;
  else if (item==1) CDTerm;
  else if (item==2) CDOpenT("Files","FileMgr;");
  else {
    cdShow=TRUE;
    cdTop=TRUE;
  }
}

U0 CDBootTime(I64 took)
{//For the next start's progress bar (BootBarRead in Kernel/Display.HC). Only when it changed by
//more than a tenth: a USB stick isn't written at every start.
  U8 *st,buf[32];
  I64 old=0;
  FwGood;	//Write combining did no harm (Gr/FbWc.HC)
  if (FileFind("::/etc/StartTime.TXT") && (st=FileRead("::/etc/StartTime.TXT"))) {
    old=Str2I64(st);
    Free(st);
  }
  if (AbsI64(took-old)*10>old) {
    StrPrint(buf,"%d\n",took);
    try
      FileWrite("::/etc/StartTime.TXT",buf,StrLen(buf));
    catch
      CDSaveErr;
  }
}

U0 ClassicDesk()
{
  I64 x,y,msg,n,i;
  F64 last=-1;
  cdUps=ms_l_ups;
  SettingsPush;
  AutoComplete;
  WinBorder;
  WinMax;
  WinVert(0,TEXT_ROWS-1);
  DocCursor;
  DocClear;
  Fs->win_inhibit=WIG_TASK_DFT-WIF_SELF_FOCUS-WIF_SELF_BORDER;
  wmDeskHit=&CDContextHit;
  wmDeskDraw=&CDDraw;
  wmTopTask=Fs;
  wmTopHit=&CDTopHit;
  wmTopKeys=&CDTopKeys;
  wmTopDraw=&CDTopDraw;
  Fs->draw_it=&CDDraw;
  try {
    for (i=0;i<100 && !desktop_drawn;i++)
      Sleep(50);
    if (boot_took) {
      i=boot_took;
      boot_took=0;
      CDBootTime(i);
    }
    while (TRUE) {
      if (cdBinLook) {
        cdBinLook=FALSE;
        BinCount(TRUE);
      }
      if ((i=cdTraySave)>=0) {
        cdTraySave=-1;
        CDTraySave(i);
      }
      if ((i=cdBarSave)>=0) {
        cdBarSave=-1;
        try
          SetNumPut("taskbar",i);
        catch
          CDSaveErr;
        BarUse;
      }
      msg=GetMsg(&x,&y,1<<MSG_KEY_DOWN+1<<MSG_DESK_CLICK+1<<MSG_WIN_CONTEXT);
      if (msg==MSG_DESK_CLICK) msg=MSG_MS_L_UP;
      if (cdOff) {
      } else if (cdShut) SDInput(msg,x,y);
      else if (msg==MSG_WIN_CONTEXT) CDContextRun(x,y);
      else if (tray_open>=0 && (msg==MSG_KEY_DOWN || !CDOnBar(x,y) || cdTrayWas)) {
        if (msg==MSG_KEY_DOWN) {
          if (x==CH_ESC || x==CH_SHIFT_ESC) tray_open=-1;
        } else if (cdTrayWas || CDTrayIn(x,y)) {
          CDTraySave(tray_open);
        } else tray_open=-1;
        cdTrayWas=FALSE;
      } else if (cdMenu && (msg==MSG_KEY_DOWN || !CDOnBar(x,y))) SMInput(msg,x,y);
      else if (pmOpen && (msg==MSG_KEY_DOWN || CDPanelAt(x,y))) PMInput(msg,x,y);
      else if (cdRead && (msg==MSG_KEY_DOWN || CDPanelAt(x,y))) {
        if (msg==MSG_KEY_DOWN) {
          if (x==CH_ESC || x==CH_SHIFT_ESC) cdRead=FALSE;
          if (y.u8[0]==SC_CURSOR_DOWN && cdLine+12<CD_LINES) cdLine++;
          if (y.u8[0]==SC_CURSOR_UP && cdLine>0) cdLine--;
          if (x=='\n' || x==13) {
            cdRead=FALSE;
            CDOpen("Type(\"::/System/Help/Welcome.DD\");DocTop;View;");
            cdRead=TRUE;
          }
        } else if (591<=x<614 && 46<=y<67) cdRead=FALSE;
      } else if (msg==MSG_KEY_DOWN) {
        if (x==CH_ESC || x==CH_SHIFT_ESC) {//Esc closes what's open, never the desktop:
          if (cdMenu) cdMenu=FALSE;	//leave it with Start > Shut Down
          else cdShow=FALSE;
        }
        if (x==CH_CTRLM) {pmOpen=TRUE; cdTop=TRUE;}
        if (x==CH_SPACE) CDTopKeys(TRUE);
        if (cdDrvPick>=0 && !cdShow) {//In the USB drives' column
          if (x=='\n' || x==13) CDDrvOpen(cdDrvPick);
          if (y.u8[0]==SC_CURSOR_UP && --cdDrvPick<0) cdIcon=CD_ICONS-1;
          if (y.u8[0]==SC_CURSOR_DOWN && ++cdDrvPick>=cdDrvN) {
            cdDrvPick=-1;
            cdIcon=0;
          }
        } else {
          if (cdShow) {
            if (x=='\n' || x==13) CDLaunch;
            if (y.u8[0]==SC_CURSOR_UP) cdPick=(cdPick+5)%6;
            if (y.u8[0]==SC_CURSOR_DOWN) cdPick=(cdPick+1)%6;
          } else {
            if (x=='\n' || x==13) CDIconOpen;
            if (y.u8[0]==SC_CURSOR_UP) {
              if (cdIcon<=0 && cdDrvN) cdDrvPick=cdDrvN-1;
              else cdIcon=(MaxI64(0,cdIcon)+CD_ICONS-1)%CD_ICONS;
            } else if (y.u8[0]==SC_CURSOR_DOWN) {
              if (cdIcon==CD_ICONS-1 && cdDrvN) cdDrvPick=0;
              else cdIcon=(cdIcon+1)%CD_ICONS;
            }
          }
        }
      } else if (CDOnBar(x,y)) {
        if (x<CD_SBX+CD_SBW && y<CD_TBB+32) {
	  cdMenu=!cdMenu; smHi=-1; smSub=-1; smSubHi=-1; smMx=ms.pos.x; smMy=ms.pos.y;
	}
        else {
          cdMenu=FALSE;
          for (i=0;i<CD_TB_N;i++)
            if (CDBtnAt(i,x,y) && cdTasks[i])
              WinFrameRestore(cdTasks[i]);
          if (cdShow && CDTTX<=x<CDTTX+CD_TTW && CDTTY<=y<CDTTY+24) {//Behind a window: to the front, not away
            cdShow=!cdTop;
            cdTop=cdShow;
          }
          if (CDClockX<=x && CDClockY<=y)
            CDOpenT("Date and time","SetClockOpen(0)");
          if ((i=CDTrayAt(x,y))>=0) CDTrayClick(i);
          else tray_open=-1;
        }
      } else if (cdShow && 551<=x<574 && 87<=y<107)
        cdShow=FALSE;
      else if (cdShow && 177<=x<569 && 122<=y<302) {
        cdPick=(y-122)/30;
        CDLaunch;
      } else if (0<=CDSpotAt(x,y)<CD_ICONS && !cdShow) {
        n=CDSpotAt(x,y);
        i=cdIcon==n && cdDrvPick<0 && tS-last<0.5;
        cdIcon=n;
        cdDrvPick=-1;
        last=tS;
        if (i) {
          last=-1;	//A third click doesn't open it again
          CDIconOpen;
        }
      } else if (CDSpotAt(x,y)>=CD_ICONS && !cdShow) {
        n=CDSpotAt(x,y)-CD_ICONS;
        i=cdDrvPick==n && tS-last<0.5;
        cdDrvPick=n;
        last=tS;
        if (i) {
          last=-1;
          CDDrvOpen(n);
        }
      }
      if (cdQuit) break;
    }
  } catch
    CDErr("the desktop");
  Fs->draw_it=NULL;
  wmDeskDraw=NULL;
  wmTopDraw=NULL;
  wmTopKeys=NULL;
  wmTopHit=NULL;
  wmDeskHit=NULL;
  SettingsPop;
}
ClassicDesk;

