//Loads the hardware layer and every driver, then looks for devices.
//Use: Adam("#include \"C:/Home/Drivers/MakeDrivers\";");
Cd(__DIR__);;
#include "HwBus"
#include "SB16"
HwScan;
