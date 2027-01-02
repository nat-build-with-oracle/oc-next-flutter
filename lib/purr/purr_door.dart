import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import '../door/door.dart';
import '../door/door_client.dart' show DoorClient, Halt;
import '../door/trouble.dart';
import '../door/wire.dart';
import '../state/keep.dart';
import '../state/steps.dart' show cut;
import '../state/transcript.dart';
import 'purr_line.dart';

/// A cat of a team, or a folder with chats that belongs to nobody.
class _Cat {
  const _Cat({required this.space, required this.place, required this.cwd, this.bot, this.name});
  final String space, place, cwd;
  final String? bot, name;
}

/// One chat, as the server lists it.
class _Chat {
  _Chat(this.id, {required this.cwd, required this.changed, this.title = '', this.tag, this.engine, this.by, this.isErrand = false});
  final String id, cwd, title;
  final String? tag, engine;

  /// when it changed last, and when a person wrote there last, ms
  double changed;
  final double? by;

  /// what a task or a group's round runs in: no chat of its own
  final bool isErrand;

  static _Chat? read(Object? v) {
    if (v is! Json || v['sessionId'] is! String) return null;
    String words(String k) => v[k] is String ? v[k] as String : '';
    final first = words('firstPrompt').isNotEmpty ? words('firstPrompt') : words('summary');
    var title = [words('customTitle'), words('summary'), words('firstPrompt')].firstWhere((t) => t.isNotEmpty, orElse: () => '');
    final files = title.indexOf('\n\nAttached files: ');
    if (files >= 0) title = title.substring(0, files);
    return _Chat(
      v['sessionId'] as String,
      cwd: words('cwd').isEmpty ? '/' : words('cwd'),
      changed: v['lastModified'] is num ? (v['lastModified'] as num).toDouble() : 0,
      title: title.replaceAll(RegExp(r'\s+'), ' ').trim(),
      tag: v['tag'] is String ? v['tag'] as String : null,
      engine: v['engine'] is String ? v['engine'] as String : null,
      by: v['humanAt'] is num ? (v['humanAt'] as num).toDouble() : null,
      isErrand: _task.hasMatch(first) || _round.hasMatch(first),
    );
  }

  static final _task = RegExp(r'^Task from [^\n]*\((purrclaws|purrbot) task '), _round = RegExp(r'^You are [^\n]* in the (purrclaws|purrbot) room "');
}

/// A turn that was begun here, while its answer comes in.
class _Flow {
  _Flow(this.turn);
  final String turn;

  /// what it writes now, until the transcript has all of it
  String text = '';
  int part = 0, n = 0;
  bool isWhole = false;
  Work work = Work(since: _now());
}

enum _Want { spaces, chats, works, asks }

/// A purrclaws server behind the same door as a Mac: PurrReach and CatHouse of its iPad app, told in the words of Oracle One.
///
///   A team's workspace stands where a computer stands, a cat is an oracle, and each chat with it is one of its bodies.
///   The server says what has changed, and only that is asked for.
///   It knows nothing of what was read or pinned: that is kept on this device.
class PurrDoor implements Door {
  PurrDoor(Uri address, String key, {required this.keep, this.soon = const Duration(milliseconds: 1200), Duration silence = const Duration(seconds: 45)})
    : _line = PurrLine(address, key, silence: silence),
      _hasKey = key.isNotEmpty;
  final Keep keep;

  /// so long it waits for more before it reads the list of the chats once more
  final Duration soon;
  final PurrLine _line;
  final bool _hasKey;
  @override
  ServerKind get kind => ServerKind.purr;

  /// what a chat says that is still at work when the app is put away: the words did not leave this device
  static const notSent = 'it is still at work, and nothing was sent';
  static const _notHere = DoorTrouble(TroubleKind.refused, status: 404, message: 'not here');

  String _machine = 'purrclaws';
  List<_Cat> _cats = const [];
  List<({String id, String name})> _spaces = const [];
  Map<String, _Chat> _chats = {};
  Set<String> _works = {};
  List<Approval> _asks = const [];
  final Map<String, _Flow> _flows = {};
  Map<String, String> _colours = {}, _icons = {};
  final Map<String, ({double at, LastLine? last})> _lasts = {};
  final Map<String, Message> _failed = {};
  final Map<String, ({String? etag, List<Message> messages})> _read = {};
  final Map<String, String> _shots = {};

  /// A chat without words yet, by the id it has here. It keeps that id for as long as the app runs, also when the server has given it another
  /// ([_ids]): whoever looks at it goes on looking at it.
  final Map<String, _Cat> _drafts = {};
  final Map<String, String> _ids = {};

