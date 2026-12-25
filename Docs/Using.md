# Using the app

Menu names here are the Mac's. On the iPhone and iPad most of them are in the
*Machine* menu, and on the Apple TV in the menu you open with the Back button
(see [Devices.md](Devices.md)).

## Starting

| To | Do |
|---|---|
| boot a disk | ⌘O, drop a disk image on the screen, or `open -a Apple2 disk.dsk` |
| start BASIC | start with no disk, or ⌘B (*Start BASIC*: a power cycle without booting; the disks stay in) |
| restart | ⌘R (a power cycle) |
| Ctrl-RESET | ⇧⌘R |
| pick a machine | Machine ▸ *Model*: ][, ][+, //e or enhanced //e |

## Floppy disks

- **Second drive:** ⌥⌘O, or *Insert Disk…* in the *Drive 2* menu (in the
  toolbar, or File ▸ *Drive 2*).
- **Writing:** every disk goes in write-protected, so DOS says
  `WRITE PROTECTED`. Uncheck *Write Protected* in the drive's menu and what is
  written goes into the file you opened when the drive stops. An open lock
  shows in the status bar. A file that can't be written stays protected.
- **Keeping a copy:** *Save Image As…* in the drive's menu saves the disk with
  what was written to it. The drive stays on the original file.
- **New disk:** *Insert Blank Disk* gives an empty, unformatted 140K disk.
  `INIT` it with DOS 3.3 or format it with the ProDOS Filer, then *Save Image
  As…* to keep it.
- **Fast Disk** (on by default) runs as fast as possible while a drive spins,
  so DOS boots in under a second.

## Hard disks

Plug the *Hard Disk Controller* into slot 7 first (see *Cards*). Then, in
File ▸ *Hard Disk 1* / *Hard Disk 2*:

- *Attach Image…* a `.hdv`, `.po` or `.2mg`. It is written in place.
- *Attach and Boot…* (disk 1 only). Hard disk 1 boots before the floppy.
- *New Blank Image* ▸ 32 MB / 16 MB / 5 MB / 800 KB makes an unformatted
  `.hdv`; format it in ProDOS. On the iPhone and iPad it goes into the app's
  folder.
- *Write Protected* and *Save Image As…* work as for floppies.

ProDOS sees both disks as slot 7, drives 1 and 2.

## Binaries

Load and run binaries from the [shell](Shell.md) at the `]` prompt: `cd` to
the folder, then `BLOAD HELLO` or `BRUN HELLO`.

## Cards

Machine ▸ *Peripherals* has a picker for each slot. Choose which card goes
where:

| Card | Slot |
|---|---|
| Language Card | 0 (built into the //e) |
| Mouse Card | 4 |
| ThunderClock Plus | any, usually 5 (ProDOS dates files with it) |
| Disk II | any, usually 6 |
| Hard Disk Controller | 7 |
| Mockingboard (up to two), Phasor | any |

Also in the menu: the //e's *Extended 80-Column Card* (128K) and the
*No-Slot Clock*. The No-Slot Clock needs a driver on the disk, such as
`NS.CLOCK.SYSTEM` from [a2stuff/prodos-drivers](https://github.com/a2stuff/prodos-drivers).

Your choice is kept for the next launch. Programs look for cards when they
start, so restart after a change. Removing the Disk II ejects its disks, and
removing the hard disk controller detaches its images.

## Keyboard and clipboard

| To | Do |
|---|---|
| type a program in | copy it, then ⌘V (*Paste as Keys*) |
| copy the screen as text | ⌘C (*Copy Screen Text*) |
| caps lock | Machine ▸ Keyboard ▸ *Caps Lock* |
| the shell at `]` | Machine ▸ Keyboard ▸ *Shell at ] Prompt* ([Shell.md](Shell.md)) |

## Joystick

Machine ▸ *Joystick* (on by default) plugs in a joystick. A game controller
works as one: the left stick or d-pad moves it, A/X is button 0 and B/Y is
button 1. With it off, nothing is plugged in: some games then use the keys.

*Joystick* springs back to the middle when you let go. *Paddles* stay where
you leave them, and the stick moves them; for games made for paddles, such as
Galaxian. In *Paddles* you can set, kept for the next launch:

- *Speed*: how fast they move with the stick all the way over. Galaxian's ship
  keeps up with 20 (the default); games where you cross the screen quickly,
  such as Breakout, need more.
- *Acceleration*: how soon that speed comes as you push the stick. High: fast
  early; 50%: evenly; low: slow until near the end.
- *Ramp-Up*: the time to get up to speed, off by default. For a d-pad or the
  Siri Remote, which are always all the way over.
- *Range*: how far they go, in percent, the same to both sides of the middle.
  At 49% (the default) Galaxian's ship turns back at once at the screen's
  right edge; 100% is all the way, 0 to 255.

On the iPad they are in the Machine sheet (…), not the ⌘ menu.

## Display

- *Color*, *Filled* or *Mono*, in the toolbar or the Machine menu.
- Screen size: ⌘1, ⌘2, ⌘4, or *1× 2× 4× Any* in the toolbar. A fixed size
  keeps the screen sharp; resizing the window by hand switches to *Any*.

Both are kept for the next launch.

## Sound

Machine ▸ *Sound* has the volume and *Enable Sound*.

*System Bell* (on by default) plays a soft chime in place of the Apple's harsh
beep (Ctrl-G and error beeps). Turn it off for the real thing.

## Debugging

- ⌘P pauses; *Step* in the toolbar runs one instruction.
- ⌘I (*Show Info*) opens a panel beside the screen with the registers and the
  soft switches, live. Click a segment to flip a switch: text/graphics,
  page 1/2, lo-res/hi-res, //e memory, language card.
- Machine ▸ *Reset (Monitor)* (Mac) breaks into the monitor's `*` prompt,
  whatever the program did to the reset vector. The PC where it stopped is
  kept, so `L` lists from there and `G` carries on (with luck: the stack,
  registers and graphics mode are not restored).
- *Save Memory Dump…* writes `memory.bin` (64K) and `memory.bin.lc` (the
  language card), for Apple2Kit's `Data/dis6502.py`.
