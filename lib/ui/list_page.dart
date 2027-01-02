import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../door/door.dart';
import '../door/trouble.dart';
import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';
import 'arrows.dart';
import 'canvas_page.dart';
import 'chat_row.dart';
import 'mission_view.dart';
import 'new_session.dart';
import 'parts.dart';
import 'rooms_page.dart';
import 'theme.dart';
import 'tree_view.dart';

/// The pages that are neither a chat nor the list, and whether one of them is the one that stands there [now]. What this Mac does not know is
/// not there.
List<(IconData, String, bool, Widget)> pagesOf(Store store, {Widget? now}) => [
  if (hasMissions(store)) (Icons.flag_outlined, L('ภารกิจ', 'Missions'), now is MissionsPage, MissionsPage(store: store)),
  // (a room is made of panes in herdr)
  if (store.kind == ServerKind.one) (Icons.grid_view_outlined, L('ห้อง', 'Rooms'), now is RoomsPage, RoomsPage(store: store)),
  if (hasCanvases(store))
    (
      Icons.draw_outlined,
      L('กระดานของคุณ', 'Your canvas'),
      switch (now) {
        CanvasPage(of: '') => true,
        _ => false,
      },
      CanvasPage(store: store, of: '', title: L('กระดานของคุณ', 'Your canvas')),
    ),
];

/// Whom one can talk to: what waits, then a tree of oracles and the computers they are on, or the chats of lately and every oracle by
/// name. ios/One/ListView.swift.
class ListPage extends StatefulWidget {
  const ListPage({
    super.key,
    required this.store,
    required this.onSettings,
    required this.onPairAgain,
    this.look,
    this.onPage,
    this.page,
    this.isBeside = false,
    this.servers,
  });
  final Store store;

  /// the way from one server to another, over everything else
  final Widget? servers;
  final VoidCallback onSettings;

  /// null: it keeps its own, for as long as it stands there
  final ListLook? look;

  /// Where the pages go that are neither a chat nor the list, and the one that stands there now. null: there are no ways to them
  final void Function(Widget page)? onPage;
  final Widget? page;

  /// null: it is not offered
  final VoidCallback? onPairAgain;

  /// A chat stands beside it: the open one is marked, and there is no title.
  final bool isBeside;
  @override
  State<ListPage> createState() => ListPageState();
}

class ListPageState extends State<ListPage> {
  final _words = TextEditingController(), _search = FocusNode(), _scroll = ScrollController();
  final _opened = <String>{};
  String? _host;
  bool _atWork = false, _isSeen = true, _isTrying = false;

  List<ListLine> _lines = const [];
  final _keys = <String, GlobalKey>{};
  final _made = <String, (Object, Widget)>{};
  Lang _madeIn = lang;

  final _own = ListLook();

  Store get _store => widget.store;
  ListLook get _look => widget.look ?? _own;

  @override
  void initState() {
    super.initState();
    _store.addListener(_news);
    _look.addListener(_news);
  }

  @override
  void didUpdateWidget(ListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final was = oldWidget.look ?? _own;
    if (was != _look) {
      was.removeListener(_news);
      _look.addListener(_news);
    }
    if (oldWidget.store == _store) return;
    oldWidget.store.removeListener(_news);
    _store.addListener(_news);
    _made.clear();
  }

