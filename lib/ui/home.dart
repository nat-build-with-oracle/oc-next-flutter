import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../door/door.dart';
import '../state/model.dart';
import '../state/pairing.dart';
import '../state/store.dart';
import '../words.dart';
import 'arrows.dart';
import 'chat_row.dart' show sure;
import 'details_panel.dart';
import 'form.dart' show closeForm;
import 'list_page.dart';
import 'parts.dart';
import 'privacy_page.dart';
import 'theme.dart';
import 'tree_view.dart' show ListLook;

bool get _isDesktop => const {TargetPlatform.macOS, TargetPlatform.windows, TargetPlatform.linux}.contains(defaultTargetPlatform);

/// What a chat can ask of the window around it.
class Ways {
  const Ways({this.onBack, required this.onDetails, this.hasDetails = false, required this.onPage});

  /// null: the list stands beside it
  final VoidCallback? onBack;

  /// opens what there is to know of it, and closes it again; whether it stands beside it
  final VoidCallback onDetails;
  final bool hasDetails;

  /// a page that takes the place of the chat until somebody goes back
  final void Function(Widget page) onPage;
}

/// The window: whom one can talk to, and the chat; one after the other where it is narrow, side by side where there is room.
class Home extends StatefulWidget {
  const Home({
    super.key,
    required this.store,
    required this.onDisconnect,
    required this.chat,
    this.onPairAgain,
    this.look,
    this.onLang,
    this.onTheme,
    this.language,
    this.theme = ThemeMode.system,
    this.servers = const [],
    this.server,
    this.onSwitch,
    this.onAdd,
  });
  final Store store;

  /// every server this device knows, and the one that stands here
  final List<Pairing> servers;
  final Pairing? server;
  final void Function(Pairing to)? onSwitch;

  /// one more. null: it is not offered
  final VoidCallback? onAdd;

  /// Forget this Mac. The person was asked already.
  final VoidCallback onDisconnect;

  /// The Mac does not know this device any more: pair it anew, and keep what was written. Nobody was asked. null: it is not offered
  final VoidCallback? onPairAgain;

  /// The chat itself.
  final Widget Function(BuildContext context, String id, Ways ways) chat;

  /// how the person has set up the window. null: it is forgotten with it
  final ListLook? look;

  /// null: as the system has it. Without these two the settings do not offer the choice. [onLang] has to set `lang` before it returns.
  final void Function(Lang? to)? onLang;
  final void Function(ThemeMode to)? onTheme;

  /// what is chosen now; null: as the system has it
  final Lang? language;
  final ThemeMode theme;

  /// from here on the list and a chat have room beside each other
  static const wide = 640.0;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final _list = GlobalKey<ListPageState>(), _inner = GlobalKey<NavigatorState>(), _pane = GlobalKey<NavigatorState>();
  final _own = ListLook();
  late final AppLifecycleListener _life = AppLifecycleListener(onStateChange: _follow);
  bool _isResting = false, _isGone = false, _isWide = false;
  String? _open;

  /// Which time a chat was opened: each is a page of its own, also while the last one still slides away.
  int _turn = 0;

  /// The same chat keeps its state when the window gets wide or narrow.
  GlobalKey _chat = GlobalKey();

  /// A page that is neither the list nor a chat. While it stands there no chat is open, so that nothing counts as read behind it; the one it
  /// came over ([_under]) is there again afterwards.
  Widget? _page;
  String? _under;
  GlobalKey _pageKey = GlobalKey();
  int _pageTurn = 0;

  ModalRoute<Object?>? _route;

  Store get _store => widget.store;
  ListLook get _look => widget.look ?? _own;

  @override
  void initState() {
    super.initState();
    _read();
    _store.addListener(_news);
    _look.addListener(_looks);
    _life;
    if (WidgetsBinding.instance.lifecycleState case final s?) _follow(s);
  }

