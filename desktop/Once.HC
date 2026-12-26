OnceExe;
//sys_boot_mode is the boot menu digit (BootMHD2 -> KStart16).
switch (sys_boot_mode) {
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
