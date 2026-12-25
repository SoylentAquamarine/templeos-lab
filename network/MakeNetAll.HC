//MakeNetAll.HC - loads the whole network. Load the drivers first, once, into the Adam task:
//  Adam("#include \"C:/Home/Drivers/MakeDrivers\";#include \"C:/Home/Net/MakeNetAll\";");
//The network stays off until someone types NetUp;
Cd(__DIR__);;
#include "MakeNet"
#include "NetRand"
#include "Net"
#include "NetCfg"
#include "NetCmd"
#include "NetTCP"
#include "NetText"
#include "NetWin"
