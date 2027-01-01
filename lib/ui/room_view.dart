import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/model.dart';
import '../state/rooms.dart';
import '../state/starting.dart' show everybody;
import '../state/store.dart';
import '../words.dart';
import 'chat_page.dart';
import 'form.dart' show closeForm;
import 'home.dart' show Home;
import 'parts.dart';
import 'picking.dart';
import 'rooms_page.dart';
import 'theme.dart';

/// The room over everything else: its chats side by side, and on a phone one after the other. Afterwards the chat is open again that was
/// open before, unless the person has opened another one from in there: then that one.
Future<void> openRoom(BuildContext context, Store store, Room room) async {
  final before = store.open;
  var isElsewhere = false;
  await Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute(
      builder: (_) => RoomView(store: store, room: room, onElsewhere: () => isElsewhere = true),
    ),
  );
  if (!isElsewhere) store.open = before;
}

class RoomView extends StatefulWidget {
  const RoomView({super.key, required this.store, required this.room, this.onElsewhere});
  final Store store;
  final Room room;

  /// a chat was opened that is none of this room, such as a new side job: the room goes, for it lies over that
  final VoidCallback? onElsewhere;

  /// how wide one chat is at least, where several stand side by side
  static const seat = 320.0;
  @override
  State<RoomView> createState() => _RoomViewState();
}

class _RoomViewState extends State<RoomView> {
  late final Rooms _rooms = Rooms.of(widget.store);
  late final _Turns _turns = _Turns(widget.store);

  /// who sits here, by their sessions. Who sleeps now keeps the seat
  late final List<String> _mine = [for (final r in widget.room.all) r.body.session];

  bool _isRoom = true;
  late String _id = widget.room.id;

  /// whose chats are seen, the one that was picked last at the end
  List<String> _shown = [];
  int _most = 0;
  late final String? _before = widget.store.open;

  @override
  void initState() {
    super.initState();
    _before;
    widget.store.addListener(_follow);
  }

  void _follow() {
    final open = widget.store.open;
    if (open == null || open == _before || _turns.has(open)) return;
    final row = widget.store.row(open);
    if (row != null && _mine.contains(row.body.session)) return;
    _turns.stop();
    widget.onElsewhere?.call();
    closeForm(context);
  }

  @override
  void dispose() {
    widget.store.removeListener(_follow);
    _turns.stop();
    super.dispose();
  }

  Room _now() {
    final now = _rooms.meet(_mine.toSet(), at: _id);
    _isRoom = now != null;
    _id = now?.id ?? _id;
    for (final r in now?.all ?? const <ChatRow>[]) {
      if (!_mine.contains(r.body.session)) _mine.add(r.body.session);
    }
    if (now != null) {
      // who has gone over to another room has no seat here any more
      for (final o in _rooms.all.where((o) => o.id != now.id)) {
        for (final r in o.all) {
          _mine.remove(r.body.session);
        }
      }
    }
    final by = <String, ChatRow>{};
    for (final r in [...?now?.all, ...everybody(widget.store)]) {
      by[r.body.session] ??= r;
    }
    return Room(id: now?.id ?? widget.room.id, name: now?.name ?? widget.room.name, host: widget.room.host, all: [for (final s in _mine) ?by[s]]);
  }

