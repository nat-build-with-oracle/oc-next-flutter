import 'package:flutter/material.dart';

import '../state/listing.dart' show compareNames;
import '../state/model.dart';
import '../words.dart';
import 'chat_row.dart';
import 'face.dart';
import 'parts.dart';
import 'theme.dart';

// The list as a tree: each oracle once, and its computers as branches, as herdr draws a repo and its worktrees. ios/One/Tree.swift, and
// Spots.swift for who stands where.

/// How the person has set up the window. It is kept on this device like the language ([toJson]); what is folded tells of the oracles of
/// one Mac and is kept with that Mac ([turned]).
class ListLook extends ChangeNotifier {
  /// the list is a tree; side jobs are told everywhere; the details stand beside the chat where there is room
  bool asTree = false, jobs = false, details = true;

  /// how wide the list was made
  double? side;

  /// Oracle Desk: what its rows are, by the name of a DeskBy
  String? desk;

  /// parts of the tree, and rows of Oracle Desk, that the person has opened or closed against what they are by themselves
  Set<String> turned = {};

  void change(VoidCallback what) {
    what();
    notifyListeners();
  }

  void turn(String key) => change(() => turned.remove(key) || turned.add(key));

  /// Nobody is told: this is for the start.
  void read(Map<String, dynamic> j) {
    asTree = j['tree'] == true;
    jobs = j['jobs'] == true;
    details = j['details'] != false;
    desk = switch (j['desk']) {
      final String s => s,
      _ => null,
    };
    side = switch (j['side']) {
      final num n when n.isFinite && n > 0 => n.toDouble(),
      _ => null,
    };
  }

  Map<String, Object> toJson() => {'tree': asTree, 'jobs': jobs, 'details': details, 'side': ?side, 'desk': ?desk};
}

/// One line of the list, not built yet. [sign]: what it shows; while that stays the same, so does the line. null: it is cheap, or not often there.
typedef ListLine = ({String key, String? chat, Object? sign, Widget Function() build});

// ── who stands where ──

/// Where an oracle is, on one computer in one account: the chat in its own folder, and its side jobs there.
class Spot {
  Spot(this.id, this.name, this.host, this.session);
  final String id;

  /// "garden", "garden ada"
  final String name;
  final String host, session;

  /// null: there are side jobs only
  ChatRow? main;
  final List<ChatRow> jobs = [];
  List<ChatRow> get rows => [?main, ...jobs];

  /// the one that speaks for this place where side jobs are not told
  ChatRow get front => main ?? jobs.reduce((a, b) => b.talked > a.talked ? b : a);

  /// What a chat is called under its computer.
  String title(ChatRow r) {
    final b = r.body, mark = b.name ?? b.pane;
    if (b.isTwin && r.id != main?.id) return L('แชทเดียวกัน · ${b.pane}', 'Same chat · ${b.pane}');
    if (b.worktree != null) return _after(r);
    final isAlone = rows.where((o) => o.body.worktree == null).length < 2;
    final own = L('แชทหลัก', 'Main chat'), said = b.title.contains(' ') ? b.title : own;
    if (isAlone) return own;
    // two in one folder: by what the terminal says it is about, and the pane only where nothing else tells them apart
    final isTold = said != own && !rows.any((o) => o.id != r.id && o.body.title == b.title);
    return isTold || mark.isEmpty ? said : '$said · $mark';
  }

  /// "garden ada · move db" without the computer: what is done there
  static String _after(ChatRow r) => r.place.split(' · ').skip(1).join(' · ');
}

/// This computer first, then the others by name; on each one's own account first. [here]: the host of the Mac itself
List<Spot> spotsOf(SoulRow soul, String? here) {
  final by = <String, Spot>{};
  for (final r in soul.chats) {
    final b = r.body, key = b.pane.isEmpty ? '${b.host}/asleep' : b.place;
    final p = by[key] ??= Spot(key, r.place.split(' · ').first, b.host, b.pane.isEmpty ? '' : b.hsession);
    b.worktree == null && p.main == null ? p.main = r : p.jobs.add(r);
  }
  int far(Spot p) => p.host == here ? 0 : 1;
  return ([...by.values.indexed]..sort((a, b) {
        final c = far(a.$2) - far(b.$2), d = c != 0 ? c : a.$2.host.compareTo(b.$2.host);
        return d != 0 ? d : a.$1 - b.$1;
      }))
      .map((e) => e.$2)
      .toList();
}

