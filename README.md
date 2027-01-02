# Oracle One Flutter

A Flutter client of [oc-next](https://github.com/nat-build-with-oracle/oc-next) for iOS, Android, macOS, Windows and Linux: all your
oracles on all your computers, read live and written to, as in Oracle One on the iPad.

**[The page](https://nat-build-with-oracle.github.io/oc-next-flutter/)** · [ภาษาไทย](https://nat-build-with-oracle.github.io/oc-next-flutter/th/)

![Oracle One Flutter on a Mac](docs/pictures/new-mac.jpg)

The list, also as a tree, the chats with their questions and steps, details, new sessions and worktrees, rooms, missions, canvases, and files
of every kind. It is new: it was walked through on simulators and test machines with made-up oracles, used with a real Mac from Linux and Android, and
Oracle One Flutter is in [Google Play](https://play.google.com/store/apps/details?id=com.buildwithoracle.ocnext.flutter), except in the EEA and the UK.

It is not [Oracle One](https://github.com/nat-build-with-oracle/oc-next) itself: that is the native app of the Mac, and this one is a client that
needs it there. It has no ssh and no server of its own. It asks the **Oracle One of a Mac, through its door**, over https on your own tailnet.

## Connect to your Mac

1. On the Mac: Oracle One, Settings, iPad: open the door. It shows a code.
2. Here: scan that code, or paste its link, or type the address and the key.

The key goes into the keychain or keystore of the device and nowhere else, and it is never sent: every request carries a seal made with it.

## Or to purrclaws, and back

The app also talks to a [purrclaws](https://github.com/laris-co/purrclaws) server, which needs no Mac. Settings, **Add a Mac or purrclaws**, then pick
purrclaws and paste the link of `purrbot pair`, or only the address when you own the tailnet. With two or more connected, a row over the chats goes
from one to the other with one press. Drafts stay with the server they were written for.

There you see the cats of its teams: chats, answers as they are written, their questions, files up to 20 MB, new chats, pins. What only herdr on a Mac
has is not offered: worktrees, rooms, missions, canvases, waking and sleeping. Group rooms and tasks of purrclaws are not in this app yet.

Other than with a Mac, the key of purrclaws **is** sent, over https, with every request: that is how its server knows a device. Its link is the key of
the admin, one for all devices.

Or let an AI do it with you: [docs/setup.md](docs/setup.md) has a page of words to paste ([ภาษาไทย](docs/setup.th.md)).

## Build

Flutter 3.41.9.

| for | on | command |
|---|---|---|
| macOS | a Mac with Xcode | `flutter build macos` |
| iOS | a Mac with Xcode | `flutter build ios --no-codesign` |
| Android | anything with the Android SDK | `flutter build apk` |
| Linux | Linux, with `clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev` | `flutter build linux` |
| Windows | Windows, with Visual Studio's C++ tools | `flutter build windows` |

Nobody builds Linux or Windows on a Mac: the workflow `check` does both on machines of GitHub, and the tests with them.

## Try it without a real Mac

Oracle One can play a Mac with made-up computers. Build it in oc-next (`swift build --product OracleOne` in `native/`), then:

```bash
tool/made-up-mac.sh PATH/TO/OracleOne 47993     # ten minutes; the key of its door is the word: stage
flutter run -d macos                            # address http://127.0.0.1:47993
```

In an Android emulator the address is `http://10.0.2.2:47993`. Plain http works for these two alone, the second one in debug builds only.

**Never use 4749 and 4750**: those are the door of a real Mac. And never start `OracleOne` without `--do`: then it is the real app.

## Tests

```bash
flutter analyze && flutter test
DOOR=http://127.0.0.1:47993 flutter test test/door/live_check.dart   # against the made-up Mac
```

## How it is made

| folder | what |
|---|---|
| `lib/door` | the door in plain Dart: seal, wire, the live line, who is there. No Flutter |
| `lib/purr` | purrclaws behind the same door: its answers told in the words of Oracle One |
| `lib/state` | rows, chats, bubbles and questions out of what the door tells |
| `lib/ui` | the screens |
| `lib/desk` | Oracle Desk: everybody on one page. `flutter run -t lib/main_desk.dart`; `tool/as-desk.sh` gives it a name, an id and an icon of its own |
| `tool` | the made-up Mac, the icons |
| `site` | the page: `kit` has the parts (React, daisyUI, Tailwind), `app` puts them together. `bun install && bun run build` makes plain HTML without a script |

## Licence

MIT, see [LICENSE](LICENSE).