  void _pick(String session) => setState(() {
    _shown = [..._shown.where((s) => s != session), session];
    if (_shown.length > _most) _shown = _shown.sublist(_shown.length - _most);
  });

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store, _rooms]),
    builder: (context, _) {
      final t = T.of(context), room = _now(), width = MediaQuery.sizeOf(context).width;
      _most = width < Home.wide ? 1 : (width ~/ RoomView.seat).clamp(2, 4);
      final there = [for (final r in room.all) r.body.session];
      _shown = _shown.where(there.contains).toList();
      for (final s in there) {
        if (_shown.length < _most && !_shown.contains(s)) _shown.add(s);
      }
      if (_shown.length > _most) _shown = _shown.sublist(_shown.length - _most);
      final seats = room.all.where((r) => _shown.contains(r.body.session)).toList();
      _turns.look(seats, last: _shown.lastOrNull);
      return PopScope(
        // (while it slides away it must open nothing any more: the chat from before is open by then)
        onPopInvokedWithResult: (isGone, _) => isGone ? _turns.stop() : null,
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.maybePop(context)},
          child: FocusScope(
            autofocus: true,
            child: Scaffold(
              backgroundColor: t.page,
              body: SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _head(room),
                    if (room.all.length > seats.length) _tabs(room, seats),
                    Expanded(child: seats.isEmpty ? _nobody() : _seats(seats)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _nobody() => Center(
    child: SingleChildScrollView(
      child: Nothing(
        Icons.meeting_room_outlined,
        L('ห้องนี้ไม่มีใครแล้ว', 'Nobody is in this room any more'),
        L('pane ของทุกตัวปิดไปแล้ว', 'All their panes were closed'),
      ),
    ),
  );

  Widget _head(Room room) {
    final (words, ink) = roomState(room, T.of(context));
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 10, 4),
      child: LayoutBuilder(
        builder: (context, space) {
          final deeds = RoomDeeds(room, widget.store, isRoom: _isRoom, onParted: () => mounted ? closeForm(this.context) : null), isSlim = space.maxWidth < 560;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  RoundButton(Icons.arrow_back_ios_new, L('ออกจากห้อง', 'Leave the room'), () => Navigator.pop(context), ground: Colors.transparent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(header: true, child: Txt(room.name, Role.name, lines: 1)),
                        Txt('${L('${room.all.length} ตัวในห้อง', '${room.all.length} in the room')} · ${room.host} · $words', Role.small, color: ink, lines: 2),
                      ],
                    ),
                  ),
                  if (!isSlim) deeds,
                ],
              ),
              if (isSlim) Padding(padding: const EdgeInsets.only(left: 6), child: deeds),
            ],
          );
        },
      ),
    );
  }

  /// Everybody of the room, where not all of them fit: pressed, one comes to the front.
  Widget _tabs(Room room, List<ChatRow> seats) => SideScroll(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      spacing: 6,
      children: [
        for (final r in room.all)
          PillChip(
            room.all.any((o) => o.id != r.id && o.name == r.name) ? '${r.name} · ${r.body.worktree ?? r.body.pane}' : r.name,
            () => _pick(r.body.session),
            isOn: seats.contains(r),
            hasDot: r.state == ChatState.needsYou,
            isPale: isAsleep(r),
          ),
      ],
    ),
  );

  Widget _seats(List<ChatRow> seats) {
    final t = T.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in seats.indexed) ...[
          if (i > 0) ColoredBox(color: t.ink(0.12), child: const SizedBox(width: 0.5)),
          Expanded(
            key: ValueKey(r.body.session),
            // whoever writes in it has it open: the store keeps that one current before all others
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onFocusChange: (on) => on ? _turns.take(r.id) : _turns.let(r.id),
              child: ChatPage(store: widget.store, id: r.id, onPick: (c) => pickInto(context, c)),
            ),
          ),
        ],
      ],
    );
  }
}

/// A store reads only the chat that is open, and here several are. So each of them is opened in its turn: once when it comes into sight, and
/// again when the list tells of something new in it. Nothing is asked while nothing is new.
class _Turns {
  _Turns(this.store);
  final Store store;
  final Map<String, Object> _seen = {};
  final List<String> _due = [];
  Conversation? _talk;
  Timer? _clock;
  bool _isOver = false;

  /// who is written to at this moment
  String? _own;

  /// (not its line: that is its draft while another one is open, so two with a draft would open each other for ever)
  static Object _sign(ChatRow r) => (r.state, r.at);
  bool has(String id) => _seen.containsKey(id);

  /// Called with everything that is drawn. [last]: whom the person picked last is open at the end.
  void look(List<ChatRow> seats, {String? last}) {
    final ids = {for (final r in seats) r.id};
    _seen.removeWhere((id, _) => !ids.contains(id));
    _due.removeWhere((id) => !ids.contains(id));
    if (!ids.contains(_own)) _own = null;
    final before = _due.length;
    for (final r in [...seats.where((r) => r.body.session != last), ...seats.where((r) => r.body.session == last)]) {
      final sign = _sign(r);
      if (_seen[r.id] == sign) continue;
      final isNew = !_seen.containsKey(r.id);
      _seen[r.id] = sign;
      if ((isNew || store.open != r.id) && !_due.contains(r.id)) _due.add(r.id);
    }
    // (the screen is being put together at this moment: nobody may be told anything now)
    if (_due.length > before && _talk == null) scheduleMicrotask(_next);
  }

  void take(String id) {
    if (_isOver) return;
    _own = id;
    _due.remove(id);
    store.open = id;
  }

  void let(String id) => _own == id ? _own = null : null;

  void _next() {
    if (_talk != null || _isOver) return;
    // all are read: the one that is written to is the open one again
    if (_due.isEmpty) {
      if (_own != null) store.open = _own;
      return;
    }
    final id = _due.removeAt(0);
    _talk = store.conversation(id)..addListener(_heard);
    // (one that is here already may have nothing to say, and a slow one must not hold up the others)
    _clock = Timer(const Duration(seconds: 2), _done);
    store.open = id;
  }

  void _heard() {
    if (_talk?.isLoading == false || _talk?.problem != null) scheduleMicrotask(_done);
  }

  void _done() {
    if (_talk == null) return;
    _rest();
    _next();
  }

  void _rest() {
    _clock?.cancel();
    _talk?.removeListener(_heard);
    _talk = null;
  }

  void stop() {
    _isOver = true;
    _rest();
  }
}
