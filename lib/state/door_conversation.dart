part of 'door_store.dart';

/// Words of the person that are not in the transcript yet.
class _Mine {
  _Mine({required this.id, required this.text, required this.at, this.files = const [], this.delivery = Delivery.sending, this.after});
  final String id, text;
  final List<Draft> files;
  final DateTime at;
  Delivery delivery;

  /// so many of its files are still being read from the disk: it does not go without them
  int coming = 0;

  /// and until then this is what was kept of them: whoever ends the app meanwhile finds them again
  List<Json>? unread;

  /// it was given to the door: from then on it may have arrived, whatever the door says
  bool isOut = false;

  /// the newest own message that was there when it went out: only a later one can be this one. null: nobody knew
  String? after;

  /// what the list says of it. null: only its files could tell, and they are not read yet
  String? get line => text.isNotEmpty ? text : (files.firstOrNull?.isPicture ?? false ? L('รูป', 'Picture') : files.firstOrNull?.name);

  Bubble get bubble => Bubble(
    id: id,
    author: Author.me,
    text: text,
    at: at,
    files: [for (final f in files) Attached(name: f.name, bytes: f.bytes, isPicture: f.isPicture, progress: f.isReady ? null : f.progress)],
    delivery: delivery,
  );
}

/// One chat: Conversation.swift, Engine.swift and Sending.swift in oc-next. The store makes it, and it lives as long as the store.
class DoorConversation extends ChangeNotifier implements Conversation {
  DoorConversation._(this._store, this.id);
  final DoorStore _store;
  @override
  final String id;

  // what was read, as the Mac sent it: only what is new has to come
  static const _usual = 4000000;
  int _bytes = _usual, _had = 0;
  String? _etag;
  List<Message> _messages = [];

  List<Bubble> _all = [], _shown = const [];
  int _window = 20;
  String? _from, _newFrom, _markBefore;
  bool _isLoading = true, _isNew = false, _isAgain = false;
  Future<void>? _reading, _older;
  Timer? _later;
  (double, double, String)? _seen;

  final List<_Mine> _pending = [];
  bool _isDelivering = false, _isCarrying = false, _sendsWhenUp = false;

  /// large files that are on their way, by their id
  final Map<String, Halt> _halts = {};
  String _draft = '';
  List<Draft> _files = [];

  /// the files of a kept draft while they are read from the disk, and whether all of them were there
  List<Json>? _unread;
  Future<bool>? _unpacking;
  String? _problem, _readProblem;

  /// [_problem] tells of words that were lost on the way: it goes when they turn up after all
  bool _isOfLost = false;

  /// what is left of an own message, words and number of files, when what was found in it is taken out: "yes" twice is two messages
  final Map<String, (String, int)> _left = {};

  Body? get _body => _store._herd.bodies[id];
  bool get _isSilent => _store._list.rows[id]?.isSilent ?? false;
  bool get _goesOn => _body?.status == 'working' || _body?.status == 'blocked' || ask != null;

  @override
  bool get isLoading => _isLoading;
  @override
  String? get problem => _problem ?? _readProblem;
  @override
  List<Bubble> get bubbles => _shown;
  @override
  String? get newFrom => _newFrom;
  @override
  AskCard? get ask => _store._asks[id]?.first;
  @override
  Work? get work => _body?.status != 'working' || _isSilent ? null : _store._herd.works[id] ?? const Work();
  @override
  bool get hasOlder => _all.length > _window || _hasMore;
  @override
  String get draft => _draft;
  @override
  List<Draft> get files => _files;
  @override
  bool get sendsWhenUp => _sendsWhenUp;

  @override
  void clearProblem() {
    if (problem == null) return;
    _problem = _readProblem = null;
    _tell();
  }

  void _says(String? problem, {bool isOfLost = false}) {
    _problem = problem;
    _isOfLost = isOfLost;
  }

  void _tell() {
    if (!_store._isGone) notifyListeners();
  }

  // ── reading ──

  void _visit() {
    _window = 20;
    _from = _newFrom = null;
    _markBefore = _store._herd.marks['s:$id'];
    _isNew = true;
    _show();
    _later?.cancel();
    _later = null;
    unawaited(_read());
  }

  void _forget() {
    if (_pending.isNotEmpty || _reading != null) return;
    _messages = [];
    _all = [];
    _shown = const [];
    _etag = null;
    _isLoading = true;
    _bytes = _usual;
    _left.clear();
  }

  /// The Mac said something: does it mean this chat?
  void _hears({bool isAll = false}) {
    final b = _body, now = b == null ? null : (b.size, b.changed, b.status);
    final isNear = _store._open == id || _pending.any((p) => p.delivery != Delivery.sending);
    if (b != null && isNear && _later == null && (isAll || now != _seen)) unawaited(_read());
    if (!_isLoading) _fold(isNews: false);
    final a = ask, w = work, sign = '${a?.id} ${a?.until} ${w?.kind} ${w?.tool} ${w?.detail} ${w?.since} $_isSilent $_wasOn';
    if (sign != _sign) _tell();
    _sign = sign;
    unawaited(_pump());
    unawaited(_carry());
  }

