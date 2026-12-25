//MakeNet.HC - loads the network code, lowest layer first.
//Nothing here starts a network or touches a network card. Net.HC does that, and is loaded
//separately, after the drivers.
Cd(__DIR__);;
#include "PktRd"
#include "PktWr"
#include "NetPkt"
#include "NetBuild"