  // (this comes again when something comes to lie over the window, and when it goes)
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _read();
  }

  @override
  void didUpdateWidget(Home old) {
    super.didUpdateWidget(old);
    (old.look ?? _own).removeListener(_looks);
    _look.addListener(_looks);
    if (old.store == _store) return;
    _page = _under = null;
    old.store.removeListener(_news);
    _store.addListener(_news);
    _isResting = false;
    _read();
  }

  /// all of it, for the keys
  final _all = FocusScopeNode();

  @override
  void dispose() {
    _life.dispose();
    _store.removeListener(_news);
    _look.removeListener(_looks);
    _own.dispose();
    _all.dispose();
    super.dispose();
  }

  /// true: something changed that is seen here
  bool _read() {
    // Whoever opens a chat wants to see it, wherever that was pressed. (A room lies over all of this and opens one chat after the other:
    // behind it nothing changes)
    final hadPage = _page != null;
    if (hadPage && !(_route?.isCurrent ?? true)) return false;
    if (_store.open != null) _page = _under = null;
    final open = _store.open ?? _under, isGone = open != null && _store.isListed && _store.row(open) == null;
    if (open == _open && isGone == _isGone) return hadPage && _page == null;
    if (open != _open) {
      _chat = GlobalKey();
      if (_open == null) _turn++;
    }
    _open = open;
    _isGone = isGone;
    return true;
  }

  // the list and the chat follow the store themselves
  void _news() {
    if (_read()) setState(() {});
  }

  void _looks() => setState(() {});

  /// Nobody looks: nothing runs. A window on a desktop that has lost the keyboard can still be seen.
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

  void _back() => _store.open = null;

  void _goTo(Widget page) {
    final under = _store.open ?? _under;
    setState(() {
      _page = page;
      _under = under;
      _pageKey = GlobalKey();
      _pageTurn++;
    });
    _store.open = null;
  }

  void _leavePage() {
    final under = _under;
    setState(() => _page = _under = null);
    _store.open = under;
  }

  /// One step back: out of what lies over the page, out of the page, or out of the chat.
  void _stepBack() {
    if (_page == null) return _back();
    (_isWide ? _pane : _inner).currentState?.maybePop();
  }

  bool get _isRoomy => MediaQuery.sizeOf(context).width >= T.roomy;

  /// The details stand beside the chat where there is room for three, and lie over it where there is not.
  void _details() {
    final id = _open;
    if (id == null || _page != null) return;
    if (_isRoomy) return _look.change(() => _look.details = !_look.details);
    BuildContext? sheet;
    // whoever opens another chat wants to see it: a side job that was made or ended from here
    void follow() {
      if (sheet case final c? when c.mounted && _store.open != id) closeForm(c);
    }

    final store = _store..addListener(follow);
    _sheet((context) {
      sheet = context;
      void close() => Navigator.pop(context);
      return DetailsPanel(
        store: _store,
        id: id,
        onClose: close,
        onOpen: (id) {
          close();
          _store.open = id;
        },
        onPage: (page) {
          close();
          _goTo(page);
        },
      );
    }).whenComplete(() => store.removeListener(follow));
  }

  void _search() {
    if (!_isWide) {
      setState(() => _page = _under = null);
      _back();
      // (behind a page no chat is open, so that is no news of the store)
      _news();
    }
    // (the list gets the keys only when it is on top again)
    WidgetsBinding.instance.addPostFrameCallback((_) => _list.currentState?.search());
  }

  void _settings() => _sheet((_) => Settings(home: widget));

  Future<void> _sheet(WidgetBuilder build) {
    final page = Lifted(child: Builder(builder: build));
    if (_isWide) {
      return showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(T.field)),
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
          child: page,
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      builder: (_) => page,
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width, isApple = defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.iOS;
    _isWide = width >= Home.wide;
    return CallbackShortcuts(
      bindings: {
        // (on Apple's systems ⌥ with an arrow goes from paragraph to paragraph in a text field)
        SingleActivator(LogicalKeyboardKey.arrowUp, alt: true, meta: isApple): () => _list.currentState?.step(-1),
        SingleActivator(LogicalKeyboardKey.arrowDown, alt: true, meta: isApple): () => _list.currentState?.step(1),
        SingleActivator(LogicalKeyboardKey.keyK, meta: isApple, control: !isApple): _search,
        SingleActivator(LogicalKeyboardKey.keyI, meta: isApple, control: !isApple): _details,
        if (_page != null || !_isWide && _open != null) const SingleActivator(LogicalKeyboardKey.escape): _stepBack,
      },
      // the keys work from the start, before anything was touched
      child: FocusScope(
        node: _all,
        autofocus: true,
        onKeyEvent: (_, e) => leaveEmpty(_all, e),
        child: Scaffold(
          backgroundColor: T.of(context).side,
          body: _isWide ? Builder(builder: (context) => _beside(context, width)) : _stacked(),
        ),
      ),
    );
  }

  Widget _listPage() => ListPage(
    key: _list,
    store: _store,
    isBeside: _isWide,
    look: _look,
    onSettings: _settings,
    onPairAgain: widget.onPairAgain,
    onPage: _goTo,
    page: _page,
    servers: ServerChips.of(widget),
  );

  Widget _chatPage(String id) {
    final back = _isWide ? null : _back;
    final ways = Ways(onBack: back, onDetails: _details, hasDetails: _isRoomy && _look.details, onPage: _goTo);
    return KeyedSubtree(
      key: _chat,
      child: Material(color: T.of(context).page, child: _isGone ? ChatGone(back) : widget.chat(context, id, ways)),
    );
  }

  Widget _pagePage(Widget page) => KeyedSubtree(
    key: _pageKey,
    child: Material(color: T.of(context).page, child: page),
  );

  Widget _stacked() {
    final page = ValueKey('chat $_turn');
    return NavigatorPopHandler(
      enabled: _open != null || _page != null,
      onPopWithResult: (_) => _inner.currentState?.maybePop(),
      child: Navigator(
        key: _inner,
        pages: [
          MaterialPage(key: const ValueKey('list'), child: _listPage()),
          if (_open case final id?) MaterialPage(key: page, child: _chatPage(id)),
          if (_page case final p?) MaterialPage(key: ValueKey('page $_pageTurn'), child: _pagePage(p)),
        ],
        // the swipe or the button of the system; one that we took away ourselves is none of the open one any more
        onDidRemovePage: (gone) {
          if (gone.key == ValueKey('page $_pageTurn') && _page != null) return _leavePage();
          if (gone.key == ValueKey('chat $_turn') && _open != null && _page == null) _back();
        },
      ),
    );
  }

  /// [context]: inside the Scaffold, which has taken the keyboard off already. With the one around it the chat would make room for it twice.
  Widget _beside(BuildContext context, double width) {
    final t = T.of(context), id = _open, page = _page, hasDetails = width >= T.roomy && _look.details && id != null && page == null;
    // the chat keeps 320
    final most = width - 320 - (hasDetails ? T.details : 0),
        side = (_look.side ?? (width < 700 ? T.listNarrow : T.list)).clamp(280.0, most.clamp(280.0, 520.0));
    final chat = id != null
        ? _chatPage(id)
        : ColoredBox(
            color: t.page,
            child: Center(
              child: SingleChildScrollView(
                child: Nothing(
                  Icons.forum_outlined,
                  L('เลือกแชทจากรายชื่อ', 'Pick a chat from the list'),
                  L('แตะชื่อ oracle หรือเครื่องที่มันอยู่', 'Tap an oracle, or a computer it is on'),
                ),
              ),
            ),
          );
    // (always in a place of its own: a chat that is moved while somebody writes in it loses the hand)
    final pane = NavigatorPopHandler(
      enabled: page != null,
      onPopWithResult: (_) => _pane.currentState?.maybePop(),
      child: Navigator(
        key: _pane,
        // (an arrow at its edge leads back to the list)
        routeDirectionalTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
        pages: [
          MaterialPage(key: const ValueKey('chat'), child: chat),
          if (page != null) MaterialPage(key: ValueKey('page $_pageTurn'), child: _pagePage(page)),
        ],
        onDidRemovePage: (gone) {
          if (gone.key == ValueKey('page $_pageTurn') && _page != null) _leavePage();
        },
      ),
    );
    return Stack(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: side,
              child: MediaQuery.removePadding(context: context, removeRight: true, child: _listPage()),
            ),
            ColoredBox(color: t.ink(0.12), child: const SizedBox(width: 0.5)),
            Expanded(
              child: MediaQuery.removePadding(context: context, removeLeft: true, removeRight: hasDetails, child: pane),
            ),
            if (hasDetails) ...[
              ColoredBox(color: t.ink(0.12), child: const SizedBox(width: 0.5)),
              SizedBox(
                width: T.details,
                child: MediaQuery.removePadding(
                  context: context,
                  removeLeft: true,
                  child: DetailsPanel(store: _store, id: id, onClose: _details, onPage: _goTo),
                ),
              ),
            ],
          ],
        ),
        if (_isDesktop)
          Positioned(
            key: const ValueKey('edge'),
            left: side - 4,
            top: 0,
            bottom: 0,
            width: 8,
            child: MouseRegion(
              cursor: SystemMouseCursors.resizeColumn,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) =>
                    setState(() => _look.side = (context.findRenderObject()! as RenderBox).globalToLocal(d.globalPosition).dx.clamp(280, 520)),
                // (it is kept once, and not with every step)
                onHorizontalDragEnd: (_) => _look.change(() {}),
              ),
            ),
          ),
      ],
    );
  }
}

