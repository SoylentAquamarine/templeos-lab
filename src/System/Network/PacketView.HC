//PacketView.HC - starts the Packet Viewer, a program in ring 3. Type PacketView; or Start > System > Packet viewer.
#needs packets "to show what goes over the network"
#ifjit	//Started with #include: it needs what only programs in ring 3 have
PacketView;
#else
Cd(__DIR__);;
#include "PktRd"
#include "NetPkt"
#include "CapLib"
#include "PktView"
ProgHelp("::/System/Help/PacketView.DD");
PacketViewer;
#endif