  // ── what this device remembers ──
  Map<String, double> _seen = {}, _talked = {};
  List<String> _pins = [];
  bool _isRemembered = false;

  Future<void> _remember() async {
    if (_isRemembered) return;
    _isRemembered = true;
    try {
      if (jsonDecode(await keep.read('purr') ?? '{}') case final Json j) {
        Map<String, double> times(Object? v) => {
          if (v is Json)
            for (final e in v.entries)
              if (e.value is num) e.key: (e.value as num).toDouble(),
        };
        _seen = times(j['seen']);
        _talked = times(j['talked']);
        if (j['pins'] is List) _pins = (j['pins'] as List).whereType<String>().toList();
      }
    } on FormatException {
      // (as if it was here for the first time)
    }
  }

  void _save() => unawaited(keep.write('purr', jsonEncode({'seen': _seen, 'talked': _talked, 'pins': _pins})));

  // ── who answers ──

  /// The key goes only to somebody who has answered like a purrclaws server without it.
  @override
  Future<Hello> hello() async {
    Object? j;
    try {
      j = await _line.get('/api/info', wait: 12, isNaked: true);
    } on DoorTrouble catch (e) {
      if (e.kind != TroubleKind.unpaired || !_hasKey) rethrow;
    }
    if (_hasKey) j = await _line.get('/api/info', wait: 12);
    if (j case {'machine': final String machine, 'version': final String version, 'claudeVersion': _}) {
      _machine = machine;
      return Hello(app: 'purrclaws', machine: machine, version: version);
    }
    throw const DoorTrouble(TroubleKind.notOracleOne);
  }

  // ── what comes by itself ──

  StreamController<DoorNews>? _out;

  /// what was told on this line so far, each thing by a name of its own. null: nothing yet
  Map<String, String>? _told;
  final Set<_Want> _wants = {};
  bool _isAsking = false;
  Timer? _again, _later;

  @override
  Stream<DoorNews> live({Map<String, double> known = const {}, double? every}) {
    late final StreamController<DoorNews> out;
    StreamSubscription<String>? line;
    void end([Object? why]) {
      if (_out == out) {
        _out = null;
        _again?.cancel();
        _later?.cancel();
        _later = null;
      }
      line?.cancel().ignore();
      if (out.isClosed) return;
      if (why != null) out.addError(why);
      out.close();
    }

    Future<void> start() async {
      await _remember();
      if (out.isClosed || _out != out) return;
      line = _line
          .lines('GET', '/api/events', silence: _line.silence)
          .listen(
            (l) {
              if (!l.startsWith('data:')) {
                if (_told != null && l.startsWith(':')) out.add(const DoorNews(isEmpty: true));
                return;
              }
              try {
                if (jsonDecode(l.substring(5)) case final Json e) _hears(e, end);
              } on FormatException {
                // one line that nobody understands does not end the others
              }
            },
            onError: end,
            onDone: () => end(DoorTrouble.noConnection),
          );
      // (in case a word was lost)
      _again = Timer.periodic(const Duration(minutes: 1), (_) => _want(_Want.values, end));
    }

    out = StreamController(onListen: start, onCancel: end);
    _out?.close();
    _again?.cancel();
    _later?.cancel();
    _later = null;
    _told = null;
    return (_out = out).stream;
  }

  void _hears(Json e, void Function([Object?]) end) {
    final ids = e['ids'] is List ? (e['ids'] as List).whereType<String>().toSet() : <String>{}, id = e['id'];
    switch (e['type']) {
      case 'hello':
        _want(_Want.values, end);
      case 'working.changed' || 'turn.started' || 'turn.ended':
        if (e['type'] == 'working.changed') {
          _works = ids;
        } else if (id is String) {
          e['type'] == 'turn.started' ? _works.add(id) : _works.remove(id);
        }
        if (e['type'] == 'turn.ended' || !_works.every(_chats.containsKey)) _want(const [_Want.chats], end);
        _tell();
      case 'sessions.changed':
        for (final i in ids) {
          final c = _chats[i];
          if (c != null) c.changed = max(c.changed, _now());
        }
        _want(const [_Want.chats], end);
        _tell();
      case 'approvals.changed':
        _want(const [_Want.asks], end);
    }
  }

