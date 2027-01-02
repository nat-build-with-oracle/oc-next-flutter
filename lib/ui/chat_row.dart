import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../door/door.dart';
import '../door/trouble.dart';
import '../door/wire.dart' show Author;
import '../state/model.dart';
import '../state/steps.dart' show workLine;
import '../state/starting.dart' show newChat;
import '../state/store.dart';
import '../words.dart';
import 'connect_page.dart' show connectWords;
import 'face.dart';
import 'new_session.dart';
import 'parts.dart';
import 'theme.dart';

// The rows of the list, and what one can do with a chat besides opening it. ios/One/Rows.swift.

/// Everything of a chat that its row shows or needs. Two that are equal look the same: then the row is not built again.
Object rowSign(ChatRow r) => (
  (r.id, r.name, r.place, r.state, r.line, r.lineAuthor, r.body.agent),
  (r.isUnread, r.isPinned, r.isSilent, r.work?.kind, r.work?.tool, r.work?.detail, r.work?.since),
  (r.soul.color, r.soul.letters, r.soul.emoji, r.soul.picture),
);

/// The second line of a row.
String rowLine(ChatRow r) {
  if (r.line.isEmpty) {
    return switch (r.state) {
      ChatState.needsYou => L('รอคุณตอบ', 'Waiting for you'),
      ChatState.working when r.work != null => workLine(r.work!),
      _ => '',
    };
  }
  final isSaid = r.state == ChatState.awake || r.state == ChatState.asleep;
  return isSaid && r.lineAuthor == Author.me ? '${L('คุณ: ', 'You: ')}${r.line}' : r.line;
}

/// For a list: 14:05 today, "Yesterday", the weekday this week, else 21 Dec. '' where nothing was said yet.
String rowTime(double? ms, {DateTime? now}) {
  if (ms == null || ms <= 0) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms.toInt()), n = now ?? DateTime.now(), ago = n.difference(d);
  bool isOn(DateTime day) => d.year == day.year && d.month == day.month && d.day == day.day;
  // shortly after midnight the evening before is still told by its hour
  if (isOn(n) || !ago.isNegative && ago.inHours < 6) return '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}';
  if (isOn(DateTime(n.year, n.month, n.day - 1))) return L('เมื่อวาน', 'Yesterday');
  const daysTh = ['จ.', 'อ.', 'พ.', 'พฤ.', 'ศ.', 'ส.', 'อา.'], days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const monthsTh = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  if (!ago.isNegative && ago.inDays < 6) return L(daysTh[d.weekday - 1], days[d.weekday - 1]);
  return '${d.day} ${L(monthsTh[d.month - 1], months[d.month - 1])}';
}

/// The time at the end of a row: when one talked there last.
String timeOf(ChatRow r) => rowTime(r.talked > 0 ? r.talked : r.at);