/// From one server to the other and back with one press. Only where there are several.
class ServerChips extends StatelessWidget {
  const ServerChips(this.servers, this.now, this.onSwitch, {super.key});
  final List<Pairing> servers;
  final Pairing? now;
  final void Function(Pairing to) onSwitch;

  static ServerChips? of(Home home) => switch (home.onSwitch) {
    final to? when home.servers.length > 1 => ServerChips(home.servers, home.server, to),
    _ => null,
  };

  @override
  Widget build(BuildContext context) => SideScroll(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: Row(
      children: [
        for (final (i, p) in servers.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          PillChip(p.name, () => onSwitch(p), isOn: p.address == now?.address, icon: serverIcon(p.kind), label: '${p.name}, ${p.kind.app}'),
        ],
      ],
    ),
  );
}

IconData serverIcon(ServerKind k) => k == ServerKind.purr ? Icons.pets_outlined : Icons.desktop_mac_outlined;

/// The open one is no longer there.
class ChatGone extends StatelessWidget {
  const ChatGone(this.onBack, {super.key});
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: SingleChildScrollView(
        child: Nothing(
          Icons.speaker_notes_off_outlined,
          L('แชทนี้ไม่อยู่แล้ว', 'This chat is not there any more'),
          L('pane ของมันปิดไปแล้ว หรือเริ่มเซสชันใหม่', 'Its pane was closed, or another session goes on in it'),
          button: onBack == null ? null : Pill(L('ดูแชททั้งหมด', 'Show all chats'), onBack, kind: PillKind.ink),
        ),
      ),
    ),
  );
}

