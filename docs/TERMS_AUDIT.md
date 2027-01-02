# TempleOS religious terms audit

Dec 26, 2026 · @Steve

Report only: nothing in the code has been changed. Most of the religious content, and most of the racist content, sits in one optional folder that no kernel or compiler code calls. The Titanium game also contains a disguised racial slur. The harder part is four names used throughout the system: Adam, Seth, RedSea and HolyC.

## Names built into the system

These are working parts, so they can be renamed but not removed. Counts are approximate and cover Terry’s original source.

| Term | What it does | Where | Uses | REBRAND.md says |
| --- | --- | --- | --- | --- |
| TempleOS | Product name: boot loader, version line, debugger title, help files | Everywhere | 345 in 111 files | CalicOS |
| Adam | The first task, parent of all others. Also the folder holding everything outside the kernel and compiler | `/Adam`, `adam_task`, `Adam()`, `AdamLog`, `AdamErr`, `AdamFile`, `MakeAdam` | 303 in 98 files, plus 41 of `adam_task` | Init (approved) |
| Seth | The main task on each processor core, named after Adam’s son | `seth_task`, `CoreAPSethTask`, `CoreAPSethInit`; mostly `Kernel/MultiProc.HC` and `Kernel/Sched.HC` | 59 in 14 files | Not listed |
| RedSea | Terry’s own simple file system | `Kernel/BlkDev/FileSysRedSea.HC`, `CRedSeaBoot`, `FSt_REDSEA` | 264 in 49 files | Keep (approved) |
| HolyC | The programming language. The `.HC` file ending comes from it | Mostly help files and comments | 121 in 37 files | Was "keep". Since 28 December 2026: Calico C |
| Psalmody, Psm | Music editor and jukebox | `/Apps/Psalmody` | 79 in 23 files, plus 496 `Psm` names in 4 files | Music Editor (approved) |

Two names are checked as data, so changing them can break reading existing disks or discs:

- `TempleOS RedSea` is written on install discs, and the kernel compares it when mounting a disc.
- RedSea partitions are marked with type number `0x88`. The number must stay even if the name changes.

## Features that could be removed

The “God” features turn the timing of a key press into random numbers, then use them to pick words, verses, notes or shapes. They live in `/Adam/God`.

| Term | What it does | How it is reached | REBRAND.md says |
| --- | --- | --- | --- |
| God (`god`, `CGodGlbls`, `GodBits`, `GodBitsIns`, `GodHexIns`, `GodPick`, `GodInit`) | Shared random-number store and word list loader | Used by the rows below | Randomizer (approved) |
| HolySpirit (`HolySpirit.HC`) | File holding most of that code; its pop-up says “The Holy Spirit can puppet you” | Pop-ups | Entropy Collector (approved) |
| GodWord, GodWordStr | Types a random word | F7 | RandomWord (approved) |
| GodBiblePassage | Prints a random Bible passage, 20 lines by default | Shift+F7 | Bible functions stay (approved) |
| GodSong, GodSongStr | Makes up a short random tune | F6, and the comma key in the music editor | RandomSong (approved) |
| GodDoodle, GodDoodleSprite | Draws a random picture | Shift+F6 | Remove key binding |
| HSNotes.DD | Terry’s religious essay, about 3,700 words, linked from the pop-ups | Help links | Review |
| Vocab.DD | Word list, about 7,500 words. Only the random word feature uses it | F7 | Not decided |
| Bible.TXT | Full King James Bible, 4.3 MB | Shift+F7, Bible links, two demos | Keep (approved) |
| Bible links (`BF:`, `LK_BIBLE_FIND`, `CEdBibleLink`, `ST_BIBLE_BOOKS`) | Lets a document link to a verse | Link editor (Ctrl+L) | Keep (approved) |
| BibleInit, BibleLine2Verse, BibleVerse, BookLines | Finds and prints verses | Called by the features above | Keep (approved) |
| NumBible | Demo that numbers the Bible’s lines | `/Demo/DolDoc` | Review |

### What would break

No kernel or compiler code calls the God features. Outside their own folder, only these do:

