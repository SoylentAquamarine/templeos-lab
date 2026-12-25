//Loads the hardware layer and every driver, finds the devices and starts the sound card.
//Use: Adam("#include \"C:/Home/Drivers/MakeDrivers\";");
//Load it once. To look for devices again: HwSndStop;HwScan;HwSndStart;
Cd(__DIR__);;
#include "HwBus"
#include "HwSnd"
#include "SB16"
#include "AC97"
HwScan;
HwSndStart;
