# The shell at the `]` prompt

At Applesoft's `]` prompt, a few extra commands work on the host's files: your
Mac's folders, or the app's folder on the iPhone, iPad and Apple TV. They are
built into the app; no host program runs. Turn the shell on or off in
Machine ▸ Keyboard ▸ *Shell at ] Prompt* (on by default; on the Apple TV, in
the menu).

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

Applesoft gets the first claim on each line. Numbered lines, statements
(`PRINT`, `HOME`…), assignments (`A=1`) and empty lines are its own. The rest
goes to the shell, and a line that isn't a shell command gets the usual
`?SYNTAX ERROR`.

## Commands

| Command | What it does |
|---|---|
| `ls [-al] [path]` | lists a folder the way `CATALOG` lists a disk (below) |
| `cd [path]` | changes the folder; `cd` alone or `cd ~` goes home, `cd -` goes back. Kept for the next launch |
| `pwd` | shows the folder |
| `LOAD name` | loads an Applesoft program, as text (`.bas`) or tokenized |
| `RUN name` | `LOAD`, then `RUN` |
| `SAVE name` | saves the program as text, `name.bas` |
| `BLOAD name[,A$addr]` | loads a binary |
| `BRUN name[,A$addr]` | loads a binary and calls it; its RTS comes back to `]` |
| `BSAVE name,A$addr,L$len` | saves memory as `NAME#06XXXX.bin` |
| `mount image` | copies a disk image's files to a folder ([below](#mounted-disks)) |
| `mount` | lists the mounted disks |
| `umount [-a] name` | deletes a mounted disk's folder; `-a`: all of them |

