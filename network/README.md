# TempleOS networking: guide to the code

Start here if you are reviewing or changing this. It is early work, and we expect to redesign parts of it.

**What works:** TempleOS gets an address by itself, looks up names, pings, and opens connections (TCP) to other machines. It can fetch a plain web page and show it as text. **What doesn't:** no encryption, no browser, no incoming connections, and a temporary fence stops it from reaching anything outside the private test network.

| Read | For |
|---|---|
| [DESIGN.md](DESIGN.md) | The plan, the layers and the order of the steps |
| [SECURITY.md](SECURITY.md) | What we protect against, and what we can't |
| [FIREWALL.md](FIREWALL.md) | The firewall design. Not built yet |
| This file | What the code does today, how it is tested, and why it is the way it is |

## The files

| File | Job | State |
|---|---|---|
| `PktRd.HC` | The only code that reads bytes from a packet. Knows where the packet ends | Working, tested |
| `NetPkt.HC` | Checks a whole packet: Ethernet, ARP, IPv4, ICMP, UDP, TCP | Working, tested |
| `PktWr.HC` | Writes bytes into a packet we build. Knows where the buffer ends | Working, tested |
| `NetBuild.HC` | Builds ARP, ping and UDP packets | Working, tested. UDP not used yet |
| `NetDHCP.HC` | Builds and reads DHCP messages | Working, tested |
| `NetDNS.HC` | Builds and reads DNS messages | Working, tested |
| `NetRand.HC` | Numbers a stranger can't guess | Working. Quality rests on the processor's RDRAND |
| `Net.HC` | The Net task, sending, receiving, finding machines, UDP | Working, tested on the private network |
| `NetCfg.HC` | Settings, and how we get and keep an address | Working, tested |
| `NetTCP.HC` | Connections: reliable, in order, outgoing only | Working, tested |
| `NetText.HC` | Shows text from outside without letting it do anything. `NetFetch` | Working, tested |
| `NetTCPTest.HC` | TCP tests, run inside TempleOS | Working |
| `NetCmd.HC` | The commands people type | Working, tested |
| `NetWin.HC` | The network card's menu in the Hardware window | Working, tested |
| `../drivers/HwWin.HC`, `SoundWin.HC` | The Hardware window, and the sound card's menu | Working. The sound menu's tone button isn't tested |
| `MakeNet.HC` | Loads only the parts that touch no hardware, for tests | Working |
| `MakeNetAll.HC` | Loads everything | Working |
| `NetTest.HC` | Tests, run inside TempleOS | Working |
| `../drivers/E1000.HC` | Intel network card: start, stop, send, receive | Working in VirtualBox |
| `../tools/net_vectors.py` | Makes test packets with the right answers | Working |
| `../tools/net-test.sh` | Runs the packet tests in the test VM | Working |
| `../tools/net-card.sh` | Plugs in the virtual card and checks that the driver finds it | Working |
| `../tools/net_peer.py` | Builds and runs TempleNet, the Linux VM we talk to | Working |

| `../tools/net-boot.sh`, `net-do.sh` | Start both VMs with everything loaded, then type commands into TempleOS | Working |
| `../tools/net-tcp.sh`, `net_tcp_server.py` | The TCP tests, and the Linux side of them | Working |
| `../tools/net_flood.py` | Linux floods TempleOS with junk and lies | Working |

Still to write: the firewall.

## Try it

![The Hardware window](hardware.png)

```c
Adam("#include \"T:/Drivers/MakeDrivers\";#include \"T:/Net/MakeNetAll\";");
NetUp;                       //On, and get an address. 5 to 20 seconds.
NetPing("test.temple");
Hardware;                    //Double-click the network card
NetDown;                     //Off
```

| TempleOS | Windows | Linux |
|---|---|---|
| `NetUp;` `NetDown;` | Enable, Disable | `ifup`, `ifdown` |
| `NetRep;` | `ipconfig /all` | `ip addr` |
| `NetSetup;` | Network settings | network settings |
| `NetRenew;` `NetRelease;` | `ipconfig /renew`, `/release` | `dhclient` |
| `NetPing("name");` | `ping` | `ping` |
| `NetName("name");` | `nslookup` | `nslookup` |
| `NetARPRep;` | `arp -a` | `ip neigh` |
| `DNSRep;` `DNSFlush;` | `ipconfig /displaydns`, `/flushdns` | `resolvectl` |
| `NetStats;` | `netstat -s` | `netstat -s` |
| `TCPRep;` | `netstat` | `ss` |
| `NetFetch("name","/");` | | `curl` |

Settings are kept in `C:/Home/NetCfg.TXT`: automatic or fixed address, private address if that fails, mask, gateway, two name servers, machine name.

## How we get an address

1. Ask for a DHCP server three times, over about 9 seconds.
2. No answer: choose a private address, 169.254.x.x. Windows calls this APIPA. Try DHCP again every 5 minutes.
3. Before using any address, ask the network three times if someone already has it.
4. Halfway through the lease, ask to keep the address. If the lease ends, stop using it at once.

