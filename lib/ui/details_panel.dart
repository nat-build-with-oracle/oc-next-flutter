import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../door/trouble.dart';
import '../door/wire.dart' show Json, Talk;
import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';
import 'bubble.dart' show dayWords;
import 'canvas_page.dart';
import 'chat_row.dart';
import 'face.dart';
import 'mission_view.dart';
import 'parts.dart';
import 'theme.dart';
import 'tree_view.dart' show hereOf, spotsOf;

/// "claude-opus-5-6[1m]" is "Opus 5.6"; as they were called once: "claude-3-5-sonnet-20241022" is "Sonnet 3.5".
String modelName(String id) {
  String of(String family, String? a, String? b) => '${family[0].toUpperCase()}${family.substring(1)} $a${b == null ? '' : '.$b'}';
  final now = RegExp(r'^claude-([a-z]+)-(\d+)(?:-(\d{1,2})(?!\d))?').firstMatch(id);
  if (now != null) return of(now[1]!, now[2], now[3]);
  final once = RegExp(r'^claude-(\d+)(?:-(\d{1,2}))?-([a-z]+)').firstMatch(id);
  return once == null ? id : of(once[3]!, once[1], once[2]);
}

/// "820 KB", "3.4 MB"
String _size(double bytes) => bytes < 1e6 ? '${(bytes / 1e3).ceil()} KB' : '${(bytes / 1e6).toStringAsFixed(1)} MB';

/// What there is to know of the chat that stands open, and what can be done with it: ios/One/Details.swift. Beside the chat, or as a sheet.
class DetailsPanel extends StatefulWidget {
  const DetailsPanel({super.key, required this.store, required this.id, this.onClose, this.onOpen, this.onPage});
  final Store store;
  final String id;
  final VoidCallback? onClose;

  /// Another chat of the same oracle. null: it is opened in the store, and this stays where it is
  final void Function(String id)? onOpen;

  /// Where a page of its own goes, such as the canvas. null: over everything
  final void Function(Widget page)? onPage;
  @override
  State<DetailsPanel> createState() => _DetailsPanelState();
}

class _DetailsPanelState extends State<DetailsPanel> {
  Store get _store => widget.store;

  /// With what it thinks, as the last thing it said tells it.
  String? _model;
  String? _etag, _last;
  bool _isReading = false, _worked = false, _couldAsk = false;

  /// what is done with it now, and what went wrong with it
  bool _isBusy = false;
  String? _said;

  @override
  void initState() {
    super.initState();
    _store.addListener(_news);
    _begin();
  }

  void _begin() {
    _worked = _works;
    _couldAsk = _canAsk;
    _readModel();
  }

  @override
  void didUpdateWidget(DetailsPanel old) {
    super.didUpdateWidget(old);
    if (old.store != _store) {
      old.store.removeListener(_news);
      _store.addListener(_news);
    }
    if (old.store == _store && old.id == widget.id) return;
    _model = _etag = _last = _said = null;
    _isReading = _isBusy = false;
    _begin();
  }

  @override
  void dispose() {
    _store.removeListener(_news);
    super.dispose();
  }

  /// only one of Claude's says which model it has
  bool get _canAsk => _store.link.state == LinkState.online && _store.row(widget.id)?.body.agent == 'claude';
  bool get _works => _store.row(widget.id)?.state == ChatState.working;

  void _news() {
    final works = _works, can = _canAsk;
    // (it may have been given another one: what it has just said tells. And while there was no line nobody could be asked)
    if (_worked && !works || can && !_couldAsk && _model == null) _readModel();
    _worked = works;
    _couldAsk = can;
    setState(() {});
  }

