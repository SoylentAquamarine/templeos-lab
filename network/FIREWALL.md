# The firewall: design

Status: design only, 25 December 2026. No code exists yet. It is part of the plan in [DESIGN.md](DESIGN.md) and is built after TCP/IP but **before any network card is connected**.

## The short version

- Every packet, in or out, passes through one gate. No rule for it means it is dropped.
- The gate remembers what we asked for and lets in only the answers.
- Programs can reach only the places you have allowed.
- If the firewall isn't running, the network isn't either.
- A second firewall sits outside TempleOS, where nothing in TempleOS can switch it off.

## Where it sits

```
Programs
   |
TCP, UDP, DNS, DHCP
   |
IP and ARP
   |
FIREWALL      Fw.HC, the only way through, both directions
   |
Packet reader PktRd.HC, checks sizes first
   |
Card driver
========================= edge of the virtual machine
OUTER FIREWALL on the Arch laptop
   |
Home network and internet
```

Linux has several checkpoints along a packet's path, because it also forwards packets for other machines. We don't, so one checkpoint is enough, and one is easier to get right.

The card driver knows only one function to hand a packet to, and it belongs to the firewall. IP knows only one function to send with, and that belongs to the firewall too. There is no second route to forget about.

## What happens to a packet

**Coming in.** The checks run in this order, and the first failure drops it:

1. Is it whole, with honest lengths?
2. Is it a kind we use: ARP, or IPv4 carrying TCP, UDP or ICMP?
3. Is it addressed to us? Is the sender's address one that makes sense? A packet claiming to come from ourselves is fake.
4. Does it answer something we asked, matching both addresses, both ports and the protocol?
5. For TCP, does it fit where that conversation is?

**Going out.**

1. Is the network on?
2. Is there a rule that allows this place, port and protocol?
3. Is it really from our own address?
4. Then write it in the memory table, so the answer can come back.

**Two special cases.** ARP is allowed only for finding the gateway and machines we are calling, and an answer counts only if we asked. We also answer when someone on the same network asks who has our address, because otherwise nobody could send us a reply. DHCP needs a broadcast before we have an address, so it has its own narrow rule that closes once an address is held.

Pings are not answered. ICMP error messages count only when they quote a conversation we have open, and they can't redirect us.

## The memory table

This is what makes it a "stateful" firewall, the same idea as connection tracking in Linux. Each line holds a protocol, two addresses, two ports, the stage of the conversation and the time of the last packet.

- 64 lines, fixed. When it is full, new outgoing connections fail with a clear message. Old ones are never pushed out.
- Only **our** outgoing packets can add a line. A stranger can't fill the table.
- Lines expire: a DNS question after a few seconds, a quiet TCP connection after some minutes, a closed one after a short wait.

## Rules

The rules are few and readable, kept in one HolyC file, `C:/Home/FwRules.HC`:

```c
//          protocol  to               port  why
FwAllow(FW_UDP, FW_DNS_SERVER,  53,   "Look up names");
FwAllow(FW_TCP, "10.0.0.154",   8080, "Test page on the Arch laptop");
```

- The starting list allows only DHCP and DNS. You add everything else.
- There is no rule type for incoming connections. It can't be switched on by mistake, because it doesn't exist.
- Rules use number addresses, not names. A name can be made to point somewhere else.
- The home network is treated as outside. TempleOS can't reach other machines at home unless a rule names them, so a problem there can't spread.
- A rule that makes no sense stops the network from starting.

| Command | What it does |
|---|---|
| `FwRep;` | Shows the rules, open conversations and what was dropped, counted by reason |
| `FwAllow(...)` | Adds a rule until the next restart |
| `FwPanic;` | Cuts everything at once and stops the card |

The last 256 drops are kept in memory, a fixed amount. Only addresses, ports and reasons are kept, never the contents.

## If something goes wrong

- The network can't start unless the firewall has passed its own self-test.
- If the firewall finds its table damaged, it stops the card.
- An error always means "drop", never "let through".

## What it can't do

**It can't stop a program running inside TempleOS.** Every program there has full control, so a bad one could switch the firewall off or talk to the network card directly. Linux can prevent that and TempleOS can't. The firewall protects against outsiders and accidents.

It also can't judge the contents of a page from an allowed place. That is the job of the safe display rule in DESIGN.md.

## The outer firewall

Because of that limit, a second firewall runs on the Arch laptop. It repeats the same short list for this one virtual machine:

- Nothing in, except answers.
- Out only to the allowed places. Nothing to the rest of the home network.

If something took over TempleOS completely, it would still be held inside this list. VirtualBox's NAT blocks incoming connections but **not** outgoing ones, so NAT alone isn't enough.

How to build it needs one decision during that step. VirtualBox's own traffic looks like any other program's on the laptop, so the rules can't simply name the virtual machine. The likely answer is a private network between the VM and the laptop, with the laptop's firewall as the only way out. This changes settings on the laptop, so Steve approves it first.

## Tests

The firewall is tested alone, with made-up packets and no network card. That is possible because it is one function: a packet goes in, and yes or no comes out.

| Test | Must happen |
|---|---|
| A stranger tries to connect, on every port | All dropped |
| Answers that are right except for one detail: address, port, protocol or number | All dropped |
| A true answer to our question | Let in |
| The same answer after the line has expired | Dropped |
| Packets claiming to come from ourselves or from impossible addresses | Dropped |
| Damaged and random packets, at least a million | Dropped, no crash, nothing written outside its own memory |
| A million different strangers at once | Table unchanged, open conversations still work |
| A program calls a place with no rule | Refused with a clear message |
| No rules file, or a broken one | Network doesn't start |
| `FwPanic;` | Not one packet leaves, checked from the laptop |
| With the TempleOS firewall removed on purpose | The outer firewall still holds |

The last two are measured from outside the virtual machine, because a machine shouldn't be the only witness to its own behaviour.

## Sources

- [NIST guidelines on firewalls, summary](https://csrc.nist.gov/files/pubs/shared/itlb/itlbul2009-10.pdf)
- [How packets move through Linux](https://wiki.linuxfoundation.org/networking/kernel_flow)
- [VirtualBox networking and NAT](https://docs.oracle.com/en/virtualization/virtualbox/7.0/user/networkingdetails.html)