## How a packet is checked

```
bytes from the card
   NetPktParse     starts the reader with the size the CARD reports
      NetPktEth    to, from, kind
         NetPktARP
         NetPktIP  header, lengths, checksum, addresses
            NetPktICMP / NetPktUDP / NetPktTCP
   result: a CNetPkt with everything filled in, or only a reason for refusal
```

`NetPkt.HC` answers "is this packet well formed?". The firewall will answer "did we ask for it?". Keep those two apart.

## Tests

Run on 25 December 2026 in VirtualBox. The first five use no network. The rest use the private test network.

| Test | Result |
|---|---|
| 20,755 prepared packets, good and bad. TempleOS and a separate Python checker must agree on every field | All agree |
| 3,000,000 packets damaged at random | Nothing read or written outside the packet that the test could see. No crash |
| 20,707 DHCP and DNS messages, including old tricks such as names that jump in circles | TempleOS and Python agree on all |
| 1,000,000 DHCP and DNS messages damaged at random | No crash, nothing read or written outside that the test could see |
| 10,000 packets built with random contents and read back, some into buffers that are too small | All right. Nothing written outside |
| Six deliberate mistakes planted in copies of the code | All six noticed |
| Virtual Intel card plugged in | Driver found it. Address matches VirtualBox's |
| Four pings to TempleNet | Four answers, about 1 ms each. Linux found no bad checksums |
| Ping to an address nobody has | Asked three times, then gave up |
| Ping to 8.8.8.8 | Refused. Linux saw nothing leave |
| 20,000 junk and forged frames in 0.3 seconds | All 20,000 collected, none accepted. Pings still worked |
| 8,000 of those claimed to be TempleNet's address with a false card address | Not believed. The right one was kept |
| Linux asks for TempleOS after `NetDown` | No answer |
| Get an address from Linux's DHCP server | 10.77.0.77, with mask, gateway and name server |
| No DHCP server | Chose 169.254.176.76, and could ping another 169.254 machine |
| The server comes back, `NetRenew` | Got 10.77.0.77 again |
| Lease of 2 minutes | Renewed by itself after exactly 1 minute |
| `NetRelease` | Linux received it |
| Fixed address that Linux already uses | Refused, with the reason |
| Fixed address, gateway and name server from the settings screen | Works, and saved |
| Wrong mask typed in the settings screen | Refused, with the reason |
| 3,000 name lookups during a flood of 100,000 frames in 20 seconds, 37,500 of them perfectly formed false answers | All 3,000 right |
| Mouse: click selects, double-click opens the network card | Works |

### TCP

Against Linux 7.3 in TempleNet. Every byte of every transfer is checked. Faults are made inside TempleOS, between the card driver and the network code, in both directions.

| Test | Result |
|---|---|
| Receive and send 0 bytes, 1 byte and 5 MB | Right, about 13 MB a second |
| We read slowly, or the other side does | Right. The sender waits |
| 4 connections at once, 30 in a row | Right |
| Port where nobody listens, address nobody has, outside the fence, broken off | Each gives its own clear message |
| 2 MB with 1% of packets lost, 1% repeated, 1% swapped | Right |
| 2 MB with 5% of each | Right, slower |
| 2 MB with a wrong bit in 5% of packets | Right. The checksum found them |
| 100 KB with 15% lost | Right, slow |
| 60 MB while Linux sends 85,500 forged resets, starts and ends | Right. Not one was believed |
| 5,000 connections with 0.5% of each fault | 5,000 right. Memory use unchanged |
| A page full of DolDoc commands, `%` signs and control characters | Shown as plain text. Nothing ran |

**A bug these tests found:** about 1 connection in 500 failed. TempleOS had picked a port that Linux still remembered from an earlier connection, and Linux ignored our reset on purpose (RFC 1337). Now we call again from another port. Only a long test with a recording of the traffic showed it.

What the tests **don't** prove:

- The Python checker was written by the same author from the same understanding of the standards. A shared misunderstanding would not show. Packets recorded from real computers should be added.
- The false answers in the flood had to guess a port and a number. Someone who can read our traffic doesn't have to guess. Only encryption solves that.
- Not tested: a DHCP server that says no, a lease that runs out, two machines wanting the same private address, trying DHCP again after 5 minutes, two name servers.
- The flood test ran while TempleOS was collecting packets. A busy program would lose some.
- A read past the end that doesn't change the answer goes unnoticed.
- Nothing is known yet about a real network card.

## The test network

Two virtual machines on a private virtual network, `temple-test`. Nothing else is on it. The laptop, the home network and the internet can't reach it, and it can't reach them.

| Machine | Address | What it does |
|---|---|---|
| TempleDrivers | from DHCP | TempleOS with a virtual Intel card |
| TempleNet | 10.77.0.1 | Alpine Linux 3.25.1. Gives out addresses 10.77.0.50 to 99, answers the name `test.temple`, serves one web page, records traffic with `tcpdump` |

