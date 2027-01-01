The first files to try. It is new: it was walked through on simulators and test machines with made-up oracles, and hardly with a real Mac yet.

| for | file | first start |
|---|---|---|
| Android 7 and later | `…-android.apk` | open it on the phone, and allow your browser or file app to install it |
| Mac with Apple silicon, macOS 12 and later | `…-macos-arm64.zip` | it is not notarised: open it once, then System Settings > Privacy & Security > Open Anyway |
| Windows, 64 bit | `…-windows-x64.zip` | unpack the whole folder, start `oc_next.exe`; SmartScreen: More info > Run anyway |
| Linux, 64 bit | `…-linux-x64.tar.gz` | unpack, start `OracleOne/oc_next`; it needs GTK 3, libsecret and a keyring that runs |

iPhone and iPad: build it from the source, Apple allows no other way without a store.

You need a Mac with [Oracle One](https://github.com/nat-build-with-oracle/oc-next) and Tailscale on both devices. What you write there goes to your real oracles.

`SHA256SUMS.txt` tells whether a file arrived whole.
