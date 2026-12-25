# Networking for TempleOS: design

Status, 25 December 2026: Steve approved the start of step 2. What exists so far is in [README.md](README.md).

## The short version

- A small network layer that only makes **outgoing** connections. It never listens, so there is no door to knock on.
- A firewall is built in, and every packet passes through it. It has its own design: [FIREWALL.md](FIREWALL.md). The overall security thinking is in [SECURITY.md](SECURITY.md).
- It is off until you type `NetUp;`, and `NetDown;` turns it off.
- One path for every packet, one place that checks sizes, and a fixed amount of memory.
- First card: Intel PRO/1000, which VirtualBox, QEMU and VMware all imitate.

## The main risk

Terry left networking out on purpose. His charter says: "No networking, so malware is not an issue."

He was right about his design. Every program in TempleOS has full control of the machine, with no passwords and no protected memory. On Linux, a mistake in one program is often contained. Here, **one mistake in the code that reads packets could hand over the whole machine**. No design can remove that, so we do three things:

1. Keep the code that touches outside data very small.
2. Test that code with damaged packets before it ever sees a real network.
3. Run it only in a virtual machine behind VirtualBox's NAT, with a second firewall on the laptop around it. It holds nothing valuable.

This makes it reasonably safe to experiment with. It doesn't make it safe for passwords, banking or private files.

## How Linux does it, and what we take

| | Linux | TempleOS |
|---|---|---|
| Card has a packet | Interrupt, then a second stage collects packets in batches | One `Net` task checks the card every millisecond. No interrupt code |
| Holding a packet | `sk_buff`, a flexible structure passed through every layer | Fixed 2 KB buffers from a fixed pool. Full means the packet is dropped |
| Layers | Card, then IP, then TCP or UDP, then sockets. Firewall checkpoints at several points | The same order as plain function calls. One firewall checkpoint, in and out |
| What programs use | Sockets, with the kernel guarding the border | A few functions: `TCPConnect`, `TCPSend`, `TCPRecv`, `TCPClose` |
| Choosing a route | Routing tables, many cards | One card, one gateway |
| Accepting connections | Yes | No |

We keep the Linux idea that matters most: each layer checks its own part and knows nothing about the others. We drop what exists for servers, many users and high speed.

Checking the card on a timer is simpler and safer than interrupts, because packets are never handled in the middle of other work. The cost is that a program that hogs the processor pauses the network. TCP is built to resend, so short pauses only slow it down.

## The parts

```
Program      TCPConnect / TCPSend / TCPRecv / DNSLookup
Net.HC       the Net task, buffers, NetUp, NetDown, NetRep
  TCP.HC     reliable connections, outgoing only
  UDP.HC     short messages: DHCP (get an address) and DNS (look up a name)
  IP.HC      IPv4, ARP (find a card on the local network)
  Fw.HC      the firewall. Everything passes through it, both ways
  PktRd.HC   the only code that reads bytes out of a packet
Card driver  E1000.HC first. It gets four functions: start, stop, send, receive
```

Card drivers plug into the driver list that sound already uses (`drivers/HwBus.HC`).

**Load a driver only when its card is present.** The scan reads the PCI ID, finds the matching file in a table, and only then compiles that file. TempleOS compiles source as it loads it, so this suits it well. Files for absent hardware just sit on the disk. The sound drivers move to the same method.

## Security rules

Forescout's AMNESIA:33 study found 33 weaknesses in four small network stacks like this one. DNS, TCP and IP were hit most. The usual causes were lengths that nobody checked, and using data before checking all of it. The rules follow from that:

1. **One reader.** Only `PktRd.HC` reads packet bytes. It knows where the packet ends and refuses to read past it. Every length inside a packet counts as a lie until it is compared with the real size.
2. **Check first, use second.** A layer checks its whole header before it acts on any of it. Anything odd is dropped and counted.
3. **Fixed memory.** Fixed numbers of buffers and connections. A stranger can't make us allocate memory.
4. **Nothing uninvited.** The firewall drops everything that has no rule and lets in only answers to what we asked. If it isn't running, the network isn't either.
5. **Hard-to-guess numbers.** TCP and DNS need numbers a stranger can't predict. TempleOS's `Rand` is a simple formula plus a clock, so it isn't good enough. Use the processor's own random generator (`RDRAND`) where there is one, mixed with timing. Without one, `NetUp` warns.
6. **Received text is only text.** TempleOS documents can hold clickable commands, written with dollar signs. So a web page printed the normal way could plant a button that runs code. All received text goes through one function that makes it harmless. Received data is never compiled, never run and never used as a `Print` format.
7. **Off by default.** Nothing starts the network at boot.

