import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../door/door.dart';
import '../door/trouble.dart';
import '../state/model.dart';
import '../state/starting.dart' show crewsOf;
import '../state/store.dart';
import '../ui/chat_row.dart' show chatMenu, letSleep, rowLine, showDeeds, wakeUp;
import '../ui/face.dart';
import '../ui/details_panel.dart';
import '../ui/home.dart' show ChatGone, Home, ServerChips, Settings, Ways;
import '../ui/list_page.dart' show pagesOf;
import '../ui/new_session.dart' show startSession;
import '../ui/parts.dart';
import '../ui/theme.dart';
import '../ui/tree_view.dart' show ListLook;
import '../words.dart';
import 'groups.dart';

Color inkOf(T t, Doing d) => switch (d) {
  Doing.waits => t.needsDot,
  Doing.works => t.working,
  Doing.finished => t.done,
  Doing.login => t.danger,
  Doing.free => t.text2,
  Doing.asleep => t.text2.withValues(alpha: 0.4),
};

/// Oracle Desk: how many there are, where, and what they do, on one page. A press on somebody brings the chat beside it.
class DeskPage extends StatefulWidget {
  const DeskPage({super.key, required this.one});

  /// What Oracle One would show with the same Mac: its store, its chat and its settings are used here, too.
  final Home one;

  /// from here on a chat has room beside the page
  static const wide = 920.0;
  @override
  State<DeskPage> createState() => _DeskPageState();
}

class _DeskPageState extends State<DeskPage> {
  late final _life = AppLifecycleListener(onStateChange: _follow);
  final _own = ListLook();
  bool _isResting = false;

  /// how many pages lie over this one that are no chat
  int _over = 0;

  /// who is being woken or put to sleep from here
  final Set<String> _turning = {};
  Store get _store => widget.one.store;

  /// what the person has chosen is kept with the language and the Mac, as that of Oracle One
  ListLook get _look => widget.one.look ?? _own;
  DeskBy get _by => DeskBy.values.where((b) => b.name == _look.desk).firstOrNull ?? DeskBy.computers;
  static String _fold(String group) => 'desk:$group';

  static bool get _isDesktop => const {TargetPlatform.macOS, TargetPlatform.windows, TargetPlatform.linux}.contains(defaultTargetPlatform);

  @override
  void initState() {
    super.initState();
    _life;
  }

  @override
  void dispose() {
    _life.dispose();
    _own.dispose();
    super.dispose();
  }

  /// Nobody looks: nothing runs. As in Oracle One (ui/home.dart).
  void _follow(AppLifecycleState s) {
    final isAway = s == AppLifecycleState.hidden || s == AppLifecycleState.paused && !_isDesktop;
    final isBack = s == AppLifecycleState.resumed || s == AppLifecycleState.inactive && _isDesktop;
    if (isAway && !_isResting) {
      _isResting = true;
      _store.rest();
    } else if (isBack && _isResting) {
      _isResting = false;
      _store.comeBack();
    }
  }

  /// A page in the place of this one. While it stands there no chat is open, so that nothing counts as read behind it; afterwards the one
  /// from before is there again, unless another one was opened from in there.
  Future<void> _goTo(Widget page) async {
    final pages = Navigator.of(context), store = _store, before = store.open;
    setState(() => _over++);
    store.open = null;
    await _lay(pages, page);
    if (!mounted) return;
    setState(() => _over--);
    if (store == _store && store.open == null) store.open = before;
  }

  /// What there is to know of a chat: that stays open under it.
  void _details(String id) => _lay(Navigator.of(context), DetailsPanel(store: _store, id: id, onClose: () => Navigator.of(context).pop(), onPage: _goTo));

  Future<void> _lay(NavigatorState pages, Widget page) => pages.push(
    MaterialPageRoute<void>(
      builder: (context) => _Over(
        store: _store,
        child: Scaffold(
          backgroundColor: T.of(context).page,
          body: SafeArea(child: page),
        ),
      ),
    ),
  );

  /// Wakes who sleeps and lets sleep who is awake; once, however often it is pressed.
  Future<void> _turn(ChatRow r) async {
    if (!_turning.add(r.id)) return;
    setState(() {});
    await (r.body.pane.isEmpty ? wakeUp(context, _store, r) : letSleep(context, _store, r));
    _turning.remove(r.id);
    if (mounted) setState(() {});
  }

