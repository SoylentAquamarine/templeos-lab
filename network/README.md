# TempleOS networking: guide to the code

Start here if you are reviewing or changing this. It is early work, and we expect to redesign parts of it.

**It can't use a network yet.** It can check received packets, and it can recognise an Intel network card. It can't send or receive.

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
| `MakeNet.HC` | Loads the files above, lowest first | Working |
| `NetTest.HC` | Tests, run inside TempleOS | Working |
| `../drivers/E1000.HC` | Intel network card | Recognises the card and reads its address only |
| `../tools/net_vectors.py` | Makes test packets with the right answers | Working |
| `../tools/net-test.sh` | Runs the packet tests in the test VM | Working |
| `../tools/net-card.sh` | Plugs in the virtual card and checks that the driver finds it | Working |
| `../tools/net_peer.py` | Builds and runs TempleNet, the Linux VM we talk to | Working |

Still to write: building packets to send, ARP and address handling, DHCP, DNS, TCP connections, the firewall, sending and receiving on the card.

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

Run on 25 December 2026 in VirtualBox, with no packet ever sent or received.

| Test | Result |
|---|---|
| 20,755 prepared packets, good and bad. TempleOS and a separate Python checker must agree on every field | All agree |
| 3,000,000 packets damaged at random | Nothing read or written outside the packet that the test could see. No crash |
| Three deliberate mistakes planted in copies of the code | All three noticed |
| Virtual Intel card plugged in | Driver found it. Address matches VirtualBox's |

What the tests **don't** prove:

- The Python checker was written by the same author from the same understanding of the standards. A shared misunderstanding would not show. Packets recorded from real computers should be added.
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

Checked on 25 December 2026: its address, names and web page work from inside it. It can't reach the internet or the laptop, and the laptop can't reach it. Whether TempleOS can talk to it isn't tested yet, because TempleOS can't send.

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

## Open questions for review

- Is 6 too strict for real networks?
- ARP questions from a machine that has no address yet are refused. Is that a problem in practice?
- Should UDP without a checksum be refused for DNS?

## Changing the code

1. Change `NetPkt.HC` and `check()` in `tools/net_vectors.py` separately, from the standard. Don't copy one from the other.
2. Run `tools/net-test.sh`. "wrong" and "broken" must be 0, and all three planted mistakes must be noticed.
3. Add a row to the decisions table.

HolyC traps we have met:

- `>>` and `<<` come before `*`, and `&`, `|`, `^` come before `+` and `-`. Use brackets.
- `reg`, `start`, `end` and `offset` are reserved words.
- There is no `continue` and no `? :`.
