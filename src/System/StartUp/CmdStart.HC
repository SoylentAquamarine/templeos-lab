//Starting without a desktop: number 2 of the start menu and both safe modes (docs/COMMAND-PROMPT.md).
//StartUp/Once.HC runs this in the first command line. That command line stays behind the prompt, so that
//nobody is left without a way in when the prompt doesn't come up.
Bool OnceSafeShell()
{//Did the person choose "Safe mode with Calico C Shell"? The start menu's number is the same for both safe
//modes, so that an older system is as safe with a newer loader. UEFI says it in the second handoff word
//(LDRm_SHELL), BIOS leaves "CSHL" at physical 4F0 (Adam/Opt/Boot/BootMHD2.HC).
  U32 *f=(mem_boot_base&0xFFFFFFFF)+offset(CKernel.mem_E820)-sizeof(CBinFile)+46*sizeof(CMemE820),
	*mark=0x4F0;
  Bool res=FALSE;
  if (f[0]=='TEFI') res=f[1]&512!=0;
  else if (*mark=='CSHL') res=TRUE;
  *mark=0;
  return res;
}
U0 OnceCommandPrompt(Bool usb)
{//The Command Prompt on the whole screen
  Bool ok=FALSE;
  try {
    //What the command line in ring 3 needs of the desktop's files. They only define things: no device is
    //looked for and nothing is started
    Adam("#include \"::/System/Settings/MakeSettings\";#include \"::/System/Drivers/HwBus\";"
	  "#include \"::/System/Drivers/Sound\";");
    Adam("#include \"::/System/Ring3/TaskMgr\";#include \"::/System/Ring3/Make\";#include \"::/System/Ring3/Host\";"
	  "#include \"::/System/Ring3/Stream\";");
    Adam("#include \"::/System/Prompt/MakePrompt\";");
    if (usb)	//A stick plugged in gets a drive letter
      Spawn(&UsbWatch,NULL,"USB");
    ok=Adam("CmdpBoot;");
  } catch
    PutExcept;
  if (!ok)
    "$$RED$$\nThe Command Prompt couldn't start. This is the Calico C Shell instead.$$FG$$\n"
	  "To see what is wrong with it, type #include \"::/System/Prompt/MakePrompt\";\n"
	  "Type Help; for help.\n";
}
//On a computer with accounts (docs/PROTECTION.md): somebody's password for the Command Prompt. This command
//line itself is the Calico C Shell: Once.HC asks for an administrator's when this file has ended, or can't be compiled
Bool once_shell=FALSE;
if (sys_boot_blk==3)
  once_shell=OnceSafeShell;;
if (once_accounts && !once_shell) {
  BootDesktopReady;
  OnceLogin("AcctText","AcctText(FALSE);");
}
if (!once_shell)
  OnceCommandPrompt(sys_boot_blk!=3);

