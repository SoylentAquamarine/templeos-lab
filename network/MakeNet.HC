//MakeNet.HC - loads the network code, lowest layer first.
//Nothing here starts a network or touches a network card. MakeNetAll.HC adds
//the parts that do.
Cd(__DIR__);;
#include "PktRd"
#include "PktWr"
#include "NetPkt"
#include "NetBuild"
#include "NetDHCP"
#include "NetDNS"