  void _want(Iterable<_Want> what, [void Function([Object?])? end]) {
    _wants.addAll(what);
    if (_isAsking) return;
    _isAsking = true;
    unawaited(() async {
      try {
        while (_wants.isNotEmpty && _out != null) {
          final now = {..._wants}, out = _out;
          _wants.clear();
          try {
            await _load(now);
            if (_out != out) {
              // (another line was opened meanwhile, and it has to hear everything)
              _wants.addAll(_Want.values);
              continue;
            }
            _tell(isFirst: now.length == _Want.values.length);
          } on DoorTrouble catch (e) {
            // the first time there is nothing to show instead, and whoever listens tries again
            if (_told == null || e.kind == TroubleKind.unpaired) end?.call(e);
            break;
          }
          if (now.contains(_Want.chats)) {
            unawaited(_looks());
            unawaited(_previews());
            await Future<void>.delayed(soon);
          }
        }
      } finally {
        _isAsking = false;
      }
      // (asked for while the last one went wrong)
      if (_wants.isNotEmpty && _out != null) _want(const [], end);
    }());
  }

  static List<T> _all<T>(Object? told, T? Function(Object?) read) {
    if (told is! List) throw const DoorTrouble(TroubleKind.notOracleOne);
    return [for (final e in told) ?read(e)];
  }

  Future<void> _load(Set<_Want> w) async {
    await Future.wait([
      if (w.contains(_Want.spaces)) _loadSpaces(),
      if (w.contains(_Want.chats))
        () async {
          final all = _all(await _line.get('/api/sessions?limit=500'), _Chat.read);
          // the first time ever: what was said before this device came is no news
          if (_seen.isEmpty && all.isNotEmpty) {
            _seen = {for (final c in all) c.id: c.changed};
            _save();
          }
          // (one that was begun here a moment ago may not be in the list yet)
          final there = {for (final c in all) c.id: c};
          _chats = {...there, for (final id in _flows.keys) id: ?(there[id] ?? _chats[id])};
        }(),
      if (w.contains(_Want.works))
        () async {
          final busy = _all(
            await _line.get('/api/session-states'),
            (s) => switch (s) {
              {'session': final String id, 'state': 'work'} => id,
              _ => null,
            },
          );
          _works = {...busy, ..._flows.keys};
        }(),
      if (w.contains(_Want.asks))
        () async {
          _asks = _all(await _line.get('/api/approvals'), (a) {
            final r = a is Json ? Approval.read(a) : null;
            return r == null ? null : Approval(id: r.id, tool: _known(r.tool), at: r.at, session: r.session, cwd: r.cwd, input: r.input);
          });
        }(),
    ]);
  }

  Future<void> _loadSpaces() async {
    final rows = _all(
      await _line.get('/api/workspaces'),
      (r) => switch (r) {
        {'kind': 'local'} => null,
        {'id': final String id, 'name': final String name} => (id: id, name: name),
        _ => null,
      },
    );
    final teams = await Future.wait([for (final r in rows) _line.get('/api/workspaces/${Uri.encodeComponent(r.id)}')]);
    _spaces = rows;
    _cats = [
      for (final (i, t) in teams.indexed)
        if (t is Json && t['bots'] is List)
          for (final b in t['bots'] as List)
            if (b case {'id': final String id, 'name': final String name})
              _Cat(space: rows[i].id, place: rows[i].name, bot: id, name: name, cwd: b['cwd'] is String ? b['cwd'] as String : '/${rows[i].id}/$id'),
    ];
  }

  // ── told in the words of Oracle One ──

  static const _others = 'others';

  /// so many chats of a cat stand in the list, and any more that are at work, wait or are pinned
  static const most = 8;

  _Cat _catOf(_Chat c) {
    for (final k in _cats) {
      if (c.tag == 'purrbot:${k.space}:${k.bot}') return k;
    }
    return _cats.where((k) => k.cwd == c.cwd).firstOrNull ?? _Cat(space: _others, place: _machine, cwd: c.cwd);
  }

  /// the id a chat has here
  String _seat(String session) => _ids.entries.where((e) => e.value == session).firstOrNull?.key ?? session;

  /// the id it has on the server; null: nothing was said there yet
  String? _session(String id) => _ids[id] ?? (_drafts.containsKey(id) || id.startsWith('new:') ? null : id);
  static String _first(_Cat c) => 'new:${c.space}/${c.bot}';

