import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../door/trouble.dart';
import '../words.dart';
import 'model.dart';
import 'store.dart';

// ── what lies there, in the Mac's words (OracleCore/Slate/Slate.swift). (Canvas is Flutter's word, so a row of it is a SlateRow here as there) ──

double? _number(Object? j) => j is num && j.isFinite ? j.toDouble() : null;
String? _words(Object? j) => j is String && j.isNotEmpty ? j : null;
List<double>? _place(Object? j) =>
    j is List && j.length == 2 && j.every((x) => x is num && x >= 0 && x <= 1) ? [for (final x in j) (x as num).toDouble()] : null;

/// "demo-co/solis-oracle" has its canvas in "solis-oracle", and the person in ''.
String canvasFolder(String soul) => soul.split('/').last.toLowerCase();

/// One of the pictures that lay in this place: [sum] names it, and it is so wide and high.
class SlateVersion {
  const SlateVersion(this.sum, this.w, this.h);
  static SlateVersion? read(Object? j) {
    // (without a size it is a square, as on the Mac, and not a picture of no size that nobody can see)
    double side(Object? x) => switch (_number(x)) {
      final n? when n > 0 => n,
      _ => 1,
    };
    return j is! Map || j['sum'] is! String ? null : SlateVersion(j['sum'] as String, side(j['w']), side(j['h']));
  }

  final String sum;
  final double w, h;

  /// (the Mac takes none that is longer than sixty times its width)
  double get aspect => w > 0 && h > 0 ? (w / h).clamp(1 / 60, 60) : 1;
}

typedef SlateLine = ({String words, bool isDone});

/// A word of the person about one thing. [sum]: the picture that lay there when it was said
typedef SlateSaid = ({String words, List<double>? at, String? sum});

/// One thing: a picture (perhaps of a page, with its address), a few words, or a small list.
class SlateThing {
  const SlateThing({required this.id, this.title, this.say, this.link, this.words, this.list, this.versions = const []});
  static SlateThing? read(Object? j) {
    if (j is! Map || j['id'] is! String) return null;
    final now = SlateVersion.read(j), link = _words(j['link']);
    return SlateThing(
      id: j['id'] as String,
      title: _words(j['title']),
      say: _words(j['say']),
      link: link != null && link.startsWith('https://') ? link : null,
      words: _words(j['words']),
      list: j['list'] is! List
          ? null
          : [
              for (final l in j['list'] as List)
                if (l is Map) (words: '${l['words'] ?? ''}', isDone: l['done'] == true),
            ],
      versions: [
        if (now != null && j['was'] is List)
          for (final v in (j['was'] as List).reversed) ?SlateVersion.read(v),
        ?now,
      ],
    );
  }

  /// its row and a letter: "k3f7b"
  final String id;
  final String? title, say, link, words;
  final List<SlateLine>? list;

  /// its pictures, the one that lies there now last
  final List<SlateVersion> versions;
  bool get isPicture => versions.isNotEmpty;
  String? get sum => versions.lastOrNull?.sum;

  /// width by height. Of a very long page only the head is shown
  double get aspect => isPicture ? max(versions.last.aspect, 1 / 2.2) : 1;
}

/// What the person did with a row.
class SlateMine {
  const SlateMine({this.took, this.none, this.said = const {}, this.seen = 0, this.top, this.isDown = false, this.owed = const []});
  static SlateMine read(Object? j) => j is! Map
      ? const SlateMine()
      : SlateMine(
          took: _words(j['took']),
          none: j['none'] is String ? j['none'] as String : null,
          said: {
            if (j['said'] case final Map said)
              for (final MapEntry(:key, :value) in said.entries)
                if (value is Map && value['words'] is String)
                  '$key': (words: value['words'] as String, at: _place((value['at'] as List?)?.firstOrNull), sum: value['sum'] as String?),
          },
          seen: _number(j['seen']) ?? 0,
          top: _number(j['top']),
          isDown: j['isDown'] == true,
          owed: [
            if (j['owed'] case final List owed)
              for (final o in owed) o is Map && o['stuck'] == true,
          ],
        );

