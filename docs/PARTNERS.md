# Computers that work together

**State: a directive from Steve, 31 December 2026. To be designed, nothing is built.** A thinking session of Claude Code writes the design here, and Steve reads it before anything is built. Roadmap item 16c.

"Partners" is a working name. Steve hasn't chosen one.

## What Steve wants

In his words: "We need more of a paradigm, more of a way that they communicate securely. Keep it secure, keep it simple, and keep it functional."

1. **A secure connection first.** Nothing else happens before it stands
2. **An app where you add another computer,** by hand: "Adding manually is good enough. We don't need to make it complicated." No searching the network
3. **An API to understand the environment:** what is the other computer, what does it have, what can it do
   - Each computer tells its partners what it has to offer: processor, memory, network and storage (Steve, 11:41)
4. **Commands back and forth,** once they are connected: "We have to figure out how to do whatever it is that things do over the wire"
5. **A planning phase,** as for [logging](LOGGING.md). He says himself that this is outside what he knows, so explain the choices in plain words, with a recommendation, and few of them

## What is decided already

[SHARING.md](SHARING.md), from 28 December, is the other half of this: trusted computers, the code on both screens, a key for each computer, and shared folders. **Take it as the start and don't plan it twice.** Those rules stay unless Steve changes them:

- Computers that weren't added get no answer at all
- Both sides say yes, and each decides for itself how far it trusts the other
- Trust isn't passed on
- Passwords and private keys never leave their computer
- Home network only

This page adds the layer in between: how two paired computers talk. Sharing folders (item 23) then becomes one of the things that uses it.

## A sketch, to argue with

*From the planning chat, not decided.*

| Layer | What it does |
|---|---|
| 1. Pair | Type the address, compare the code on both screens, yes on both. Once |
| 2. Connect | An encrypted connection that proves who is there, with the keys from step 1 |
| 3. Ask and answer | One small message form: a request with a name and values, and an answer or an error. Text, so that people and an AI can read it, and the same form for everything |
| 4. Requests | A fixed list. A program may add its own, and the person says which partner may use it |

**The first requests:** who are you, what can you do, how are you (version, uptime, memory, disks). Then: show me a log, send me a file, here is a message for the person, is there an update.

**"Commands" means requests from that list, not a command line.** SHARING.md says that no partner can run anything it likes, and that keeps one computer that was broken into from taking the other along. Something that changes the other computer (restart, install an update) needs its own permission there. If Steve wants more than this, it is his decision, with the risk explained.

**What it is good for,** so that it is worth having: update one from the other, see how all your computers are doing on one page, read the logs of one on the other when it won't start properly, send a file or a message, later play a game together.

## What the design has to answer

1. **What carries it:** SSH, which we have and which SHARING.md chose, or WireGuard (item 15b)? One of them, not two. Which is simpler for the person, and which has fewer ways in?
2. **How requests are described,** so that a newer and an older CalicOS understand each other, and one can ask the other what it knows
3. **The API for programs:** few calls, usable from ring 3. A program never sees the keys, and can only do what the person allowed for it
4. **Permissions:** per computer and per kind of request. Steve thought aloud about putting a partner in a category, up to "full control of my machine", then left it open: is it about the machine or the user? "Hold off and see what this turns into." Bring him a proposal, with what full control would risk. How are they shown so that nobody clicks yes without understanding?
5. **Hostile partners:** a paired computer that was taken over. Limits on size, number and time of requests, checks on everything that comes in, and nothing in a message is ever run
6. **Trouble:** the other one is off, asleep, has a new address, was installed again, or the connection breaks in the middle
7. **The app:** add, see, remove, permissions. Removing locks out at once
8. **Logs:** who asked for what, and what was answered
9. **How it fits** with what Claude Code uses today for updates and tests over SSH. That must keep working
10. **Is it worth making other systems talk to it too,** such as the ThinkStation? Simple text over a standard connection would make that easy

## How to go about it

1. Think first, no code. Look at how others do it: KDE Connect, Syncthing, and SSH with one fixed command for each key. What do people like, and what went wrong in each?
2. Write the design here, short, with the choices for Steve at the top
3. **Wait for his yes**
4. Build it between two virtual machines first. The HP and the MacBook after a security review and attack tests

## To think about later: finding each other

Steve, 2 January 2027, when he said that pings stay unanswered: "I would like to make a customizable CalicOS discovery protocol. Aside from ping. But that's a future thinking project." Nothing is designed or started. He decides when.

## Tentative: one computer gathers for all

The idea, from the night to 2 January 2027: the CalicOS computers choose one among them, and it gathers everyone's logs and lists of shared files.

Steve, 2 January 2027, asked whether it goes into the plan: "Tentative. We have to figure out details. Right now, it's a way that we're enhancing our development mode."

So it is for development mode for now. The details are open and Steve works them out first. Don't build it yet.