  void _settings() => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Settings(home: widget.one)));

  void _press(String id) => _store.open = _store.open == id ? null : id;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_store, _look]),
    builder: (context, _) => LayoutBuilder(
      builder: (context, room) {
        final t = T.of(context), open = _over > 0 ? null : _store.open, isWide = room.maxWidth >= DeskPage.wide;
        Widget chat(String id) => KeyedSubtree(
          key: ValueKey('chat $id'),
          child: _store.isListed && _store.row(id) == null
              ? Material(color: t.page, child: ChatGone(() => _store.open = null))
              : widget.one.chat(context, id, Ways(onBack: () => _store.open = null, onDetails: () => _details(id), onPage: _goTo)),
        );
        if (open != null && !isWide) {
          return PopScope(canPop: false, onPopInvokedWithResult: (didPop, _) => didPop ? null : _store.open = null, child: chat(open));
        }
        return Scaffold(
          backgroundColor: t.page,
          body: SafeArea(
            child: Row(
              children: [
                Expanded(child: _page(context)),
                if (open != null) ...[VerticalDivider(width: 1, color: t.raised), SizedBox(width: min(480, room.maxWidth * 0.42), child: chat(open))],
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _page(BuildContext context) {
    final t = T.of(context);
    if (!_store.isListed) {
      final isOff = _store.link.state == LinkState.offline, isStranger = _store.link.trouble?.kind == TroubleKind.unpaired;
      final isPurr = _store.kind == ServerKind.purr;
      // (also here one gets to the settings, and to another server)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              children: [
                Expanded(child: ServerChips.of(widget.one) ?? const SizedBox()),
                RoundButton(Icons.settings_outlined, L('ตั้งค่า', 'Settings'), _settings),
              ],
            ),
          ),
          Expanded(
            child: !isOff
                ? const SkeletonRows()
                : SingleChildScrollView(
                    child: isStranger
                        ? Nothing(
                            Icons.qr_code_scanner,
                            L('ปลายทางไม่รู้จักเครื่องนี้แล้ว', 'It does not know this device any more'),
                            L('จับคู่ใหม่ หรือสลับไปอีกเครื่อง', 'Pair it again, or switch to another one.'),
                            button: switch (widget.one.onPairAgain) {
                              final again? => Pill(L('จับคู่ใหม่', 'Pair again'), again),
                              _ => null,
                            },
                          )
                        : Nothing(
                            Icons.cloud_off_outlined,
                            isPurr ? L('ต่อกับ purrclaws ไม่ได้', 'purrclaws does not answer') : L('ต่อกับ Mac ไม่ได้', 'The Mac does not answer'),
                            isPurr
                                ? L('เปิด purrclaws และ Tailscale ทั้งสองเครื่อง', 'Start purrclaws, and Tailscale on both.')
                                : L('เปิด Oracle One บน Mac และ Tailscale ทั้งสองเครื่อง', 'Open Oracle One on the Mac, and Tailscale on both.'),
                            button: Pill(L('ลองอีกครั้ง', 'Try again'), _store.refresh),
                          ),
                  ),
          ),
        ],
      );
    }
    final rows = deskRows(_store.listing(jobs: true)), groups = deskGroups(rows, _store.hosts, _by);
    final busy = rows.where((r) => doingOf(r).index <= Doing.works.index).toList(), logins = deskLogins(rows), next = deskUnread(rows, _store.open);
    final crews = {for (final c in crewsOf(_store)) c.host};
    Widget group(DeskGroup g, {String? help}) => _Group(
      group: g,
      help: help,
      isUnfolded: _look.turned.contains(_fold(g.id)),
      open: _store.open,
      store: _store,
      turning: _turning,
      onFold: () => _look.turn(_fold(g.id)),
      onPress: _press,
      onTurn: _turn,
      // (only where herdr runs and answers, and somebody is there to open it beside)
      onNew: _by == DeskBy.computers && !g.isLost && crews.contains(g.title) ? () => startSession(context, _store, host: g.title) : null,
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              sliver: SliverList.list(
                children: [
                  _Top(
                    rows: rows,
                    hosts: _store.hosts,
                    link: _store.link,
                    onSettings: _settings,
                    onNew: () => startSession(context, _store),
                    pages: pagesOf(_store),
                    onPage: _goTo,
                    onUnread: next == null ? null : () => _store.open = next.id,
                    onPairAgain: widget.one.onPairAgain,
                  ),
                  if (busy.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    Semantics(header: true, child: Txt(L('กำลังทำ', 'At work'), Role.name)),
                    const SizedBox(height: 8),
                    _AtWork(rows: busy, open: _store.open, onPress: _press),
                  ],
                  if (logins != null) ...[
                    const SizedBox(height: 20),
                    group(
                      logins,
                      help: L('บัญชีของตัวเหล่านี้หลุดจากระบบ เปิดเครื่องนั้นแล้วล็อกอินใหม่', 'Their account is logged out. Log in again on that computer.'),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _Choice(by: _by, onPick: (b) => _look.change(() => _look.desk = b.name)),
                  const SizedBox(height: 12),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              sliver: SliverList.separated(
                itemCount: groups.length,
                separatorBuilder: (_, _) => Divider(height: 1, color: t.raised),
                itemBuilder: (context, i) => group(groups[i]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A page over the Desk. Whoever opens a chat in it wants to see that: then it goes.
class _Over extends StatefulWidget {
  const _Over({required this.store, required this.child});
  final Store store;
  final Widget child;
  @override
  State<_Over> createState() => _OverState();
}

class _OverState extends State<_Over> {
  late final String? _before = widget.store.open;
  ModalRoute<Object?>? _route;

  @override
  void initState() {
    super.initState();
    _before;
    widget.store.addListener(_follow);
  }

  // (a room lies over this one and opens one chat after the other: what it leaves open counts once it is gone)
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
  }

  void _follow() {
    if (mounted && widget.store.open != _before && (_route?.isCurrent ?? false)) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    widget.store.removeListener(_follow);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// One number, on so many computers, and what they do.
class _Top extends StatelessWidget {
  const _Top({
    required this.rows,
    required this.hosts,
    required this.link,
    required this.pages,
    required this.onPage,
    required this.onNew,
    required this.onSettings,
    this.onUnread,
    this.onPairAgain,
  });
  final List<ChatRow> rows;
  final List<HostInfo> hosts;
  final Link link;
  final List<(IconData, String, bool, Widget)> pages;
  final void Function(Widget page) onPage;
  final VoidCallback onNew, onSettings;

  /// to the next one that has finished and was not read. null: there is none
  final VoidCallback? onUnread, onPairAgain;

  /// A button for each where there is room, and else one for all of them.
  List<Widget> _buttons(BuildContext context, {required bool isWide}) {
    final add = RoundButton(Icons.add, L('เปิด session ใหม่', 'New session'), onNew, size: 40);
    final settings = (Icons.settings_outlined, L('ตั้งค่า', 'Settings'));
    if (isWide) {
      return [
        for (final (icon, words, _, page) in pages) RoundButton(icon, words, () => onPage(page), size: 40),
        add,
        RoundButton(settings.$1, settings.$2, onSettings, size: 40),
      ];
    }
    return [
      add,
      Builder(
        builder: (context) => RoundButton(Icons.more_horiz, L('เพิ่มเติม', 'More'), () {
          final box = context.findRenderObject()! as RenderBox;
          showDeeds(context, box.localToGlobal(Offset(0, box.size.height)), [
            [for (final (icon, words, _, page) in pages) (icon: icon, words: words, act: (_, _) async => onPage(page), isDanger: false)],
            [(icon: settings.$1, words: settings.$2, act: (_, _) async => onSettings(), isDanger: false)],
          ]);
        }, size: 40),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), lost = hosts.where((h) => h.isLost).length, awake = rows.where((r) => doingOf(r) != Doing.asleep).length;
    int count(Doing d) => rows.where((r) => doingOf(r) == d).length;
    Widget one(Doing d, String words) {
      final n = count(d);
      return n == 0
          ? const SizedBox.shrink()
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _Tick(d),
                const SizedBox(width: 8),
                Flexible(child: Txt('$n $words', Role.label, color: d == Doing.waits ? t.needs : t.text)),
              ],
            );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                label: L('$awake session บน ${hosts.length} เครื่อง', '$awake sessions on ${hosts.length} computers'),
                excludeSemantics: true,
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  children: [
                    // (it is large enough as it is)
                    Text(
                      '$awake',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: 76, height: 1.1, fontWeight: FontWeight.w700, letterSpacing: -2, color: t.text),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Txt(awake == 1 ? 'session' : L('session', 'sessions'), Role.heading),
                        Txt(L('บน ${hosts.length} เครื่อง', 'on ${hosts.length} computers'), Role.body, color: t.text2),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            ..._buttons(context, isWide: MediaQuery.sizeOf(context).width >= Home.wide),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 24,
          runSpacing: 8,
          children: [
            one(Doing.waits, L('รอคุณ', 'waiting for you')),
            one(Doing.works, L('กำลังทำ', 'working')),
            one(Doing.finished, L('เสร็จแล้ว ยังไม่ได้อ่าน', 'finished, unread')),
            one(Doing.login, L('ต้องล็อกอินใหม่', count(Doing.login) == 1 ? 'needs a new login' : 'need a new login')),
            one(Doing.free, L('ว่าง', 'free')),
            one(Doing.asleep, L('หลับ', 'asleep')),
          ],
        ),
        if (onUnread != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Pill(L('อ่านตัวที่เสร็จแล้ว', 'Read the next finished one'), onUnread, icon: Icons.mark_chat_unread_outlined),
          ),
        if (link.trouble?.kind == TroubleKind.unpaired)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Pill(L('ปลายทางไม่รู้จักเครื่องนี้แล้ว จับคู่ใหม่', 'It does not know this device any more. Pair again'), onPairAgain),
          )
        else if (link.state != LinkState.online)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Txt(L('สายหลุด กำลังต่อใหม่ นี่คือภาพล่าสุด', 'The line is gone and is tried again. This is how it was.'), Role.label, color: t.danger),
          ),
        if (lost > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Txt(
              lost == 1 ? L('1 เครื่องไม่ตอบ', '1 computer does not answer') : L('$lost เครื่องไม่ตอบ', '$lost computers do not answer'),
              Role.label,
              color: t.danger,
            ),
          ),
      ],
    );
  }
}

/// One session.
class _Tick extends StatelessWidget {
  const _Tick(this.doing);
  final Doing doing;
  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 18,
    decoration: BoxDecoration(color: inkOf(T.of(context), doing), borderRadius: BorderRadius.circular(3)),
  );
}

/// Whoever works or waits for the person, large. As many as have room, and the rest in the rows below.
class _AtWork extends StatelessWidget {
  const _AtWork({required this.rows, required this.open, required this.onPress});
  final List<ChatRow> rows;
  final String? open;
  final void Function(String id) onPress;
  static const _each = 148.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      // (two lines of them at most: the page is about everybody)
      final t = T.of(context), across = max(2, room.maxWidth ~/ _each), most = across * 2, shown = rows.length > most ? rows.take(most - 1) : rows;
      final width = room.maxWidth / across;
      return Wrap(
        children: [
          for (final r in shown)
            SizedBox(
              width: width,
              child: Press(
                onTap: () => onPress(r.id),
                label: '${r.name}, ${r.place}, ${rowLine(r)}',
                child: Container(
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
                  decoration: BoxDecoration(color: open == r.id ? t.card : null, borderRadius: BorderRadius.circular(T.corner)),
                  child: Column(
                    children: [
                      Face(r.soul, size: 76, state: r.state, isSilent: r.isSilent, ground: t.page),
                      const SizedBox(height: 14),
                      Txt(r.name, Role.name, lines: 1, align: TextAlign.center),
                      Txt(rowLine(r), Role.small, lines: 1, align: TextAlign.center, color: r.state == ChatState.needsYou ? t.needs : t.working),
                      Txt(r.place, Role.small, lines: 1, align: TextAlign.center, color: t.text2),
                    ],
                  ),
                ),
              ),
            ),
          if (rows.length > shown.length)
            SizedBox(
              width: width,
              height: 120,
              child: Center(child: Txt('+${rows.length - shown.length}', Role.heading, color: t.text2)),
            ),
        ],
      );
    },
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.by, required this.onPick});
  final DeskBy by;
  final void Function(DeskBy) onPick;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final (b, words, icon) in [
        (DeskBy.computers, L('เครื่อง', 'Computers'), Icons.computer_outlined),
        (DeskBy.teams, L('ทีม', 'Teams'), Icons.group_outlined),
        (DeskBy.works, L('งาน', 'Works'), Icons.work_outline),
      ])
        PillChip(words, () => onPick(b), isOn: b == by, icon: icon),
    ],
  );
}