  List<Body> _bodies() {
    final by = <String, (_Cat, List<_Chat>)>{}, waits = {for (final a in _asks) ?a.session};
    for (final c in _chats.values) {
      if (c.isErrand && !_works.contains(c.id) && !waits.contains(c.id)) continue;
      final cat = _catOf(c);
      (by['${cat.space} ${cat.bot ?? cat.cwd}'] ??= (cat, [])).$2.add(c);
    }
    final out = <Body>[], places = <String>{};
    void add(String id, _Cat cat, {String title = '', double changed = 0, String? session, String engine = 'thclaws'}) {
      // the name of its place is what it is about: two of one cat are told apart by it
      var place = title.isEmpty ? 'new' : cut(title, 32);
      if (!places.add('${cat.space} ${cat.cwd} $place')) places.add('${cat.space} ${cat.cwd} ${place = '$place · ${cut(id, 4)}'}');
      final flow = _flows[session];
      out.add(
        Body(
          id: id,
          session: session ?? id,
          target: cat.space,
          user: '',
          host: cat.place,
          hsession: place,
          pane: 'chat',
          title: title,
          agent: engine,
          // (what it asks comes as a card: 'blocked' would mean a question in a terminal)
          status: flow != null || _works.contains(session) ? 'working' : 'idle',
          cwd: cat.cwd,
          size: (flow?.n ?? 0).toDouble(),
          changed: changed,
        ),
      );
    }

    for (final (cat, all) in by.values) {
      all.sort((a, b) => b.changed != a.changed ? b.changed.compareTo(a.changed) : a.id.compareTo(b.id));
      for (final (i, c) in all.indexed) {
        if (i < most || _works.contains(c.id) || waits.contains(c.id) || _pins.contains(c.id) || _ids.containsValue(c.id)) {
          add(_seat(c.id), cat, title: c.title, changed: c.changed, session: c.id, engine: c.engine ?? 'thclaws');
        }
      }
    }
    for (final MapEntry(:key, :value) in _drafts.entries) {
      if (!_ids.containsKey(key)) add(key, value);
    }
    for (final cat in _cats) {
      if (!by.containsKey('${cat.space} ${cat.bot}') && !_drafts.containsKey(_first(cat))) add(_first(cat), cat);
    }
    return out;
  }

  static Json _lineJson(LastLine l) => {'id': l.id, 'author': l.author.name, 'text': l.text, 'name': ?l.name, 'failed': l.failed};

  /// Everything the first time, and after that what has become another thing.
  void _tell({bool isFirst = false}) {
    final out = _out, had = _told;
    if (out == null || out.isClosed || had == null && !isFirst) return;
    final told = <String, String>{}, bodies = _bodies(), spots = {for (final b in bodies) b.id: b.spot};
    bool isNew(String name, Object? what) => (told[name] = what is String ? what : jsonEncode(what)) != had?[name];
    final changed = [
      for (final b in bodies)
        if (isNew('body ${b.id}', [b.session, b.hsession, b.host, b.status, b.title, b.agent, b.cwd, b.size, b.changed])) b,
    ];
    final gone = [
      for (final k in had?.keys ?? const <String>[])
        if (k.startsWith('body ') && !told.containsKey(k)) k.substring(5),
    ];
    final lasts = <String, SavedLast>{}, marks = <String, String>{}, talked = <String, double>{};
    for (final b in bodies) {
      final c = _chats[b.session], mine = _talked[b.session];
      if (mine != null && isNew('talked ${b.id}', '$mine ${b.spot}')) talked[b.spot] = mine;
      if (c == null) continue;
      final last = _lasts[c.id]?.last ?? LastLine(id: 'at-${c.changed.round()}', author: Author.note, text: c.title);
      if (isNew('last ${b.id}', [_lineJson(last), c.changed, c.by])) {
        lasts[b.id] = SavedLast(modified: c.changed, last: last, ids: [last.id], reply: last.id, direct: c.by, at: c.changed, v: 3);
      }
      final mark = c.changed <= (_seen[c.id] ?? 0) ? last.id : '';
      if (isNew('mark ${b.id}', mark)) marks['s:${b.id}'] = mark;
    }
    final names = {for (final k in _cats) Body.soulOf(k.cwd): ?k.name};
    final pins = [for (final p in _pins) ?spots[_seat(p)]];
    final works = {
      for (final b in bodies)
        if (b.status == 'working') b.id: _flows[b.session]?.work ?? const Work(),
    };
    final hasOthers = bodies.any((b) => b.target == _others);
    final accounts = [
      for (final s in _spaces) AccountState(target: s.id, user: '', host: s.name, isOk: true, kind: 'server'),
      if (hasOthers) AccountState(target: _others, user: '', host: _machine, isOk: true, kind: 'server'),
    ];
    final faces = {for (final e in _colours.entries) e.key: Face(emoji: '', color: e.value)};
    T? other<T>(String name, Object? sign, T what) => isNew(name, sign) ? what : null;
    final news = DoorNews(
      isAll: had == null,
      bodies: changed.isEmpty && had != null ? null : changed,
      gone: gone.isEmpty ? null : gone,
      names: other('names', names, names),
      accounts: other('accounts', [for (final a in accounts) '${a.target} ${a.host}'], accounts),
      faces: other('faces', _colours, faces),
      pictures: other('pictures', _icons, {..._icons}),
      asks: other('asks', [for (final a in _asks) a.id], [..._asks]),
      lasts: lasts.isEmpty ? null : lasts,
      works: other('works', [for (final e in works.entries) '${e.key} ${e.value.kind} ${e.value.tool} ${e.value.since}'], works),
      marks: marks.isEmpty ? null : marks,
      pins: other('pins', pins, pins),
      talked: talked.isEmpty ? null : talked,
    );
    final isSame = had != null && gone.isEmpty && told.length == had.length && told.entries.every((e) => had[e.key] == e.value);
    _told = told;
    if (!isSame) out.add(news);
  }

