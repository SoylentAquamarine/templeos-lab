//A new system that is being tried (docs/UPDATE-SWAP.md) reports in after two minutes. If it
//can't, the computer restarts, and the loader takes the old system.
#define SLOT_WAIT	120	//Seconds

Bool slot_bad=FALSE;	//The desktop or the start log failed

I64 SlotFun(U8 *name)
{//The seed kernel, which runs the build's first stage, doesn't have these functions.
  CHashExport *e=HashFind(name,Fs->hash_table,HTT_EXPORT_SYS_SYM);
  if (e) return e->val;
  return 0;
}

I64 slot_net=1;	//Our address. The network is loaded later, so it is looked at by ExePutS.

Bool SlotNetOk()
{//Only if the updater noted that the network worked before.
  slot_net=0;
  try {	//A disk error here is a no. This task would end, and the old system come back without a word
    if (!FileFind("::/Logs/UpdateNet.TXT")) slot_net=1;
    else ExePutS("slot_net=net.up && net.ip;");
  } catch
    Fs->catch_except=TRUE;
  return slot_net!=0;
}

Bool SlotDiskOk()
{
  U8 *b,*txt=MStrPrint("Try of a new system, %D %T\n",Now,Now);
  Bool res=FALSE;
  try {
    FileWrite("::/Logs/UpdateTry.TXT",txt,StrLen(txt));
    DskCacheInvalidate(Let2Drv(':'));	//Read it from the disk. DskChg does that only for sticks
    b=FileRead("::/Logs/UpdateTry.TXT");
    if (b && !StrCmp(b,txt)) res=TRUE;
    Free(b);
  } catch
    Fs->catch_except=TRUE;
  Free(txt);
  return res;
}

U0 SlotDogStop()
{//The loader armed AMD's or Intel's watchdog, if there is one: see LdrDogArm.
  U32 *w;
  I64 at=0;
  if (PCIReadU16(0,31,4,0)==0x8086 && PCIReadU32(0,31,4,8)>>16==0x0C05) {
    if (PCIReadU32(0,31,4,0x54)&0x100) at=PCIReadU32(0,31,4,0x50)&0xFFE0;
  } else if (PCIReadU16(0,31,0,0)==0x8086 && PCIReadU32(0,31,0,8)>>16==0x0601 &&
	PCIReadU32(0,31,0,0xF0)&1 && PCIReadU32(0,31,0,0x44)&0x80) {
    at=PCIReadU32(0,31,0,0x40)&0xFF80;
    if (at) at+=0x60;
  }
  if (at) OutU16(at+8,InU16(at+8)&0xFEFF|0x800);	//Intel's: halt. Bit 8 is cleared by writing 1
  if (PCIReadU32(0,0x14,0,0)==0x790B1022) {
    w=MmioMap(0xFEB00000,8);
    if (w[0]!=0xFFFFFFFF && !(w[0]&8)) w[0]=w[0]&~3;
  }
}

U0 SlotWatchTask(I64)
{
  Bool (*verdict)(Bool good);
  U8 *why=NULL;
  F64 end=tS+SLOT_WAIT;
  verdict=SlotFun("SlotVerdict");
  while (tS<end) Sleep(500);
  if (slot_bad || !desktop_drawn) why="the desktop didn't start";
  else if (!SlotDiskOk) why="the disk can't be written";
  else if (!SlotNetOk) why="the network worked before and doesn't now";
  if (!why && (*verdict)(TRUE)) {
    SlotDogStop;	//First: an error below would leave the watchdog on, and it restarts a good system
    if (FileFind("::/Logs/UpdateNet.TXT")) Del("::/Logs/UpdateNet.TXT");
    LogPut(LP_TRIAL,LL_NOTE,"The new system works and stays");
    return;
  }
  if (!why) why="the result couldn't be saved";
  LogPut(LP_TRIAL,LL_WARNING,"Back to the old system: %s",why);
  (*verdict)(FALSE);
  Sleep(2000);
  ShutDown(SD_RESTART|SDF_MUST,0,"the updater (the new system failed its trial)");
}

U0 SlotDogOff()
{//Until it is off: left on, it restarts a computer that works
  I64 err[2];
  Bool done=FALSE;
  err[0]=err[1]=0;
  while (!done) {
    try {
      SlotDogStop;
      done=TRUE;
    } catch
      GoesOn("The watchdog of the start",err);
    if (!done) Sleep(1000);
  }
}

U0 StartDogTask(I64)
{//STARTUP.TXT asked the loader for a watchdog: this start is good when the desktop has been there for a while.
  F64 end;
  while (sys_boot_blk!=2 && sys_boot_blk!=3 && !desktop_drawn && !slot_bad) Sleep(500);
  end=tS+15;
  while (tS<end) Sleep(500);
  SlotDogOff;
  LogPut(LP_START,LL_NOTE,"The start was good, the watchdog is off");
}

#include "::/System/StartUp/NextBoot"

U0 SlotWatch()
{
  I64 (*trying)(),(*flags)();
  NextBootLeft;
  flags=SlotFun("SlotFlags");
  if (flags && (*flags)()&256) Spawn(&StartDogTask,NULL,"Watchdog");
  trying=SlotFun("SlotTrying");
  if (trying && (*trying)()) {
    LogPut(LP_TRIAL,LL_NOTE,"Trying the new system");
    Spawn(&SlotWatchTask,NULL,"Update");
  }
}
