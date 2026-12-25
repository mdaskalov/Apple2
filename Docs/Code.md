# The code

The emulator is the [Apple2Kit](https://github.com/mdaskalov/Apple2Kit)
package. This project is the app around it: windows, menus, files and the
shell.

## Folders

One folder per app, so each has its own UI and none of the code needs
`#if os(...)`:

```
Apple2/               the Mac app (target Apple2)
  Apple2App.swift       one window, the menus, files sent to the app (open -a)
  ContentView.swift        Apple2View, toolbar, drop a disk to boot
  UI/Files.swift           the open/save panels (disks, memory) and the clipboard
  UI/ScreenScaler.swift    the screen's size; fitting the window to it
  UI/SliderMenuItems.swift the sliders in Machine ▸ Sound and Joystick
Apple2Touch/          the iPhone and iPad app (target Apple2Touch)
  Apple2TouchApp.swift  the scene, the iPad's ⌘ menu, files opened in the app
  ContentView.swift        Apple2View, navigation bar, drop a disk to boot
  MachineMenu.swift        the Machine menu and the sound popover
  Files.swift              SwiftUI file dialogs and the clipboard
  ScreenScaler.swift       the screen's size, given up when there's no room
  DocumentsFolder.swift    the app's folder in the Files app, its ROMs
Apple2TV/             the Apple TV app (target Apple2TV)
  MenuView.swift           the menu, the drives, the Images screen
  MenuSlider.swift         a setting on a bar as a menu row (tvOS has no Slider)
  ImageLibrary.swift       the images received, kept in Library/Caches/Disks
  ImageReceiver.swift      the Bonjour listener
Shared/               all three apps: saved settings, PaddleControls, names, TVTransfer, the ROMs,
                      SystemBell, the shell at ] (Shell/)
SharedUI/             the Mac and iPhone/iPad apps: menu commands, drive menu,
                      status bar, message bar, volume slider, ScreenScale
```

**Targets.** The iOS app has the same bundle identifier as the Mac app,
`$(APP_BUNDLE_ID)`; the Apple TV app is `$(APP_BUNDLE_ID)TV`. The iOS
Info.plist sets `UIFileSharingEnabled` and
`LSSupportsOpeningDocumentsInPlace` for the Files app. The Mac app isn't
sandboxed, so the shell can work on files anywhere from `/` and `mount` can
run `diskutil`. It allows outgoing connections
(`ENABLE_OUTGOING_NETWORK_CONNECTIONS`); the Info.plists list the Bonjour
service (`NSBonjourServices`) and say why the local network is used
(`NSLocalNetworkUsageDescription`).

## The screen's size

`ScreenScale` is 1×, 2×, 4× (the Apple's 280 × 192 at 1, 2 or 4 points a
dot) or Any; it goes to `Apple2View`'s `scale`. `ScreenScaler` (owned by the
app delegate, like the model) keeps it in the user defaults and fits the
window around the screen:

* A fixed scale fixes the screen's size however big the window is; it is
  centred on black and is the window's minimum, so the message bar grows the
  window. Any fits the screen in the window.
* Choosing a scale fits the window around the screen, the top left corner
  staying put; the window's extra size (toolbar, bars) is its frame minus the
  screen's area (`onGeometryChange`). The resize waits for the layout under
  way (`onChange(of: fits)` → `DispatchQueue.main.async`).
* Resizing the window (drag, zoom) makes it Any. Both post
  `willStartLiveResize`, and so does the scaler's own animated resize, which
  is skipped (`fitting`).
* A scale the display hasn't room for is greyed out in the View menu and left
  out of the toolbar's segmented control (rebuilt with `.id` when its segments
  change). Moving to a display without room makes it Any.
* The status bar drops the registers, then the mode, then the disks' names
  when narrow (`ViewThatFits`).
* With the Info panel open (⌘I), the window is as high as the panel; at 1×–4×
  the screen keeps its size.

## System Bell

A hook at the monitor's BELL1, $FBDD (Ctrl-G, error beeps), plays a soft chime
at the app's volume in place of the speaker's beep
(`Shared/SystemBell.swift`). The shell's own beep (Tab with nothing to add)
is the Mac's alert sound; the iPhone, iPad and Apple TV have none.

## The shell

`Shared/Shell`. User guide: [Shell.md](Shell.md).