  /// the thing they took; or none of them, and why ('': without a word)
  final String? took, none;
  final Map<String, SlateSaid> said;

  /// the row as it was at this time was on the screen; and since when it is carried to the top
  final double seen;
  final double? top;
  final bool isDown;

  /// What the oracle has to hear in its chat and has not heard yet. true: nobody knows whether it did, and the person has to say
  final List<bool> owed;
}

/// What belongs together: one to six things, with a title and a line. It may ask which of them is to be taken.
class SlateRow {
  const SlateRow({
    required this.id,
    required this.of,
    required this.things,
    this.isMine = false,
    this.title,
    this.say,
    this.ask,
    this.at = 0,
    this.raised = 0,
    this.changed = 0,
    this.mine = const SlateMine(),
  });

  /// null: nobody can read it
  static SlateRow? read(Object? j) {
    if (j is! Map || j['id'] is! String || j['of'] is! String || j['things'] is! List) return null;
    try {
      final at = _number(j['at']) ?? 0;
      return SlateRow(
        id: j['id'] as String,
        of: j['of'] as String,
        isMine: j['isMine'] == true,
        title: _words(j['title']),
        say: _words(j['say']),
        ask: _words(j['ask']),
        things: [for (final t in j['things'] as List) ?SlateThing.read(t)],
        at: at,
        raised: _number(j['raised']) ?? 0,
        changed: _number(j['changed']) ?? at,
        mine: SlateMine.read(j['mine']),
      );
    } on TypeError {
      return null;
    }
  }

  final String id, of;

  /// the person put it there
  final bool isMine;
  final String? title, say, ask;
  final List<SlateThing> things;

  /// when it was put, brought to the front by its oracle, and changed last, ms
  final double at, raised, changed;
  final SlateMine mine;

  String get key => '$of/$id';
  double get newest => max(at, raised);
  bool get isShown => !mine.isDown && things.isNotEmpty;

  /// it waits for the person
  bool get waits => isShown && ask != null && mine.took == null && mine.none == null;
  bool get isNew => isShown && !isMine && changed > mine.seen;

  /// which one was taken
  int? get took {
    final i = ask == null || mine.took == null ? -1 : things.indexWhere((t) => t.id == mine.took);
    return i < 0 ? null : i;
  }

  /// "B", and only where there is something to choose. It keeps it when another draft is taken down
  String? letter(SlateThing t) => ask == null || t.id.isEmpty ? null : t.id[t.id.length - 1].toUpperCase();

  /// the last word about it, unless another version lies there since
  SlateSaid? said(SlateThing t) => switch (mine.said[t.id]) {
    final s? when s.sum == t.sum => s,
    _ => null,
  };

  /// The same as SlateDeed.done on the Mac: how it stands after [d]. What makes no sense there (any more) changes nothing
  SlateRow after(SlateDeed d) {
    final m = mine, to = things.where((t) => t.id == d.to).firstOrNull;
    final takes = ask != null && d.takes != m.took && things.any((t) => t.id == d.takes), refuses = ask != null && d.none != null;
    final says = of.isNotEmpty && to != null && (d.says ?? '').isNotEmpty;
    final old = to == null || d.about == null || d.about == to.sum ? -1 : to.versions.indexWhere((v) => v.sum == d.about);
    return SlateRow(
      id: id,
      of: of,
      isMine: isMine,
      title: title,
      say: say,
      ask: ask,
      things: things,
      at: at,
      raised: raised,
      changed: changed,
      mine: SlateMine(
        took: refuses
            ? null
            : takes
            ? d.takes
            : m.took,
        none: refuses
            ? d.none
            : takes
            ? null
            : m.none,
        // (under the newest one stands which one was meant, and no ring: that place was on another picture)
        said: !says
            ? m.said
            : {
                ...m.said,
                to.id: (words: '${old < 0 ? '' : L('แบบที่ ${old + 1}: ', 'Version ${old + 1}: ')}${d.says}', at: old < 0 ? d.at : null, sum: to.sum),
              },
        seen: max(m.seen, min(d.seen ?? 0, changed)),
        top: switch (d.top) {
          null => m.top,
          true => DateTime.now().millisecondsSinceEpoch.toDouble(),
          false => null,
        },
        isDown: d.isDown ?? m.isDown,
        owed: switch (d.again) {
          null => [...m.owed, if (takes || refuses || says) false],
          true => [for (final _ in m.owed) false],
          false => m.owed.where((isStuck) => !isStuck).toList(),
        },
      ),
    );
  }
}

