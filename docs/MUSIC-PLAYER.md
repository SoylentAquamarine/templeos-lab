# The music player

Steve, 30 December 2026: people should be able to bring their own MP3 files, play them and watch visualizers from day one, and the screen savers could work together with the player. "Don't get us in trouble, but make it interesting." **State, 30 December 2026:** MOD songs play in QEMU (`src/Programs/MusicPlayer`). MP3 and pictures come next.

**It is called Calico Amp** (Steve, 2 January 2027).

## What it does

- [ ] A small window in the spirit of the players of the late 1990s, **with our own design**: a big time display, the song's name rolling by, bouncing bars, large buttons, volume, and a playlist that can be opened below it
- [ ] Plays **MP3** and **MOD** files. Double-click a song in Files, or add a file or a whole folder to the list. The list is remembered
- [ ] Shows title and artist from the MP3 file. That text comes from strangers: show it as plain text only, never as a document that can hold commands
- [ ] Goes on playing while other windows are used, without stutters
- [ ] **Visualizers:** level bars, a wave line, and a few full-color ones that move with the music
- [ ] Skins later: colors first, through the [themes](THEMES.md)

**Getting songs in:** from a FAT32 USB stick, or over the network with `scp`. Plugging a stick in is already noticed in QEMU. Large sticks often use exFAT, which is switched off for now, so say so clearly when one is plugged in.

## Screen savers and visualizers are the same thing

One small part draws one picture at a time, and is given the time and, when music plays, the loudness of the low, middle and high tones. It doesn't care where it is shown:

- in the player's window: a visualizer
- over the full screen, started from the player: a light show
- after some minutes without a key or the mouse: a screen saver. **With music playing it dances to it, in silence it moves by itself**

So the stars, the cats, the shapes and the fire are each written once. The cats could dance. Any key or mouse move ends the full screen, and the music goes on.

## The parts we use

| Part | For | Licence | Size |
|---|---|---|---|
| [minimp3](https://github.com/lieff/minimp3) | MP3 | CC0, public domain | One file, 1,957 lines, the special processor versions included |
| Our own, `Mod.HC` | MOD | Public domain, as CalicOS | About 500 lines |

- **MP3 is free to use:** the owners [ended their licensing](https://www.iis.fraunhofer.de/en/ff/amm/prod/audiocodec/audiocodecs/mp3.html) on 23 April 2017, when the known patents had run out
- **Nothing from XMMS,** which is GPL, and nothing from Winamp: not its code, its pictures, its skins or its name. The code that Winamp's owner showed in 2024 had its own strict licence, so don't look at it either
- Songs that come with CalicOS: only ones whose makers allow it. People's own MP3s stay on their disk, never in the repository

## Order

1. [x] A way for a program to hand sound to the driver in pieces, ahead of time. Needed by everything below. *`SoundStreamNew` in `Drivers/Sound.HC`, tried with four sound cards in QEMU by `tools/tests/stream_vm.py`: every sample arrives*
2. [x] MOD songs, with the window: play, pause, next, list, volume, going to another place. *Our own player in Calico C, not Micromod, because borrowed code waits. `tools/tests/mod_vm.py` compares every sample with a second version in Python. Both come from one description of the format, so real songs still have to be listened to. Known differences from the Amiga: no filter switch (E0), no smooth/step switch (E3), no inverted loop (EF); a song that jumps back to an earlier place ends there*
3. [ ] The drawing part, with bars and stars, in the window and as a screen saver
4. [ ] minimp3 in Calico C. **Calico C has no 32-bit `float`,** which minimp3 uses throughout: use F64. Results can then differ in the last digit, so compare with its test files within a small limit, not bit for bit. Leave its special processor versions out
5. [ ] Reading songs in pieces, not whole, because of the [HP's memory](progress/NOTES.md)
6. [ ] The other pictures, and full screen from the player

**Finished when** an MP3 from a USB stick plays to the end on the HP and the MacBook without a stutter, with bars moving, while another window is used. Damaged files must give a message, never a crash: minimp3 comes with test files for that.