- `Adam/DolDoc/DocPutKey.HC`: the F6 and F7 keys. This must be edited before the folder can go.
- `Adam/MakeAdam.HC`: two lines that load the folder at boot.
- `Apps/Psalmody/PsalmodyMain.HC` and `JukeBox.HC`: the comma key, and a “reward from God” line that prints random words.
- `Demo/AcctExample/TOS`: a copy of Terry’s personal website code, not part of the running system.

Removing the Bible as well means editing the link code in `DocLink.HC` and `DocWidgetWiz.HC`, `HomeKeyPlugIns.HC`, the Palindrome and NumBible demos, a tour step and the test suite.

## Text people see

These are wording only. Changing them does not affect how anything runs.

| Terms | What it says | Where |
| --- | --- | --- |
| God’s temple, Solomon, altar, cherubims, oracle, covenant, circumcision, offerings, jubilee | Calls TempleOS God’s official temple and gives that as the reason for design limits such as 640x480 | `Doc/Charter.DD` |
| High priest, third temple, divine, hymns | Terry’s demands to the computer industry | `Doc/Demands.DD` |
| God said, Exodus, stained glass | Plan for a standard “Temple PC” | `Doc/StdTempleOSPC.DD` |
| God said, covenant, circumcision, Biblical, Luke 5:37 | Reasons for graphics and language choices | `Doc/Welcome.DD`, `Doc/WhyNotMore.DD`, `Doc/Credits.DD` |
| Oracle, tongues, God Word, God Passage, God Song, God Doodle | Lists the F6 and F7 keys | `Doc/Features.DD`, `Doc/StandBy.DD`, `Doc/EdPullDown.DD` |
| God | Help topic and index entry | `Doc/God.DD`, `Doc/HelpIndex.DD` |
| Adam and Eve, Seth, Genesis 4:25 | Explains the task names | `Doc/Glossary.DD`, `Doc/GuideLines.DD` |
| Christ | Says dates count days from the birth of Christ | `Doc/Date.DD`, `Doc/TimeDate.DD` |
| Creationist | A question in the FAQ | `Doc/FAQ.DD` |
| God has PTSD | Reason for simple sound | `Doc/Snd.DD`, also in Charter and the Temple PC plan |
| “Randomly generate (by God :-)” | Code comments | Elephant, ZoneOut, TheDead and RawHide demos |
| Saint, Christian, bless | Words of the carol “Good King Wenceslas” | `Demo/Games/Wenceslas.HC` |
| “God is a god of love” | Words of a song | `Demo/Snd/OhGreat.HC` |
| “God said this was a dirge” | Song caption | `Apps/Psalmody/Examples/night.HC` |
| God said, hymns, Psalms, Bible links | Terry’s personal notes, menus and website code | `Demo/AcctExample` |
| GodWords, GodPassage | Linux scripts that do the same as F7 and Shift+F7 | `Linux` folder |

## Racist and offensive content

The worst items are one game and Terry’s essay, HSNotes.DD. None of this is needed by the system. Nothing similar was found in the lab’s own code.

### Racist or bigoted

| What it is | Where | What it affects |
| --- | --- | --- |
| A misspelled racial slur used as a picture name, `CIA_neeger_imgs`. It is the same soldier as the friendly one, recolored from cyan to brown, and it flashes in the game | `Apps/Titanium/Titanium.HC`, lines 94 and 314; the `CIA` flag at lines 29, 313, 586 and 588 | Shown in the game. Rename or remove; nothing else uses it |
| Says slavery was just and that Hollywood made it look worse than it was | `Adam/God/HSNotes.DD` | Essay text only |
| A flippant “answer from God” about the Holocaust and Jews, and a line calling early Jews primitive | `Adam/God/HSNotes.DD` | Essay text only |
| Remarks on Mexicans, Arabs, “Indian slaves”, Africans, Palestinians and immigration, and a claim that Jesus was a racist | `Adam/God/HSNotes.DD` | Essay text only |
| “Homo” used as an insult, several times | `Adam/God/HSNotes.DD`; “homos” in `Demo/AcctExample/TOS/TOSPolicies.DD`, line 157 | Text only |
| A joke that compares critics to “the black woman who sued for a trillion dollars” | `Doc/Strategy.DD`, line 7 | Help text only |
| A web address naming a video “SpaghettiJew”, and one request for an image with a racial slur in its name | Visitor logs in `Demo/WebLogDemo` | Sample data for a log demo |

