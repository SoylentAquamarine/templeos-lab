//Loads the hardware layer and every driver, finds the devices and starts the sound card.
//Use: Adam("#include \"C:/Home/Drivers/MakeDrivers\";");
//Load it once. To look for devices again: SoundStop;HwScan;SoundStart;
Cd(__DIR__);;
#include "../Settings/MakeSettings"
Cd(__DIR__);;
#include "HwBus"
#include "Sound"
#include "SB16"
#include "AC97"
#include "E1000"
#include "NVMe"
#include "RTL8168"
#include "HwWin"
#include "SoundWin"
#include "../Help/MakeHelp"
Cd(__DIR__);;
HwScan;
SoundStart;
