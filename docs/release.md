**Oracle One Flutter** is a client: it needs the Mac app [Oracle One](https://github.com/nat-build-with-oracle/oc-next), and does not take its place.

**Oracle Desk Flutter** is there, too (`OracleDeskFlutter-…`): everybody on one page, who works and who waits for you, by computer, team or work, and the chat beside it. It wakes them, lets them sleep and opens new sessions, and has the rooms, missions and canvas, too. It installs beside Oracle One Flutter, and is paired by itself, with the same code.

The first files to try. It is new: it was walked through on simulators and test machines with made-up oracles. With a real Mac it was used for the first time on 1 January 2027: from Linux (list, chat, a message) and from an Android phone (list and chat).

| for | file (`OracleOneFlutter-…` or `OracleDeskFlutter-…`) | first start |
|---|---|---|
| Android 7 and later | [Google Play](https://play.google.com/store/apps/details?id=com.buildwithoracle.ocnext.flutter) (Oracle One Flutter, not in the EEA and the UK), or `…-android.apk` | the file: open it on the phone, and allow your browser or file app to install it. To change between the two, remove the app and connect again |
| Android TV, Google TV | `…-android.apk`, the same file | bring it over with an app like Send files to TV, then walk with the arrows of the remote control. New: tried on an emulator only |
| Mac with Apple silicon, macOS 12 and later | `…-macos-arm64.zip` | it is not notarised: open it once, then System Settings > Privacy & Security > Open Anyway |
| Mac with an Intel processor, macOS 12 and later | `…-macos-intel.zip` | the same |
| Windows, 64 bit | `…-windows-x64.zip` | unpack the whole folder, start `oc_next.exe` (Desk: `oc_desk.exe`); SmartScreen: More info > Run anyway |
| Linux, 64 bit | `…-linux-x64.tar.gz` | unpack, start `OracleOneFlutter/oc_next`; it needs GTK 3, libsecret and a keyring that runs |
| Linux on ARM, 64 bit (Raspberry Pi 4 and 5) | `…-linux-arm64.tar.gz` | the same |

iPhone and iPad: build it from the source, Apple allows no other way without a store.

**Let an AI set it up with you:** [docs/setup.md](https://github.com/nat-build-with-oracle/oc-next-flutter/blob/main/docs/setup.md) has a page of words to paste ([ภาษาไทย](https://github.com/nat-build-with-oracle/oc-next-flutter/blob/main/docs/setup.th.md)).

You need a Mac with Oracle One and Tailscale on both devices. What you write there goes to your real oracles.

New since v27.1.2-alpha.1243:

- **Look around without a Mac**: a button on the first page of Oracle One Flutter opens the app with made-up oracles. Nothing in it is real, and nothing is sent anywhere. "Connect a Mac" leads back.
- **The privacy policy** stands in the app, too: on the first page, and in the settings.

New since v27.1.2-alpha.650:

- **Televisions with Android TV or Google TV**: both apps stand among the apps of the television, and everything is reached with the arrows of the remote control. Tried on an emulator, not yet on a real television. Fire TV was not tried.
- **Macs with an Intel processor** have a file of their own. Oracle One Flutter was opened on such a Mac; Oracle Desk Flutter was only built for it.
- **Linux on ARM**, like a Raspberry Pi with a 64 bit system, has a file of its own. It was tested on an ARM server, not on a Raspberry Pi.
- **Older Linux systems**: the files now ask for glibc 2.34, as in Ubuntu 22.04 and Debian 12. The files before asked for a newer one.

The app was called just Oracle One in v27.1.1-alpha.1852. Whoever had that one on Windows has to connect to the Mac again.

`SHA256SUMS.txt` tells whether a file arrived whole.