  /// One reader at a time. Somebody who writes on while it is read makes it read again, and then it rests three times as long as that took.
  Future<void> _read() {
    if (_reading case final r?) {
      _isAgain = true;
      return r;
    }
    return _reading = _readOnce().whenComplete(() => _reading = null);
  }

  Future<void> _readOnce() async {
    // (one whom no list has named yet is read when it has: each whole news leads here)
    if (_store._isResting || _store._isGone || !_store.isListed) return;
    final began = DateTime.now(), b = _body;
    _seen = b == null ? null : (b.size, b.changed, b.status);
    _isAgain = false;
    final isKept = _messages.isNotEmpty && _had == _bytes, asked = _bytes, last = isKept ? _messages.where((m) => m.uuid != null).lastOrNull?.uuid : null;
    try {
      final t = await _store.door.talk(id, bytes: asked, had: isKept ? _etag : null, after: last);
      if (_store._isGone) return;
      if (!t.same) {
        final at = t.from == null ? -1 : _messages.lastIndexWhere((m) => m.uuid == t.from);
        _messages = [..._messages.take(at + 1), ...t.messages];
        _etag = t.etag;
      }
      _had = asked;
      _isLoading = false;
      _readProblem = null;
      _fold(isNews: true);
      _tell();
    } on DoorTrouble catch (e) {
      // (closed by ourselves, or already told by the line over the list)
      if (_store._isResting || _store._isGone) return;
      if (_isLoading || e.kind == TroubleKind.refused) _readProblem = _whyUnread(e);
      _tell();
      // the line to the Mac is there, and this was lost on the way
      if (e.mayHaveArrived && _store._open == id && _store._link.state == LinkState.online) _readLater(const Duration(seconds: 4));
      return;
    }
    if (!_isAgain || _store._isResting) return;
    final took = DateTime.now().difference(began) * 3, wait = took > const Duration(seconds: 20) ? const Duration(seconds: 20) : took;
    _readLater(wait);
  }

  void _readLater(Duration wait) {
    _later?.cancel();
    _later = Timer(wait, () {
      _later = null;
      unawaited(_read());
    });
  }

  bool _wasOn = false;

  /// what a screen shows beside the bubbles: with ten at work there is news every second, and hardly any of it is for this chat
  String _sign = '';

  /// Makes the bubbles out of what was read. Without news only when whether it goes on is another thing by now: then an unfinished step is
  /// over, or runs.
  void _fold({required bool isNews}) {
    final goesOn = _goesOn;
    if (!isNews && goesOn == _wasOn) return;
    _wasOn = goesOn;
    _all = foldTranscript(_messages, isWorking: goesOn);
    _settle();
    if (isNews && _isNew) {
      _isNew = false;
      final mark = _markBefore, i = mark == null ? -1 : _all.lastIndexWhere((b) => mark == b.id || mark.startsWith('${b.id}·'));
      final at = i < 0 ? -1 : _all.indexWhere((b) => b.author == Author.oracle, i + 1);
      if (at >= 0) {
        _newFrom = _all[at].id;
        _window = max(_window, min(60, _all.length - at + 2));
      }
    }
    _show();
    _markRead();
  }

  void _show() {
    // The window grows at its lower end: if its first message went with every new one, the words would move under the eyes of somebody who
    // reads further up. Opening the chat again cuts it back.
    final i = _from == null ? -1 : _all.indexWhere((b) => b.id == _from);
    if (i >= 0 && _all.length - i <= 600) _window = max(_window, _all.length - i);
    final first = max(0, _all.length - _window);
    _from = first < _all.length ? _all[first].id : null;
    _shown = List.unmodifiable([..._all.skip(first), for (final p in _pending) p.bubble]);
  }

  /// The Mac reads the end of a transcript, and four times as much when somebody wants more. One that nobody can wake is read whole already.
  bool get _hasMore {
    final b = _body;
    return b != null && !_isLoading && !(b.pane.isEmpty && b.slept == null) && _bytes < b.size && _bytes < 200000000;
  }

  @override
  Future<void> loadOlder() => _older ??= _loadOlder().whenComplete(() => _older = null);

  Future<void> _loadOlder() async {
    if (_all.length <= _window) {
      if (!_hasMore) return;
      final was = _bytes;
      _bytes *= 4;
      await _reading;
      await _read();
      if (_had != _bytes) {
        _bytes = was;
        _readProblem ??= L('ข้อความเก่ากว่านี้ยังไม่มา ลองอีกครั้ง', 'The older messages did not come. Try again.');
        return _tell();
      }
    }
    _window = max(20, min(_window + 60, _all.length));
    _show();
    _tell();
  }

