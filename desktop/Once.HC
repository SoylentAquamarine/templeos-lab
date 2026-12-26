OnceExe;
//Kernel USB/NVMe reports, callable at the prompt.
Adam("public extern U0 UsbRep();public extern U0 NVKRep();"
      "public extern U8 *UsbLogTxt();public extern I64 UsbLet();");

try
  Adam("ExeFile(\"%s/BootLog.HC\");",blkdev.home_dir);
catch
  Fs->catch_except=TRUE;
//Boot menu digit, passed by BootMHD2/BootHD in sys_boot_blk.
switch (sys_boot_blk) {
  case 2:
    "\nCommand line mode. Drivers are not loaded.\n"
	  "Type Help; for help.\n";
    break;
  case 3:
    "\nSAFE MODE: text screen, 1 CPU, 128 MB, no NVMe, no drivers.\n";
    break;
  default:
    Adam("#include \"C:/Home/Drivers/MakeDrivers\";"
	  "#include \"C:/Home/Net/MakeNetAll\";");
    ExeFile("~/Classic.HC");
}