  void _tellSoon() => _later ??= Timer(const Duration(milliseconds: 250), () {
    _later = null;
    _tell();
  });

  // ── what the list says of each ──

  bool _isLooking = false, _isPreviewing = false;

  Future<void> _looks() async {
    if (_isLooking) return;
    _isLooking = true;
    try {
      final folders = {for (final b in _bodies()) b.cwd}.toList();
      if (folders.isEmpty) return;
      String key(String f) => f.split('/').last.endsWith('-oracle') ? 'oracle:${f.split('/').last}' : f;
      final got = await _line.post('/api/bots/identities', [
        for (final f in folders) {'key': key(f), 'folder': f},
      ]);
      if (got is! Json) return;
      final colours = <String, String>{}, icons = <String, String>{};
      for (final f in folders) {
        final look = got[key(f)], soul = Body.soulOf(f);
        if (look is! Json) continue;
        if (look['color'] case final String c) colours[soul] = c;
        // (an address of its own alone: the key goes along)
        if (look['iconUrl'] case final String u when u.startsWith('/api/')) icons[soul] = u;
      }
      _colours = colours;
      _icons = icons;
      _tell();
    } on DoorTrouble {
      // (their letters stand there)
    } finally {
      _isLooking = false;
    }
  }

  /// The newest line of each chat that has changed, those of lately first.
  Future<void> _previews() async {
    if (_isPreviewing) return;
    _isPreviewing = true;
    try {
      final shown = {for (final b in _bodies()) b.session};
      final due = [
        for (final c in _chats.values)
          if (shown.contains(c.id) && !_flows.containsKey(c.id) && _lasts[c.id]?.at != c.changed) c,
      ]..sort((a, b) => b.changed.compareTo(a.changed));
      final left = due.take(40).iterator;
      Future<void> some() async {
        while (_out != null && left.moveNext()) {
          final c = left.current, at = c.changed;
          try {
            final j = await _line.get('/api/sessions/${Uri.encodeComponent(c.id)}/tail?last=12');
            final all = _messages(j is Json ? j['messages'] : null, c.id), end = all.lastOrNull;
            // why it failed stands only here, and not in the whole talk
            end?.model == '<synthetic>' ? _failed[c.id] = end! : _failed.remove(c.id);
            _lasts[c.id] = (at: at, last: lastLineOf(foldTranscript(all)));
          } on DoorTrouble catch (e) {
            if (e.mayHaveArrived) return;
            _lasts[c.id] = (at: at, last: null);
          }
        }
      }

      await Future.wait([some(), some(), some(), some()]);
      _tell();
    } finally {
      _isPreviewing = false;
    }
  }

  @override
  Future<Uint8List> face(String soul) async {
    final d = await _line.bytes(_icons[soul] ?? (throw _notHere));
    // (a drawing in words, or a page, is no picture here)
    if (d.length < 12 || d[0] == 0x3C) throw _notHere;
    return d;
  }

  // ── reading ──

  /// thClaws and omp have names of their own for what Claude Code calls Bash and Read
  static String _known(String tool) =>
      const {
        'bash': 'Bash',
        'read': 'Read',
        'edit': 'Edit',
        'write': 'Write',
        'grep': 'Grep',
        'search': 'Grep',
        'find': 'Glob',
        'glob': 'Glob',
        'ls': 'Glob',
        'fetch': 'WebFetch',
        'web_search': 'WebSearch',
        'task': 'Task',
        'todo_write': 'TodoWrite',
        'ask': 'AskUserQuestion',
      }[tool] ??
      tool;