  /// Read is what stands before the person's eyes: the chat is open, the app in front, and the answer is through.
  void _markRead() {
    final s = _store;
    if (s._open != id || !s._isFront || s._isResting || _isLoading || _body == null || _body!.status == 'working') return;
    final last = _all.where((b) => b.author != Author.note).lastOrNull;
    if (last == null || last.author == Author.me && last.name == null) return;
    if (s._herd.lasts[id]?.last.id case final l? when _all.any((b) => l.startsWith(b.id))) s._readHere[id] = l;
    final mark = markOf(last);
    if (s._herd.marks['s:$id'] == mark) return;
    s._owe('marks', {'s:$id': mark});
    s._changed();
  }

  // ── writing ──

  @override
  set draft(String words) {
    if (words == _draft) return;
    final wasEmpty = _draft.trim().isEmpty;
    // (else half a sentence would go out as soon as a file is up)
    final waited = _sendsWhenUp;
    _sendsWhenUp = false;
    _draft = words;
    _store._wordsChanged();
    // (the text field shows the words itself: whoever listens wants to know whether there are any)
    if (waited || wasEmpty != words.trim().isEmpty) _tell();
  }

  @override
  void addFile(String name, Uint8List bytes, {required bool isPicture}) {
    final f = Draft(id: _newId(), name: name, bytes: bytes, isPicture: isPicture);
    if (_adds(f)) unawaited(_store.keep.write('file-${f.id}', base64Encode(bytes)));
  }

  @override
  void addPath(String name, String path, int size, {required bool isPicture, bool isCopy = false}) {
    final f = Draft.at(path, id: _newId(), name: name, size: size, isPicture: isPicture, isCopy: isCopy);
    if (size > DoorClient.big) {
      _clean(f);
      _says(L('ไฟล์นั้นใหญ่กว่า 2 GB ส่งไม่ได้', 'That file is larger than 2 GB, and cannot be sent.'));
      return _tell();
    }
    if (_adds(f)) unawaited(_carry());
  }

  bool _adds(Draft f) {
    final isFull = _files.length >= 10;
    if (isFull) {
      _clean(f);
      _says(L('ข้อความหนึ่งแนบได้ไม่เกิน 10 ไฟล์ ที่เหลือส่งในข้อความถัดไป', 'One message takes up to 10 files. Send the rest with the next one.'));
    } else {
      _files = [..._files, f];
      _sendsWhenUp = false;
      _store._wordsChanged();
      _says(null);
    }
    _tell();
    return !isFull;
  }

  @override
  void removeFile(String id) {
    final gone = _files.where((f) => f.id == id).toList();
    _files = _files.where((f) => f.id != id).toList();
    _sendsWhenUp = false;
    _halts[id]?.call();
    gone.forEach(_clean);
    _store._wordsChanged();
    _tell();
  }

  /// Nobody needs it here any more. Of what lies at a path only the copy goes that a phone made for this app: everything else is the person's own.
  void _clean(Draft f) {
    if (f.path == null) return unawaited(_store.keep.write('file-${f.id}', ''));
    final all = _store._talks.values.expand((c) => [...c._files, for (final p in c._pending) ...p.files]);
    if (f.isCopy && !all.any((o) => o.id != f.id && o.path == f.path)) throwAway(f.path!);
  }

  /// Large files go ahead of the words, one after the other, while the person still writes. After a broken line this is called again by the
  /// next news, and it goes on where the Mac has it.
  Future<void> _carry() async {
    final s = _store;
    // (nothing goes up for a chat that is not there any more)
    bool isOn() => !s._isGone && s._link.state == LinkState.online && _body != null;
    Draft? next() => _files.where((f) => !f.isReady && !f.hasFailed).firstOrNull;
    if (_isCarrying || next() == null || s._isResting || !isOn()) return;
    _isCarrying = true;
    try {
      await s._deed(() async {
        for (Draft? f; isOn() && (f = next()) != null;) {
          if (!await _carryOne(f!)) break;
        }
      });
    } finally {
      _isCarrying = false;
    }
    if (s._isGone || !_sendsWhenUp || !_files.every((f) => f.isReady)) return;
    _sendsWhenUp = false;
    await send();
  }

  /// false: there is no line, and it waits for one.
  Future<bool> _carryOne(Draft f) async {
    final s = _store, halt = _halts[f.id] = Halt();
    void put(Draft now) {
      if (s._isGone || !_files.any((o) => o.id == f.id)) return;
      _files = [for (final o in _files) o.id == f.id ? now : o];
      _tell();
    }

    try {
      final sent = await s.door.carry(
        f.path!,
        f.name,
        chat: id,
        tells: (p) => put(f.goes(progress: p)),
        halt: halt,
      );
      put(f.goes(sent: sent));
      s._wordsChanged();
    } on DoorTrouble catch (e) {
      // (the person took it out, or the app is closed)
      if (halt.isAsked || s._isGone) return !s._isGone;
      if (e.mayHaveArrived && (s._isResting || s._link.state != LinkState.online)) {
        put(f.goes());
        return false;
      }
      _sendsWhenUp = false;
      if (e.message == DoorClient.noFile || e.message == DoorClient.oldMac) {
        // no second try helps
        removeFile(f.id);
        _says(
          e.message == DoorClient.oldMac
              ? doorWords(e)
              : L('เปิด ${f.name} ไม่ได้แล้ว เลือกไฟล์ใหม่อีกครั้ง', '${f.name} cannot be opened any more. Pick it again.'),
        );
      } else {
        put(f.goes(hasFailed: true));
        _says(
          e.mayHaveArrived ? L('${f.name} ไปไม่ถึง Mac กดส่งเพื่อลองอีกครั้ง', '${f.name} did not get to the Mac. Press Send to try it again.') : doorWords(e),
        );
      }
      _tell();
    } finally {
      _halts.remove(f.id);
    }
    return true;
  }

