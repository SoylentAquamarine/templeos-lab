# Security: what Linux worries about, and what we do

Status: design only, 25 December 2026. Goes with [DESIGN.md](DESIGN.md) and [FIREWALL.md](FIREWALL.md).

## The big difference

Linux security is built on walls: between users, between programs, and between programs and the kernel. Most Linux advice is about keeping those walls standing. TempleOS has no walls and was never meant to.

So we can't copy Linux's approach. We put **one strong wall around the whole machine**, let very little through it, and assume that anything inside could be lost.

## Concern by concern

| What Linux people worry about | In TempleOS | What we do |
|---|---|---|
| Services listening for connections | None exist | Never add one. No incoming connections at all |
| Mistakes with memory: reading or writing past the end | Same risk, worse result | One small packet reader, fixed buffers, a million damaged packets as a test |
| Using data before all of it is checked | Same | Check first, use second |
| A normal user becoming administrator | Everyone already has full control | Can't fix. Keep nothing valuable inside |
| Unknown programs running | Any program can do anything | Received data is never run. You choose what to load |
| Stolen passwords and keys | No passwords exist | Never type one there, and never store one |
| Someone listening in or changing data on the way | No encryption | Treat everything received as untrusted. Plain, public pages only |
| Fake addresses and forged answers | Same | Firewall checks, hard-to-guess numbers |
| Being flooded with traffic | Same | Fixed limits. Too much is dropped |
| Tampered downloads and packages | No package system | Code comes only from our own repository, read by us |
| Old software with known holes | Nobody issues fixes for ours | Little code, and we fix it ourselves |
| A break-in spreading to other machines | Same | The outer firewall blocks the home network |
| Not noticing a break-in | No records | Count drops inside, and watch from the laptop outside |
| Recovering afterwards | Same | Go back to a clean VM snapshot, which takes seconds |

Two lessons from recent Linux break-ins matter most here:

- Several of the kernel bugs attackers have really used were simple size mistakes: a length nobody checked, or a write past the end of a buffer.
- **Two of them were in Linux's own firewall code.** A firewall is also code that reads strangers' packets. So ours must stay tiny.

## The rules we keep

1. **No door is safer than a locked door.** If we don't need it, we don't build it.
2. **No by default.** Off until switched on, dropped unless allowed.
3. **Two walls.** One inside TempleOS and one outside it. The outside one is the one we rely on.
4. **Assume it will be broken into.** Nothing private inside, nothing nearby in reach, and a clean copy ready.
5. **Small enough to read.** One person should be able to read all the network code in an afternoon. If it grows past that, we cut something.
6. **Fail closed.** Any error stops the traffic.
7. **Try to break it before others do.** Damaged-packet tests run again after every change.

## What it is safe for

| Fine | Not fine |
|---|---|
| Reading plain, public pages | Passwords, email, banking, shopping |
| Moving test files to and from the Arch laptop | Private files |
| Learning and experimenting in the virtual machine | A real computer connected straight to the internet |

## Sources

- [Linux kernel: how it protects itself](https://docs.kernel.org/security/self-protection.html)
- [Linux kernel: what counts as a security bug](https://docs.kernel.org/process/threat-model.html)
- [Australian Signals Directorate: hardening Linux, October 2026](https://www.cyber.gov.au/sites/default/files/2026-10/Hardening%20Linux%20workstations%20and%20servers%20%28October%202026%29.pdf)
- [Kernel bugs used in real attacks, 2025](https://linuxsecurity.com/news/security-vulnerabilities/7-linux-kernel-vulnerabilities-exploited-in-2025) and [September 2026](https://labs.cloudsecurityalliance.org/research/csa-research-note-linux-kernel-kev-active-exploitation-20260/)
- [AMNESIA:33, weaknesses in small network stacks](https://i.blackhat.com/eu-20/Wednesday/eu-20-dosSantos-How-Embedded-TCPIP-Stacks-Breed-Critical-Vulnerabilities-wp.pdf)