Left out on purpose, because each one adds risk and we don't need it yet: IPv6, packets split into pieces, IP options, listening, file sharing, remote control, and anything that updates or installs itself.

**No encryption yet.** Without it, anyone on the path can read and change what we send, and most websites will refuse us. Writing our own is how people get hurt. A later choice is to port a small, well-tested library, or let the Arch laptop handle encryption and pass on plain text.

## Where we differ from the TCP standard

RFC 9293 is the standard. We follow it for checksums, resending, slowing down when packets are lost, windows, closing, and hard-to-guess starting numbers. A reset that isn't an exact match gets a check instead of being believed.

We skip three required parts: accepting connections, both sides opening at once, and urgent data. The last is little used and has often caused bugs. So this is an outgoing-only TCP and must not be called complete.

## Network cards

| Order | Card | Found in |
|---|---|---|
| 1 | Intel PRO/1000 (82540EM, then 82545EM) | VirtualBox, QEMU, VMware |
| 2 | virtio-net | VirtualBox, QEMU/KVM |
| 3 | AMD PCnet | VirtualBox's default for some systems, older VMware |
| 4 | vmxnet3 | VMware |
| 5 | Realtek and newer Intel chips | Real motherboards |

Hyper-V uses its own method for most devices and needs separate research. Real motherboards come last: there are hundreds of chips, so we pick by what Steve's machines have.

## Steps

Each step ends with a test, and the next one waits for it.

1. Load drivers only when the card is present. Test: with each sound card, only its file is compiled.
2. **Done, 25 December 2026.** TCP/IP, with **no network card at all**: packet reader, ARP, IP, UDP, DHCP, DNS and TCP. Test: made-up packets fed in by a test program, including lost, repeated, damaged and random ones.
3. Firewall, still with no card. Test: the list in FIREWALL.md.
4. Outer firewall on the Arch laptop. Test: from the laptop, nothing gets in or out except the allowed list. Steve approves the laptop change first.
5. Intel card driver, connected only through the firewall. Test: get an address, look up a name and fetch a page from the Arch laptop.
6. **Done, 25 December 2026.** Safe display of received text. Test: a page full of hidden commands shows as plain text.
7. **Senior Claude review of everything**, before it goes beyond the test network.
8. First use of the internet: fetch one plain web page.

TCP/IP comes first because the firewall needs the packet reader and the packet formats. No card is connected to a real network until both walls are up. (Changed on 25 December 2026: the card is already used on the private test network, behind a temporary fence. See decision 10 in README.md.)

## Earlier work

Two TempleOS relatives have done this. [Shrine](https://github.com/minexew/Shrine) has a TCP/IP stack and used the AMD PCnet card. [ZealOS](https://github.com/Zeal-Operating-System/ZealOS) lists its networking as still in development. We will read both before writing each part, check their licences, and credit anything we use. This design doesn't yet draw on their code.

## Sources

- [RFC 9293, the TCP standard](https://www.rfc-editor.org/rfc/rfc9293.html)
- [AMNESIA:33 research paper](https://i.blackhat.com/eu-20/Wednesday/eu-20-dosSantos-How-Embedded-TCPIP-Stacks-Breed-Critical-Vulnerabilities-wp.pdf)
- [How packets move through Linux](https://wiki.linuxfoundation.org/networking/kernel_flow)
- [VirtualBox network cards and NAT](https://docs.oracle.com/en/virtualization/virtualbox/7.0/user/networkingdetails.html)
- [Intel cards that virtual machines imitate](https://doc.dpdk.org/guides/nics/e1000em.html)
- TempleOS 5.03 source: `Doc/Charter.DD`, `Doc/Strategy.DD`, `Doc/DolDocOverview.DD`, `Kernel/KMathB.HC`