/// the Mac whose list this is
String? hereOf(List<SoulRow> all) => all.expand((s) => s.chats).where((c) => c.body.target.isEmpty).firstOrNull?.body.host;

/// An oracle in the tree: the chats it is told with, and whether they show. Open where something goes on, until somebody says otherwise.
class TreeNode {
  TreeNode(this.soul, this.look, {this.open, String? here, DateTime? now}) : spots = spotsOf(soul, here) {
    final since = (now ?? DateTime.now()).subtract(const Duration(days: 2)).millisecondsSinceEpoch;
    rows = [
      for (final p in spots) ...shows(p) ? p.rows : [p.front],
    ];
    final isLate = rows.any((r) => r.state == ChatState.needsYou || r.state == ChatState.working || r.talked > since);
    key = 'tree:${soul.look.id}:$isLate';
    isOpen = rows.length > 1 && isLate != look.turned.contains(key);
  }
  final SoulRow soul;
  final ListLook look;

  /// the chat that stands open
  final String? open;
  final List<Spot> spots;
  late final List<ChatRow> rows;
  late final String key;
  late final bool isOpen;

  String jobsKey(Spot p) => 'jobs:${soul.look.id}:${p.id}';

  /// Its side jobs show in any case: where all of them are told, where no chat stands over them, and while one of them is the open one.
  bool mustShow(Spot p) => look.jobs || p.main == null || p.jobs.any((r) => r.id == open);
  bool shows(Spot p) => mustShow(p) || look.turned.contains(jobsKey(p));

  /// the most pressing chat: it still shows when the oracle is folded
  ChatRow? get pressing =>
      rows.where((r) => r.state == ChatState.needsYou).firstOrNull ??
      rows.where((r) => r.state == ChatState.working).firstOrNull ??
      rows.where((r) => r.isUnread).firstOrNull;

  /// newest talk first, then by name
  static List<SoulRow> order(List<SoulRow> all) {
    final last = {for (final s in all) s.look.id: s.chats.fold(0.0, (m, c) => c.talked > m ? c.talked : m)};
    return [...all]..sort((a, b) {
      final c = last[b.look.id]!.compareTo(last[a.look.id]!);
      return c != 0 ? c : compareNames(a.look.name, b.look.name);
    });
  }
}

/// The lines of the tree. [here]: from [hereOf], of everybody and not only of those shown. [isBeside]: the open one is marked
Iterable<ListLine> treeLines(
  List<SoulRow> all,
  ListLook look, {
  String? here,
  String? open,
  bool isBeside = false,
  required void Function(String id) onOpen,
  required void Function(String id, Offset at) onMenu,
  DateTime? now,
}) sync* {
  for (final s in TreeNode.order(all)) {
    final n = TreeNode(s, look, open: open, here: here, now: now);
    final one = n.rows.length == 1 ? n.rows.first : null;
    // (one has to see where one is, also in an oracle that is folded)
    final isOn = isBeside && !n.isOpen && n.rows.any((r) => r.id == open);
    yield (
      key: 'tree/${s.look.id}',
      chat: one?.id,
      sign: (
        SoulLine.sign(s),
        n.isOpen,
        n.rows.length,
        isOn,
        n.key,
        n.spots.first.session,
        one == null ? null : rowSign(one),
        n.pressing == null ? null : rowSign(n.pressing!),
      ),
      build: () =>
          TreeHead(n, isOn: isOn, onTap: () => one == null ? look.turn(n.key) : onOpen(one.id), onMenu: one == null ? null : (at) => onMenu(one.id, at)),
    );
    if (!n.isOpen) continue;
    for (final p in n.spots) {
      yield* _branch(n, p, isBeside, onOpen, onMenu);
    }
  }
}