  /// Nothing tells the model but the talk itself. The Mac sends only the end of it, and after that only what is new.
  Future<void> _readModel() async {
    if (_isReading || !_canAsk) return;
    final id = widget.id, store = _store;
    bool isOver() => !mounted || id != widget.id || store != _store;
    _isReading = true;
    try {
      final j = await store.ask('/one/talk', query: {'id': id, 'bytes': '100000', 'had': ?_etag, 'after': ?_last});
      if (isOver() || j is! Json) return;
      final talk = Talk.read(j), said = talk.messages.where((m) => m.role == 'assistant' && (m.model ?? '').startsWith('claude-')).lastOrNull;
      _etag = talk.etag ?? _etag;
      _last = talk.messages.lastOrNull?.uuid ?? _last;
      if (said != null) setState(() => _model = [modelName(said.model!), ?said.effort].join(' · '));
    } on DoorTrouble {
      // (then it is not known)
    } finally {
      if (!isOver()) _isReading = false;
    }
  }

  Future<void> _do(Deed d) async {
    // (two fingers may press before it is drawn that one of them counts)
    if (_isBusy) return;
    final id = widget.id, page = Navigator.of(context, rootNavigator: true).context;
    void say(String? words) {
      if (mounted && id == widget.id) setState(() => _said = words);
    }

    setState(() {
      _isBusy = true;
      _said = null;
    });
    try {
      await d.act(page, say);
    } finally {
      if (mounted && id == widget.id) setState(() => _isBusy = false);
    }
  }

  void _page(Widget page) {
    final to = widget.onPage;
    to != null ? to(page) : unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)));
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), r = _store.row(widget.id);
    return Material(
      color: t.side,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 10, 4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: T.touch),
                child: Row(
                  children: [
                    Expanded(child: Semantics(header: true, child: Txt(L('รายละเอียด', 'Details'), Role.name))),
                    if (widget.onClose case final close?) RoundButton(Icons.close, L('ปิดรายละเอียด', 'Close the details'), close),
                  ],
                ),
              ),
            ),
            Expanded(
              child: r == null
                  ? SingleChildScrollView(
                      child: Nothing(
                        Icons.speaker_notes_off_outlined,
                        L('แชทนี้ไม่อยู่แล้ว', 'This chat is not there any more'),
                        L('เลือกแชทจากรายชื่อก่อน', 'Pick one from the list first'),
                      ),
                    )
                  : ListView(
                      key: ValueKey(r.id),
                      primary: false,
                      padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
                      children: [
                        _who(t, r),
                        const SizedBox(height: 16),
                        MissionCard(store: _store, soul: r.soul.id),
                        if (hasMissions(_store)) const SizedBox(height: 16),
                        _deeds(t, r),
                        const SizedBox(height: 16),
                        _facts(r),
                        ..._others(r),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _who(T t, ChatRow r) => Column(
    children: [
      Face(r.soul, size: 84, state: r.state == ChatState.asleep ? r.state : null, isSilent: r.isSilent),
      const SizedBox(height: 8),
      Semantics(header: true, child: Txt(r.name, Role.heading, align: TextAlign.center)),
      Txt(r.soul.id, Role.preview, color: t.text2, align: TextAlign.center),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        decoration: BoxDecoration(color: t.ink(0.07), borderRadius: BorderRadius.circular(22)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StateMark(r),
            const SizedBox(width: 8),
            Flexible(
              child: Txt(
                '${r.place} · ${r.isSilent ? L('เครื่องไม่ตอบ', 'its computer does not answer') : stateWords(r.state)}',
                Role.label,
                align: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _rows(List<Widget> all) => PaperCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (final (i, w) in all.indexed) ...[if (i > 0) const Divider(indent: 16), w],
      ],
    ),
  );

  Widget _deeds(T t, ChatRow r) {
    Widget line(IconData icon, String words, VoidCallback? onTap, {bool isDanger = false}) {
      final ink = onTap == null ? t.text2 : (isDanger ? t.danger : t.text);
      return Press(
        onTap: onTap,
        radius: 0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: T.touch),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Sign(icon, 20, color: ink),
                const SizedBox(width: 12),
                Expanded(child: Txt(words, Role.body, color: ink)),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _rows([
          if (hasCanvases(_store))
            line(
              Icons.draw_outlined,
              L('กระดานของ ${r.name}', '${r.name}’s canvas'),
              () => _page(CanvasPage(store: _store, of: r.soul.id, title: L('กระดานของ ${r.name}', '${r.name}’s canvas'))),
            ),
          // while one of them is on its way, another press would be a second one
          for (final d in deedsOf(_store, r).expand((g) => g)) line(d.icon, d.words, _isBusy ? null : () => _do(d), isDanger: d.isDanger),
        ]),
        if (_said case final words?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Semantics(liveRegion: true, child: Txt(words, Role.preview, color: _isBusy ? t.text2 : t.needs)),
          ),
      ],
    );
  }

  Widget _facts(ChatRow r) {
    final b = r.body, at = r.at == null ? null : DateTime.fromMillisecondsSinceEpoch(r.at!.toInt());
    final all = [
      (L('โมเดล', 'Model'), _model ?? ''),
      (L('ที่อยู่', 'Place'), b.computer),
      ('herdr', [if (b.pane.isNotEmpty) b.hsession, b.pane, b.name ?? ''].where((w) => w.isNotEmpty).join(' · ')),
      ('Worktree', b.worktree ?? ''),
      (L('โฟลเดอร์', 'Folder'), b.cwd),
      (L('ข้อความล่าสุด', 'Last message'), at == null ? '' : dayWords(at)),
      (L('บทสนทนา', 'Transcript'), b.size > 0 ? _size(b.size) : ''),
      (L('เซสชัน', 'Session'), b.session),
    ];
    return _rows([
      for (final (name, value) in all)
        if (value.isNotEmpty) _Fact(name, value, key: ValueKey(name)),
    ]);
  }

  /// the oracle's other chats: two of them do not know what the other was told
  List<Widget> _others(ChatRow r) {
    final all = _store.listing(jobs: true).all, soul = all.where((s) => s.look.id == r.soul.id).firstOrNull;
    if (soul == null || soul.chats.length < 2) return const [];
    return [
      const SizedBox(height: 8),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: T.touch),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Semantics(
            header: true,
            child: Txt(
              L('${r.name} มี ${soul.chats.length} แชท', '${r.name} has ${soul.chats.length} chats'),
              Role.label.weigh(FontWeight.w600),
              color: T.of(context).text2,
            ),
          ),
        ),
      ),
      PaperCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (final o in spotsOf(soul, hereOf(all)).expand((p) => p.rows))
              PlaceLine(
                o,
                left: 8,
                time: timeOf(o),
                isOn: o.id == r.id,
                onTap: () => o.id == r.id
                    ? null
                    : widget.onOpen != null
                    ? widget.onOpen!(o.id)
                    : _store.open = o.id,
                onMenu: (at) => chatMenu(context, _store, o, at),
              ),
          ],
        ),
      ),
    ];
  }
}