  List<Message> _messages(Object? told, String session) {
    final out = <Message>[];
    if (told is! List) return out;
    for (final (i, j) in told.indexed) {
      final m = j is Json ? Message.read(j) : null;
      // (what the server remembered for it, 'recall', is no part of the talk)
      if (m == null || m.role != 'user' && m.role != 'assistant') continue;
      final id = m.uuid ?? '$session-$i';
      var n = 0;
      // pictures come inside the talk: they are kept under a name, as those of a Mac
      String? shot(String? src) {
        if (src == null || !src.startsWith('data:image/')) return null;
        final name = 'shot:$session/$id-${n++}.png';
        _shots[name] = src;
        return name;
      }

      out.add(
        Message(
          role: m.role,
          uuid: id,
          model: (j as Json)['failed'] == true ? '<synthetic>' : m.model,
          at: m.at,
          blocks: [
            for (final b in m.blocks)
              Block(
                type: b.type,
                text: b.text,
                id: b.id,
                name: b.name == null ? null : _known(b.name!),
                input: b.input,
                toolUseId: b.toolUseId,
                isError: b.isError,
                src: shot(b.src),
                images: b.images == null ? null : [for (final p in b.images!) WireImage(src: shot(p.src), note: p.note)],
              ),
          ],
        ),
      );
    }
    return out;
  }

  @override
  Future<Talk> talk(String id, {int? bytes, String? had, String? after}) async {
    final s = _session(id);
    if (s == null) return Talk(same: had == 'none', etag: 'none');
    final kept = _read[s];
    try {
      final got = await _line.fresh('/api/sessions/${Uri.encodeComponent(s)}?times=1', etag: kept?.etag);
      if (got != null || kept == null) {
        _shots.removeWhere((k, _) => k.startsWith('shot:$s/'));
        _read.remove(s);
        _read[s] = (etag: got?.etag, messages: _messages(got?.told, s));
        while (_read.length > 6) {
          final old = _read.keys.first;
          _read.remove(old);
          _shots.removeWhere((k, _) => k.startsWith('shot:$old/'));
        }
      }
    } on DoorTrouble catch (e) {
      // (begun a moment ago)
      if (e.status != 404 || !_flows.containsKey(s)) rethrow;
    }
    final now = _read[s], all = now?.messages ?? const <Message>[], flow = _flows[s], failed = flow == null ? _failed[s] : null;
    final tag = '${now?.etag ?? all.length}·${flow?.turn}·${flow?.n}·${failed?.uuid}';
    if (tag == had) return Talk(same: true, etag: tag);
    return Talk(
      etag: tag,
      messages: [
        ...all,
        ?(flow == null ? null : _writing(flow, all)),
        if (failed != null && !all.any((m) => m.uuid == failed.uuid) && (failed.at ?? 0) >= (all.lastOrNull?.at ?? 0)) failed,
      ],
    );
  }

  /// The words that come in now, as one more message, as long as the transcript does not have them.
  static Message? _writing(_Flow f, List<Message> all) {
    final t = f.text.trim();
    final isThere = all.reversed.take(8).any((m) => m.role == 'assistant' && m.blocks.any((b) => b.type == 'text' && (b.text?.contains(t) ?? false)));
    if (t.isEmpty || isThere) return null;
    return Message(
      role: 'assistant',
      uuid: 'flow-${f.turn}-${f.part}',
      at: _now(),
      blocks: [Block(type: 'text', text: t)],
    );
  }

  @override
  Future<Uint8List> picture(String src) async {
    final s = _shots[src], i = s?.indexOf(';base64,') ?? -1;
    if (i < 0) throw _notHere;
    try {
      return base64Decode(s!.substring(i + 8));
    } on FormatException {
      throw _notHere;
    }
  }

  // ── saying something ──

  int _renewed = 0;
  bool _isClosed = false;

