import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../door/door.dart';
import '../door/door_client.dart';
import '../door/herd.dart';
import '../door/trouble.dart';
import '../door/wire.dart';
import '../words.dart';
import 'keep.dart';
import 'listing.dart';
import 'model.dart';
import 'store.dart';
import 'transcript.dart';
import 'transcript_asks.dart';

part 'door_conversation.dart';

/// What the terminal of a chat asks, as it was seen last.
class _Look {
  AskCard? card;

  /// answered a moment ago: until the Mac has seen that, the same words are the old question
  AskCard? answered;
  DateTime? at, answeredAt;
  bool isAsking = false, hasFailed = false;

  /// the answer is on its way there: until it has arrived, the old question still stands in the terminal
  bool isAnswering = false;

  /// the looks that follow an answer
  List<Timer> soon = const [];

  void stop() {
    for (final t in soon) {
      t.cancel();
    }
    soon = const [];
  }
}

/// Everything the screens show, kept current by the one line of the door: FarReach.swift and Store.swift in oc-next.
///
/// It begins by itself. Nothing in it looks at a clock again and again: it moves when the Mac says something, and while it rests it has no
/// timer at all.
class DoorStore extends ChangeNotifier implements Store {
  DoorStore({
    required this.door,
    required this.keep,
    this.grace = const Duration(seconds: 45),
    this.firstWait = const Duration(milliseconds: 500),
    this.longestWait = const Duration(seconds: 4),
    this.slowWait = const Duration(seconds: 45),
    this.lookAgain = const Duration(seconds: 8),
    this.tooSoon = const Duration(milliseconds: 500),
  }) : _wait = firstWait {
    ready = _begin();
  }

  final Door door;
  @override
  ServerKind get kind => door.kind;
  final Keep keep;

  /// so long without the line, and every computer counts as silent
  final Duration grace;

  /// between two tries to get the line back: the first wait, doubled up to the longest
  final Duration firstWait, longestWait;

  /// and while whoever answers there does not take the key: that changes only when another Mac, or another program, stands there by then
  final Duration slowWait;

  /// how soon the terminal of the open chat is looked at again while it asks something
  final Duration lookAgain;

  /// an answer sooner than that after its question came up was meant for what stood there before
  final Duration tooSoon;

  /// what was kept is here
  late final Future<void> ready;

  final Herd _herd = Herd();
  final Map<String, DoorConversation> _talks = {};
  final Map<String, _Look> _looks = {};
  Map<String, List<AskCard>> _asks = {};
  final Map<String, AskCard> _cards = {};
  final Map<String, DateTime> _appeared = {};

  /// approvals that were answered here, and what was said so far to those that ask several things
  final Set<String> _answered = {};
  final Map<String, List<String>> _said = {};
  final Map<String, String> _readHere = {};
  final Map<String, Uint8List> _faces = {};
  final Map<String, String> _faceTags = {};
  final LinkedHashMap<String, Uint8List> _pictures = LinkedHashMap();
  final Map<String, Future<Uint8List>> _coming = {};

  Link _link = const Link(LinkState.connecting);
  Hello? _mac;
  String? _open;
  Lister? _lister;
  StreamSubscription<DoorNews>? _line;
  Timer? _retry, _hush, _listSoon, _wordsSoon, _tick;
  Completer<void>? _whole;
  Duration _wait;
  DateTime _heardAt = DateTime.now(), _tickedAt = DateTime.now();
  int _round = 0, _deeds = 0;
  bool _isResting = false, _isGone = false, _isFront = true, _isFetching = false, _hasSlept = false, _isTold = false;

  /// What the Mac was not told yet, and what is on its way there: marks, pins, order, talked, written.
  Json _owed = {}, _going = {};
  Future<DoorTrouble?>? _paying;

  // ── what the screens ask ──