  @override
  Future<void> send() async {
    // (a draft of the last time stands there before its files do: it does not go without them)
    if (_unpacking case final all?) {
      final isWhole = await all;
      if (!isWhole || _store._isGone) return;
    }
    final text = _draft.trim();
    if (text.isEmpty && _files.isEmpty) return;
    if (_isNowhere()) return;
    if (!_files.every((f) => f.isReady)) {
      _sendsWhenUp = true;
      _files = [for (final f in _files) f.hasFailed ? f.goes() : f];
      _says(null);
      _tell();
      return _carry();
    }
    _pending.add(_Mine(id: _newId(), text: text, files: _files, at: DateTime.now()));
    _draft = '';
    _files = [];
    _newFrom = null;
    _says(null);
    await _goOn();
  }

  bool _isNowhere() {
    if (_body != null || !_store.isListed) return false;
    _says(L('แชทนี้ไม่อยู่แล้ว', 'This chat is not there any more.'));
    _tell();
    return true;
  }

  @override
  String? say(String words) {
    final text = words.trim();
    if (text.isEmpty || _isNowhere()) return null;
    final mine = _Mine(id: _newId(), text: text, files: const [], at: DateTime.now());
    _pending.add(mine);
    _newFrom = null;
    _says(null);
    unawaited(_goOn());
    return mine.id;
  }

  @override
  Future<void> sendAgain(String bubble) async {
    final p = _pending.where((p) => p.id == bubble && p.delivery == Delivery.notSent).firstOrNull;
    if (p == null) return;
    _pending
      ..remove(p)
      ..add(
        p
          ..delivery = Delivery.sending
          ..isOut = false,
      );
    _says(null);
    await _goOn();
  }

  @override
  void drop(String bubble) {
    final p = _pending.where((p) => p.id == bubble && (p.delivery == Delivery.notSent || !p.isOut)).firstOrNull;
    if (p == null) return;
    _gone(p);
    _says(null);
    unawaited(_store._saveWords());
    _show();
    _tell();
    _store._changed();
  }

  void _gone(_Mine p) {
    _pending.remove(p);
    p.files.forEach(_clean);
  }

  Future<void> _goOn() async {
    unawaited(_store._saveWords());
    _show();
    _tell();
    _store._changed();
    await _pump();
  }

  /// What may go out now. What was written without a line waits, and so does what was written while a menu stands in the terminal: words typed
  /// now would answer it.
  List<_Mine> _due() {
    final s = _store, out = _pending.where((p) => p.delivery == Delivery.sending && !p.isOut).toList();
    if (out.isEmpty || out.any((p) => p.coming > 0) || s._isResting || s._isGone || s._link.state != LinkState.online) return const [];
    final look = s._looks[id];
    if (look?.card != null) {
      if (_problem == null) {
        _says(L('มันกำลังถามคุณอยู่ ตอบก่อน แล้วข้อความนี้จะไปเอง', 'It is asking you something. Answer that first, and your words go out by themselves.'));
        _tell();
      }
      return const [];
    }
    // (an answer is on its way there, or nobody has looked since what it asks next)
    if (look?.answered != null) return const [];
    // (its question is on the way here)
    if (_body?.status == 'blocked' && (look == null || look.isAsking)) return const [];
    return out;
  }

  /// One delivery at a time. What was written meanwhile waits, and goes out together.
  Future<void> _pump() async {
    if (_isDelivering || _due().isEmpty) return;
    _isDelivering = true;
    await _store._deed(() async {
      // what was said there before has to be known, or an older message with the same words would count as this one
      if (_isLoading) {
        try {
          await (_reading ?? _read());
        } catch (_) {
          // (nobody can read it: the words go all the same)
        }
      }
      final out = _due();
      if (out.isNotEmpty) return _deliver(out);
      _isDelivering = false;
    });
  }