/// Which Mac this is, the language and the look. Everything works at once. ios/One/SettingsView.swift.
class Settings extends StatefulWidget {
  const Settings({super.key, required this.home});
  final Home home;
  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  late Lang? _lang = widget.home.language;
  late ThemeMode _theme = widget.home.theme;

  Future<void> _leave() async {
    final mac = widget.home.server?.name ?? widget.home.store.mac?.machine ?? 'Mac', pages = Navigator.of(context);
    final yes = await sure(
      context,
      L('ออกจาก $mac?', 'Leave $mac?'),
      widget.home.store.kind == ServerKind.purr
          ? L('แชทยังอยู่ครบ จะต่อกลับต้องใส่ที่อยู่อีกครั้ง', 'The chats stay. To come back, connect with its address once more.')
          : L('แชทยังอยู่ครบ จะต่อกลับต้องสแกน QR อีกครั้ง', 'The chats stay. To come back, scan the code once more.'),
      L('เลิกเชื่อมต่อ', 'Disconnect'),
      isDanger: true,
    );
    if (!yes || !mounted) return;
    pages.pop();
    widget.home.onDisconnect();
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), home = widget.home;
    return ColoredBox(
      color: t.side,
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(16, 8, 16, 28 + MediaQuery.paddingOf(context).bottom),
        children: [
          Row(
            children: [
              Expanded(child: Semantics(header: true, child: Txt(L('ตั้งค่า', 'Settings'), Role.heading))),
              RoundButton(Icons.close, L('ปิด', 'Close'), () => Navigator.pop(context)),
            ],
          ),
          const SizedBox(height: 12),
          ListenableBuilder(listenable: home.store, builder: (context, _) => _mac(home.store)),
          if (ServerChips.of(home) != null || home.onAdd != null) ...[
            const SizedBox(height: 12),
            PaperCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (ServerChips.of(home) != null) ...[
                    Txt(L('สลับไปที่', 'Switch to'), Role.body),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final p in home.servers)
                          PillChip(
                            '${p.name} · ${p.kind.app}',
                            () {
                              Navigator.pop(context);
                              home.onSwitch!(p);
                            },
                            isOn: p.address == home.server?.address,
                            icon: serverIcon(p.kind),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (home.onAdd case final add?)
                    Pill(L('เพิ่ม Mac หรือ purrclaws…', 'Add a Mac or purrclaws…'), () {
                      Navigator.pop(context);
                      add();
                    }, isWide: true),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          if (home.onLang case final onLang?)
            _choice<Lang?>(L('ภาษา', 'Language'), _lang, [(null, L('ตามเครื่อง', 'Automatic')), (Lang.th, 'ไทย'), (Lang.en, 'English')], (v) {
              onLang(v);
              setState(() => _lang = v);
            }),
          if (home.onTheme case final onTheme?)
            _choice(
              L('หน้าจอ', 'Appearance'),
              _theme,
              [(ThemeMode.system, L('ตามเครื่อง', 'Automatic')), (ThemeMode.light, L('สว่าง', 'Light')), (ThemeMode.dark, L('มืด', 'Dark'))],
              (v) {
                onTheme(v);
                setState(() => _theme = v);
              },
            ),
          Pill(PrivacyPage.title, () => PrivacyPage.open(context), isWide: true),
        ],
      ),
    );
  }