  @override
  Link get link => _link;
  @override
  Hello? get mac => _mac;
  @override
  Object? told(String page) => _herd.more[page];
  @override
  Future<Object?> ask(String path, {Map<String, String> query = const {}, Object? body, int wait = 30}) => door.ask(path, query: query, body: body, wait: wait);
  @override
  Future<Uint8List> bytes(String path, {Map<String, String> query = const {}, Uint8List? body, int wait = 60}) =>
      door.bytes(path, query: query, body: body, wait: wait);
  @override
  bool get isListed => _herd.isListed;
  @override
  List<HostInfo> get hosts => _list.hosts;
  @override
  Listing listing({String? host, String words = '', bool jobs = false}) => _list.list(host: host, words: words, jobs: jobs);
  @override
  ChatRow? row(String id) => _list.rows[id];

  /// Made anew when something has changed, and only when somebody looks.
  Lister get _list => _lister ??= Lister(
    _herd,
    asks: _asks,
    open: _open,
    isReading: _isFront && !_isResting,
    drafts: {
      for (final c in _talks.values)
        if (c._draft.trim().isNotEmpty) c.id: c._draft,
    },
    mine: {for (final c in _talks.values) c.id: ?c._pending.lastOrNull?.line},
    readHere: _readHere,
    pictures: _faces,
    grace: grace,
  );

  @override
  String? get open => _open;
  @override
  set open(String? id) {
    if (id == _open) return;
    _open = id;
    if (id != null) {
      _touch();
      conversation(id)._visit();
      _forgetOld();
    }
    _look();
    _changed();
  }

  @override
  DoorConversation conversation(String id) => _talks[id] ??= DoorConversation._(this, id);

  /// The window lies before the person's eyes. On a computer it may be open and behind another one: then nothing in it counts as read.
  bool get isFront => _isFront;
  set isFront(bool on) {
    if (on == _isFront) return;
    _isFront = on;
    if (on) _talks[_open]?._markRead();
    _changed();
  }

  /// Something the person did is on its way (words, an answer, a wake): a phone should not put the app to rest yet.
  bool get isSending => _deeds > 0;

  /// The line is kept for it, also when the app is left in the middle.
  Future<void> _deed(Future<void> Function() act) async {
    _deeds++;
    try {
      await act();
    } finally {
      _deeds--;
      _hangUp();
    }
  }

  /// Somebody one looked at stands in the list of lately, too.
  void _touch() {
    final r = row(_open ?? '');
    if (r == null || r.talked > 0) return;
    _owe('talked', {r.body.spot: _nowMs()});
  }

  /// A long talk takes megabytes: those of the last few chats stay, the others are read again when somebody opens them.
  void _forgetOld() {
    final c = _talks.remove(_open)!;
    _talks[c.id] = c;
    final full = _talks.values.where((c) => c._messages.isNotEmpty && c.id != _open).toList();
    for (final c in full.take(max(0, full.length - 5))) {
      c._forget();
    }
  }

  @override
  Future<void> pin(String id, bool on) async {
    final spot = _herd.bodies[id]?.spot;
    if (spot == null || _herd.pins.contains(spot) == on) return;
    _herd.pins = [..._herd.pins.where((p) => p != spot), if (on) spot];
    _owe('pins', {spot: on});
    _changed();
  }

  @override
  Future<void> wake(String id) => _deed(() => door.wake(id));
  @override
  Future<void> sleep(String id, {bool anyway = false}) => _deed(() => door.sleep(id, anyway: anyway));

  @override
  Future<Uint8List> picture(String src) {
    if (_pictures.remove(src) case final d?) return Future.value(_pictures[src] = d);
    return _coming[src] ??= () async {
      try {
        final d = await door.picture(src);
        _pictures[src] = d;
        var size = _pictures.values.fold(0, (n, p) => n + p.length);
        while (size > 48 << 20 && _pictures.length > 1) {
          size -= _pictures.remove(_pictures.keys.first)!.length;
        }
        return d;
      } finally {
        _coming.remove(src);
      }
    }();
  }

  // ── the line ──

