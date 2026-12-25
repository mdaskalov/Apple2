# Apple2

An Apple ][ / ][+ / //e / enhanced //e emulator for **Mac, iPhone, iPad and
Apple TV**, written in Swift and SwiftUI. The emulator itself is the
[Apple2Kit](https://github.com/mdaskalov/Apple2Kit) package; this repo is the
app around it.

![Mounting a disk image at the prompt and running a program from it](Docs/images/shell-mount.png)
![tvOS configuration menu](Docs/images/tvos.png)

## Why this one

[AppleWin](https://github.com/AppleWin/AppleWin) and
[Mariani](https://github.com/sh95014/AppleWin) are great, mature emulators. This
one is built for a different job: **making and testing Apple II software on a
modern Mac**, and playing on every Apple device.

- **Your Mac's folders at the `]` prompt.** `cd`, `ls`, `LOAD`, `RUN`, `BRUN`,
  `SAVE` and `BSAVE` work on Mac files directly. Build with cc65 and type
  `BRUN HELLO`, or edit a `.bas` file in your editor and `RUN` it. No disk
  image in between.
- **Disk images as folders.** `mount GAMES.DSK` copies a DOS 3.3 or ProDOS
  disk's files to `/Volumes/Apple2/GAMES`, where you can open them in the
  Finder. Programs appear as readable `.bas` text.
- **A friendlier prompt.** Tab completes file names on the disk, DOS,
  ProDOS and Applesoft keywords, and Mac paths. ↑ and ↓ go through the lines
  you typed before.
- **One app for all your devices.** The same emulator runs natively on macOS,
  iOS, iPadOS and tvOS. You can send disk images from your Mac or iPhone to
  the Apple TV with one click, and play with a game controller.
- **Picks up where you left off.** On the iPhone, iPad and Apple TV, the whole
  machine (memory, disks and all) is saved when the app goes to the
  background.
- **Fast and easy to live with.** A DOS boot takes under a second, you can
  paste a program in as keystrokes, copy the screen as text, and the harsh
  beep becomes a soft chime.
- **A live look inside.** The Info panel shows the registers and soft
  switches as they change, and you can click a switch to flip it.
- **Reusable.** Apple2Kit is a plain Swift package. You can put an Apple II
  in your own SwiftUI app or game port with a few lines of code.

## What it emulates

- Apple ][, ][+, //e and enhanced //e, up to 128K
- Disk II with `.dsk`, `.do`, `.po`, `.nib` and `.woz`, read and write
- Hard disks (`.hdv`, `.po`, `.2mg`, up to 32 MB)
- Text in 40 and 80 columns, lo-res, hi-res, double lo-res and double hi-res
- Speaker, two Mockingboards or a Phasor, mouse card, ThunderClock Plus,
  No-Slot Clock, joystick or game controller

## Getting started

Open `Apple2.xcodeproj` and run the **Apple2** (Mac), **Apple2Touch** (iPhone
and iPad) or **Apple2TV** scheme.

Then drop a disk image on the window, or press ⌘O. With no disk, you get
Applesoft BASIC.

```
]cd ~/Games
]ls
]RUN DEMO
```

## Documentation

| | |
|---|---|
| [Using the app](Docs/Using.md) | disks, hard disks, cards, keys, display, debugging |
| [The shell at `]`](Docs/Shell.md) | working with Mac files from BASIC, `mount`, Tab and history |
| [iPhone, iPad and Apple TV](Docs/Devices.md) | the Files app, sending disks to the Apple TV, saved state |
| [The code](Docs/Code.md) | project layout and how the parts work |
| [Apple2Kit docs](https://github.com/mdaskalov/Apple2Kit) | the emulator: hardware, Disk II, tools |