  Widget _mac(Store store) {
    final t = T.of(context), mac = store.mac;
    final (words, ink) = switch (store.link.state) {
      LinkState.online => (L('ต่ออยู่', 'Connected'), t.success),
      LinkState.connecting => (L('กำลังต่อ', 'Connecting'), t.text2),
      LinkState.offline => (L('ต่อไม่ติด กำลังลองใหม่ให้เอง', 'Not connected. It keeps trying.'), t.needs),
    };
    return PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: t.ink(0.06), shape: BoxShape.circle),
                child: Icon(serverIcon(store.kind), size: 22, color: t.text),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Txt(store.kind == ServerKind.purr ? widget.home.server?.name ?? 'purrclaws' : mac?.machine ?? 'Mac', Role.name),
                    if (mac?.version case final v?) Txt('${store.kind.app} $v', Role.small, color: t.text2),
                    Txt(words, Role.small.weigh(FontWeight.w500), color: ink),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Pill(L('เลิกเชื่อมต่อ…', 'Disconnect…'), _leave, kind: PillKind.danger, isWide: true),
        ],
      ),
    );
  }

  Widget _choice<V>(String name, V now, List<(V, String)> all, void Function(V) pick) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: PaperCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Txt(name, Role.body),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [for (final (v, words) in all) PillChip(words, () => pick(v), isOn: v == now)]),
        ],
      ),
    ),
  );
}