  Future<void> _begin() async {
    final list = await keep.read('list'), words = await keep.read('words');
    if (_isGone) return;
    // (a line cannot have said anything yet: it waits for this)
    herdFromText(_herd, list);
    _takeWords(words);
    _renew();
    _changed();
    unawaited(_connect());
    for (final MapEntry(:key, :value) in _herd.pictures.entries.toList()) {
      final kept = (await keep.read('face-$key'))?.split('\n');
      if (kept case [final tag, final data] when tag == value && !_faceTags.containsKey(key)) {
        _faces[key] = base64Decode(data);
        _faceTags[key] = tag;
      }
    }
    if (_faces.isNotEmpty) _changed();
  }

  Future<void> _connect() async {
    _retry?.cancel();
    _retry = null;
    final mine = ++_round;
    unawaited(_line?.cancel());
    _line = null;
    await ready;
    bool isOver() => mine != _round || _isResting || _isGone;
    if (isOver()) return;
    // first what was done here meanwhile: else the Mac's older word would undo it
    final why = await _pay();
    if (isOver()) return;
    if (why != null) return _lost(why);
    _line = door.live(known: _herd.known).listen(_hear, onError: (Object e) => _lost(e is DoorTrouble ? e : DoorTrouble.noConnection), cancelOnError: true);
  }

  void _lost(DoorTrouble why) {
    _line = null;
    if (_isResting || _isGone) return;
    _link = Link(LinkState.offline, why);
    // nobody knows any more who works there: after a while everybody counts as silent, and nothing turns on
    _hush ??= Timer(grace, () {
      _herd.hush(_heardAt.millisecondsSinceEpoch.toDouble());
      _changed();
      _tellAll();
    });
    // a key that is not taken will not be taken in a moment, either. Later on the right Mac may stand there again
    final isUnpaired = why.kind == TroubleKind.unpaired;
    _retry = Timer(isUnpaired ? slowWait : _wait, _connect);
    if (!isUnpaired) _wait = _wait * 2 > longestWait ? longestWait : _wait * 2;
    _settleWhole();
    _changed();
    _tellAll();
  }

  void _settleWhole() {
    _whole?.complete();
    _whole = null;
  }

  void _hear(DoorNews n) {
    _heardAt = DateTime.now();
    if (n.isEmpty) {
      // (a sign of life: nothing is new but the time)
      final was = _lister?.silent;
      if (was != null && !setEquals(was, Lister(_herd, grace: grace).silent)) {
        _changed();
        _tellAll();
      }
      return _look();
    }
    final old = {for (final b in n.bodies ?? const <Body>[]) b.id: _herd.bodies[b.id]};
    _herd.take(n);
    // (the Mac may have written this before it had our last word)
    _overlay();
    if (n.isAll) {
      _isTold = true;
      _hush?.cancel();
      _hush = null;
      _wait = firstWait;
      if (_link.state != LinkState.online || _mac == null) unawaited(_greet());
      _link = const Link(LinkState.online);
      for (final l in _looks.values) {
        l.at = null;
      }
      _settleWhole();
      _touch();
    }
    _renew();
    _look();
    for (final c in _talks.values.toList()) {
      c._hears(isAll: n.isAll);
    }
    if (n.faces != null || n.pictures != null) unawaited(_fetchFaces());
    _listSoon ??= Timer(const Duration(seconds: 20), _saveList);
    if (_isSeen(n, old)) _changed();
  }

  /// With ten at work a transcript grows all the time, and nobody sees that in a list.
  bool _isSeen(DoorNews n, Map<String, Body?> old) {
    String seen(Body? b) => b == null ? '' : [b.status, b.place, b.pane, b.title, b.cwd, b.name, b.slept, b.isTwin].join('\n');
    return n.isAll ||
        n.more.isNotEmpty ||
        [n.gone, n.names, n.accounts, n.faces, n.pictures, n.rest, n.asks, n.lasts, n.works, n.marks, n.pins, n.talked, n.titles].any((f) => f != null) ||
        (n.bodies ?? const []).any((b) => seen(b) != seen(old[b.id]));
  }

