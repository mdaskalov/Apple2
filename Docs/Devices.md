# iPhone, iPad and Apple TV

The three apps share the emulator and most of the code. The Mac app is
`Apple2`, the iPhone and iPad app is `Apple2Touch`, and the Apple TV app is
`Apple2TV`.

## iPhone and iPad

Most commands are in the *Machine* menu in the navigation bar. On an iPad
with a keyboard, the ⌘ shortcuts work as on the Mac.

**Your files.** The app's folder shows up in the Files app under *On My
iPhone/iPad ▸ Apple2*, and in the Finder's Files tab when the device is
connected. Put disk images, binaries and ROMs there. Everything sits in it
flat, since the Finder can't open folders there. The file dialogs start in
this folder, but can open files from iCloud Drive or any other provider too.

**Your own ROMs.** A ROM file in that folder replaces the bundled one with the
same name, if it has the right size: `apple2.rom`, `apple2plus.rom`,
`apple2e.rom`, `apple2ee.rom`, `disk2.rom`, `ThunderClockPlus.rom`. ROMs are
read at launch.

## Apple TV

The Apple TV has no Files app, so you send disk images to it over your local
network:

1. On the Apple TV, open the menu (Back button) and choose *Images…*. It lists
   the images it has, and waits for new ones while it is open.
2. On the Mac, iPhone or iPad, choose *Send Image to tvOS* in a drive's menu.
   The app finds the Apple TV (within 5 seconds) and sends the disk, with what
   was written to it.

Both devices must be on the same network. The first time, the Mac, iPhone or
iPad asks for permission to use the local network.

On the *Images* screen, select an image to remove it; a long press removes any
image. tvOS may delete cached files when it runs short of space: such images
show as *missing*, and *Remove Missing and Invalid* clears them out.

Disks go in write-protected here too. With *Write Protected* off, what is
written goes into the image on the Apple TV. *Save Image* in a drive's menu
saves a copy as `NAME-saved.dsk`.

The menu also has keys you can't type with the remote, such as Ctrl-K and
Ctrl-J.

### Sending by hand

The protocol is one TCP connection per file (`Shared/TVTransfer.swift`):
`"A2E1"`, the name's length (UInt16, big endian) and UTF-8 bytes, the data's
length (UInt32) and bytes. The Apple TV answers one byte, 0 if it kept the
file and 1 if not (an image Apple2Kit can't read, no name, too big), and
closes the connection. The service is `_apple2._tcp`. To send a file
(`$PORT` from `dns-sd -L Name _apple2._tcp`):

```sh
python3 -c "import socket,struct,sys; n=sys.argv[1].split('/')[-1].encode(); d=open(sys.argv[1],'rb').read(); s=socket.create_connection((sys.argv[2],int(sys.argv[3]))); s.sendall(b'A2E1'+struct.pack('>H',len(n))+n+struct.pack('>I',len(d))+d); print(s.recv(1))" disk.dsk apple-tv.local $PORT
```

The files are kept in `Library/Caches/Disks` (where tvOS lets an app keep
files across launches) and their names in the user defaults
(`ReceivedImages`). The same name sent again replaces the file
(`Apple2TV/ImageLibrary.swift`, `ImageReceiver.swift`).

No iCloud is used, so the apps need no paid developer account.

## Leaving and coming back

iOS and tvOS end apps in the background when they need the memory. So the
iPhone, iPad and Apple TV apps save the whole machine as they go to the
background (memory, CPU, switches, and the disks with what was written to
them), and the next launch carries on from there. The shell's history is kept
too.

The state is `Library/Caches/SavedState.plist`, read once at launch and then
deleted (`Shared/SavedModel.swift`, `saveState`; Apple2Kit's `savedState()`).
One that can't be restored, such as from an older Apple2Kit, is dropped and
the machine starts fresh. The Mac app starts fresh at every launch.