  // under an open chat nobody sees the list: it is put together again when it comes back, and not with every piece of news
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isSeen = TickerMode.valuesOf(context).enabled;
  }

  void _news() {
    if (_isSeen) setState(() {});
  }

  @override
  void dispose() {
    _store.removeListener(_news);
    _look.removeListener(_news);
    _own.dispose();
    _words.dispose();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// To the field of the search, with what stands there ready to be written over.
  void search() {
    _search.requestFocus();
    _words.selection = TextSelection(baseOffset: 0, extentOffset: _words.text.length);
  }

  /// The chat above or below the open one, as the list has them.
  void step(int by) {
    _lines = _all();
    final ids = {for (final l in _lines) ?l.chat}.toList();
    if (ids.isEmpty) return;
    final at = ids.indexOf(_store.open ?? ''), to = at < 0 ? (by > 0 ? 0 : ids.length - 1) : at + by;
    if (to < 0 || to >= ids.length) return;
    _store.open = ids[to];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final line = _lines.where((l) => l.chat == ids[to]).firstOrNull, place = _keys[line?.key]?.currentContext;
      if (!mounted || !_isSeen || place == null) return;
      for (final edge in const [ScrollPositionAlignmentPolicy.keepVisibleAtEnd, ScrollPositionAlignmentPolicy.keepVisibleAtStart]) {
        Scrollable.ensureVisible(place, alignmentPolicy: edge);
      }
    });
  }

  void _leaveSearch() {
    setState(_words.clear);
    _search.unfocus();
  }

  Future<void> _refresh() async {
    try {
      await _store.refresh();
    } on DoorTrouble {
      // the card on top says what is wrong
    }
  }

  Future<void> _try() async {
    setState(() => _isTrying = true);
    await _refresh();
    if (mounted) setState(() => _isTrying = false);
  }

  void _menu(String id, Offset at) {
    if (_store.row(id) case final row?) chatMenu(context, _store, row, at);
  }

  // ── what stands in it ──

  ListLine _plain(String key, Widget Function() build) => (key: key, chat: null, sign: null, build: build);

  ListLine _chat(String part, ChatRow r, {bool isPlace = false}) {
    final time = timeOf(r), isOn = widget.isBeside && r.id == _store.open;
    void tap() => _store.open = r.id;
    void menu(Offset at) => _menu(r.id, at);
    return (
      key: '$part/${r.id}',
      chat: r.id,
      sign: (rowSign(r), time, isOn),
      build: () => isPlace ? PlaceLine(r, time: time, isOn: isOn, onTap: tap, onMenu: menu) : ChatLine(r, time: time, isOn: isOn, onTap: tap, onMenu: menu),
    );
  }

  List<ListLine> _all() {
    // (a computer that was taken away on the Mac does not keep the list empty)
    final host = _store.hosts.any((h) => h.host == _host) ? _host : null;
    // (the tree knows all side jobs: it says how many there are under each computer)
    final isTree = _look.asTree, list = _store.listing(host: host, words: _words.text.trim(), jobs: _look.jobs || isTree);
    final trouble = _store.link.state == LinkState.offline;
    final said = _words.text.trim();
    return [
      if (trouble) _plain('trouble', _trouble),
      if (list.found case final found?) ...[
        for (final r in found) _chat('found', r),
        if (found.isEmpty)
          _plain(
            'nothing',
            () => Nothing(
              Icons.search,
              L('ไม่พบ “$said”', 'Nothing for “$said”'),
              L('ลองชื่อ oracle ชื่อเครื่อง หรือเรื่องที่คุย พิมพ์หลายคำต่อกันได้', 'Try a name, a computer or a subject, or several of them together'),
            ),
          ),
      ] else ...[
        if (list.needs.isNotEmpty) _plain('needs', () => SectionHead(L('รอคุณตอบ', 'Waiting for you'), color: T.of(context).needs)),
        for (final r in list.needs) _chat('needs', r),
        if (!isTree && list.recent.isNotEmpty) _plain('recent', () => SectionHead(L('คุยล่าสุด', 'Recent'))),
        if (!isTree)
          for (final r in list.recent) _chat('recent', r),
        if (list.all.isNotEmpty) ..._souls(list.all) else if (_store.isListed) _plain('nobody', () => _nobody(host)),
        // without a line the card on top says why nobody is here: nothing is on its way
        if (list.all.isEmpty && !_store.isListed && !trouble) _plain('waits', () => const SkeletonRows()),
      ],
    ];
  }

  Iterable<ListLine> _souls(List<SoulRow> all) sync* {
    final working = all.where((s) => s.isWorking).toList(), only = _atWork && working.isNotEmpty, n = working.length;
    yield _plain(
      'all',
      () => SectionHead(
        only ? L('กำลังทำ $n', 'At work $n') : L('ทั้งหมด ${all.length}', 'All ${all.length}'),
        // while nobody works there is nothing to choose
        side: working.isEmpty
            ? null
            : Press(
                onTap: () => setState(() => _atWork = !_atWork),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: T.touch, maxWidth: 170),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Txt(only ? L('ดูทั้งหมด', 'Show all') : L('กำลังทำ $n', '$n at work'), Role.label, color: T.of(context).accentText),
                    ),
                  ),
                ),
              ),
      ),
    );
    if (_look.asTree) {
      yield* treeLines(
        only ? working : all,
        _look,
        here: hereOf(all),
        open: _store.open,
        isBeside: widget.isBeside,
        onOpen: (id) => _store.open = id,
        onMenu: _menu,
      );
    }
    for (final s in _look.asTree ? const <SoulRow>[] : (only ? working : all)) {
      final one = s.chats.length == 1 ? s.chats.first.id : null, isOn = widget.isBeside && one != null && one == _store.open;
      final isOpen = one == null && _opened.contains(s.look.id);
      yield (
        key: 'soul/${s.look.id}',
        chat: one,
        sign: (SoulLine.sign(s), one, isOn, isOpen),
        build: () => SoulLine(
          s,
          isOn: isOn,
          isOpen: isOpen,
          onTap: () => one != null ? _store.open = one : setState(() => _opened.remove(s.look.id) || _opened.add(s.look.id)),
          onMenu: one == null ? null : (at) => _menu(one, at),
        ),
      );
      if (isOpen) {
        for (final r in s.chats) {
          yield _chat('place', r, isPlace: true);
        }
      }
    }
    yield _plain('foot', _foot);
  }

  Widget _nobody(String? host) => Nothing(
    Icons.hive_outlined,
    host == null ? L('ยังไม่มี oracle', 'No oracles yet') : L('ไม่มีใครอยู่ที่ $host', 'Nobody is at $host'),
    _store.kind == ServerKind.purr
        ? L('แมวในทีมของ purrclaws จะขึ้นที่นี่เอง', 'The cats in the teams of purrclaws show up here by themselves')
        : L('oracle ที่เปิดอยู่ใน herdr จะขึ้นที่นี่เอง', 'Oracles that are open in herdr show up here by themselves'),
  );

  /// Why there is no line, and the one thing that helps.
  Widget _trouble() {
    final t = T.of(context),
        kind = _store.link.trouble?.kind,
        mac = _store.mac?.machine ?? (_store.kind == ServerKind.purr ? 'purrclaws' : 'Mac'),
        isStranger = kind == TroubleKind.unpaired;
    final (icon, words) = switch (kind) {
      TroubleKind.unpaired => (Icons.qr_code_scanner, L('$mac ไม่รู้จักเครื่องนี้แล้ว', '$mac does not know this device any more')),
      TroubleKind.shut => (
        Icons.web_asset_off,
        _store.kind == ServerKind.purr
            ? L('purrclaws ไม่ได้ทำงานอยู่ เปิดแล้วจะต่อเอง', 'purrclaws does not run. Start it, and this connects by itself.')
            : L('Oracle One ปิดอยู่บน $mac เปิดไว้แล้วจะต่อเอง', 'Oracle One is not open on $mac. Open it there, and this connects by itself.'),
      ),
      TroubleKind.notOracleOne => (
        Icons.help_outline,
        _store.kind == ServerKind.purr
            ? L('มีคนตอบ แต่ไม่ใช่ purrclaws', 'Something answers, but it is not purrclaws.')
            : L('มีคนตอบ แต่ไม่ใช่ Oracle One ดูว่ามันเปิดอยู่บน $mac', 'Something answers, but it is not Oracle One. Check that it is open on $mac.'),
      ),
      _ => (
        Icons.wifi_off,
        L(
          'ต่อ $mac ไม่ติด กำลังลองใหม่ให้เอง ดูว่า Tailscale เปิดอยู่ทั้งสองเครื่อง',
          'No connection to $mac. It keeps trying. Check that Tailscale is on here and there.',
        ),
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: PaperCard(
        padding: const EdgeInsets.all(12),
        ring: t.needs.withValues(alpha: 0.35),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: t.needs.withValues(alpha: 0.14), shape: BoxShape.circle),
              child: Icon(icon, size: 20, color: t.needs),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(liveRegion: true, child: Txt(words, Role.preview)),
                  if (!isStranger || widget.onPairAgain != null) const SizedBox(height: 10),
                  if (!isStranger)
                    Pill(_isTrying ? L('กำลังลอง…', 'Trying…') : L('ลองตอนนี้', 'Try now'), _try, isBusy: _isTrying)
                  else if (widget.onPairAgain case final again?)
                    Pill(L('จับคู่ใหม่', 'Pair again'), again),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// which computers do not answer, and which version the Mac has
  Widget _foot() {
    final t = T.of(context), lost = _store.hosts.where((h) => h.isLost).map((h) => h.host).join(', ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (lost.isNotEmpty)
            Row(
              children: [
                Sign(Icons.wifi_off, 14, color: t.needs),
                const SizedBox(width: 8),
                Flexible(child: Txt(L('$lost ไม่ตอบ', '$lost: no answer'), Role.small, color: t.text2)),
              ],
            ),
          if (_store.mac?.version case final v?) Txt(v, Role.small, color: t.text2),
        ],
      ),
    );
  }

  // ── how it is put together ──

  Widget _line(int i) {
    final l = _lines[i], sign = l.sign, key = _keys[l.key] ??= GlobalKey();
    if (sign == null) return KeyedSubtree(key: key, child: l.build());
    final old = _made[l.key];
    if (old != null && old.$1 == sign) return old.$2;
    final made = KeyedSubtree(key: key, child: l.build());
    _made[l.key] = (sign, made);
    return made;
  }

  @override
  Widget build(BuildContext context) {
    _lines = _all();
    final there = {for (final l in _lines) l.key};
    _keys.removeWhere((k, _) => !there.contains(k));
    _made.removeWhere((k, _) => _madeIn != lang || !there.contains(k));
    _madeIn = lang;
    final list = ListView.builder(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: 12 + MediaQuery.paddingOf(context).bottom),
      itemCount: _lines.length,
      itemBuilder: (_, i) => _line(i),
      findChildIndexCallback: (key) {
        final i = _lines.indexWhere((l) => identical(_keys[l.key], key));
        return i < 0 ? null : i;
      },
    );
    final t = T.of(context);
    return ColoredBox(
      color: t.side,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ?widget.servers,
            _top(),
            if (_store.hosts.length > 1) _chips(),
            Expanded(
              child: RefreshIndicator(color: t.text, backgroundColor: t.sheet, onRefresh: _refresh, child: list),
            ),
          ],
        ),
      ),
    );
  }

  Widget _switch(IconData icon, String words, bool isOn, VoidCallback onTap) {
    final t = T.of(context);
    return RoundButton(icon, words, onTap, isOn: isOn, ground: isOn ? t.text : null, ink: isOn ? t.onInk : null);
  }

  /// The one that stands there stays: begun anew it would lose what somebody writes in it.
  void _goTo(Widget page, {required bool isOn}) => isOn ? null : widget.onPage?.call(page);

  String get _jobsWords => _look.jobs ? L('ซ่อนงานแยก (worktree)', 'Hide side jobs (worktrees)') : L('แสดงงานแยก (worktree)', 'Show side jobs (worktrees)');
  void _jobsTurn() => _look.change(() => _look.jobs = !_look.jobs);

  /// What there is no room for in the head.
  Widget _more({required bool hasJobs}) => Builder(
    builder: (context) => RoundButton(Icons.more_horiz, L('เพิ่มเติม', 'More'), () {
      final box = context.findRenderObject()! as RenderBox, onPage = widget.onPage;
      showDeeds(context, box.localToGlobal(Offset(0, box.size.height)), [
        if (onPage != null)
          [
            for (final (icon, words, isOn, page) in pagesOf(_store, now: widget.page))
              (icon: icon, words: words, act: (_, _) async => _goTo(page, isOn: isOn), isDanger: false),
          ],
        if (hasJobs) [(icon: Icons.call_split, words: _jobsWords, act: (_, _) async => _jobsTurn(), isDanger: false)],
      ]);
    }),
  );

  Widget _top() => Padding(
    padding: EdgeInsets.fromLTRB(16, 4, widget.isBeside ? 16 : 10, 4),
    child: Column(
      children: [
        LayoutBuilder(builder: (context, room) => _buttons(context, room.maxWidth)),
        const SizedBox(height: 6),
        // (made anew when the window gets wide or narrow: one that is moved to below an open chat would paint before it has a place)
        Padding(
          key: ValueKey(widget.isBeside),
          padding: EdgeInsets.only(right: widget.isBeside ? 0 : 6),
          child: _field(),
        ),
      ],
    ),
  );

  Widget _buttons(BuildContext context, double width) {
    final onPage = widget.onPage,
        isBeside = widget.isBeside,
        pages = onPage == null || !isBeside ? const <(IconData, String, bool, Widget)>[] : pagesOf(_store, now: widget.page);
    // beside a chat there is room for a button for each, down to a list that was made narrow
    final fits = isBeside && width >= (4 + pages.length) * T.touch;
    final host = _store.hosts.any((h) => h.host == _host) ? _host : null;
    return Row(
      children: [
        if (fits && onPage != null)
          for (final (icon, words, isOn, page) in pages) _switch(icon, words, isOn, () => _goTo(page, isOn: isOn)),
        if (isBeside)
          const Spacer()
        else
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              // (large letters beside the buttons: smaller, and never cut)
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Semantics(header: true, child: Txt(L('แชท', 'Chats'), Role.title, lines: 1)),
              ),
            ),
          ),
        _switch(
          Icons.account_tree_outlined,
          _look.asTree ? L('แสดงเป็นรายชื่อ', 'Show as a list') : L('แสดงเป็นต้นไม้ แยกตามเครื่อง', 'Show as a tree, by computer'),
          _look.asTree,
          () => _look.change(() => _look.asTree = !_look.asTree),
        ),
        if (isBeside) _switch(Icons.call_split, _jobsWords, _look.jobs, _jobsTurn),
        RoundButton(Icons.settings_outlined, L('ตั้งค่า', 'Settings'), widget.onSettings),
        RoundButton(
          Icons.add,
          _store.kind == ServerKind.purr ? L('แชทใหม่', 'New chat') : L('เปิด session ใหม่', 'New session'),
          () => startSession(context, _store, host: host),
        ),
        if (!isBeside || !fits && onPage != null) _more(hasJobs: !isBeside),
      ],
    );
  }

  Widget _field() {
    final t = T.of(context), style = Role.body.style(t.text);
    OutlineInputBorder edge(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(T.touch / 2),
      borderSide: BorderSide(color: c, width: 1.5),
    );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _leaveSearch},
      child: LeavesField(
        _words,
        child: TextField(
          controller: _words,
          focusNode: _search,
          onChanged: (_) => setState(() => _scroll.hasClients ? _scroll.jumpTo(0) : null),
          // Enter: the first one that was found
          onSubmitted: (_) {
            final first = _words.text.trim().isEmpty ? null : _all().where((l) => l.chat != null).firstOrNull;
            if (first != null) _store.open = first.chat;
          },
          textInputAction: TextInputAction.search,
          autocorrect: false,
          style: style,
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: t.ink(0.07),
            // in a narrow list there is room for one word
            hintText: widget.isBeside ? L('ค้นหา', 'Search') : L('ชื่อ เครื่อง หรือเรื่องที่คุย', 'Name, computer, subject'),
            hintStyle: style.copyWith(color: t.text2),
            hintMaxLines: 1,
            contentPadding: const EdgeInsets.symmetric(vertical: 9),
            prefixIcon: Icon(Icons.search, size: 20, color: t.text2),
            prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: T.touch),
            suffixIcon: _words.text.isEmpty ? null : RoundButton(Icons.close, L('ล้าง', 'Clear'), _leaveSearch, size: 22),
            suffixIconConstraints: const BoxConstraints(minWidth: T.touch, minHeight: T.touch),
            enabledBorder: edge(Colors.transparent),
            focusedBorder: edge(t.accentText),
          ),
        ),
      ),
    );
  }

  /// Only the oracles of one computer. They run off the edge where they do not fit.
  Widget _chips() {
    final hosts = _store.hosts, on = hosts.any((h) => h.host == _host) ? _host : null;
    return SideScroll(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          PillChip(L('ทั้งหมด', 'All'), () => setState(() => _host = null), isOn: on == null, label: L('ทุกเครื่อง', 'Every computer')),
          for (final h in hosts) ...[
            const SizedBox(width: 6),
            PillChip(
              h.host,
              () => setState(() => _host = h.host == on ? null : h.host),
              isOn: h.host == on,
              icon: h.isLost ? Icons.wifi_off : null,
              isPale: h.isLost,
              hasDot: h.needsYou,
              label: [h.host, if (h.isLost) L('ไม่ตอบ', 'no answer') else L('${h.chats} แชท', h.chats == 1 ? '1 chat' : '${h.chats} chats')].join(', '),
            ),
          ],
        ],
      ),
    );
  }
}