  Future<void> _greet() async {
    try {
      _mac = await door.hello();
      _changed();
    } on DoorTrouble {
      // (only its name is missing)
    }
  }

  @override
  void rest() {
    if (_isResting || _isGone) return;
    _isResting = true;
    _stop();
    unawaited(_saveList());
    unawaited(_saveWords());
    if (isSending) _watchSleep();
    _hangUp();
  }

  /// While something is still on its way a tick tells whether the device slept: a second that took much longer.
  void _watchSleep() {
    _hasSlept = false;
    _tickedAt = DateTime.now();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      _hasSlept = _hasSlept || _isLate;
      _tickedAt = DateTime.now();
    });
  }

  bool get _isLate => DateTime.now().difference(_tickedAt) > const Duration(seconds: 4);

  void _endTick() {
    _tick?.cancel();
    _tick = null;
  }

  void _stop() {
    _round++;
    unawaited(_line?.cancel());
    _line = null;
    for (final t in [_retry, _hush]) {
      t?.cancel();
    }
    _retry = _hush = null;
    for (final c in _talks.values) {
      c._later?.cancel();
      c._later = null;
    }
    for (final l in _looks.values) {
      l.stop();
    }
    _endTick();
    _settleWhole();
  }

  /// The last line to the Mac is let go as soon as nothing of the person's is on it.
  void _hangUp() {
    if (!isSending) _endTick();
    if (_isResting && !isSending && _paying == null) door.renew();
  }

  /// Nothing on the screen says that the line was away, unless it does not come back.
  @override
  void comeBack() {
    if (_isGone || !_isResting && _link.state == LinkState.online) return;
    // a phone that slept has dead lines, and they do not say so. One that did not sleep keeps what is on its way
    final slept = _tick != null && (_hasSlept || _isLate);
    _endTick();
    _isResting = false;
    _wait = firstWait;
    if (slept || !isSending) door.renew();
    unawaited(_connect());
    _changed();
  }

  @override
  Future<void> refresh() async {
    if (_isResting || _isGone) return;
    if (_link.state != LinkState.online) {
      _link = const Link(LinkState.connecting);
      if (!isSending) door.renew();
      _changed();
    }
    _wait = firstWait;
    final whole = _whole ??= Completer();
    unawaited(_connect());
    await whole.future;
  }

  // ── what the Mac is told ──

  void _owe(String what, Json more) {
    (_owed[what] ??= <String, dynamic>{}).addAll(more);
    if (what == 'pins') _owed['order'] = _herd.pins;
    _overlay();
    _wordsChanged();
    if (!_isResting && _link.state == LinkState.online) unawaited(_pay());
  }

  void _overlay() {
    for (final d in [_going, _owed]) {
      _herd.marks.addAll(Map<String, String>.from(d['marks'] ?? const {}));
      _herd.talked.addAll(Map<String, double>.from(d['talked'] ?? const {}));
      _herd.written.addAll(Map<String, double>.from(d['written'] ?? const {}));
      for (final MapEntry(:key, :value) in Map<String, bool>.from(d['pins'] ?? const {}).entries) {
        if (_herd.pins.contains(key) != value) _herd.pins = [..._herd.pins.where((p) => p != key), if (value) key];
      }
    }
  }

  /// All of it goes out together, one after the other; what does not arrive is owed again. Gives back why there is no line.
  Future<DoorTrouble?> _pay() => _paying ?? (_owed.isEmpty ? Future.value() : _paying = _payAll());

  Future<DoorTrouble?> _payAll() async {
    try {
      while (_owed.isNotEmpty && !_isGone) {
        _going = _owed;
        _owed = {};
        try {
          await door.done(
            marks: _part('marks'),
            pins: _part('pins'),
            talked: _part('talked'),
            written: _part('written'),
            order: (_going['order'] as List?)?.cast<String>(),
          );
        } on DoorTrouble catch (e) {
          // (what the Mac does not understand it will not understand later, either)
          if (e.status == 400 || e.status == 404) continue;
          _owed = _unpaid;
          return e;
        } finally {
          _going = {};
          _wordsChanged();
        }
      }
      return null;
    } finally {
      _paying = null;
      _hangUp();
    }
  }

  /// What is on its way may not arrive, so it is still owed; what was done since stands over it.
  Json get _unpaid => {
    ..._going,
    for (final MapEntry(:key, :value) in _owed.entries) key: value is Map ? <String, dynamic>{...?_going[key] as Map?, ...value} : value,
  };

  Map<String, T>? _part<T>(String what) => (_going[what] as Map?)?.cast<String, T>();

  // ── what waits for the person ──

  /// Which cards stand where, from the approvals and the terminals. A card is made once, so that it stays the same one.
  void _renew() {
    final there = {for (final a in _herd.asks) a.id};
    _answered.retainAll(there);
    // (what was kept has to wait until the Mac has said what it asks)
    if (_isTold && _said.keys.any((id) => !there.contains(id))) {
      _said.removeWhere((id, _) => !there.contains(id));
      _wordsChanged();
    }
    _looks.removeWhere((id, l) {
      final isOver = _herd.bodies[id]?.status != 'blocked' && !l.isAnswering;
      if (isOver) l.stop();
      return isOver;
    });
    final now = <String, List<AskCard>>{};
    for (final a in _herd.asks.where((a) => !_answered.contains(a.id))) {
      final chat = _chatOf(a), said = _said[a.id] ?? const [];
      if (chat == null) continue;
      (now[chat] ??= []).add(_cards['${a.id}·${said.length}'] ??= cardOfApproval(a, chat: chat, said: said));
    }
    for (final all in now.values) {
      all.sort((a, b) => a.at!.compareTo(b.at!));
    }
    for (final MapEntry(:key, :value) in _looks.entries) {
      if (value.card case final c?) (now[key] ??= []).add(c);
    }
    _asks = now;
    _cards.removeWhere((k, _) => !there.contains(k.substring(0, k.lastIndexOf('·'))));
    final ids = {for (final all in now.values) ...all.map((c) => c.id)};
    _appeared.removeWhere((id, _) => !ids.contains(id));
    for (final id in ids) {
      _appeared[id] ??= DateTime.now();
    }
    _lister = null;
  }

  String? _chatOf(Approval a) {
    if (_herd.bodies.containsKey(a.session)) return a.session;
    final all = _herd.bodies.values, same = all.where((b) => b.session == a.session).firstOrNull;
    if (same != null) return same.id;
    final near = all.where((b) => a.session == null && b.cwd == a.cwd).toList();
    return near.length == 1 ? near.first.id : null;
  }

  /// Looks at the terminals that ask something: once when they begin to, and now and then the one of the open chat and those whose
  /// question is not known, for another one may stand there by now. Only news of the Mac lead here, so nothing is asked while nothing comes.
  void _look() {
    if (_isResting || _link.state != LinkState.online) return;
    for (final b in _herd.bodies.values.where((b) => b.status == 'blocked').toList()) {
      final l = _looks[b.id] ??= _Look(), at = l.at;
      if (l.isAsking || l.isAnswering) continue;
      final again = b.id == _open || l.hasFailed || l.card == null;
      if (at == null || again && DateTime.now().difference(at) >= lookAgain) unawaited(_lookAt(b.id, l));
    }
  }

  /// After an answer the next question may come at once, and the status says 'blocked' all the time. The second look comes when the very same
  /// question counts as a new one.
  void _lookSoon(String id, _Look l) {
    l.stop();
    if (_isResting || _isGone) return;
    l.soon = [
      for (final ms in const [1000, 4200])
        Timer(Duration(milliseconds: ms), () {
          if (!l.isAsking && !l.isAnswering && _link.state == LinkState.online) unawaited(_lookAt(id, l));
        }),
    ];
  }

  Future<void> _lookAt(String id, _Look l) async {
    l.isAsking = true;
    l.at = DateTime.now();
    try {
      final m = await door.menu(id);
      l.hasFailed = false;
      // (it was read before the answer got there)
      if (l.isAnswering) return;
      final now = m == null ? null : cardOfMenu(id, m), had = l.card, gone = l.answered;
      if (gone != null && gone.id == now?.id && DateTime.now().difference(l.answeredAt!) < const Duration(seconds: 4)) return;
      l.answered = null;
      // the very same may be asked again, and has a time of its own then
      final isSame = had?.id == now?.id && (now?.until?.difference(had?.until ?? now.until!).inSeconds.abs() ?? 0) <= 4;
      if (isSame && had?.options.map((o) => o.on).join() == now?.options.map((o) => o.on).join()) return;
      l.card = now;
    } on DoorTrouble {
      // what was known stays
      l.hasFailed = true;
    } finally {
      l.isAsking = false;
      if (!_isGone) {
        _renew();
        _talks[id]?._hears();
        _changed();
      }
    }
  }

  // ── faces ──

  Future<void> _fetchFaces() async {
    if (_isFetching) return;
    _isFetching = true;
    final missing = [
      for (final e in _herd.pictures.entries)
        if (_faceTags[e.key] != e.value) e,
    ].iterator;
    // a few at a time: the Mac has only so many places at its door
    Future<void> some() async {
      while (!_isResting && !_isGone && missing.moveNext()) {
        final MapEntry(:key, :value) = missing.current;
        try {
          final d = await door.face(key);
          if (_isGone) return;
          _faces[key] = d;
          _faceTags[key] = value;
          unawaited(keep.write('face-$key', '$value\n${base64Encode(d)}'));
          _changed();
        } on DoorTrouble {
          // its letters stand there, and the next whole news asks again
        }
      }
    }

    await Future.wait([some(), some(), some(), some()]);
    _isFetching = false;
  }

  // ── what is kept ──

  Future<void> _saveList() {
    _listSoon?.cancel();
    _listSoon = null;
    return _herd.isListed ? keep.write('list', herdToText(_herd)) : Future.value();
  }

  /// false: the disk did not take them.
  Future<bool> _saveWords() {
    _wordsSoon?.cancel();
    _wordsSoon = null;
    final talks = {for (final c in _talks.values) c.id: ?c._kept};
    final owed = _unpaid, isNone = talks.isEmpty && owed.isEmpty && _said.isEmpty;
    return keep.write('words', isNone ? '' : jsonEncode({'talks': talks, 'owed': owed, 'said': _said}));
  }

  void _wordsChanged() {
    if (_isGone) return;
    // (while it rests the app may be ended before a timer comes)
    if (_isResting) return unawaited(_saveWords());
    _wordsSoon ??= Timer(const Duration(seconds: 1), _saveWords);
  }

  void _takeWords(String? text) {
    if (text == null || text.isEmpty) return;
    try {
      if (jsonDecode(text) case {'talks': final Json talks, 'owed': final Json owed} && final Json all) {
        _owed = owed;
        _overlay();
        for (final MapEntry(:key, :value) in talks.entries) {
          conversation(key)._take(value as Json);
        }
        for (final MapEntry(:key, :value) in (all['said'] as Json? ?? const {}).entries) {
          _said[key] = (value as List).cast<String>().toList();
        }
      }
    } catch (_) {
      // (nobody can read it: it is as if nothing had been written)
    }
  }

  // ── telling ──

  void _changed() {
    _lister = null;
    if (!_isGone) notifyListeners();
  }

  void _tellAll() {
    for (final c in _talks.values) {
      c._hears();
    }
  }

  /// Whoever still waits for something of a store that was left hears nothing more, and ends by its own clock.
  @override
  void addListener(VoidCallback listener) => _isGone ? null : super.addListener(listener);

  @override
  void dispose() {
    _isGone = true;
    _stop();
    unawaited(_saveList());
    unawaited(_saveWords());
    door.close();
    for (final c in _talks.values) {
      c.dispose();
    }
    super.dispose();
  }
}

double _nowMs() => DateTime.now().millisecondsSinceEpoch.toDouble();