/// As they stand on a canvas: what waits for the person, what they carried to the top, and then the newest first.
List<SlateRow> sortRows(Iterable<SlateRow> all) {
  (int, double) place(SlateRow r) => r.waits
      ? (2, r.at)
      : r.mine.top != null
      ? (1, r.mine.top!)
      : (0, r.newest);
  return all.where((r) => r.isShown).toList()..sort((x, y) {
    final a = place(x), b = place(y);
    return a.$1 != b.$1
        ? b.$1.compareTo(a.$1)
        : a.$2 != b.$2
        ? b.$2.compareTo(a.$2)
        : y.id.compareTo(x.id);
  });
}

/// One thing the person did on a canvas. The Mac is told these words, and makes of them what the oracle hears in its chat.
class SlateDeed {
  SlateDeed(SlateRow r, {this.takes, this.none, this.says, this.to, this.at, this.about, this.again, this.seen, this.top, this.isDown})
    : id = _freshDeed(),
      row = r.key,
      of = r.of,
      thai = lang == Lang.th;
  final String id, row, of;

  /// its oracle hears Thai
  final bool thai;
  final String? takes, none, says, to, about;
  final List<double>? at;
  final bool? again, top, isDown;
  final double? seen;

  Map<String, Object?> toJson() => {
    'id': id,
    'row': row,
    'thai': thai,
    'takes': ?takes,
    'none': ?none,
    'says': ?says,
    'to': ?to,
    'at': ?at,
    'about': ?about,
    'again': ?again,
    'seen': ?seen,
    'top': ?top,
    'isDown': ?isDown,
  };
}

final _random = Random.secure();

/// eight signs, as the Mac's own apps name their deeds
String _freshDeed() => [for (var i = 0; i < 8; i++) _random.nextInt(16).toRadixString(16)].join().toUpperCase();

// ── all of them, of one Mac ──

/// The Mac tells of canvases. An older one says nothing of them, and is told of no deed.
bool knowsCanvases(Store store) => store.told('canvases') is Map;

/// A canvas in a few words, out of the news: when its oracle put something last, whether it asks, whether something is new.
typedef CanvasHead = ({double at, bool asks, bool isNew, String mark});

/// [of]: a SoulLook.id, or '' for the person's own. null: nothing lies there.
CanvasHead? canvasHead(Store store, String of) {
  final all = store.told('canvases'), h = all is Map ? all[canvasFolder(of)] : null;
  if (h is! Map) return null;
  return (
    at: h['at'] is num ? (h['at'] as num).toDouble() : 0,
    asks: h['asks'] == true,
    isNew: h['isNew'] == true,
    mark: h['mark'] is String ? h['mark'] as String : '',
  );
}

/// What lies on the canvases of one Mac, and what the person did there and the Mac does not have yet. There is one for each store, and it outlives the page: what was done
/// goes out when the line is back, whatever one looks at by then. It lies in memory alone: when the app ends first, it is gone.
class Canvases extends ChangeNotifier {
  Canvases._(this.store) {
    store.addListener(_news);
    _told = store.told('canvases');
    _wasOnline = _isOnline;
  }

  static final _all = Expando<Canvases>();
  static Canvases at(Store store) => _all[store] ??= Canvases._(store);
  final Store store;

