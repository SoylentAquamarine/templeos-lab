//MakeNetAll.HC - loads the whole network. Load the drivers first, once, into the Adam task:
//  Adam("#include \"::/System/Drivers/MakeDrivers\";#include \"::/System/Network/MakeNetAll\";");
//The network stays off until someone types NetUp;
Cd(__DIR__);;
#include "MakeNet"
#include "NetRand"
#include "Net"
#include "NetCfg"
#include "NetCmd"
#include "NetTCP"
#include "NetScan"
#include "Fw"
#include "NetTime"
#include "NetCapture"
#include "NetIDS"
#include "NetText"
#include "NetWin"
