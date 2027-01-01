**Oracle One Flutter** is a client: it needs the Mac app [Oracle One](https://github.com/nat-build-with-oracle/oc-next), and does not take its place.

The first files to try. It is new: it was walked through on simulators and test machines with made-up oracles. With a real Mac it was used from Linux for the first time on 1 January 2027: list, chat and a message.

| for | file | first start |
|---|---|---|
| Android 7 and later | `…-android.apk` | open it on the phone, and allow your browser or file app to install it |
| Mac with Apple silicon, macOS 12 and later | `…-macos-arm64.zip` | it is not notarised: open it once, then System Settings > Privacy & Security > Open Anyway |
| Windows, 64 bit | `…-windows-x64.zip` | unpack the whole folder, start `oc_next.exe`; SmartScreen: More info > Run anyway |
| Linux, 64 bit | `…-linux-x64.tar.gz` | unpack, start `OracleOneFlutter/oc_next`; it needs GTK 3, libsecret and a keyring that runs |

iPhone and iPad: build it from the source, Apple allows no other way without a store.

You need a Mac with Oracle One and Tailscale on both devices. What you write there goes to your real oracles.

New: on Linux the window comes up first, also when the keyring is locked and asks for its password. Before, there was no window until somebody had answered.

The app was called just Oracle One in v27.1.1-alpha.1852. Whoever had that one on Windows has to connect to the Mac again.

`SHA256SUMS.txt` tells whether a file arrived whole.