/// A computer, a team or a work: a tick for each session, and everybody in it once it is unfolded.
class _Group extends StatelessWidget {
  const _Group({
    required this.group,
    required this.isUnfolded,
    required this.open,
    required this.store,
    required this.turning,
    required this.onFold,
    required this.onPress,
    required this.onTurn,
    this.onNew,
    this.help,
  });
  final DeskGroup group;
  final bool isUnfolded;
  final String? open;
  final Store store;
  final Set<String> turning;
  final VoidCallback onFold;
  final void Function(String id) onPress;
  final void Function(ChatRow r) onTurn;

  /// a new session on this computer. null: it is not offered here
  final VoidCallback? onNew;

  /// what helps all of them
  final String? help;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), g = group, n = g.rows.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: isUnfolded,
          child: Press(
            onTap: n == 0 ? null : onFold,
            label: '${g.title}, $n',
            child: Opacity(
              opacity: g.isLost ? 0.6 : 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: LayoutBuilder(
                  builder: (context, room) => Row(
                    children: [
                      AnimatedRotation(
                        turns: isUnfolded ? 0.25 : 0,
                        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 160),
                        child: Sign(Icons.chevron_right, 20, color: n == 0 ? Colors.transparent : t.text2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt(g.title, Role.name, lines: 1),
                            if (g.about.isNotEmpty) Txt(g.about, Role.small, lines: 1, color: g.isLost ? t.danger : t.text2),
                          ],
                        ),
                      ),
                      if (room.maxWidth > 420) ...[const SizedBox(width: 16), Expanded(flex: 4, child: _Ticks(g.rows))],
                      const SizedBox(width: 16),
                      Txt('$n', Role.heading),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (isUnfolded && help != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Txt(help!, Role.label, color: t.text2),
          ),
        if (isUnfolded)
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: LayoutBuilder(
              builder: (context, room) {
                final across = max(1, room.maxWidth ~/ 300), width = (room.maxWidth - (across - 1) * 10) / across;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final r in g.rows)
                      SizedBox(
                        key: ValueKey(r.id),
                        width: width,
                        child: _Box(
                          row: r,
                          isOpen: r.id == open,
                          store: store,
                          onPress: () => onPress(r.id),
                          onTurn: turning.contains(r.id) ? null : () => onTurn(r),
                        ),
                      ),
                    if (onNew != null) Pill(L('เปิด session ใหม่ที่นี่', 'New session here'), onNew, icon: Icons.add),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

/// A tick each, as many as have room; who waits first.
class _Ticks extends StatelessWidget {
  const _Ticks(this.rows);
  final List<ChatRow> rows;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: LayoutBuilder(
      builder: (context, room) => Row(
        children: [for (final r in rows.take(room.maxWidth ~/ 10)) Padding(padding: const EdgeInsets.only(right: 3), child: _Tick(doingOf(r)))],
      ),
    ),
  );
}

class _Box extends StatelessWidget {
  const _Box({required this.row, required this.isOpen, required this.store, required this.onPress, required this.onTurn});
  final ChatRow row;
  final bool isOpen;
  final Store store;
  final VoidCallback onPress;

  /// to sleep, or awake. null: that is on its way
  final VoidCallback? onTurn;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), r = row, d = doingOf(r), sleeps = r.body.pane.isEmpty;
    // (as in its menu: the others cannot sleep, and nobody is put to sleep in the middle of something by a slip of the finger)
    final canTurn = store.kind == ServerKind.one && r.body.agent == 'claude' && !r.isSilent && (d == Doing.free || d == Doing.asleep);
    final who = Press(
      onTap: onPress,
      onMenu: (at) => chatMenu(context, store, r, at),
      label: '${r.name}, ${r.place}, ${rowLine(r)}',
      radius: T.small,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Face(r.soul, size: 40, state: r.state, isSilent: r.isSilent, ground: t.card),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Row(
                          children: [
                            Flexible(child: Txt(r.name, Role.name, lines: 1)),
                            if (r.isPinned) ...[const SizedBox(width: 6), Sign(Icons.push_pin, 13, color: t.text2)],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: Txt(r.place, Role.small, lines: 1, align: TextAlign.end, color: t.text2),
                      ),
                    ],
                  ),
                  Txt(
                    rowLine(r),
                    Role.small,
                    lines: 1,
                    color: switch (d) {
                      Doing.waits => t.needs,
                      Doing.works => t.working,
                      Doing.finished => t.done,
                      Doing.login => t.danger,
                      _ => t.text2,
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(T.small),
        border: Border.all(color: isOpen ? t.text2 : t.card),
      ),
      child: Row(
        children: [
          Expanded(child: who),
          if (canTurn)
            RoundButton(
              sleeps ? Icons.light_mode_outlined : Icons.bedtime_outlined,
              sleeps ? L('ปลุก ${r.name}', 'Wake ${r.name}') : L('ให้ ${r.name} หลับ', 'Let ${r.name} sleep'),
              onTurn,
              ground: Colors.transparent,
            ),
        ],
      ),
    );
  }
}