/// Very large letters: the time gets a line of its own, and the words more than one.
bool hasLargeWords(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 15;

/// One chat: who, where, and what it said to the person last.
class ChatLine extends StatelessWidget {
  const ChatLine(this.row, {super.key, required this.time, required this.onTap, required this.onMenu, this.isOn = false});
  final ChatRow row;
  final String time;
  final VoidCallback onTap;
  final void Function(Offset at) onMenu;

  /// it stands open beside the list
  final bool isOn;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), line = rowLine(row), isNew = row.isUnread && !isOn, isLarge = hasLargeWords(context);
    final ink = switch (row.state) {
      ChatState.needsYou => t.needs,
      ChatState.failed => t.danger,
      ChatState.working => t.text2,
      _ => isNew ? t.text : t.text2,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Press(
        onTap: onTap,
        onMenu: onMenu,
        isOn: isOn,
        ground: isOn ? t.raised : null,
        label: [
          row.name,
          row.place,
          if (isNew) L('ใหม่', 'new'),
          stateWords(row.state),
          if (row.isSilent) L('เครื่องไม่ตอบ', 'its computer does not answer'),
          if (row.isPinned) L('ปักหมุดไว้', 'pinned'),
          line,
        ].where((w) => w.isNotEmpty).join(', '),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
            child: Row(
              children: [
                Face(row.soul, state: row.state, isSilent: row.isSilent, ground: isOn ? t.raised : t.side),
                const SizedBox(width: 14),
                Expanded(
                  child: Opacity(
                    opacity: row.isSilent ? 0.6 : 1,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            // one text: where it is gives way first, the name last
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: row.name,
                                      style: Role.name.style(t.text, of: row.name),
                                    ),
                                    TextSpan(
                                      text: '  ${row.place}',
                                      style: Role.preview.style(t.text2, of: row.place),
                                    ),
                                  ],
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (row.isPinned) ...[const SizedBox(width: 6), Sign(Icons.push_pin, 12, color: t.text2)],
                            if (!isLarge) ...[const SizedBox(width: 6), When(row, time)],
                          ],
                        ),
                        const SizedBox(height: 1),
                        Row(
                          children: [
                            Expanded(
                              child: Txt(line, Role.preview, color: ink, lines: isLarge ? 3 : 1),
                            ),
                            if (isNew) ...[const SizedBox(width: 7), Dot(t.accent)],
                          ],
                        ),
                        if (isLarge) When(row, time),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Since when it works, or when one talked there last.
class When extends StatelessWidget {
  const When(this.row, this.time, {super.key});
  final ChatRow row;
  final String time;
  @override
  Widget build(BuildContext context) {
    final since = row.work?.since;
    return row.state == ChatState.working && !row.isSilent && since != null && since > 0
        ? _Since(since)
        : Txt(time, Role.small, color: T.of(context).text2, lines: 1);
  }
}

/// "3 min". It wakes once a minute, and only while somebody can see it.
class _Since extends StatefulWidget {
  const _Since(this.since);
  final double since;
  @override
  State<_Since> createState() => _SinceState();
}

class _SinceState extends State<_Since> with WidgetsBindingObserver {
  Timer? _next;
  bool _isSeen = true;
  Duration get _for => Duration(milliseconds: DateTime.now().millisecondsSinceEpoch - widget.since.toInt());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isSeen = TickerMode.valuesOf(context).enabled;
    _wait();
  }

  @override
  void didUpdateWidget(_Since old) {
    super.didUpdateWidget(old);
    if (old.since != widget.since) _wait();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => setState(_wait);

  void _wait() {
    _next?.cancel();
    _next = null;
    final app = WidgetsBinding.instance.lifecycleState;
    if (!_isSeen || app != null && app != AppLifecycleState.resumed) return;
    // to the moment when the next minute is full
    final rest = 60000 - _for.inMilliseconds % 60000;
    _next = Timer(Duration(milliseconds: rest), () => setState(_wait));
  }

  @override
  void dispose() {
    _next?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _for.inMinutes;
    final words = m < 1
        ? L('เมื่อกี้', 'just now')
        : m < 60
        ? L('$m นาที', '$m min')
        : L('${m ~/ 60} ชม. ${m % 60} นาที', '${m ~/ 60} h ${m % 60} min');
    return Txt(words, Role.small, color: T.of(context).text2, lines: 1);
  }
}

/// One oracle by its name, and the computers it is on. One that has several chats opens them below.
class SoulLine extends StatelessWidget {
  const SoulLine(this.soul, {super.key, required this.onTap, this.onMenu, this.isOn = false, this.isOpen = false});
  final SoulRow soul;
  final VoidCallback onTap;
  final void Function(Offset at)? onMenu;
  final bool isOn, isOpen;

  static Object sign(SoulRow s) => (
    s.look.id,
    s.look.name,
    s.look.color,
    s.look.letters,
    s.look.emoji,
    s.look.picture,
    _state(s),
    s.chats.every((c) => c.isSilent),
    _place(s),
    s.chats.length,
  );

  /// what counts of all its chats
  static ChatState _state(SoulRow s) {
    if (s.chats.any((c) => c.state == ChatState.needsYou)) return ChatState.needsYou;
    if (s.isWorking) return ChatState.working;
    return s.chats.every((c) => c.state == ChatState.asleep) ? ChatState.asleep : ChatState.awake;
  }

  static String _place(SoulRow s) {
    final hosts = {for (final c in s.chats) c.body.host};
    return hosts.length > 2 ? L('${hosts.length} เครื่อง', '${hosts.length} computers') : hosts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), n = soul.chats.length, state = _state(soul), place = _place(soul), isSilent = soul.chats.every((c) => c.isSilent);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Press(
        onTap: onTap,
        onMenu: onMenu,
        isOn: isOn,
        radius: T.small,
        ground: isOn ? t.raised : null,
        label: [
          soul.look.name,
          place,
          stateWords(state),
          if (isSilent) L('เครื่องไม่ตอบ', 'its computer does not answer'),
          if (n > 1) L('$n แชท', '$n chats'),
          if (n > 1) isOpen ? L('กางอยู่', 'open') : L('พับอยู่', 'folded'),
        ].join(', '),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Center(
                    child: Face(soul.look, size: 32, state: state, isSilent: isSilent, ground: isOn ? t.raised : t.side),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(flex: 3, child: Txt(soul.look.name, Role.body, lines: 1)),
                      const SizedBox(width: 8),
                      Flexible(flex: 2, child: Txt(place, Role.preview, color: t.text2, lines: 1)),
                    ],
                  ),
                ),
                if (n > 1) ...[const SizedBox(width: 6), Sign(isOpen ? Icons.expand_less : Icons.expand_more, 20)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One of several places of an oracle, below its name.
class PlaceLine extends StatelessWidget {
  const PlaceLine(this.row, {super.key, required this.time, required this.onTap, required this.onMenu, this.isOn = false, this.left = 56});
  final ChatRow row;
  final String time;
  final VoidCallback onTap;
  final void Function(Offset at) onMenu;
  final bool isOn;

  /// how far in it stands
  final double left;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), isNew = row.isUnread && !isOn, isLarge = hasLargeWords(context);
    return Padding(
      padding: EdgeInsets.only(left: left, right: 8),
      child: Press(
        onTap: onTap,
        onMenu: onMenu,
        isOn: isOn,
        radius: T.inner,
        ground: isOn ? t.raised : null,
        label: [
          row.name,
          row.place,
          stateWords(row.state),
          if (row.isSilent) L('เครื่องไม่ตอบ', 'its computer does not answer'),
          if (isNew) L('ใหม่', 'new'),
        ].join(', '),
        child: Opacity(
          opacity: row.isSilent ? 0.6 : 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: T.touch),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 14, 4),
              child: Row(
                children: [
                  StateMark(row),
                  const SizedBox(width: 10),
                  Expanded(
                    child: isLarge
                        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Txt(row.place, Role.label), When(row, time)])
                        : Txt(row.place, Role.label, lines: 1),
                  ),
                  if (isNew) ...[const SizedBox(width: 7), Dot(t.accent)],
                  if (!isLarge) ...[const SizedBox(width: 8), When(row, time)],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// herdr's own marks: half full at work, a check when it has finished, a ring when it is free, full when it waits for the person.
class StateMark extends StatelessWidget {
  const StateMark(this.row, {super.key});
  final ChatRow row;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    final (icon, ink) = switch (row.state) {
      ChatState.needsYou => (Icons.circle, t.needsDot),
      ChatState.failed => (Icons.error_outline, t.danger),
      ChatState.working => (Icons.contrast, t.working),
      ChatState.awake when row.body.status == 'done' => (Icons.check, t.done),
      ChatState.awake => (Icons.circle_outlined, t.success),
      ChatState.asleep => (Icons.bedtime_outlined, t.text2),
    };
    return Sign(icon, 16, color: ink);
  }
}

// ── what one can do with a chat ──

/// What is going on with it, and what went wrong. null: nothing to say any more
typedef Say = void Function(String? words);

/// One thing that can be done with a chat. [act] is given a page that stays, whatever becomes of the row or the menu.
typedef Deed = ({IconData icon, String words, Future<void> Function(BuildContext page, Say say) act, bool isDanger});

/// Everything that can be done with it now, in groups.
List<List<Deed>> deedsOf(Store store, ChatRow row) {
  final b = row.body, isThere = b.pane.isNotEmpty && !row.isSilent;
  Deed deed(IconData icon, String words, Future<void> Function(BuildContext page, Say say) act, {bool isDanger = false}) =>
      (icon: icon, words: words, act: act, isDanger: isDanger);
  return [
    [
      row.isPinned
          ? deed(Icons.push_pin_outlined, L('เลิกปักหมุด', 'Unpin'), (_, say) => _try(say, null, () => store.pin(row.id, false)))
          : deed(Icons.push_pin, L('ปักหมุดไว้บนสุด', 'Pin to the top'), (_, say) => _try(say, null, () => store.pin(row.id, true))),
      // the others cannot sleep, and a computer that does not answer can do neither
      if (store.kind == ServerKind.one && b.agent == 'claude' && !row.isSilent)
        // (not by its state: one whose last answer failed says that, also while it sleeps)
        b.pane.isEmpty
            ? deed(Icons.light_mode_outlined, L('ปลุก', 'Wake'), (page, say) => wakeUp(page, store, row, say: say))
            : deed(Icons.bedtime_outlined, L('ให้หลับ', 'Let it sleep'), (page, say) => letSleep(page, store, row, say: say)),
    ],
    if (store.kind == ServerKind.purr)
      [
        deed(
          Icons.add_comment_outlined,
          L('แชทใหม่', 'New chat'),
          (_, say) => _try(
            say,
            null,
            () => newChat(store, folder: b.cwd, account: b.target),
            kind: store.kind,
          ),
        ),
      ]
    else if (isThere)
      [
        deed(Icons.call_split, L('worktree ใหม่…', 'New worktree…'), (page, _) => branchOff(page, store, row)),
        if (b.worktree != null) deed(Icons.cancel_outlined, L('ปิดงานนี้…', 'Close this worktree…'), (page, _) => closeJob(page, store, row), isDanger: true),
      ],
  ];
}

/// The menu of a row, where the finger or the mouse was. [first]: what stands over the rest of it
Future<void> chatMenu(BuildContext context, Store store, ChatRow row, Offset at, {List<Deed> first = const []}) {
  final b = row.body, place = '${b.place} ${b.pane}'.trim();
  final Deed copy = (
    icon: Icons.copy_outlined,
    words: L('คัดลอกที่อยู่', 'Copy its place'),
    act: (_, _) => Clipboard.setData(ClipboardData(text: place)),
    isDanger: false,
  );
  final all = deedsOf(store, row);
  return showDeeds(context, at, [
    if (first.isNotEmpty) first,
    [...all.first, copy],
    ...all.skip(1),
  ]);
}

/// A menu of such things. What goes on with them is said at the foot of the page.
Future<void> showDeeds(BuildContext context, Offset at, List<List<Deed>> groups) async {
  final t = T.of(context), over = Navigator.of(context, rootNavigator: true), box = over.overlay!.context.findRenderObject()! as RenderBox;
  final deed = await showMenu<Deed>(
    context: over.context,
    position: RelativeRect.fromRect(box.globalToLocal(at) & Size.zero, Offset.zero & box.size),
    color: t.sheet,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(T.small)),
    items: [
      for (final (i, g) in groups.indexed) ...[
        if (i > 0) const PopupMenuDivider(),
        for (final d in g)
          PopupMenuItem(
            value: d,
            height: 48,
            child: Row(
              children: [
                Sign(d.icon, 20, color: d.isDanger ? t.danger : t.text),
                const SizedBox(width: 12),
                Flexible(child: Txt(d.words, Role.body, color: d.isDanger ? t.danger : null)),
              ],
            ),
          ),
      ],
    ],
  );
  // (the row may be gone by now: from here on the page under all of it speaks)
  if (deed != null && over.mounted) await deed.act(over.context, _bar(over.context));
}

/// at the foot of the page
Say _bar(BuildContext page) {
  final bar = ScaffoldMessenger.of(page);
  return (words) {
    bar.clearSnackBars();
    if (words != null) bar.showSnackBar(SnackBar(content: Text(words), behavior: SnackBarBehavior.floating));
  };
}

/// It wakes up, and the foot of the page says so meanwhile.
Future<void> wakeUp(BuildContext context, Store store, ChatRow row, {Say? say}) =>
    _try(say ?? _bar(context), L('กำลังปลุก ${row.name}…', 'Waking ${row.name}…'), () => store.wake(row.id));

/// It goes to sleep. When something would stop with it, the Mac does nothing and says what; then the person is asked.
Future<void> letSleep(BuildContext context, Store store, ChatRow row, {Say? say}) async {
  final tell = say ?? _bar(context), waits = L('กำลังให้ ${row.name} หลับ…', '${row.name} falls asleep…');
  final why = await _try(tell, waits, () => store.sleep(row.id));
  if (why == null || !context.mounted) return;
  final yes = await sure(context, L('ให้ ${row.name} หลับเลยไหม', 'Let ${row.name} sleep anyway?'), _stirs(why), L('ให้หลับ', 'Let it sleep'));
  if (yes) await _try(tell, waits, () => store.sleep(row.id, anyway: true));
}

const _mark = 'it stirs: ';

/// What would stop: "works asks bot", as the Mac says it.
String _stirs(String why) {
  final all = [
    for (final w in why.split(' '))
      switch (w) {
        'works' => L('กำลังทำงานอยู่', 'It is at work.'),
        'asks' => L('กำลังรอคุณตอบ', 'It asks you something.'),
        'bot' => L('บอทของมันจะออฟไลน์', 'Its bot goes offline.'),
        _ => '',
      },
  ].where((w) => w.isNotEmpty);
  return all.isEmpty ? L('มีบางอย่างจะหยุดไปด้วย', 'Something would stop with it.') : all.join(' ');
}

/// Does it, and says [waits] meanwhile, and what went wrong. What comes back: why the Mac asks first.
Future<String?> _try(Say say, String? waits, Future<void> Function() deed, {ServerKind kind = ServerKind.one}) async {
  if (waits != null) say(waits);
  try {
    await deed();
    if (waits != null) say(null);
  } on DoorTrouble catch (e) {
    if (e.message.startsWith(_mark)) {
      say(null);
      return e.message.substring(_mark.length);
    }
    say(connectWords(e, kind));
  }
  return null;
}

/// A question before something that is not easily undone.
Future<bool> sure(BuildContext context, String title, String why, String yes, {bool isDanger = false}) async {
  final said = await showDialog<bool>(
    context: context,
    builder: (context) => Lifted(
      child: Builder(
        builder: (context) => AlertDialog(
          backgroundColor: T.of(context).sheet,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(T.corner)),
          title: Txt(title, Role.name),
          content: Txt(why, Role.preview),
          actions: [
            Pill(L('ไม่', 'Cancel'), () => Navigator.pop(context, false), kind: PillKind.plain),
            Pill(yes, () => Navigator.pop(context, true), kind: isDanger ? PillKind.danger : PillKind.ink),
          ],
        ),
      ),
    ),
  );
  return said ?? false;
}
