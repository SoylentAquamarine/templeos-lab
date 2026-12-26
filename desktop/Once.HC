OnceExe;
//Boot menu digit, left at 0000:04F0 by BootMHD2.
switch (*(U8 *)0x4F0) {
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