**Paths** work as on Unix (`/`, `..`, `.`, `~`). The root is the Mac's `/`; on
the iPhone and iPad it is the app's folder, and on the Apple TV the images
sent to it (`/Disks`). Names are found in any case, since the ][+ only types
capitals. Put a name with spaces in quotes, or write `\ `.

### `ls`

Each line has `*` if the file is locked (read-only), the type, the size in
sectors and the name. Folders (`D`) and disk images you can `mount` (`V`) come
first, then Applesoft programs (`A`, `.bas`), binaries (`B`, `.bin`), text
(`T`, `.txt`), CiderPress files (`NAME#TTAAAA`) and AppleSingle files (by
their ProDOS type, with their real name). Other files are left out. The
listing waits for a key when the screen is full, as `CATALOG` does.

- `*`, `?` and `[…]` in the name match files: `ls *.BAS`.
- `-a` shows `.`, `..` and hidden files.
- `-l` shows each file's address, length and date:
  `A$2000 L$0123 12-DEC-26 10:30`.

### `LOAD`, `RUN` and `SAVE`

`LOAD` reads a text program line by line through Applesoft's own parser,
just as if you typed it. Lines are sorted by number, a later line replaces one
with the same number, and lines without a number are skipped. It also reads
tokenized programs, as Apple2Kit's `dsk.py extract` writes them. An error,
such as a line number over 63999, stops it and shows the line.

The name can leave out `.bas` or `.as`, or a CiderPress `#TTXXXX` tag. Only
Applesoft programs load; anything else is `file type mismatch`.

`SAVE` writes the program as `LIST` shows it, replacing a file with that name.
A locked file is left alone.

### `BLOAD`, `BRUN` and `BSAVE`

A binary loads at the address you give (`,A$2000` or `,A8192`), else the one
in its name (`GAME#060800.bin`; `BLOAD game` finds it), else $0800.

An AppleSingle file, as cc65 writes it (`cl65 -t apple2 hello.c` writes
`hello`), loads at its own address. So after a build, `BRUN HELLO` runs it.

The address and length are left where DOS puts them, so a program can
`PEEK` them:

| | Address | Length |
|---|---|---|
| no DOS or DOS 3.3 | $AA72–$AA73 | $AA60–$AA61 |
| ProDOS | $BE58–$BE59 | $BE5F–$BE60 |

`BSAVE PIC,A$2000,L$2000` writes `PIC#062000.bin`, replacing the binary
`PIC` stands for in that folder.

## With DOS 3.3 or ProDOS

DOS 3.3 and ProDOS see every line typed at `]` too. While one of them is
running, the shell takes `ls`, `cd`, `pwd`, `mount` and `umount`, but `LOAD`,
`RUN`, `BLOAD`, `BRUN` and `SAVE` only with a host path, one that starts
with `./`, `../` or `/`. Every other line goes to DOS:

```
]CATALOG
]cd ~/Games
]BRUN ./SPRITES       (the shell: from the Mac)
]LOAD HELLO           (DOS: from the disk)
```

With ProDOS, `/NAME/…` is the host's only if `NAME` is a folder at the root
(`/Volumes`, `/Users`…); otherwise it is a ProDOS volume.

## Keys at `]`

While the Apple waits for a line at `]` (a program's `INPUT` and games get
their keys as usual):

- **↑ ↓** go through the last 500 lines you typed. ↓ past the newest brings
  back the line you were typing. After esc (the Apple's escape mode), the
  arrows are the Apple's.
- **Ctrl-A**, **Ctrl-E** go to the start and end of the line.
  **Ctrl-C** cancels the line.
- **Tab** completes:
  1. a file name after a DOS or ProDOS command (`LOAD HE`, `BRUN /GAMES/CH`),
     read from the disk in the drive;
  2. a keyword: DOS 3.3's (read from memory, so a patched DOS's extra
     commands too), BASIC.SYSTEM's, the shell's, or Applesoft's;
  3. on a shell line, a Mac file or folder name.

  With more than one match, Tab lists them below the line. No match: a beep.

## Disks without DOS

The drives work while you're at the shell's `]`. Insert a disk with File ▸
*Drive 1* ▸ *Insert Disk…* (not *Open and Boot…*, which boots it). A program
that reads the disk itself, with its own disk routines, finds it in the
drive. So a game made of a binary and a data disk runs straight from the
shell:

```
]cd ~/Games/MyGame
]BRUN game#060800.bin
```

This is handy when porting such a game: build the binary on the Mac, load it
from the shell, and let it read the disk as on the real machine.

## Mounted disks

```
]mount MYDISK.DSK
/Volumes/Apple2/MYDISK
]cd /Volumes/Apple2/MYDISK
]ls
]RUN CIRCLE
]umount mydisk
```

`mount` reads a 140K floppy (`.dsk`, `.do`, `.po`) or a ProDOS hard disk
(`.hdv`, `.po`, `.2mg`) and copies its files to a folder named after the
volume. You can leave out the extension (`mount GAMES` finds `GAMES.dsk`).
The shell, the Finder and the Files app see them as ordinary files:

| On the disk | On the Mac |
|---|---|
| Applesoft (A, BAS) | `NAME.bas`, the program as text: `RUN NAME` |
| text (T, TXT) | `NAME.txt`, AppleSingle |
| ProDOS directory | a folder |
| anything else (B, I, S, R, SYS…) | `NAME.bin`, AppleSingle: `BRUN NAME` for a B |

AppleSingle files keep the real name, the ProDOS type, the load address, the
access and the dates. Locked files are read-only. If two names clash on the
Mac (`HELLO.BAS` and the program `HELLO`), the shell's file gets a number:
`HELLO 2.bas`.

`umount` deletes the folder. **Changes in it are lost**: nothing is written
back to the image yet.

Not yet supported: `.nib` and `.woz` images, writing back, and running
ProDOS `SYS` files.

On the Mac, `/Volumes/Apple2` is a small disk image of the app's own (a
sparse bundle in `~/Library/Caches/com.mdaskalov.Apple2`), attached at the
first `mount` and ejected and deleted at the last `umount` or when the app
quits. Ejecting it in the Finder unmounts everything. On the iPhone, iPad and
Apple TV it is a plain folder, `Volumes/Apple2`.

How the shell works inside: [Code.md](Code.md#the-shell).
