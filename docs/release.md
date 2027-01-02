**Oracle One Flutter** is a client: it needs the Mac app [Oracle One](https://github.com/nat-build-with-oracle/oc-next), and does not take its place.

**Oracle Desk Flutter** is there, too (`OracleDeskFlutter-…`): everybody on one page, who works and who waits for you, by computer, team or work, and the chat beside it. It wakes them, lets them sleep and opens new sessions, and has the rooms, missions and canvas, too. It installs beside Oracle One Flutter, and is paired by itself, with the same code.

The first files to try. It is new: it was walked through on simulators and test machines with made-up oracles. With a real Mac it was used for the first time on 1 January 2027: from Linux (list, chat, a message) and from an Android phone (list and chat).

| for | file (`OracleOneFlutter-…` or `OracleDeskFlutter-…`) | first start |
|---|---|---|
| Android 7 and later | `…-android.apk` | open it on the phone, and allow your browser or file app to install it |
| Android TV, Google TV | `…-android.apk`, the same file | bring it over with an app like Send files to TV, then walk with the arrows of the remote control. New: tried on an emulator only |
| Mac with Apple silicon, macOS 12 and later | `…-macos-arm64.zip` | it is not notarised: open it once, then System Settings > Privacy & Security > Open Anyway |
| Mac with an Intel processor, macOS 12 and later | `…-macos-intel.zip` | the same |
| Windows, 64 bit | `…-windows-x64.zip` | unpack the whole folder, start `oc_next.exe` (Desk: `oc_desk.exe`); SmartScreen: More info > Run anyway |
| Linux, 64 bit | `…-linux-x64.tar.gz` | unpack, start `OracleOneFlutter/oc_next`; it needs GTK 3, libsecret and a keyring that runs |
| Linux on ARM, 64 bit (Raspberry Pi 4 and 5) | `…-linux-arm64.tar.gz` | the same |

iPhone and iPad: build it from the source, Apple allows no other way without a store.

**Let an AI set it up with you:** [docs/setup.md](https://github.com/nat-build-with-oracle/oc-next-flutter/blob/main/docs/setup.md) has a page of words to paste ([ภาษาไทย](https://github.com/nat-build-with-oracle/oc-next-flutter/blob/main/docs/setup.th.md)).

You need a Mac with Oracle One and Tailscale on both devices. What you write there goes to your real oracles.

New: Oracle Desk shows in one row who needs a new login, leads to what is finished, wakes and puts to sleep, and has the rooms, missions, canvas and new sessions beside the chats.

The ring of whoever works rests when nobody has touched the app for half a minute. Before, a window left open could keep a processor busy all night.

Since v27.1.1-alpha.2150: on Linux the window comes up first, also when the keyring is locked and asks for its password. Before, there was no window until somebody had answered.

The app was called just Oracle One in v27.1.1-alpha.1852. Whoever had that one on Windows has to connect to the Mac again.

`SHA256SUMS.txt` tells whether a file arrived whole.