  Future<void> _deliver(List<_Mine> out) async {
    final s = _store;
    _says(null);
    for (final p in out) {
      p.isOut = true;
      p.after = _isLoading ? null : _all.where(_isMine).lastOrNull?.id ?? '';
    }
    try {
      // whenever the app is ended, the next start knows that these may have arrived
      if (!await s._saveWords()) {
        return _back(
          out,
          L(
            'เก็บข้อความลงเครื่องนี้ไม่ได้ ดูว่าที่เก็บข้อมูลเต็มไหม ยังไม่ได้ส่งอะไร',
            'This device could not keep the message. Is its storage full? Nothing was sent.',
          ),
          isLost: false,
        );
      }
      final paths = <String>[];
      try {
        for (final p in out) {
          for (final (i, f) in p.files.indexed.toList()) {
            paths.add(f.sent ?? (f.bytes != null ? await s.door.upload(f.bytes!, f.name) : await _carryLate(p, i)));
          }
        }
      } on DoorTrouble catch (e) {
        final words = e.mayHaveArrived
            ? L('ไฟล์ไปไม่ถึง Mac ยังไม่ได้ส่งอะไร ลองส่งอีกครั้ง', 'The file did not get to the Mac, and nothing was sent. Try it again.')
            : doorWords(e);
        return _back(out, words, isLost: false);
      }
      await s.door.say(
        id,
        out.map((p) => p.text).where((t) => t.isNotEmpty).join('\n\n'),
        files: paths,
        sleeps: _body?.slept != null,
        isLarge: out.any((p) => p.files.any((f) => f.size > DoorClient.most)),
      );
      for (final p in out) {
        p.delivery = Delivery.sent;
      }
      _wrote();
    } on DoorTrouble catch (e) {
      final isLost = _isLost(e);
      // (the Mac has thrown it away meanwhile: the next try brings it there anew)
      if (e.message == DoorClient.noFile) {
        for (final p in out) {
          p.files.setAll(0, [for (final f in p.files) f.path == null ? f : f.goes()]);
        }
      }
      _back(out, isLost ? _lostWords : doorWords(e), isLost: isLost);
    } finally {
      _isDelivering = false;
      if (!s._isGone) {
        unawaited(s._saveWords());
        _show();
        _tell();
        s._changed();
        // (with an answer that was lost the transcript is the only one who knows)
        unawaited(_read());
        unawaited(_pump());
      }
    }
  }

  /// A large one that was at the Mac once, and is not there any more: the words wait for it in their bubble.
  Future<String> _carryLate(_Mine p, int i) async {
    final f = p.files[i], halt = _halts[f.id] = Halt();
    void put(Draft now) {
      p.files[i] = now;
      if (_store._isGone) return;
      _show();
      _tell();
    }

    try {
      final sent = await _store.door.carry(
        f.path!,
        f.name,
        chat: id,
        tells: (n) => put(f.goes(progress: n)),
        halt: halt,
      );
      put(f.goes(sent: sent));
      return sent;
    } on DoorTrouble {
      put(f.goes());
      rethrow;
    } finally {
      _halts.remove(f.id);
    }
  }

  /// They stand there as not sent, and so does what was to follow them. Only the person sends them again.
  void _back(List<_Mine> out, String why, {required bool isLost}) {
    // the transcript was faster than the answer, and has them
    if (isLost && !out.any(_pending.contains)) return;
    if (!isLost) _return(out);
    for (final p in _pending.where((p) => p.delivery == Delivery.sending)) {
      p.delivery = Delivery.notSent;
    }
    _says(why, isOfLost: isLost);
  }

  /// A clear no: none of it is in the transcript, whatever looked like it there.
  void _return(List<_Mine> out) {
    for (final p in out.reversed) {
      // (without a known message before it, an older one with the same words would take it away later)
      if (p.after == null) p.isOut = false;
      if (_pending.contains(p)) continue;
      _pending.insert(0, p);
      for (final f in p.files) {
        if (f.bytes case final b?) unawaited(_store.keep.write('file-${f.id}', base64Encode(b)));
      }
    }
  }

  void _wrote() {
    if (_body?.spot case final spot?) _store._owe('written', {spot: _nowMs()});
  }

  static bool _isMine(Bubble b) => b.author == Author.me && b.name == null;
  static String _norm(String s) => s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');

  /// Takes away what the transcript has by now.
  void _settle() {
    if (_pending.isEmpty) return;
    final mine = _all.where(_isMine).toList(), last = mine.skip(max(0, mine.length - 40)).toList();
    var isLess = false;
    for (final p in _pending.where((p) => p.after != null || p.isOut && p.delivery != Delivery.sending).toList()) {
      final m = _arrived(p, last);
      if (m == null) continue;
      // one that went out before it, and never got a line of its own there (a command for the terminal), is through as well
      final before = _pending.take(_pending.indexOf(p)).where((o) => o.delivery == Delivery.sent).toList();
      [...before, p].forEach(_gone);
      isLess = true;
    }
    if (!isLess) return;
    if (_isOfLost && !_pending.any((p) => p.delivery == Delivery.notSent)) _says(null);
    unawaited(_store._saveWords());
    _store._changed();
  }