  /// Returns when the server has taken the words. While somebody writes in that chat it takes none: they wait here until it is through.
  @override
  Future<void> say(String id, String text, {List<String> files = const [], bool sleeps = false, bool isLarge = false}) async {
    final round = _renewed;
    while (true) {
      if (_isClosed || round != _renewed) throw const DoorTrouble(TroubleKind.refused, status: 409, message: notSent);
      final s = _session(id);
      if (s != null && (_flows.containsKey(s) || _works.contains(s))) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        continue;
      }
      try {
        return await _begin(id, s, text, files);
      } on PurrTrouble catch (e) {
        if (e.status != 409 || e.writer == null) rethrow;
        if (e.writer != 'chat') return _type(s!, text, files);
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
  }

  /// It is open in a terminal: the words go there.
  Future<void> _type(String session, String text, List<String> files) async {
    final j = await _line.post('/api/sessions/${Uri.encodeComponent(session)}/send', {
      'text': [text, if (files.isNotEmpty) '(attached: ${files.join(', ')})'].where((t) => t.isNotEmpty).join('\n\n'),
      'origin': 'human',
      'via': _via,
    });
    if (j case {'sent': false}) throw const DoorTrouble(TroubleKind.refused, status: 409, message: 'its field is not there');
  }

  static const _via = 'oc-next-flutter';
  static final _random = Random.secure();
  static String _name() => [for (var i = 0; i < 16; i++) _random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();

  Future<void> _begin(String id, String? session, String text, List<String> files) {
    final chat = _chats[session];
    final cat = chat != null ? _catOf(chat) : _drafts[id] ?? _cats.where((c) => _first(c) == id).firstOrNull;
    if (cat == null) throw const DoorTrouble(TroubleKind.refused, status: 404, message: 'it is not there any more');
    final turn = _name(), taken = Completer<void>();
    String? s;
    void through([Object? why]) {
      if (!taken.isCompleted) return taken.completeError(why ?? DoorTrouble.noConnection);
      // (the line may break while the server goes on: what is missing is read from the talk)
      if (s == null || _flows[s]?.turn != turn) return;
      _flows.remove(s);
      _works.remove(s);
      _chats[s]?.changed = max(_chats[s]!.changed, _now());
      _tell();
      _want(const [_Want.chats, _Want.works]);
    }

    _line
        .lines(
          'POST',
          '/api/turn',
          body: {
            'prompt': text.isEmpty ? '(see the attached files)' : text,
            'cwd': chat?.cwd ?? cat.cwd,
            'sessionId': ?session,
            if (cat.bot != null) ...{'workspace': cat.space, 'bot': cat.bot},
            if (files.isNotEmpty)
              'attachments': [
                for (final f in files) {'path': f, 'mediaType': _typeOf(f)},
              ],
            'turnId': turn,
            'origin': 'human',
            'via': _via,
          },
        )
        .listen(
          (l) {
            final Json e;
            try {
              final j = jsonDecode(l);
              if (j is! Json) return;
              e = j;
            } on FormatException {
              return;
            }
            if (s == null) {
              if (e['type'] == 'error') {
                return through(DoorTrouble(TroubleKind.refused, status: 500, message: e['message'] is String ? e['message'] as String : 'it did not start'));
              }
              if (e['type'] != 'init' || e['sessionId'] is! String || taken.isCompleted) return;
              s = e['sessionId'] as String;
              _begun(id, s!, turn, text, cat);
              taken.complete();
            }
            _flowed(e, s!);
          },
          onError: through,
          onDone: through,
        );
    return taken.future;
  }

  /// The server has the words: from now on the chat is at work, and has an id.
  void _begun(String id, String s, String turn, String text, _Cat cat) {
    _flows[s] = _Flow(turn);
    _works.add(s);
    _failed.remove(s);
    _talked[s] = _now();
    if (id != s && _ids[id] == null) {
      _ids[id] = s;
      _drafts[id] ??= cat;
      _pins = [for (final p in _pins) p == id ? s : p];
    }
    _chats[s] ??= _Chat(
      s,
      cwd: cat.cwd,
      changed: _now(),
      title: text.replaceAll(RegExp(r'\s+'), ' ').trim(),
      tag: cat.bot == null ? null : 'purrbot:${cat.space}:${cat.bot}',
      by: _now(),
    );
    _save();
    _tell();
  }

  void _flowed(Json e, String s) {
    final f = _flows[s];
    if (f == null) return;
    void works(DoingKind k, [String? tool]) => f.work = Work(kind: k, tool: tool, since: f.work.since);
    switch (e['type']) {
      case 'delta':
        if (f.isWhole) {
          f
            ..text = ''
            ..isWhole = false
            ..part += 1;
        }
        if (e['text'] case final String t) f.text += t;
      case 'assistant':
        f.isWhole = true;
      case 'phase':
        switch (e['phase']) {
          case 'thinking':
            works(DoingKind.think);
          case 'writing':
            works(DoingKind.write);
          case 'tool':
            works(DoingKind.tool, e['tool'] is String ? _known(e['tool'] as String) : null);
        }
      case 'approval' || 'approval_done':
        return _want(const [_Want.asks]);
      case 'user' || 'result':
        break;
      default:
        return;
    }
    f.n++;
    _tellSoon();
  }

  static String _typeOf(String path) => switch (path.split('.').last.toLowerCase()) {
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'pdf' => 'application/pdf',
    'txt' || 'md' || 'log' || 'csv' => 'text/plain',
    _ => 'application/octet-stream',
  };

  @override
  Future<String> upload(Uint8List bytes, String name) async {
    if (bytes.length > DoorClient.most) throw const DoorTrouble(TroubleKind.refused, status: 413, message: 'file over 20 MB');
    final j = await _line.put(PurrLine.path('/api/upload', {'name': name, 'type': _typeOf(name)}), bytes);
    if (j case {'path': final String path}) return path;
    throw const DoorTrouble(TroubleKind.notOracleOne);
  }

  /// The server takes 20 MB and no more, in one go.
  @override
  Future<String> carry(String path, String name, {String? chat, void Function(double)? tells, Halt? halt}) async {
    final Uint8List d;
    try {
      if (await File(path).length() > DoorClient.most) throw const DoorTrouble(TroubleKind.refused, status: 413, message: 'file over 20 MB');
      d = await File(path).readAsBytes();
    } on FileSystemException {
      throw const DoorTrouble(TroubleKind.refused, status: 404, message: DoorClient.noFile);
    }
    final sent = await upload(d, name);
    if (halt?.isAsked ?? false) throw DoorTrouble.noConnection;
    tells?.call(1);
    return sent;
  }

  @override
  Future<void> interrupt(String id) async {
    final s = _session(id);
    if (s != null) await _line.post('/api/turn/stop', {'turnId': _flows[s]?.turn ?? '', 'sessionId': s}, wait: 20);
  }

  // ── what waits for a yes ──

  @override
  Future<void> allow(String id, {required bool yes, bool always = false, String? reason}) async {
    await _line.post('/api/approvals/${Uri.encodeComponent(id)}', {'allow': yes, if (always) 'always': true, 'reason': ?reason}, wait: 20);
    _asks = _asks.where((a) => a.id != id).toList();
    _tell();
    _want(const [_Want.asks]);
  }

  // (a cat has no terminal that asks: all its questions are cards)
  @override
  Future<Menu?> menu(String id) async => null;
  @override
  Future<void> choose(String id, Menu menu, {int? option, List<int>? several, String? text, bool cancel = false}) async =>
      throw const DoorTrouble(TroubleKind.late, status: 409);

  // ── what was read, pinned or written here ──

  @override
  Future<void> done({
    Map<String, String>? marks,
    Map<String, bool>? pins,
    List<String>? order,
    Map<String, double>? talked,
    Map<String, double>? written,
  }) async {
    await _remember();
    for (final k in marks?.keys ?? const <String>[]) {
      final c = _chats[_session(k.substring(2))];
      if (c != null) _seen[c.id] = c.changed;
    }
    // (a place has the name of its talk in it, and that may change: it is the chat that is remembered)
    final at = pins == null && talked == null ? const <String, String>{} : {for (final b in _bodies()) b.spot: b.session};
    for (final MapEntry(:key, :value) in (pins ?? const <String, bool>{}).entries) {
      final s = at[key];
      if (s != null) _pins = [..._pins.where((p) => p != s), if (value) s];
    }
    for (final MapEntry(:key, :value) in (talked ?? const <String, double>{}).entries) {
      if (at[key] case final s?) _talked[s] = value;
    }
    _save();
    _tell();
  }

  // ── a new chat ──

  int _made = 0;

  /// Of the pages of a Mac only two things are known here: who there is to talk to, and an empty chat with one of them. The server hears of
  /// that with its first words.
  @override
  Future<Object?> ask(String path, {Map<String, String> query = const {}, Object? body, int wait = 30}) async {
    switch ((path, body)) {
      case ('/one/folders', _):
        // (asked for before the first list was here: an empty answer would say that there is nobody)
        if (_spaces.isEmpty) await _loadSpaces();
        return [
          for (final c in _cats) {'path': c.cwd, 'name': c.name, 'account': c.space, 'place': c.place},
        ];
      case ('/one/open', {'folder': final String folder, 'account': final String space}):
        // (nobody would hear of it)
        if (_told == null || _out == null) throw DoorTrouble.noConnection;
        final cat = _cats.where((c) => c.cwd == folder && c.space == space).firstOrNull ?? _Cat(space: _others, place: _machine, cwd: folder);
        // one that is still empty will do
        final empty = [
          for (final b in _bodies())
            if (b.cwd == folder && b.target == cat.space && _session(b.id) == null) b.id,
        ].firstOrNull;
        final id = empty ?? 'new-${++_made}-${_name().substring(0, 6)}';
        _drafts[id] ??= cat;
        _tell();
        return {'id': id};
    }
    throw _notHere;
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, String> query = const {}, Uint8List? body, int wait = 60}) async => throw _notHere;
  @override
  Future<void> wake(String id) async => throw _notHere;
  @override
  Future<void> sleep(String id, {bool anyway = false}) async => throw _notHere;

  @override
  void renew() {
    _renewed++;
    _line.renew();
  }

  @override
  void close() {
    _isClosed = true;
    _renewed++;
    _again?.cancel();
    _later?.cancel();
    _line.close();
  }
}

double _now() => DateTime.now().millisecondsSinceEpoch.toDouble();