/// A tap copies it.
class _Fact extends StatefulWidget {
  const _Fact(this.name, this.value, {super.key});
  final String name, value;
  @override
  State<_Fact> createState() => _FactState();
}

class _FactState extends State<_Fact> {
  Timer? _back;

  @override
  void dispose() {
    _back?.cancel();
    super.dispose();
  }

  void _copy() {
    unawaited(Clipboard.setData(ClipboardData(text: widget.value)));
    _back?.cancel();
    setState(() => _back = Timer(const Duration(milliseconds: 1400), () => setState(() => _back = null)));
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), isLarge = hasLargeWords(context), name = Txt(widget.name, Role.body);
    final words = _back == null ? widget.value : L('คัดลอกแล้ว', 'Copied');
    final value = Txt(words, Role.preview, color: t.text2, lines: isLarge ? 6 : 3, align: isLarge ? TextAlign.start : TextAlign.end);
    return Press(
      onTap: _copy,
      radius: 0,
      label: [widget.name, words, if (_back == null) L('แตะเพื่อคัดลอก', 'copies it')].join(', '),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: T.touch, minWidth: double.infinity),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: isLarge
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [name, value])
              : Row(
                  children: [
                    name,
                    const SizedBox(width: 12),
                    Expanded(child: value),
                  ],
                ),
        ),
      ),
    );
  }
}