  /// The same words said earlier are no proof: it has to be a message from then on.
  Bubble? _arrived(_Mine p, List<Bubble> mine) {
    final words = _norm(p.text), at = p.after == null ? -1 : mine.indexWhere((m) => m.id == p.after);
    final from = p.at.subtract(const Duration(seconds: 60));
    for (final (i, m) in mine.indexed) {
      // without a known one before it the time has to tell. The two clocks may differ by a minute
      final isLater = at >= 0 ? i > at : p.after == '' || (m.at?.isAfter(from) ?? i >= mine.length - 3);
      if (!isLater) continue;
      final (rest, files) = _left[m.id] ?? (_norm(m.text), m.files.length);
      final found = rest.indexOf(words);
      if (words.isEmpty ? files == 0 : found < 0) continue;
      _left[m.id] = (words.isEmpty ? rest : rest.replaceRange(found, found + words.length, ' '), max(0, files - p.files.length - p.coming));
      return m;
    }
    return null;
  }

  // ── answering ──

  @override
  Future<void> answer(AskCard card, AskAnswer a) async {
    final s = _store, asked = card.approval, came = s._appeared[card.id];
    // it does not stand there any more, or nobody can have read it yet: a tap that was meant for the card before it
    if (!(s._asks[id]?.any((c) => c.id == card.id) ?? false) || came == null || DateTime.now().difference(came) < s.tooSoon) return;
    // a question is not allowed, and a tool is not chosen
    if (card.kind == AskKind.approval ? a is Choose || a is ChooseSeveral : a is Allow) return;
    _says(null);
    try {
      await s._deed(() => asked != null ? _verdict(card, asked, a) : _choose(card, a));
    } on DoorTrouble catch (e) {
      if (s._isGone) return;
      final isLate = e.kind == TroubleKind.late || e.status == 404 || const {'answered already', 'another question'}.contains(e.message);
      if (asked != null) {
        if (!isLate) s._answered.remove(asked.id);
      } else if (s._looks[id] case final l?) {
        // (a terminal may ask the very same again, and this answer did not go in)
        l.answered = null;
        if (!isLate) l.card ??= card;
        l.at = null;
      }
      _says(
        isLate
            ? _lateWords
            : (_isLost(e) ? L('คำตอบอาจไปไม่ถึง ดูก่อนว่ามันยังถามอยู่ไหม', 'Your answer may not have arrived. Look whether it still asks.') : doorWords(e)),
      );
    }
    if (s._isGone) return;
    s
      .._renew()
      .._look()
      .._changed();
    _tell();
    unawaited(_read());
    unawaited(_pump());
  }

  Future<void> _verdict(AskCard card, Approval asked, AskAnswer a) async {
    final s = _store, said = s._said[asked.id] ?? const <String>[], reply = card.kind == AskKind.menu ? replyTo(card, a) : null;
    // an oracle may ask several things, one card after the other: the answers go out together
    if (reply != null && cardOfApproval(asked, chat: id, said: [...said, reply]).kind == AskKind.menu) {
      s
        .._said[asked.id] = [...said, reply]
        .._wordsChanged();
      return;
    }
    s._answered.add(asked.id);
    _isTaken();
    await s.door.allow(
      asked.id,
      yes: a is Allow,
      always: a is Allow && a.always,
      reason: reasonFor(card, a, said: said),
    );
    _wrote();
  }

  Future<void> _choose(AskCard card, AskAnswer a) async {
    final l = _store._looks[id]!;
    l
      ..card = null
      ..answered = card
      ..answeredAt = DateTime.now()
      ..isAnswering = true;
    _isTaken();
    try {
      await _store.door.choose(
        id,
        card.menu!,
        option: a is Choose ? a.option : null,
        several: a is ChooseSeveral ? a.options : null,
        text: switch (a) {
          Choose(:final text) || ChooseSeveral(:final text) => text,
          _ => null,
        },
        cancel: a is CancelAsk || a is Deny,
      );
    } finally {
      l.isAnswering = false;
    }
    l.at = l.answeredAt = DateTime.now();
    _store._lookSoon(id, l);
    _wrote();
  }

  /// The card goes at once: a second tap finds nothing.
  void _isTaken() {
    _store
      .._renew()
      .._changed();
    _tell();
  }

  @override
  Future<void> interrupt() async {
    try {
      await _store._deed(() => _store.door.interrupt(id));
    } on DoorTrouble catch (e) {
      _says(_isLost(e) ? L('ต่อ Mac ไม่ติด มันอาจยังทำงานอยู่', 'No connection to the Mac. It may still be at work.') : doorWords(e));
      _tell();
    }
  }

  // ── what is kept ──

  Json? get _kept {
    // (a large one is not copied: only where it lies is kept, and what the Mac called it)
    Json file(Draft f) => {
      'id': f.id,
      'name': f.name,
      'isPicture': f.isPicture,
      if (f.path case final p?) ...{'path': p, 'size': f.size, 'isCopy': f.isCopy, 'sent': ?f.sent},
    };
    final left = _pending.where((p) => p.delivery != Delivery.sent);
    if (_draft.isEmpty && _files.isEmpty && _unread == null && left.isEmpty) return null;
    return {
      'draft': _draft,
      'files': [...?_unread, for (final f in _files) file(f)],
      'left': [
        for (final p in left)
          {
            'id': p.id,
            'text': p.text,
            'at': p.at.millisecondsSinceEpoch,
            'after': ?p.after,
            'isOut': p.isOut,
            'isWaiting': p.delivery == Delivery.sending && !p.isOut,
            'files': p.unread ?? [for (final f in p.files) file(f)],
          },
      ],
    };
  }

