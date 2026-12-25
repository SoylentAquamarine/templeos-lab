# TempleOS networking: guide to the code

Start here if you are reviewing or changing this. It is early work, and we expect to redesign parts of it.

**What works:** TempleOS can find another machine on the private test network and ping it. It can't open connections, look up names or reach the internet yet, and it refuses any address outside the test network.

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
| `Net.HC` | Network on and off, send, receive, find machines, ping | Working, tested on the private network |
| `MakeNet.HC` | Loads the files above, lowest first | Working |
| `NetTest.HC` | Tests, run inside TempleOS | Working |
| `../drivers/E1000.HC` | Intel network card: start, stop, send, receive | Working in VirtualBox |
| `../tools/net_vectors.py` | Makes test packets with the right answers | Working |
| `../tools/net-test.sh` | Runs the packet tests in the test VM | Working |
| `../tools/net-card.sh` | Plugs in the virtual card and checks that the driver finds it | Working |
| `../tools/net_peer.py` | Builds and runs TempleNet, the Linux VM we talk to | Working |

| `../tools/net-live.sh` | TempleOS pings TempleNet while Linux records the traffic | Working |
| `../tools/net-flood.sh`, `net_flood.py` | Linux floods TempleOS with junk and lies | Working |

Still to write: DHCP, DNS, TCP connections, the firewall, the background Net task.

## Try it

```c
Adam("#include \"T:/Drivers/MakeDrivers\";#include \"T:/Net/MakeNet\";#include \"T:/Net/Net\";");
NetUp;                       //On. Takes about 5 seconds.
NetPing(NetIP(10,77,0,1));   //Is TempleNet there?
NetRep;                      //What was sent, received and refused
NetDown;                     //Off
```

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

Run on 25 December 2026 in VirtualBox. The first four use no network. The rest use the private test network.

| Test | Result |
|---|---|
| 20,755 prepared packets, good and bad. TempleOS and a separate Python checker must agree on every field | All agree |
| 3,000,000 packets damaged at random | Nothing read or written outside the packet that the test could see. No crash |
| 10,000 packets built with random contents and read back, some into buffers that are too small | All right. Nothing written outside |
| Four deliberate mistakes planted in copies of the code | All four noticed |
| Virtual Intel card plugged in | Driver found it. Address matches VirtualBox's |
| Four pings to TempleNet | Four answers, about 1 ms each. Linux found no bad checksums |
| Ping to an address nobody has | Asked three times, then gave up |
| Ping to 8.8.8.8 | Refused. Linux saw nothing leave |
| 20,000 junk and forged frames in 0.3 seconds | All 20,000 collected, none accepted. Pings still worked |
| 8,000 of those claimed to be TempleNet's address with a false card address | Not believed. The right one was kept |
| Linux asks for TempleOS after `NetDown` | No answer |

What the tests **don't** prove:

- The Python checker was written by the same author from the same understanding of the standards. A shared misunderstanding would not show. Packets recorded from real computers should be added.
- The flood test ran while TempleOS was collecting packets. A busy program would lose some.
- A read past the end that doesn't change the answer goes unnoticed.
- Nothing is known yet about a real network card.

## The test network

Two virtual machines on a private virtual network, `temple-test`. Nothing else is on it. The laptop, the home network and the internet can't reach it, and it can't reach them.

| Machine | Address | What it does |
|---|---|---|
| TempleDrivers | from DHCP, later | TempleOS with a virtual Intel card |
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

## Open questions for review

- We answer every ARP question, so a flood makes us send as many answers. Should there be a limit for each second?
- Is 6 too strict for real networks?
- ARP questions from a machine that has no address yet are refused. Is that a problem in practice?
- Should UDP without a checksum be refused for DNS?

## Changing the code

1. Change `NetPkt.HC` and `check()` in `tools/net_vectors.py` separately, from the standard. Don't copy one from the other.
2. Run `tools/net-test.sh`. "wrong" and "broken" must be 0, and all four planted mistakes must be noticed.
3. Add a row to the decisions table.

HolyC traps we have met:

- `>>` and `<<` come before `*`, and `&`, `|`, `^` come before `+` and `-`. Use brackets.
- `reg`, `start`, `end` and `offset` are reserved words.
- There is no `continue` and no `? :`.