### Insensitive or dated

| What it is | Where | What it affects |
| --- | --- | --- |
| Says Japan, China and Korea must give up their writing systems | `Doc/Demands.DD`, line 41 | Help text only |
| Blames the CIA for technical problems, including “wicked CIA” and “CIA monkery” | `Doc/Demands.DD`, `Doc/WhyNotMore.DD`, `Demo/ToHtmlToTXTDemo/DemoInPage.DD` | Text only |
| Jokes about PTSD and wounded soldiers | `Doc/Snd.DD`, `Doc/Charter.DD`, `Doc/StdTempleOSPC.DD` | Help text only |
| Remarks on Sandy Hook, Katrina, women’s dress and adultery | `Adam/God/HSNotes.DD` | Essay text only |
| Master and slave, the older computing terms for processor cores and disk drives | `Adam/AMathODE.HC` (`slave_tasks`), `Kernel/KernelA.HH`, `Adam/ABlkDev/Mount.HC`, `Misc/OSInstall.HC`, five help files | Technical names. Not aimed at anyone, but many projects now use main and worker |
| ~~An old dictionary and word list that include slurs as entries~~ Done 2 January 2027: ten words and meanings of our own | `Adam/AutoComplete/Words.TXT` | Old versions still have them in the repository history |
| Words such as heathen, savage, slaves and harlotries | `Adam/God/Vocab.DD` | Can appear at random with F7 |

### Decision to make

Deleting HSNotes.DD removes most of this in one step. The help links and pop-ups that point to it would need to go too. The Titanium game needs its own fix, or could be removed.

## In the lab’s own code

The lab adds no religious features, but its code uses the original names and would have to change with them.

| Term | What it does | Where |
| --- | --- | --- |
| TempleOS | Desktop titles, About box, boot log, UEFI menu, SSH greeting and prompt | `desktop`, `settings`, `tools/uefi`, `ssh` |
| Temple picture | Icon in the About box | `src/System/Settings/Basics.HC` |
| “Temple Tools” and an “Open Psalmody” button | Desktop labels | `src/System/Desktop/Classic.HC` |
| `adam_task`, `Adam()`, `AdamLog`, `AdamErr` | Keeps drivers, network and SSH loaded | `drivers`, `network`, `ssh`, `desktop` |
| RedSea | Mounts RedSea disks on NVMe and USB | `src/System/Kernel/BlkDev/DskNVMe.HC`, `src/System/Kernel/BlkDev/DskUsb.HC` |
| `test.temple`, TempleNet, TempleDrivers, TempleHP, TempleStorage, TempleUSB | Test network and virtual machine names | `tools`, `network`, `src/System/Help/Network.DD` |

## Decisions

### Decided

These replace what REBRAND.md says where the two differ. REBRAND.md points here for them.

| Original | Decision |
| --- | --- |
| TempleOS | CalicOS |
| Adam | init |
| Seth | kworker |
| RedSea | CalicoFS. The disk format, the `0x88` partition number and the `TempleOS RedSea` disc label stay, so old disks and discs still read |
| HolyC | Calico C, since 28 December 2026 |
| Psalmody | Music Editor on screen, `MusicEditor` in code |
| God and Holy Spirit features, including the F6 and F7 keys | Remove |
| HSNotes.DD | Remove |
| Vocab.DD | Remove |
| Bible.TXT and all Bible links | Remove |
| Terry’s essays in the help: Charter, Demands, the Temple PC plan (StdCalicOSPC), Strategy, WhyNotMore, BlkChain, Reliability, CutCorners, NewASCII | Removed on 31 December 2026. The rows above that name them describe TempleOS 5.03, not CalicOS |
| `Demo/AcctExample`, Terry’s personal account (now `Programs/Examples/AcctExample`) | Removed on 1 January 2027, with its links |
| `DemoInPage.DD`, the page of the conversion demo | Replaced on 1 January 2027 by a neutral sample page |
| Credits.DD | Rewritten on 31 December 2026 as a short list of sources, without opinions |
| Terry’s address, phone number, e-mail address and photo | Removed on 31 December 2026. His name and the credit for TempleOS stay |

### Still open

- The Titanium game, the old dictionary and the master and slave terms.
