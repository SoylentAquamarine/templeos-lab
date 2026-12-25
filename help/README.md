# Help pages

Inside TempleOS: the Help icon in Settings, or `Guide;`. One page: `Guide("Network");`.

| File | Page |
|---|---|
| `Start.DD` | What is new, and links to the rest |
| `Settings.DD` | The Settings folder |
| `Network.DD` | Turning it on, commands, solving problems |
| `Sound.DD` | Volume, and sound in your own programs |
| `Drivers.DD` | For programmers: supporting a new device |
| `MakeHelp.HC` | Loads the pages and adds the icon. Explains how to add a page |

Every new part gets a page here.

TempleOS's own index also lists our functions, with the first comment of each: `Who("+p",,"Network");`. So the first line inside every public function should be a comment that makes sense alone.

F1 still opens Terry's page. We don't change his files.

Tested on 25 December 2026: every page opens, the Help icon opens the first page, a link opens the next, and the index lists our network functions. The other links were not all tried.