  /// what one had begun to say about a thing, where one had pointed, and on which of its pictures: it is there again when one comes back to it
  final drafts = <String, ({String words, List<double>? at, String? sum})>{};

  /// whether the plain list was wanted last. null: nobody has said
  bool? isList;

  final _rows = <String, Map<String, SlateRow>>{};

  /// the mark under which each canvas was asked for: another one in the news, and it is asked for again
  final _asked = <String, String>{};
  final _looked = <String, int>{};
  final _reading = <String>{}, _unread = <String, DoorTrouble>{}, _seen = <String, double>{};
  Object? _told;
  bool _wasOnline = false;

  /// another number when a new line has begun: what did not come over the last one is worth another try
  int round = 0;

  bool get _isOnline => store.link.state == LinkState.online && knowsCanvases(store);

  // ── what lies there ──

  /// As they lie there, those that wait first. null: they were not read yet
  List<SlateRow>? rows(String of) {
    final all = _rows[canvasFolder(of)];
    return all == null ? null : sortRows(all.values);
  }

  /// why it could not be read
  DoorTrouble? unread(String of) => _unread[canvasFolder(of)];

  /// Somebody looks at it: it is read now, and again when the news tell of another mark, until [leave].
  void look(String of) {
    final f = canvasFolder(of);
    _looked[f] = (_looked[f] ?? 0) + 1;
    unawaited(_read(f));
  }

  void leave(String of) {
    final f = canvasFolder(of), n = (_looked[f] ?? 1) - 1;
    n > 0 ? _looked[f] = n : _looked.remove(f);
  }

  Future<void> again(String of) {
    _asked.remove(canvasFolder(of));
    return _read(canvasFolder(of));
  }

  void _news() {
    final now = store.told('canvases'), isOnline = _isOnline, isBack = isOnline && !_wasOnline, isNew = !identical(now, _told);
    _told = now;
    _wasOnline = isOnline;
    if (isBack) {
      round++;
      _unread.keys.forEach(_asked.remove);
    }
    if (isOnline && _waiting.isNotEmpty && (isBack || _failed == null || DateTime.now().difference(_failed!) > const Duration(seconds: 10))) unawaited(_send());
    for (final f in _looked.keys.toList()) {
      unawaited(_read(f));
    }
    // (and whether an oracle is there that has to hear something is told by the list)
    if (isBack || isNew || _waiting.isNotEmpty || _rows.values.any((all) => all.values.any((r) => r.mine.owed.isNotEmpty))) notifyListeners();
  }

  Future<void> _read(String f) async {
    if (!_isOnline || _reading.contains(f)) return;
    final head = canvasHead(store, f), mark = head?.mark ?? '';
    if (_asked[f] == mark && _rows[f] != null || _asked[f] == mark && _unread[f] != null) return;
    _asked[f] = mark;
    if (head == null) {
      _rows[f] = {};
      _unread.remove(f);
      return Future.microtask(notifyListeners);
    }
    _reading.add(f);
    final from = _sentCount, line = round;
    try {
      final got = await store.ask('/one/canvas', query: {'of': f}, wait: 20);
      if (got is! Map || got['rows'] is! List) throw const DoorTrouble(TroubleKind.notOracleOne);
      _rows[f] = {for (final r in (got['rows'] as List).map(SlateRow.read).nonNulls) r.key: r};
      _unread.remove(f);
      // (the Mac may have written this before it had the last deeds)
      for (final d in [..._sent.where((s) => s.n >= from).map((s) => s.deed), ..._waiting]) {
        _apply(d);
      }
    } on DoorTrouble catch (e) {
      _unread[f] = e;
      // (another line has begun while this was still waiting on the old one: it is worth a try of its own)
      if (line != round) _asked.remove(f);
    } finally {
      _reading.remove(f);
      notifyListeners();
    }
    // (something else came meanwhile)
    if (_looked.containsKey(f) && (canvasHead(store, f)?.mark ?? '') != _asked[f]) unawaited(_read(f));
  }