/// One computer, and its side jobs a step further in. A single side job without a chat over it needs no step of its own.
Iterable<ListLine> _branch(TreeNode n, Spot p, bool isBeside, void Function(String) onOpen, void Function(String, Offset) onMenu) sync* {
  final isLast = identical(p, n.spots.last), isSingle = p.main == null && p.jobs.length == 1, soul = n.soul.look.id;
  ListLine leaf(ChatRow r, String name, String more, int level, {required bool isLast, bool goesOn = false, int jobs = 0}) {
    // in a tree nobody is told when an oracle one never spoke with did something
    final time = rowTime(r.talked), isOn = isBeside && r.id == n.open, isOpen = n.shows(p);
    return (
      key: 'leaf/${r.id}',
      chat: r.id,
      sign: (rowSign(r), r.body.status, time, isOn, name, more, level, isLast, goesOn, jobs, isOpen),
      build: () => TreeLeaf(
        r,
        name: name,
        more: more,
        level: level,
        isLast: isLast,
        goesOn: goesOn,
        time: time,
        isOn: isOn,
        jobs: jobs,
        isOpen: isOpen,
        onJobs: () => n.look.turn(n.jobsKey(p)),
        onTap: () => onOpen(r.id),
        onMenu: (at) => onMenu(r.id, at),
      ),
    );
  }

  final canFold = p.jobs.isNotEmpty && !n.mustShow(p);
  if (p.main case final m?) {
    yield leaf(m, p.name, p.session, 1, isLast: isLast, jobs: canFold ? p.jobs.length : 0);
  } else if (isSingle) {
    yield leaf(p.jobs.first, p.name, p.title(p.jobs.first), 1, isLast: isLast);
  } else {
    yield (key: 'spot/$soul/${p.id}', chat: null, sign: null, build: () => TreeSpot(p, isLast: isLast));
  }
  if (isSingle || !n.shows(p)) return;
  for (final r in p.jobs) {
    yield leaf(r, p.title(r), '', 2, isLast: identical(r, p.jobs.last), goesOn: !isLast);
  }
}

// ── how it looks ──

