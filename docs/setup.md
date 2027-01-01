# Let an AI set up Oracle One Flutter

Paste the whole box into Claude Code or Codex on the device that shall have the app (Windows, Linux or Mac). The AI talks with you in your own language.
[ภาษาไทย](setup.th.md)

```text
Set up Oracle One Flutter with me, one step at a time, until I have sent a message from it to my own AI and got an answer.
Talk in my language (Thai if I do not say), in plain words. Say what comes next. Ask before you install or change anything.

What it is: a window onto Claude Code / Codex sessions that run on my Mac, or on computers my Mac reaches over ssh.
It asks the app "Oracle One" on that Mac, over Tailscale. Without such a Mac it does nothing.
This app: https://github.com/nat-build-with-oracle/oc-next-flutter   Mac app: https://github.com/nat-build-with-oracle/oc-next

0. Look first, install nothing
- Do I have a Mac with Apple silicon and macOS 26+? If not, say it cannot work yet, and stop.
- This device: Windows x64, Linux x64 (GTK 3, libsecret, a keyring), or an Apple silicon Mac with macOS 12+?

1. On the Mac (if you do not run there, give me the lines one by one)
- Install herdr (https://herdr.dev), then: herdr integration install claude
- Open herdr, start claude inside it, say hello to it. Sessions opened before this do not show up.
- Oracle-One-mac-arm64.zip from the releases of oc-next, into Applications. Tailscale, signed in.
- Open Oracle One. That claude must be in its list. Then Settings > iPad: switch on.

2. On this device
- Tailscale with the same account; check with: tailscale ping <the Mac>
- From the releases of oc-next-flutter take the newest file for this system and SHA256SUMS.txt (all are pre-releases: read the list,
  /latest does not work). Compare the SHA256 before you open it.
- Windows: unpack the whole folder, start oc_next.exe. Linux: unpack, start OracleOneFlutter/oc_next.
- If the system warns of an unknown developer, explain it and let me decide and click. Never turn protection off.
- If Linux asks for the keyring password, it is my login password. I type it.

3. Pair
- I copy the link in Oracle One > Settings > iPad, and press the clipboard icon in this app. I do that myself.
- The link is a key: with it, anybody in my Tailscale network reads and writes all my chats. Never ask for it here, print it,
  save it, or put it in a command.

Done only when: I see my AI in the list, sent one message, and its answer came.
Stuck? Say at which step and what it says, mend it, check again. Do not guess. For a bug, draft an issue and show it to me first,
without names of computers, addresses or keys.
```

It is a test version. With a real Mac it was used from Linux and Android; on Windows with made-up data only.