  /// What was on its way when the app was closed is not sent again by itself: an oracle would do the thing twice. The transcript tells what
  /// arrived; the rest stands there as not sent, for the person to decide. What never left this device goes out as soon as it can.
  void _take(Json kept) {
    Future<List<Draft>> files(Object? all) async => [
      for (final f in (all as List? ?? const []).cast<Json>())
        if (f['path'] case final String path)
          Draft.at(
            path,
            id: f['id'] as String,
            name: f['name'] as String,
            size: (f['size'] as num).toInt(),
            isPicture: f['isPicture'] as bool,
            isCopy: f['isCopy'] as bool? ?? false,
            sent: f['sent'] as String?,
          )
        else if (await _store.keep.read('file-${f['id']}') case final d?)
          if (_unpack(d) case final b?) Draft(id: f['id'] as String, name: f['name'] as String, bytes: b, isPicture: f['isPicture'] as bool),
    ];
    if (_draft.isEmpty) _draft = kept['draft'] as String? ?? '';
    final was = (kept['files'] as List? ?? const []).cast<Json>();
    if (was.isNotEmpty) {
      _unread = was;
      _unpacking = () async {
        final mine = await files(was), isWhole = mine.length == was.length;
        if (_store._isGone) return isWhole;
        _files = [...mine, ..._files];
        _unread = _unpacking = null;
        if (!isWhole) _says(L('ไฟล์ที่แนบไว้หายไป ยังไม่ได้ส่งอะไร', 'An attached file is not here any more. Nothing was sent.'));
        _tell();
        unawaited(_carry());
        return isWhole;
      }();
    }
    // what was to follow a message that may be lost waits for the person as well
    var isHeld = false;
    for (final (i, j) in (kept['left'] as List? ?? const []).cast<Json>().indexed) {
      isHeld = isHeld || j['isWaiting'] != true;
      final list = <Draft>[], many = (j['files'] as List? ?? const []).length;
      final p =
          _Mine(
              id: j['id'] as String,
              text: j['text'] as String,
              at: DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt()),
              after: j['after'] as String?,
              delivery: isHeld ? Delivery.notSent : Delivery.sending,
              files: list,
            )
            // (an older file does not say so: then it may have arrived)
            ..isOut = j['isOut'] as bool? ?? true
            ..coming = many
            ..unread = many == 0 ? null : (j['files'] as List).cast<Json>();
      _pending.insert(i, p);
      if (many == 0) continue;
      unawaited(() async {
        list.addAll(await files(j['files']));
        if (_store._isGone) return;
        p
          ..coming = 0
          ..unread = null;
        if (list.length < many && _pending.contains(p)) {
          // (the other one may have arrived: only what a second try would do is said)
          _says(
            p.delivery == Delivery.sending
                ? L('ไฟล์ที่แนบไว้หายไป ยังไม่ได้ส่งอะไร', 'An attached file is not here any more. Nothing was sent.')
                : L(
                    'ไฟล์ที่แนบไว้หายไป ถ้าส่งอีกครั้ง ข้อความจะไปโดยไม่มีไฟล์นั้น',
                    'An attached file is not here any more. Sent again, the message goes without it.',
                  ),
          );
          p.delivery = Delivery.notSent;
        }
        _show();
        _tell();
        _store._changed();
        unawaited(_pump());
      }());
    }
    _show();
    _tell();
  }

  @override
  void dispose() {
    _later?.cancel();
    for (final h in _halts.values.toList()) {
      h();
    }
    super.dispose();
  }
}

/// null: nobody can read it, and it counts as missing.
Uint8List? _unpack(String text) {
  try {
    return base64Decode(text);
  } on FormatException {
    return null;
  }
}

final _random = Random();
String _newId() => 'mine-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 30).toRadixString(36)}';

/// Nobody knows whether it arrived. (The Mac says 0 when it was its own line to another computer that broke.)
///
/// Of a file that it could not bring there it says 0 as well, and then no word was typed (Reach.types in oc-next).
bool _isLost(DoorTrouble e) => (e.mayHaveArrived || e.status == 0) && e.message != DoorClient.noFile && e.message != _notWhole;
const _notWhole = 'the file did not arrive whole';

String get _lostWords =>
    L('ต่อไม่ติดกลางทาง ข้อความอาจไปถึงแล้ว ดูในแชทก่อนส่งซ้ำ', 'The line broke. Your message may have arrived: look before you send it again.');
