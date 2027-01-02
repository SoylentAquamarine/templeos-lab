OnceExe;
//The settings moved from C:/Home to ::/etc on 28 Dec 2026 (docs/FILE-LAYOUT.md). A machine
//updated from an older system still has them in the old place: copy each over once, before
//anything reads it. The old files stay where they are, as a spare.
U0 OnceMoveSetting(U8 *old,U8 *new)
{
  if (FileFind(old) && !FileFind(new))
    Copy(old,new);
}
DirMk("::/etc");
DirMk("::/etc/ssh");
DirMk("::/Logs");
OnceMoveSetting("::/Home/FwRules.TXT","::/etc/Firewall.TXT");
OnceMoveSetting("::/Home/NetCfg.TXT","::/etc/Network.TXT");
OnceMoveSetting("::/Home/Settings.TXT","::/etc/Settings.TXT");
OnceMoveSetting("::/Home/Ssh/Keys.HC","::/etc/ssh/Keys.HC");
//Kernel USB/NVMe reports, callable at the prompt.
Adam("public extern U0 UsbRep();public extern U0 NVKRep();"
      "public extern U8 *UsbLogTxt();public extern I64 UsbLet();"
      "public extern U8 *SysLogTxt();"); //System log. SysLog itself is declared in DocBin.HC

//The log's files and its commands. The build's first stage runs on a kernel without this log. LogFold: a
//name that is in no header, those that are can no longer be found this way.
if (HashFind("LogFold",adam_task->hash_table,HTT_EXPORT_SYS_SYM))
  try
    Adam("#include \"::/System/StartUp/LogFiles\";#include \"::/System/StartUp/LogShow\";");
  catch
    PutExcept;

try
  Adam("ExeFile(\"::/System/StartUp/BootLog.HC\");");
catch
  PutExcept;
try
  Adam("#include \"::/System/StartUp/SlotWatch\";SlotWatch;");
catch
  PutExcept;
try	//Says it in a window when a disk can't be written any more. Not behind the desktop: that doesn't return
  Adam("#include \"::/System/StartUp/DiskWatch\";");
catch
  PutExcept;
//Boot menu digit, passed by BootMHD2/BootHD in sys_boot_blk.
switch (sys_boot_blk) {
  case 2:	//The Command Prompt is started from a file of its own: nothing in it can stop the desktop
    "\nCommand Prompt mode: no desktop. Drivers are not loaded.\n";
    try
      ExeFile("::/System/StartUp/CmdStart");
    catch
      PutExcept;
    break;
  case 3:
    "\nSAFE MODE: text screen, 1 CPU, 128 MB, start-up disk and USB only, no drivers.\n";
    try
      ExeFile("::/System/StartUp/CmdStart");
    catch
      PutExcept;
    break;
  default:
    if (Bt(kbd.down_bitmap,SC_SHIFT)) gr_boot[0]=0;
    Adam("#include \"::/System/Drivers/MakeDrivers\";"
	  "#include \"::/System/Network/MakeNetAll\";");
    try
      Adam("ExeFile(\"::/System/StartUp/NetBoot.HC\");");
    catch
      PutExcept;
    //The task manager. Ring 3 itself is in the kernel (Kernel/Ring3.HC).
    try
      Adam("#include \"::/System/Ring3/TaskMgr\";#include \"::/System/Ring3/Make\";#include \"::/System/Ring3/Host\";#include \"::/System/Ring3/Stream\";");
    catch
      PutExcept;
    //The Command Prompt. It uses Ring3/Host's checks of paths.
    try
      Adam("#include \"::/System/Prompt/MakePrompt\";");
    catch
      PutExcept;
    //USB hot-plug: a stick plugged in gets a drive letter, one pulled out loses it.
    try
      Spawn(&UsbWatch,NULL,"USB");
    catch
      PutExcept;
    try
      ExeFile("::/System/Desktop/Classic.HC");
    catch {
      Adam("slot_bad=TRUE;");
      BootDesktopReady;
      "\nThe desktop couldn't start. This is a terminal: type Help; for help.\n";
      PutExcept;
      Fs->catch_except=TRUE;
    }
    BootDesktopReady; //Also release the screen if the desktop returned without drawing.
}