/// An oracle. A tap on one with several chats opens or closes it.
class TreeHead extends StatelessWidget {
  const TreeHead(this.node, {super.key, required this.onTap, this.onMenu, this.isOn = false});
  final TreeNode node;
  final VoidCallback onTap;
  final void Function(Offset at)? onMenu;
  final bool isOn;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), n = node, one = n.rows.length == 1 ? n.rows.first : null, isLarge = hasLargeWords(context);
    final hosts = {for (final p in n.spots) p.host}, isAsleep = n.rows.every((r) => r.state == ChatState.asleep), mark = one ?? (n.isOpen ? null : n.pressing);
    final place = one != null
        ? [one.place, n.spots.first.session].where((w) => w.isNotEmpty).join('  ')
        : n.isOpen
        ? ''
        : hosts.length > 2
        ? L('${hosts.length} เครื่อง', '${hosts.length} computers')
        : hosts.join(' · ');
    final name = Txt(n.soul.look.name, Role.body.weigh(FontWeight.w500), lines: 1), where = Txt(place, Role.preview, color: t.text2, lines: 1);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Press(
        onTap: onTap,
        onMenu: onMenu,
        isOn: isOn,
        radius: T.small,
        ground: isOn ? t.raised : null,
        label: [
          n.soul.look.name,
          one != null ? place : hosts.join(', '),
          if (mark != null) stateWords(mark.state),
          if (one?.isUnread ?? false) L('ใหม่', 'new'),
          if (n.rows.every((r) => r.isSilent)) L('เครื่องไม่ตอบ', 'its computer does not answer'),
          if (one == null) n.isOpen ? L('กางอยู่', 'open') : L('พับอยู่', 'folded'),
        ].join(', '),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            child: Row(
              children: [
                // (who works is told by its computer: here nothing turns)
                Face(n.soul.look, size: 32, state: isAsleep ? ChatState.asleep : null, isSilent: n.rows.every((r) => r.isSilent)),
                const SizedBox(width: 12),
                Expanded(
                  child: isLarge
                      ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, if (place.isNotEmpty) where])
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(flex: 3, child: name),
                            if (place.isNotEmpty) ...[const SizedBox(width: 8), Flexible(flex: 2, child: where)],
                          ],
                        ),
                ),
                if (mark != null) ...[const SizedBox(width: 8), StateMark(mark)],
                if (one == null) ...[const SizedBox(width: 6), Sign(n.isOpen ? Icons.expand_less : Icons.expand_more, 20)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One chat in the tree, on a computer ([level] 1) or a side job there (2).
class TreeLeaf extends StatelessWidget {
  const TreeLeaf(
    this.row, {
    super.key,
    required this.name,
    required this.time,
    required this.onTap,
    required this.onMenu,
    this.more = '',
    this.level = 1,
    this.isLast = false,
    this.goesOn = false,
    this.isOn = false,
    this.jobs = 0,
    this.isOpen = false,
    this.onJobs,
  });
  final ChatRow row;
  final String name, more, time;
  final int level;

  /// the last one below its parent; on the second level: the first one goes on below
  final bool isLast, goesOn;
  final bool isOn;

  /// How many side jobs come out under it, and whether they have. 0: there are none, or they show in any case
  final int jobs;
  final bool isOpen;
  final VoidCallback? onJobs;
  final VoidCallback onTap;
  final void Function(Offset at) onMenu;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), isNew = row.isUnread && !isOn, isLarge = hasLargeWords(context);
    final title = Txt(name, level == 1 ? Role.button.weigh(FontWeight.w500) : Role.preview, lines: 1),
        about = Txt(more, Role.preview, color: t.text2, lines: 1);
    final when = When(row, time);
    return CustomPaint(
      painter: _Lines(t.ink(0.24), level, isLast: isLast, goesOn: goesOn),
      child: Padding(
        padding: EdgeInsets.only(left: level == 1 ? 56 : 82, right: 8),
        child: Row(
          children: [
            Expanded(
              child: Press(
                onTap: onTap,
                onMenu: onMenu,
                isOn: isOn,
                radius: T.inner,
                ground: isOn ? t.raised : null,
                label: [
                  name,
                  more,
                  if (isNew) L('ใหม่', 'new'),
                  stateWords(row.state),
                  if (row.isSilent) L('เครื่องไม่ตอบ', 'its computer does not answer'),
                ].where((w) => w.isNotEmpty).join(', '),
                child: Opacity(
                  opacity: row.isSilent ? 0.6 : 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: T.touch),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(9, 4, jobs > 0 ? 4 : 12, 4),
                      child: Row(
                        children: [
                          StateMark(row),
                          const SizedBox(width: 9),
                          Expanded(
                            child: isLarge
                                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, if (more.isNotEmpty) about, when])
                                : Row(
                                    children: [
                                      Flexible(flex: 3, child: title),
                                      if (more.isNotEmpty) ...[const SizedBox(width: 9), Flexible(flex: 2, child: about)],
                                    ],
                                  ),
                          ),
                          if (isNew) ...[const SizedBox(width: 7), Dot(t.accent, size: 9)],
                          if (!isLarge) ...[const SizedBox(width: 8), when],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (jobs > 0)
              Press(
                onTap: onJobs,
                radius: T.inner,
                label: isOpen
                    ? L('ซ่อนงานแยก $jobs', jobs == 1 ? 'Hide 1 side job' : 'Hide $jobs side jobs')
                    : L('แสดงงานแยก $jobs', jobs == 1 ? 'Show 1 side job' : 'Show $jobs side jobs'),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 52, minHeight: T.touch),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Txt('+$jobs', Role.small.weigh(FontWeight.w500), color: t.text2),
                      Sign(isOpen ? Icons.expand_less : Icons.expand_more, 18),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A computer without a chat of its own: only side jobs hang under it.
class TreeSpot extends StatelessWidget {
  const TreeSpot(this.spot, {super.key, required this.isLast});
  final Spot spot;
  final bool isLast;
  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _Lines(T.of(context).ink(0.24), 1, isLast: isLast),
    child: Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.only(left: 65, right: 22),
      child: Row(
        children: [
          Flexible(child: Txt(spot.name, Role.button.weigh(FontWeight.w500), lines: 1)),
          const SizedBox(width: 9),
          Flexible(child: Txt(spot.session, Role.preview, color: T.of(context).text2, lines: 1)),
        ],
      ),
    ),
  );
}

/// Down from the parent, and across to this row.
class _Lines extends CustomPainter {
  const _Lines(this.ink, this.level, {required this.isLast, this.goesOn = false});
  final Color ink;
  final int level;
  final bool isLast, goesOn;

  @override
  void paint(Canvas canvas, Size size) {
    const trunk = 38.5, twig = 73.5;
    final pen = Paint()..color = ink, mid = (size.height / 2).roundToDouble() + 0.5, x = level == 1 ? trunk : twig;
    pen.strokeWidth = 1;
    if (level == 2 && goesOn) canvas.drawLine(const Offset(trunk, 0), Offset(trunk, size.height), pen);
    canvas
      ..drawLine(Offset(x, 0), Offset(x, isLast ? mid : size.height), pen)
      ..drawLine(Offset(x, mid), Offset(x + (level == 1 ? 18 : 9), mid), pen);
  }

  @override
  bool shouldRepaint(_Lines old) => old.ink != ink || old.level != level || old.isLast != isLast || old.goesOn != goesOn;
}