String get _lateWords => L('ตอบไปแล้ว หรือรอนานเกินไป คำตอบนี้ไม่มีผลอะไร', 'It was answered already, or it waited too long. This answer changed nothing.');

String _whyUnread(DoorTrouble e) => switch (e.kind) {
  TroubleKind.noConnection ||
  TroubleKind.shut ||
  TroubleKind.notOracleOne => L('ต่อ Mac ได้เมื่อไหร่ ข้อความจะขึ้นเอง', 'The messages come as soon as your Mac answers.'),
  _ => doorWords(e),
};

/// What the Mac said, in words for a person. What nobody knows is shown as the Mac said it.
String doorWords(DoorTrouble e) => switch (e.message) {
  _ when e.kind == TroubleKind.unpaired => L(
    'ปลายทางไม่รู้จักเครื่องนี้แล้ว จับคู่ใหม่ได้ที่หน้ารายชื่อ',
    'It does not know this device any more. Pair it again from the list.',
  ),
  'it is still at work, and nothing was sent' => L(
    'มันยังทำงานอยู่ และยังไม่ได้ส่งอะไร ส่งอีกครั้งได้เลย',
    'It was still at work, and nothing was sent. Send it again.',
  ),
  'no connection' || '' => L('ต่อเครื่องนั้นไม่ติด', 'No connection to that computer.'),
  'it is not there any more' => L('แชทนี้ไม่อยู่แล้ว', 'This chat is not there any more.'),
  'it is not in that pane any more' => L('pane นี้เปลี่ยนไปเป็นเซสชันอื่นแล้ว ยังไม่ได้ส่งอะไร', 'Another session runs in that pane by now. Nothing was sent.'),
  _notWhole => L('ไฟล์ไปไม่ถึงเครื่องนั้น ยังไม่ได้ส่งอะไร ลองส่งอีกครั้ง', 'The file did not get to that computer, and nothing was sent. Try it again.'),
  'the picture did not arrive' => L(
    'Claude Code ไม่ได้รับรูป ข้อความอาจค้างอยู่ในเทอร์มินัล ดูก่อนส่งซ้ำ',
    'Claude Code did not take the picture. Your words may still stand in its terminal: look before you send them again.',
  ),
  'it asks something' => L('มันกำลังถามคุณอยู่ ตอบคำถามก่อน แล้วค่อยส่ง', 'It is asking you something. Answer that first, then send this.'),
  'half-written words stand in its field' => L(
    'มีข้อความพิมพ์ค้างอยู่ในเทอร์มินัลของมัน ยังไม่ได้ส่งอะไร ส่งหรือลบข้อความที่ค้างก่อน',
    'Half-written words stand in its terminal. Nothing was sent: send or clear those first.',
  ),
  'its field is not there' => L(
    'เทอร์มินัลของมันเปิดหน้าอื่นอยู่ ยังไม่ได้ส่งอะไร ปิดหน้านั้นก่อน',
    'Its terminal shows something else instead of its text field. Nothing was sent: close that first.',
  ),
  'it sleeps, files wait' => L('มันหลับอยู่ ปลุกก่อน แล้วค่อยส่งรูปหรือไฟล์', 'It sleeps. Wake it first, then send a picture or a file.'),
  'it sleeps' => L('มันหลับอยู่', 'It sleeps.'),
  'it asks about its folder' => L('มันถามก่อนว่าเชื่อถือโฟลเดอร์นี้ไหม กดปลุกเพื่อตอบ', 'It asks first whether it may trust its folder. Press Wake to answer.'),
  'no transcript' => L('ยังไม่มีบทสนทนาในแชทนี้', 'Nothing was said in this chat yet.'),
  'too long to read while it sleeps' => L('แชทนี้ยาวเกินไปที่จะอ่านตอนหลับ', 'This chat is too long to read while it sleeps.'),
  DoorClient.noFile => L(
    'ไฟล์ที่แนบไว้ไม่อยู่แล้ว ยังไม่ได้ส่งอะไร ส่งอีกครั้ง หรือเลือกไฟล์ใหม่',
    'An attached file is not there any more, and nothing was sent. Send it again, or pick the file anew.',
  ),
  DoorClient.oldMac => L(
    'อัปเดต Oracle One บน Mac ก่อน ถึงจะส่งไฟล์ที่ใหญ่กว่า 20 MB ได้',
    'Oracle One on the Mac has to be updated before it takes files over 20 MB.',
  ),
  'the disk of that Mac is nearly full' => L(
    'ดิสก์ของ Mac เครื่องนั้นใกล้เต็ม ไฟล์นี้ยังไม่ได้ส่ง',
    'The disk of that Mac is nearly full. The file was not sent.',
  ),
  'file over 2 GB' || 'file over 20 MB' => L('ไฟล์นั้นใหญ่เกินไป', 'That file is too large.'),
  'the question did not take the answer' => L('เทอร์มินัลไม่รับคำตอบ ไปตอบที่เทอร์มินัลนั้นแทน', 'The terminal did not take the answer. Answer it there.'),
  final m => m,
};