```bash
python3 net_peer.py start
python3 net_peer.py run 'tcpdump -c 5 -n -i eth0'
python3 net_peer.py stop
```

Checked on 25 December 2026: its address, names and web page work from inside it. It can't reach the internet or the laptop, and the laptop can't reach it. TempleOS can ping it.

## Decisions, and why

Add to this table when something changes. Don't delete old rows: mark them "Replaced" and say by what.

| # | Decision | Why | Cost |
|---|---|---|---|
| 1 | One reader for all packet bytes, with a "bad" flag that stays on | One key check to review instead of dozens. Forgetting a check gives zeros, not strange memory | A little slower |
| 2 | A refused packet leaves only a reason | Nobody can use half-checked data | One extra copy for each packet |
| 3 | IP options refused | Rarely used, long history of trouble | A few unusual networks won't work |
| 4 | Split packets refused | Putting them together is a classic source of break-ins | Very large UDP answers won't arrive |
| 5 | IPv6 refused | Halves the code | IPv4 networks only |
| 6 | Lengths must agree exactly where they are given twice (UDP) | A mismatch is an error or a trick | Stricter than the standard asks |
| 7 | UDP without a checksum is accepted but marked | IPv4 allows it, and some routers do it | The caller must decide |
| 8 | Impossible TCP flag mixes refused | Only scanners send them | None known |
| 9 | Urgent data ignored | Hardly used, often buggy | Not complete TCP |
| 10 | The card is used before the firewall exists | Steve approved it for the private test network, where only our own Linux VM is. Changes the order in DESIGN.md | `Net.HC` holds a temporary fence: only 10.77.0.x, both ways. The firewall must replace it before anything else is connected |
| 11 | Received frames are copied before they are checked | The card could change its own buffer after the check | One copy for each frame |
| 12 | Every frame we send is first checked by our own reader | A mistake of ours can't send nonsense or a false sender address | A little slower |
| 13 | We answer "who has this address?" when it is ours | Without it, others can't send us their answers. The only uninvited thing we respond to | Shows that we exist, to machines on the same network |
| 14 | The first answer to our own ARP question is believed | ARP has no proof of identity. Every system has this weakness | Someone on the same network who answers first can pretend to be another machine |
| 15 | One Net task collects all packets and hands them to fixed "slots" | A waiting program can't take someone else's answer, and nothing grows during a flood | Only four UDP conversations at once |
| 16 | Checking the network about 1000 times a second instead of using interrupts | No code runs in the middle of other code | Answers take up to 1 ms longer. A program that never pauses stops the network |
| 17 | Every DNS question gets a new random port and number (RFC 5452) | A forger must guess both | None |
| 18 | DNS names may only hold letters, digits, - and _ | A name can never carry a DolDoc command onto the screen | A few odd names won't work |
| 19 | The settings file is read as text, never run as HolyC | A damaged or planted file can't run code | A small reader of our own |
| 20 | About 9 seconds of asking before a private address | The standard's 4, 8, 16 seconds feels broken on a desktop | A very slow server is missed at first. We ask again after 5 minutes |

| 21 | TCP only calls out. Uninvited packets get no answer, not even "no" | Strangers can't tell that we exist | Not complete TCP. Programs that need to be called, such as servers, can't work |
| 22 | Pieces that come early go straight to their final place in a fixed ring, with at most 4 gaps | No lists of packets to join, so no overlaps to get wrong, and no growing memory. First we dropped early pieces, but then 1% loss made receiving 200 times slower | With more than 4 gaps some pieces are sent twice |
| 23 | Our first number and port are random, not taken from a clock as RFC 9293 asks | Simpler, and just as hard to guess | A clash with an old connection is possible. We notice and try another port |
| 24 | We send again after 0.3 seconds at the earliest. RFC 6298 says 1 second | Linux uses 0.2. One second feels broken | Rarely, something is sent twice for nothing |
| 25 | We give up on a call after 20 seconds. RFC 9293 says at least 3 minutes | Nobody waits 3 minutes. A program can ask for longer | A very bad line may need a second try |
| 26 | No selective ACK, window scaling or time stamps | Each adds code that reads options from strangers | Slower on fast lines over long distances, at most 32 KB under way |

## Open questions for review

- We answer every ARP question, so a flood makes us send as many answers. Should there be a limit for each second?
- Is 6 too strict for real networks?
- When another machine claims our address, we only show a warning. RFC 3927 says a private address should then be given up.
- DHCP has no proof of identity: any machine on the network can give us a false gateway or name server. Should there be a way to accept only a known server?

## Changing the code

1. Change `NetPkt.HC` and `check()` in `tools/net_vectors.py` separately, from the standard. Don't copy one from the other.
2. Run `tools/net-test.sh`. "wrong" and "broken" must be 0, and all six planted mistakes must be noticed.
3. Add a row to the decisions table.

HolyC traps we have met:

- `>>` and `<<` come before `*`, and `&`, `|`, `^` come before `+` and `-`. Use brackets.
- `reg`, `start`, `end` and `offset` are reserved words.
- There is no `continue` and no `? :`.
