# Apple2

Multiplatform app for trying out Apple ][ / ][+ / //e / enhanced //e disk images and binaries, on the
[Apple2Kit](https://github.com/mdaskalov/Apple2Kit) package. The emulator, its
docs and the tools (headless runner, `dsk.py`, disassembler) are all in the
package; this app is the window around it:.

Open `Apple2.xcodeproj` and run.

| Do | How |
|---|---|
| boot a disk | ⌘O, drop a disk image on the screen, or `open -a Apple2 disk.dsk` |
| load a binary | ⌘L (*Load Binary…*): an address in hex, or empty for the `#06XXXX` in its name (`dsk.py extract` writes it) or $0800; an AppleSingle file (what cc65 writes) at its aux type; *Run it* jumps to it as `BRUN` does |
| BASIC | start with no disk, or ⌘B (*Start BASIC*: power cycle without booting, the disks stay) |
| second drive | ⌥⌘O, or *Insert Disk…* in the *Drive 2* menu (toolbar, or File ▸ *Drive 2*: the same menu) |
| new disk | *Insert Blank Disk* in a drive's menu: a blank 140K disk, never formatted (booted, the drive turns, finding nothing), writable: `INIT` it with DOS 3.3 or format it with the ProDOS Filer; *Save Image As…* keeps it |
| cards | Machine ▸ *Peripherals*: a switch for each card, each in its own slot – *Language Card* (0; the //e's is built in), *Mouse Card* (4), *ThunderClock Plus* (5, with its ROM: ProDOS dates files, the year from its own table), *Disk II* (6), *Hard Disk Controller* (7); then *No-Slot Clock* (under the ROM; needs a driver such as `NS.CLOCK.SYSTEM` on the disk: https://github.com/a2stuff/prodos-drivers); kept for the next launch. Programs look for cards as they start: restart after a change. Pulling the *Disk II* ejects its disks and pulling the *Hard Disk Controller* detaches its images (unsaved changes to a disk without a file are lost, as with *Eject*); while a card is out its drives' entries are greyed out – File ▸ *Drive n* / *Hard Disk n* and the toolbar's drive menus on the Mac, the drives in the Machine menu on the iPhone and iPad and in the menu on the Apple TV |
| hard disks | File ▸ *Hard Disk 1* / *Hard Disk 2* (with the controller plugged in): *Attach Image…* a `.hdv`/`.po`/`.2mg` (*Attach and Boot…* for disk 1, which boots before the floppy), written in place; *New Blank Image* (only with the controller in) ▸ 32 MB / 16 MB / 5 MB / 800 KB makes an unformatted `.hdv` where you say and attaches it (format it in ProDOS); *Write Protected*; *Save Image As…* a copy. ProDOS sees both: slot 7, drives 1 and 2. On the iPhone and iPad: the Machine menu; a blank image goes into the app's folder |
| Ctrl‑RESET | ⇧⌘R. ⌘R is a power cycle (*Restart*) |
| RESET into the monitor | Machine ▸ *Reset (Monitor)* (Mac): RESET, then the monitor's `*` in 40‑column text, whatever the program set the reset vector to; the PC it stopped at is kept, so `L` lists there and `G` goes on there – with luck (the stack, registers and graphics mode are not restored; `L` moves the PC on) |
| type a program | copy it, ⌘V (*Paste as Keys*) |
| screen to text | ⌘C (*Copy Screen Text*) |
| write to a disk | every disk goes in write‑protected (DOS says `WRITE PROTECTED`); uncheck *Write Protected* in the drive's menu (toolbar or File ▸ *Drive n*) and what is written goes into the file you opened, as the drive stops; an open lock in the status bar. A file that can't be written stays protected |
| keep a copy | *Save Image As…* in the drive's menu (the disk with what was written to it; the drive stays on the file it came from) |
| look at memory | *Save Memory Dump…* → `memory.bin` (64K) + `memory.bin.lc` (language card), then `Data/dis6502.py` in Apple2Kit |
| debug | ⌘P pause, *Step* (toolbar) one instruction; ⌘I (Machine ▸ *Show Info*) opens a panel right of the screen with the registers and the soft switches, live (on the Mac the window is fitted to it: as high as the panel, at 1×–4× the screen keeps its size): pick a segment to throw a switch (text/graphics, page 1/2, lo/hi-res, //e memory, language card) |
| display | *Color*, *Filled*, *Mono* (toolbar, Machine menu); kept for the next launch |
| screen size | ⌘1 / ⌘2 / ⌘4, or *1× 2× 4× Any* in the toolbar |

*Fast Disk* (on by default) runs as fast as possible while a drive
spins, so a DOS boot takes under a second.

*System Bell* (Machine ▸ Sound, on by default) plays a soft chime at the
app's volume in place of the Apple's harsh beep (a hook at the monitor's
BELL1, $FBDD: Ctrl-G, error beeps, `Shared/SystemBell.swift`). Off, the
speaker beeps as the real machine's does. The shell's own beep (Tab with
nothing to add) is the Mac's alert sound; the iPhone, iPad and Apple TV
have none.

## The shell at the ] prompt

At Applesoft's ] prompt a few commands work on the host's files (Machine ▸
Keyboard ▸ *Shell at ] Prompt*, on by default; on the Apple TV in the
menu). They are built in, the same on the Mac, iPhone, iPad and Apple TV:
no host program runs.

```
]CD ~/GAMES
]LS
 D 000 MYGAME
 V 000 MYDISK.DSK
 A 004 DEMO
 B 012 SPRITES
]RUN DEMO
]BRUN SPRITES
```

With no DOS in, Applesoft gets the first claim on each line. A numbered
line, a line that starts with a statement (`PRINT`, `?`, `HOME`, `&`…), an
implicit assignment (`A=1`, `CD=1`, `A$(2)="X"`) and an empty line are its
own. The rest goes to the shell; a line that isn't one of its commands gets
Applesoft's `?SYNTAX ERROR` as ever.

| Line | What it does |
|---|---|
| `ls [-al] [path]` | the folder's files as DOS 3.3's CATALOG lists a disk: `*` if locked (read-only), the type, the size in sectors (what DOS would take for it), the name; folders (`D`) and the disk images `mount` reads (`V`) first, then `.bas` (`A`), `.bin` (`B`), `.txt` (`T`), CiderPress's `NAME#TTAAAA` (by its type) and AppleSingle files, as cc65 writes a program (by their ProDOS type; with the real name inside, else the file's name without `.as`); other files are left out. It waits for a key when the screen is full, as CATALOG does. `*`, `?` and `[…]` in the last name: the files that match, in any case. `-a`: `.`, `..` and hidden files too; `-l`: each file's address (aux type), length and an AppleSingle file's creation date (`A$2000 L$0123 12-DEC-26 10:30`), on its line in 80 columns, on a line under it in 40. Options as Unix takes them: `-a -l`, `-al`, `-la` |
| `cd [path]` | the folder the commands work in (alone or `~`: the home folder, `/` on the iPhone, iPad and Apple TV; `-`: the one before); kept for the next launch |
| `pwd` | which folder that is |
| `LOAD name` | an Applesoft program in place of the one there: text (each numbered line read and tokenized by Applesoft's own LINGET and PARSE, in order of the numbers: a later line replaces one with its number, a number alone takes it out, lines without a number are left out; in capitals on the ][+ and with caps lock, else outside quotes) or tokenized (`dsk.py extract`'s); linked at TXTTAB, then `CLEAR`. An error (`?SYNTAX ERROR` for a number over 63999, `?OUT OF MEMORY ERROR`) stops it, with the line. The name as typed, else with `.bas` or `.as`, else with a CiderPress `#TTXXXX` tag, else an AppleSingle file's real name (its data fork read). Only an Applesoft program (`.bas`, or type A): anything else is `file type mismatch` |
| `RUN name` | `LOAD`, then `RUN` (a `RUN` with a line number, or none, is Applesoft's) |
| `SAVE name` | the program as text, a line each as `LIST` spells it (`name.bas` if the name has no extension), in place of a file of that name in any case; a locked one is left alone |
| `BLOAD name[,A$addr]` | a binary at `,A$2000` (hex) or `,A8192`, else at the `XXXX` of a `#TTXXXX` in its name, else at $0800. `BLOAD game` finds `GAME#060800.bin`. An AppleSingle file (cc65's `cl65 -t apple2 hello.c` writes `hello`) loads its data fork at its aux type; it is found by its real name too, as `ls` lists it. An Applesoft program is `file type mismatch` (`BRUN` too). The address and length go where DOS 3.3's own BLOAD leaves them, with DOS 3.3 or none: A at $AA72–$AA73 (`PEEK(43634)+256*PEEK(43635)`), L at $AA60–$AA61 (`PEEK(43616)+256*PEEK(43617)`). With ProDOS in, in BASIC.SYSTEM's A and L parameters: A at $BE58–$BE59 (`PEEK(48728)+256*PEEK(48729)`), L at $BE5F–$BE60 (`PEEK(48735)+256*PEEK(48736)`) |
| `BRUN name[,A$addr]` | the same, then called: its RTS comes back to ] |
| `BSAVE name,A$addr,L$len` | `len` bytes of memory from `addr` (each `$hex` or decimal, as DOS 3.3 takes them) to `NAME#06XXXX.bin`, `XXXX` the address: `BSAVE PIC,A$2000,L$2000` writes `PIC#062000.bin`. In place of the binary `name` stands for in that folder (`BLOAD`'s way, so one saved at another address goes); a locked one is left alone |
| `mount image` | the extension may be left out (`mount GAMES` finds `GAMES.dsk`); a DOS 3.3 or ProDOS disk's files copied out to `/Volumes/Apple2/NAME` (below); prints the folder. The image mounted already: its folder as it is |
| `mount` (alone) | the disks mounted, their folders and images |
| `umount [-a] name` | the folder deleted (by its name, its path or the image's path; `umount -a`: all): what was changed in it is lost, the image isn't written. The shell in it goes to the image's folder |

Paths are as Unix has them (`/`, `..`, `.`, `~`), from the shell's root:
the Mac's `/`; on the iPhone and iPad the app's folder (*On My iPhone ▸
Apple2* in the Files app); on the Apple TV its caches (`/Disks`: the
images sent to it). A name that isn't there as typed is found in any case,
since the ][+ types capitals. Spaces in a name: quotes, or `\ `. What the
shell prints is in capitals on the ][+.

### With DOS 3.3 or ProDOS

DOS 3.3 and ProDOS's BASIC.SYSTEM see every line typed at ] too. While one
of them is in, the shell takes `ls`, `cd`, `pwd`, `mount` and `umount`, and
`LOAD`, `RUN`, `BLOAD`, `BRUN` and `SAVE` only with a host path: one that
starts with `./`, `../` or `/`. With ProDOS, `/NAME/…` is the host's only if
`NAME` is a folder at the shell's root (`/Volumes/…`, `/Users/…`); otherwise
it is a ProDOS volume. Every other line is theirs:

```
]CATALOG
]cd ~/Games
]BRUN ./SPRITES
]LOAD HELLO
```

(`LOAD HELLO` is DOS's, from the disk.) BASIC.SYSTEM takes its commands in
its input hook as the Return comes, and DOS as the Return is printed: both
before Applesoft's $D444. So with one of them in, the shell holds Return
back and types Ctrl-X in its place. A hook at $FD78 (GETLN just after
RDCHAR, the same in the three ROMs) reads the line there. The shell's line
is emptied and ended, which DOS and BASIC.SYSTEM let by, and put back at
$D444 for the shell; any other line gets its Return. DOS is in when KSW or
CSW point out of the ROM, or $3D0 and $3D3 hold JMPs into RAM; it is ProDOS
when $BF00 and $BF03 hold JMPs too.

### Keys at ]

While the Apple waits for a line at ] (a program's `INPUT` and a game get
the keys as ever):

- **↑ ↓**: the lines typed at ] (Applesoft's, DOS's and ProDOS's too; the
  last 500, a line the same as the one before once). ↓ past the newest gives
  back the line being typed. A new launch starts without them; the iPhone,
  iPad and Apple TV keep them when the system ended the app in the
  background. After esc (the Apple's escape mode) the arrows are the Apple's.
- **Ctrl-A**, **Ctrl-E**: to the line's start or end (the Apple's ← and →:
  → takes the rest of the line from the screen). **Ctrl-C** cancels the line.
- **Tab** completes the first of these that fits:
  1. The file name of a DOS or BASIC.SYSTEM command (`LOAD HE`,
     `BRUN /GAMES/CH`, ProDOS's `-PRO`), from the disk as it is in the drive
     (with what was written to it; `.nib` and `.woz` too). DOS 3.3: the
     drive it used last. ProDOS: a name alone in the prefix (with none set,
     as after startup, in the volume in BASIC.SYSTEM's drive, as `PREFIX`
     shows it), `/VOLUME/…` on whichever drive or hard disk holds that
     volume, `/` alone the volumes' names. Only before a comma, and not for
     commands without a name (`MON`, `MAXFILES`, `PR#`, `FRE`…, DOS 3.3's
     `CATALOG`).
  2. A keyword: the line's first word as a command (DOS 3.3's own, read
     from its table in memory, so a patched DOS's extra commands too;
     BASIC.SYSTEM's; the shell's) or an Applesoft statement; after a line
     number, `:` or `THEN` a statement; elsewhere any Applesoft keyword.
  3. On a line that is the shell's: the last word as a host file or folder
     name, in the shell's folder or the path typed, in any case (hidden
     files only for a name typed with a `.`; after an open quote,
     `LOAD "MY PRO`, the rest of the line).

  What Tab adds is in capitals. A single match gets a space (not after
  `TAB(` and `SPC(`), a folder a `/`, a quoted name its closing quote, a
  host name's spaces `\ `. With nothing to add and more than one match,
  they are listed below the line in columns (at most 20 rows, then
  `... and N more`), and the line comes back on a new ]. No match: a beep.

How: `BasicPrompt.readsLine` checks for the prompt character `]` and, on
the stack, GETLN's return to INLIN ($D532) and INLIN's to RESTART ($D443).
The line is the one GETLN has: observers at $FD6A (a new line) and $FD84
(each key as GETLN stores it) keep its length and what is on the screen
(`KeyMirror`), whatever typed the keys, a key held down and repeating on
the //e included. A line key waits until the Apple has read the keys typed
before it (Apple2Kit's `hasUnreadKeys`), and keys typed while the shell
types go in after its text. The list of matches goes through `printAside`:
the app ends the line, the hook at $D444 prints the text through COUT,
empties the line and lets RESTART go on to the next ], and the line is
typed again. ProDOS's prefix comes from its MLI (GET_PREFIX, called with
`machine.call` from a few bytes at $300, which are put back after, as are
the registers, the stack and the clock); a call that reads a disk can't be
made that way, since the drive would see the clock go back.

### Disks without DOS

The shell needs no DOS, but the drives are there all the same: a disk can
be inserted while at the shell's ] (File ▸ Drive 1 / Drive 2 ▸ *Insert
Disk…*, or the drive's button in the toolbar – not *Open and Boot…* or a drop
on the window, which boot it), and a program that reads the disk itself, not through
DOS (its own RWTS, or the Disk II's soft switches directly), finds it in the
drive. So a game made of a binary and its own disk access runs from the
shell:

```
]cd ~/Games/MyGame
]BRUN game#060800.bin
```

with the game's data disk in drive 1 – handy when porting such a game: the
binary built and loaded from the Mac, the disk read as on the real machine.
The Disk II card stays live while the shell runs a command too (the CPU
only waits at $D459).

### Mounted disks

```
]mount MYDISK.DSK
/Volumes/Apple2/MYDISK
]cd /Volumes/Apple2/MYDISK
]ls
]RUN CIRCLE
]umount mydisk
```

`mount` reads a 140K floppy (`.dsk`/`.do`/`.po`, either sector order, as
`dsk.py` tells them apart) or a ProDOS hard disk (`.hdv`/`.po`/`.2mg`)
and writes its files to a folder named after the ProDOS volume, or the
image's file name for DOS 3.3 (`NAME 2` when taken). The shell's
commands, the Finder and the Files app see them as any files. Not yet:
nibble images (`.nib`, `.woz`), writing back to the image, and running
ProDOS `SYS` files (they need ProDOS in memory).

| On the disk | File |
|---|---|
| A, BAS | `NAME.bas`, the program as text (`LIST`'s spacing): `LOAD`/`RUN name` |
| T, TXT | `NAME.txt`, an AppleSingle file (the text without the high bit); a name with an extension already as it is (`CLOCK.S.txt`) |
| ProDOS directory | a folder with its files |
| anything else (B, I, S, R, SYS…) | `NAME.bin`, an AppleSingle file: `BRUN name` for a B |

Every file but a `.bas` is AppleSingle (Apple2Kit's `AppleSingle.bytes`):
the real name, the ProDOS type and aux type (a B file's load address;
DOS 3.3's types as ProDOS has them: I $FA, S $F2, R $FE), the access and
ProDOS's dates in it, the bytes as the disk has them in its data fork
(DOS 3.3's without the address and length in front). `ls` shows the type
and, with `-l`, the address, length and date from it.

A locked file (DOS 3.3) or one ProDOS's access byte keeps from writing is
read-only; ProDOS's files have their creation and modification dates. Control
characters in DOS 3.3 names are left out (a name of nothing else: `UNTITLED`).
Two files with one name on the Mac (`HELLO.BAS` and the program `HELLO`,
or DOS 3.3's `Hello` and `HELLO`: the volume ignores case): a name as it
is on the disk has it, the one the shell made gets a number before the
extension (`HELLO 2.bas`, `PROG 2.bin`).

On the Mac `/Volumes/Apple2` is a disk image of the app's own
(`ShellVolumes`): a sparse bundle in
`~/Library/Caches/com.mdaskalov.Apple2`, made and attached at the first
`mount` (no root needed: `diskutil image`), growing with what is in it,
ejected and deleted at the last `umount` and when the app quits. One left
behind by a killed app is ejected and deleted at the next launch (found
with `hdiutil info`). Ejected in the Finder, it is forgotten (and deleted):
nothing shows as mounted any more, and a shell in it goes to the home
folder; a disk's folder deleted there is unmounted. A RAM disk was tried:
it takes its whole size in memory as it is attached. On the iPhone, iPad
and Apple TV it is a folder, `Volumes/Apple2` in the shell's root, deleted
at the last `umount` and at the next launch.

How it works (`Shared/Shell`): `BasicPrompt` hooks the same places in the
][+, //e and enhanced //e ROMs. $D444 is just after INLIN has read the
line: the line as typed. $D459 is just after PARSE has tokenized an
unnumbered line, before it runs. A line the shell takes is emptied. The CPU
then waits at $D459, printing the output through COUT (scrolling, 80
columns and INVERSE as the ROM does them), and runs the empty line when the
command is done (or `CLEAR`/`RUN` after a program went in). A program goes
in while the CPU waits there: NEW (SCRTCH), each line through CHRGET,
LINGET and PARSE with `machine.call`, the output sent to an RTS (CSW at
IORTS), an error caught at ERROR. The registers, the stack and the clock
are put back after, so it takes no emulated time, and a few milliseconds
for 400 lines. `AppleShell` runs the commands, outside the CPU's hook;
`Shell` has the keys at ] (Apple2Kit's `Apple2.keyFilter`); `ShellLine` the
history and the keyword and host-file completion, `GuestFiles` the disk's
names, `ShellCatalog` the `ls` listing, `ShellVolumes` `mount`.

**Symbols** (Apple2Kit's `AppleROM`): the monitor's and Applesoft's places
the app's natives use, a `SharedSymbolMap` (Apple2Kit's Docs/Natives.md):
zero page (`csw`, `txttab`, `vartab`…) through `cpu.withRAM(AppleROM.map)`,
the routines hooked or called with their code's fingerprints (the same in
the three ROMs, PARSE's apart in the enhanced //e's). System Bell and the
shell check them before Swift stands in for the ROM or runs it. Check them
with `routine.matches(in: machine)`, not `matches(cpu.mem)`: with the
language card's RAM write-enabled (the ][+ after a RESET, and the //e's
too) $D000-$FFFF read the ROM, but `cpu.mem` holds the card's RAM there,
so `cpu.mem` matches nothing. For the same reason, read ROM tables with
`peek`.

The Mac app isn't sandboxed: the shell works on files anywhere from `/`,
and `mount` runs `diskutil`.

**Leaving and coming back.** iOS and tvOS end an app in the background
when they need the memory. The iPhone, iPad and Apple TV apps save the
machine as they go to the background – memory, CPU, switches, the disks
in the drives with what was written to them (Apple2Kit's `savedState()`)
– and the next launch runs on from there (`Shared/SavedModel.swift`,
`saveState`). The file is `Library/Caches/SavedState.plist`, read once at
launch and deleted; one that can't be restored (from another version of
Apple2Kit's format) is dropped and the machine starts afresh. The Mac app
starts afresh at every launch.

## Disks on the Apple TV

The Apple TV has no Files app, so disk images are sent to it over the local
network. On the Apple TV, open the menu (Back button) and choose *Images…*;
it lists the images there, and while it is open, the Apple TV advertises itself with
Bonjour (`_apple2emu._tcp`). On the Mac, iPhone or iPad, choose *Send Image
to tvOS* in a drive's menu: the app looks for an Apple TV receiving (5
seconds; the first one found) and sends the image, with what was written
to it. Both must be on the same network; the Mac, iPhone and iPad ask once
for permission to use the local network.

The protocol is one TCP connection per file, no more (`Shared/TVTransfer.swift`):
`"A2E1"`, the name's length (UInt16, big endian) and UTF-8 bytes, the
data's length (UInt32) and bytes; the Apple TV answers one byte, 0 if it
kept the file, else 1 (a disk image Apple2Kit can't read, no name, too big),
and closes. To send a file by hand (`$PORT` from `dns-sd -L Name _apple2emu._tcp`):

```sh
python3 -c "import socket,struct,sys; n=sys.argv[1].split('/')[-1].encode(); d=open(sys.argv[1],'rb').read(); s=socket.create_connection((sys.argv[2],int(sys.argv[3]))); s.sendall(b'A2E1'+struct.pack('>H',len(n))+n+struct.pack('>I',len(d))+d); print(s.recv(1))" disk.dsk apple-tv.local $PORT
```

On the Apple TV the files are kept in `Library/Caches/Disks` (where tvOS
lets an app keep files across launches) and their names in the user
defaults (`ReceivedImages`); the same name sent again replaces the file.
tvOS may delete cached files when it runs short of space: such an image
is listed as *missing*, one that can't be read as *invalid*. Select one to
remove it, or use *Remove Missing and Invalid* on the *Images*
screen; a long press removes any image. A disk goes in write‑protected;
with *Write Protected* off in the drive's menu, what is written goes into
its image here. *Save Image* in a drive's menu saves a copy of the disk
there as `NAME-saved.dsk` (`Apple2TV/ImageLibrary.swift`,
`ImageReceiver.swift`).

No iCloud: the apps need no paid developer account. The Mac app allows
outgoing connections (`ENABLE_OUTGOING_NETWORK_CONNECTIONS`); the Info.plists list the Bonjour
service (`NSBonjourServices`) and say why the local network is used
(`NSLocalNetworkUsageDescription`).

**iPhone and iPad.** The iOS app is its own target, `Apple2Touch`
(same bundle identifier as the Mac app, `$(APP_BUNDLE_ID)`; the Apple TV
app is `$(APP_BUNDLE_ID)TV`). Its Info.plist sets
`UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`, so the app's
`Documents` shows up in the Files app under *On My iPhone/iPad ▸ Apple2*,
and in the Finder's Files tab with the device connected
(`Apple2Touch/DocumentsFolder.swift`).
Everything sits in it flat, since the Finder can't open folders there:
disk images, binaries, a `Read Me.txt`, and ROMs. The file dialogs start
there. A ROM in it replaces the bundled one of the same name (`apple2.rom`,
`apple2plus.rom`, `apple2e.rom`, `apple2ee.rom`, `disk2.rom`, `ThunderClockPlus.rom`) if it has the
right size; ROMs are read at launch. The file dialogs still open files from
iCloud Drive or any other provider in the Files app.

## The code

One folder per app, so each has its own UI and none of the code needs
`#if os(...)`:

```
Apple2/               the Mac app (target Apple2)
  Apple2App.swift       one window, the menus, files sent to the app (open -a)
  ContentView.swift        Apple2View, toolbar, drop a disk to boot
  UI/Files.swift           the open/save panels (disks, binaries, memory) and the clipboard
  UI/ScreenScaler.swift    the screen's size; fitting the window to it
  UI/VolumeMenuItem.swift  the volume slider in Machine ▸ Sound
Apple2Touch/          the iPhone and iPad app (target Apple2Touch)
  Apple2TouchApp.swift  the scene, the iPad's ⌘ menu, files opened in the app
  ContentView.swift        Apple2View, navigation bar, drop a disk to boot
  MachineMenu.swift        the Machine menu and the sound popover
  Files.swift              SwiftUI file dialogs and the clipboard
  ScreenScaler.swift       the screen's size, given up when there's no room
  DocumentsFolder.swift    the app's folder in the Files app, its ROMs
Apple2TV/             the Apple TV app (target Apple2TV)
  MenuView.swift           the menu, the drives, the Images screen
  ImageLibrary.swift       the images received, kept in Library/Caches/Disks
  ImageReceiver.swift      the Bonjour listener
Shared/                  all three apps: saved settings, names, TVTransfer, the ROMs,
                         the shell at ] (Shell/)
SharedUI/                the Mac and iPhone/iPad apps: menu commands, drive menu,
                         status bar, message bar, volume slider, ScreenScale
```

**The screen's size.** `ScreenScale` is 1×, 2×, 4× (the Apple's 280 × 192
at 1, 2 or 4 points a dot) or Any; it goes to `Apple2View`'s `scale`.
`ScreenScaler` (owned by the app delegate, like the model) keeps it in the
user defaults and fits the window around the screen:

* A fixed scale fixes the screen's size however big the window is; it is
  centred on black and is the window's minimum, so the message bar grows
  the window. Any fits the screen in the window.
* Choosing a scale fits the window around the screen, the top left corner
  staying put; the window's extra size (toolbar, bars) is its frame minus
  the screen's area (`onGeometryChange`). The resize waits for the layout
  under way (`onChange(of: fits)` → `DispatchQueue.main.async`).
* Resizing the window (drag, zoom) makes it Any. Both post
  `willStartLiveResize`, and so does the scaler's own animated resize,
  which is skipped (`fitting`).
* A scale the display hasn't room for is greyed out in the View menu and
  left out of the toolbar's segmented control (rebuilt with `.id` when its
  segments change). Moving to a display without room makes it Any.
* The status bar drops the registers, then the mode, then the disks' names
  when narrow (`ViewThatFits`).