**Hooks.** `BasicPrompt` hooks the same places in the ][+, //e and enhanced
//e ROMs. $D444 is just after INLIN has read the line: the line as typed.
$D459 is just after PARSE has tokenized an unnumbered line, before it runs. A
line the shell takes is emptied. The CPU then waits at $D459, printing the
output through COUT (scrolling, 80 columns and INVERSE as the ROM does them),
and runs the empty line when the command is done (or `CLEAR`/`RUN` after a
program went in). The Disk II card stays live meanwhile.

**Loading a program.** A program goes in while the CPU waits there: NEW
(SCRTCH), each line through CHRGET, LINGET and PARSE with `machine.call`, the
output sent to an RTS (CSW at IORTS), an error caught at ERROR. The
registers, the stack and the clock are put back after, so it takes no
emulated time, and a few milliseconds for 400 lines. Text is typed in
capitals on the ][+ and with caps lock, else capitals outside quotes. The
program is linked at TXTTAB, then `CLEAR`.

**With DOS 3.3 or ProDOS.** BASIC.SYSTEM takes its commands in its input hook
as the Return comes, and DOS as the Return is printed: both before
Applesoft's $D444. So with one of them in, the shell holds Return back and
types Ctrl-X in its place. A hook at $FD78 (GETLN just after RDCHAR, the same
in the three ROMs) reads the line there. The shell's line is emptied and
ended, which DOS and BASIC.SYSTEM let by, and put back at $D444 for the
shell; any other line gets its Return. DOS is in when KSW or CSW point out of
the ROM, or $3D0 and $3D3 hold JMPs into RAM; it is ProDOS when $BF00 and
$BF03 hold JMPs too.

**Keys at `]`.** `BasicPrompt.readsLine` checks for the prompt character `]`
and, on the stack, GETLN's return to INLIN ($D532) and INLIN's to RESTART
($D443). The line is the one GETLN has: observers at $FD6A (a new line) and
$FD84 (each key as GETLN stores it) keep its length and what is on the screen
(`KeyMirror`), whatever typed the keys, a key held down and repeating on the
//e included. A line key waits until the Apple has read the keys typed before
it (Apple2Kit's `hasUnreadKeys`), and keys typed while the shell types go in
after its text. The list of matches goes through `printAside`: the app ends
the line, the hook at $D444 prints the text through COUT, empties the line
and lets RESTART go on to the next `]`, and the line is typed again.

**ProDOS file names for Tab.** From the disk as it is in the drive (with what
was written to it; `.nib` and `.woz` too). DOS 3.3: the drive it used last.
ProDOS: a name alone in the prefix (with none set, the volume in
BASIC.SYSTEM's drive), `/VOLUME/…` on whichever drive or hard disk holds that
volume, `/` alone the volumes' names. ProDOS's prefix comes from its MLI
(GET_PREFIX, called with `machine.call` from a few bytes at $300, which are
put back after, as are the registers, the stack and the clock); a call that
reads a disk can't be made that way, since the drive would see the clock go
back.

**Files.** `AppleShell` runs the commands, outside the CPU's hook; `Shell`
has the keys at `]` (Apple2Kit's `Apple2.keyFilter`); `ShellLine` the history
and the keyword and host-file completion; `GuestFiles` the disk's names;
`ShellCatalog` the `ls` listing; `ShellVolumes` `mount`.

**Mounting.** Apple2Kit's `AppleDisk` reads the image and
`AppleSingle.bytes` writes the files (DOS 3.3's types as ProDOS has them:
I $FA, S $F2, R $FE; B files without the address and length in front).
Control characters in DOS 3.3 names are left out (a name of nothing else:
`UNTITLED`). On the Mac, `ShellVolumes` makes the sparse bundle with
`diskutil image` (no root needed); one left behind by a killed app is found
with `hdiutil info` and deleted at the next launch. Ejected in the Finder, it
is forgotten, and a shell in it goes to the home folder. A RAM disk was tried:
it takes its whole size in memory as it is attached.

## Symbols

Apple2Kit's `AppleROM` names the monitor's and Applesoft's places the app's
natives use, as a `SharedSymbolMap` (Apple2Kit's Docs/Natives.md): zero page
(`csw`, `txttab`, `vartab`…) through `cpu.withRAM(AppleROM.map)`, and the
routines hooked or called, with their code's fingerprints (the same in the
three ROMs, PARSE's apart in the enhanced //e's). System Bell and the shell
check them before Swift stands in for the ROM or runs it.

Check them with `routine.matches(in: machine)`, not `matches(cpu.mem)`: with
the language card's RAM write-enabled (the ][+ after a RESET, and the //e's
too), $D000–$FFFF reads the ROM, but `cpu.mem` holds the card's RAM there, so
`cpu.mem` matches nothing. For the same reason, read ROM tables with `peek`.