  void _apply(SlateDeed d) {
    final all = _rows[d.of], r = all?[d.row];
    if (r != null) all![d.row] = r.after(d);
  }

  // ── what the person does ──

  final _waiting = <SlateDeed>[];
  final _sent = <({int n, SlateDeed deed})>[];
  int _sentCount = 0;
  bool _isSending = false, _isTurnedDown = false;
  DateTime? _failed;
  DoorTrouble? _trouble;

  /// How many deeds the Mac does not have yet. What was only looked at does not count
  int get waiting => _waiting.where((d) => d.seen == null).length;

  /// They wait because something is in the way, and not only for the blink in which they go.
  bool get isStuck => waiting > 0 && (_trouble != null || !_isOnline);
  DoorTrouble? get trouble => _trouble;

  /// The Mac did not understand something that was done here, and it was taken back.
  bool get isTurnedDown => _isTurnedDown;
  void clearTurnedDown() {
    _isTurnedDown = false;
    notifyListeners();
  }

  void take(SlateRow r, SlateThing t) => _do(SlateDeed(r, takes: t.id));
  void none(SlateRow r, String why) => _do(SlateDeed(r, none: why));

  /// A word about one thing. [at]: where they pointed, in parts of its width and height; [about]: the sum of the picture they looked at
  void say(SlateRow r, SlateThing t, String words, {List<double>? at, String? about}) => _do(SlateDeed(r, says: words, to: t.id, at: at, about: about));
  void top(SlateRow r, bool on) => _do(SlateDeed(r, top: on));

  /// (a question that is taken down is answered with it: else its oracle would wait for ever)
  void takeDown(SlateRow r) => _do(SlateDeed(r, isDown: true, none: r.waits ? '' : null));
  void putBack(SlateRow r) {
    // (the Mac may have told meanwhile that nothing lies there)
    (_rows[r.of] ??= {}).putIfAbsent(r.key, () => r);
    _do(SlateDeed(r, isDown: false));
  }

  /// Nobody knows whether the oracle heard it: it is told once more, or it is all right.
  void tellAgain(SlateRow r, bool again) => _do(SlateDeed(r, again: again));

  /// The row as it is now was on the screen. Said once: a Mac that does not take it is not asked for ever
  void seen(SlateRow r) {
    if (!r.isNew || (_seen[r.key] ?? 0) >= r.changed) return;
    _seen[r.key] = r.changed;
    _do(SlateDeed(r, seen: r.changed));
  }

  /// The person wants them to go now.
  Future<void> sendNow() => _send();

  void _do(SlateDeed d) {
    _waiting.add(d);
    _apply(d);
    notifyListeners();
    unawaited(_send());
  }

  /// In the order in which they were done, and none before the Mac has the ones ahead of it. One that may have arrived goes again: each has its own id, and the Mac does none
  /// of them twice.
  Future<void> _send() async {
    if (_isSending || !_isOnline) return;
    _isSending = true;
    // after a no to several, one by one: so only what the Mac does not understand is dropped
    var most = 50;
    try {
      while (_waiting.isNotEmpty && _isOnline) {
        final some = _waiting.take(most).toList();
        var isTaken = true;
        try {
          await store.ask(
            '/one/done',
            body: {
              'deeds': [for (final d in some) d.toJson()],
            },
          );
        } on DoorTrouble catch (e) {
          if (e.status != 400) {
            _trouble = e;
            _failed = DateTime.now();
            return;
          }
          if (some.length > 1) {
            most = 1;
            continue;
          }
          isTaken = false;
        }
        _trouble = null;
        _failed = null;
        _waiting.removeRange(0, some.length);
        if (isTaken) {
          _sent.addAll([for (final d in some) (n: _sentCount++, deed: d)]);
          if (_sent.length > 100) _sent.removeRange(0, _sent.length - 100);
        } else {
          // (what it will never understand did not happen: it is shown as it is there)
          if (some.first.seen == null) _isTurnedDown = true;
          _asked.remove(some.first.of);
          unawaited(_read(some.first.of));
        }
      }
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }
}
