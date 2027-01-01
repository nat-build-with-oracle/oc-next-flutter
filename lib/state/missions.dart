import '../door/trouble.dart';
import '../door/wire.dart' show Author;
import '../words.dart';
import 'model.dart';
import 'store.dart';

// What an oracle is after, as the Mac tells of it: Mission.swift in oc-next. The oracle wrote it into a file itself. Nothing in it is ever
// carried out: it is words, and what the person presses goes into its chat as words.

enum MissionState { done, now, next, blocked }

/// What one can hold a step against: a page (https alone), or some lines out of a program, a check or a log.
class Proof {
  const Proof({required this.title, this.link, this.code, this.at});
  final String title;
  final Uri? link;
  final String? code;
  final double? at;
}

/// When it began and when it was through, in ms.
class Stamps {
  const Stamps({this.began, this.ended, this.due, this.asked, this.added});
  final double? began, ended, due, asked, added;
}

/// A step, or a milestone: that is one with a [flow]. [told]: the times its oracle wrote down. [seen]: when the Mac's app read it there first.
class MissionItem {
  const MissionItem({
    required this.title,
    this.state = MissionState.next,
    this.say,
    this.detail,
    this.flow = const [],
    this.steps = const [],
    this.proof = const [],
    this.afk,
    this.told,
    this.seen,
  });
  final String title;
  final MissionState state;
  final String? say, detail;
  final List<MissionItem> flow, steps;
  final List<Proof> proof;

  /// its oracle can do it while the person is away; false: it needs the person
  final bool? afk;
  final Stamps? told, seen;

  bool get isOn => state == MissionState.now || state == MissionState.blocked;
  bool get isStuck => state == MissionState.blocked || state != MissionState.done && steps.any((s) => s.isStuck);
}

class MissionAsk {
  const MissionAsk(this.words, this.choices);
  final String words;
  final List<String> choices;
}

class Mission {
  const Mission({required this.title, required this.milestones, this.say, this.ask, this.at = 0});
  final String title;
  final String? say;
  final List<MissionItem> milestones;
  final MissionAsk? ask;

  /// when it was written, ms
  final double at;

  int get done => milestones.where((m) => m.state == MissionState.done).length;
  bool get isDone => done == milestones.length;
  bool get isStuck => milestones.any((m) => m.isStuck);

  /// where it is: the one it is at, or else the next one
  MissionItem? get current => milestones.where((m) => m.isOn).firstOrNull ?? milestones.where((m) => m.state != MissionState.done).firstOrNull;

  /// What can be understood is taken, and what is none is left out. null: there is nothing to show
  static Mission? read(Object? v) {
    if (v is! Map) return null;
    final title = _line(v['title']), all = _items(v['milestones']), ask = v['ask'];
    if (title == null || all.isEmpty) return null;
    final words = ask is Map ? _line(ask['words']) : null;
    return Mission(
      title: title,
      say: _line(v['say']),
      milestones: all,
      ask: words == null ? null : MissionAsk(words, _all((ask as Map)['choices'], _line).toSet().toList()),
      at: _ms(v['at']) ?? 0,
    );
  }
}

List<X> _all<X extends Object>(Object? v, X? Function(Object?) read) => v is List ? [for (final x in v) ?read(x)] : const [];

List<MissionItem> _items(Object? v) => _all(v, (x) {
  if (x is! Map) return null;
  final title = _line(x['title']);
  if (title == null) return null;
  return MissionItem(
    title: title,
    state: MissionState.values.asNameMap()[x['state']] ?? MissionState.next,
    say: _line(x['say']),
    detail: _lines(x['detail']),
    flow: _items(x['flow']),
    steps: _items(x['steps']),
    proof: _all(x['proof'], _proof),
    afk: switch (x['afk']) {
      final bool b => b,
      _ => null,
    },
    told: _stamps(x['told']),
    seen: _stamps(x['seen']),
  );
});

Proof? _proof(Object? v) {
  if (v is! Map) return null;
  final to = Uri.tryParse(_line(v['link']) ?? ''), link = to != null && to.isScheme('https') && to.host.isNotEmpty && to.userInfo.isEmpty ? to : null;
  final title = _line(v['title']) ?? link?.host;
  return title == null ? null : Proof(title: title, link: link, code: _lines(v['code']), at: _ms(v['at']));
}

Stamps? _stamps(Object? v) =>
    v is Map ? Stamps(began: _ms(v['began']), ended: _ms(v['ended']), due: _ms(v['due']), asked: _ms(v['asked']), added: _ms(v['added'])) : null;

// (a time that no calendar has would throw where it is shown)
double? _ms(Object? v) => v is num && v > 0 && v < 8e15 ? v.toDouble() : null;

/// What draws nothing, or turns the direction of the words around it, could make them say something else. The Mac takes it out as well.
final _unseen = RegExp(r'[\p{Cc}\p{Cf}\p{Co}\p{Cs}\p{Zl}\p{Zp}]', unicode: true), _gaps = RegExp(r'\s+');

String? _line(Object? v) {
  if (v is! String) return null;
  final s = v.replaceAll(_unseen, ' ').replaceAll(_gaps, ' ').trim();
  return s.isEmpty ? null : s;
}

/// several lines stay several lines
String? _lines(Object? v) {
  if (v is! String) return null;
  final s = v.replaceAll('\t', '  ').split('\n').map((l) => l.replaceAll(_unseen, '').trimRight()).join('\n');
  return s.trim().isEmpty ? null : s;
}

// ── all of them ──

/// What the news told is the same object until it is another one: it is read once.
final _read = Expando<Object>();

/// By oracle (SoulLook.id). null: this Mac does not tell of missions, or has told nothing yet.
Map<String, Mission>? missionsOf(Store store) {
  final told = store.told('missions');
  if (told is! Map) return null;
  return (_read[told] ??= {
        for (final MapEntry(:key, :value) in told.entries)
          if (key is String) key: ?Mission.read(value),
      })
      as Map<String, Mission>;
}

/// The missions before this one, the oldest first.
List<Mission> oldMissionsOf(Store store, String soul) {
  final told = store.told('oldMissions'), some = told is Map ? told[soul] : null;
  return some is List ? (_read[some] ??= _all(some, Mission.read)) as List<Mission> : const [];
}

/// Those that ask first, then those that are stuck, then those on their way, and last what is done; of the same kind the newest first. One
/// that was answered stays where it is until its oracle has written it anew: nothing jumps under the finger.
List<String> missionOrder(Map<String, Mission> all) {
  int rank(Mission m) => m.ask != null
      ? 0
      : m.isDone
      ? 3
      : m.isStuck
      ? 1
      : 2;
  return all.keys.toList()..sort((a, b) {
    final x = all[a]!, y = all[b]!, by = rank(x).compareTo(rank(y));
    return by != 0
        ? by
        : x.at != y.at
        ? y.at.compareTo(x.at)
        : a.compareTo(b);
  });
}

// ── what the person says to one ──

/// Where an oracle can be told something: wherever it is awake and in the chat that stands open, or else wherever it is.
List<ChatRow> placesOf(Store store, String soul) {
  final all = store.listing(jobs: true).all.where((s) => s.look.id == soul).firstOrNull?.chats ?? const <ChatRow>[];
  final awake = all.where((r) => r.state != ChatState.asleep || r.id == store.open).toList();
  return awake.isEmpty ? all : awake;
}

/// Why nothing can go to this chat right now. null: it can.
String? whyNotTo(Store store, ChatRow r) {
  final c = store.conversation(r.id);
  if (store.link.state != LinkState.online) return L('ยังต่อ Mac ไม่ติด', 'There is no connection to the Mac right now.');
  if (r.isSilent) return L('${r.body.host} ไม่ตอบ', '${r.body.host} does not answer.');
  // (words that are typed now would answer that question)
  if (r.state == ChatState.needsYou || c.ask != null) {
    return L('${r.name} กำลังถามเรื่องอื่นในแชทนั้น ตอบก่อน', '${r.name} asks you something else in that chat. Answer that first.');
  }
  return null;
}

/// What the person answered to the question of a mission, and where it went.
class MissionAnswer {
  MissionAnswer._(this.choice, this.row, this._soul, this._ask, this._words, this._bubble, this._at);
  final String choice;

  /// the chat it went to, as it was then
  final ChatRow row;
  final String _soul, _words, _bubble;
  final MissionAsk _ask;
  final DateTime _at;
  Delivery _last = Delivery.sending;

  /// how it was when [MissionAnswers.to] looked last
  Delivery get delivery => _last;
}

/// The answers of this run of the app, until an oracle asks something else. One for each store.
class MissionAnswers {
  MissionAnswers._(this._store);
  static final _all = Expando<MissionAnswers>();
  static MissionAnswers of(Store store) => _all[store] ??= MissionAnswers._(store);
  final Store _store;
  final Map<String, MissionAnswer> _said = {};
  static String _key(String soul, MissionAsk ask) => '$soul\n${ask.words}';

  /// The chats with an answer on its way. They are followed also when nobody looks at the mission: once the transcript has gone on, or is
  /// forgotten, nobody could tell any more that it arrived, and the question would stand there as if it was open.
  Set<String> _followed = {};
  bool _isFollowing = false;

  void _news() {
    for (final a in _said.values.toList()) {
      final now = missionsOf(_store)?[a._soul];
      // (it asks something else by now, or nothing: when the same comes up again later, that is a new question)
      if (now != null && now.ask?.words != a._ask.words) {
        _said.remove(_key(a._soul, a._ask));
      } else {
        _look(a);
      }
    }
    _follow();
  }

  void _follow() {
    final now = {
      for (final a in _said.values)
        if (a._last != Delivery.sent) a.row.id,
    };
    for (final id in _followed.difference(now)) {
      _store.conversation(id).removeListener(_news);
    }
    for (final id in now.difference(_followed)) {
      _store.conversation(id).addListener(_news);
    }
    _followed = now;
    if (_said.isNotEmpty == _isFollowing) return;
    _isFollowing = !_isFollowing;
    _isFollowing ? _store.addListener(_news) : _store.removeListener(_news);
  }

  void _keep(MissionAnswer a) {
    _said[_key(a._soul, a._ask)] = a;
    _follow();
  }

  /// null: not answered, or the person took back what had not gone out.
  MissionAnswer? to(String soul, MissionAsk ask) {
    final a = _said[_key(soul, ask)];
    if (a != null && _look(a)) return a;
    final found = _find(soul, ask);
    if (found != null) _keep(found);
    return found;
  }

  /// Given before the app was started anew: it still waits in a chat, or stands in a transcript that was read, and is younger than the
  /// mission as it is.
  MissionAnswer? _find(String soul, MissionAsk ask) {
    final m = missionsOf(_store)?[soul], since = m?.ask?.words == ask.words && m!.at > 0 ? m.at : double.infinity;
    for (final r in placesOf(_store, soul)) {
      for (final b in _store.conversation(r.id).bubbles.reversed) {
        final at = b.at;
        if (b.author != Author.me || b.name != null || at == null) continue;
        if (b.delivery == Delivery.sent && at.millisecondsSinceEpoch <= since) continue;
        for (final c in ask.choices) {
          final words = _ways(ask, c).where(b.text.split('\n').contains).firstOrNull;
          if (words != null) return MissionAnswer._(c, r, soul, ask, words, b.id, at).._last = b.delivery;
        }
      }
    }
    return null;
  }

  /// in both languages: it may have been another one then
  static List<String> _ways(MissionAsk ask, String choice) => ['[ภารกิจ] เรื่อง “${ask.words}” เอา: $choice', '[mission] On “${ask.words}” I take: $choice'];

  /// How it goes by now. false: the person took it back, and it is forgotten.
  bool _look(MissionAnswer a) {
    final all = _store.conversation(a.row.id).bubbles, mine = all.where((b) => b.id == a._bubble).firstOrNull;
    if (mine != null) {
      a._last = mine.delivery;
    } else if (a._last != Delivery.sent) {
      // the transcript has it now in the place of ours, or the person dropped it in the chat before it went
      final from = a._at.subtract(const Duration(minutes: 1));
      if (all.any((b) => b.author == Author.me && b.name == null && b.text.contains(a._words) && !(b.at?.isBefore(from) ?? false))) {
        a._last = Delivery.sent;
      } else {
        _said.remove(_key(a._soul, a._ask));
        return false;
      }
    }
    return true;
  }

  /// It waits for the person: nobody answered, or the answer did not get there.
  bool waits(String soul, Mission m) => switch (m.ask) {
    final ask? => switch (to(soul, ask)) {
      final a? => a._last == Delivery.notSent,
      null => true,
    },
    null => false,
  };

  /// Into that chat, once. What comes back says why nothing went out; null: it is on its way, and [to] tells how it goes.
  String? say(String soul, MissionAsk ask, String choice, ChatRow r) {
    if (to(soul, ask) != null) return null;
    final why = whyNotTo(_store, r);
    if (why != null) return why;
    // (what the news told a moment ago may not be on the screen yet)
    final all = missionsOf(_store), now = all?[soul]?.ask;
    if (all != null && (now?.words != ask.words || !now!.choices.contains(choice))) {
      return L('ภารกิจนี้ไม่ได้ถามเรื่องนี้แล้ว ยังไม่ได้ส่งอะไร', 'The mission does not ask this any more. Nothing was sent.');
    }
    final c = _store.conversation(r.id);
    final [th, en] = _ways(ask, choice);
    final words = L(th, en), mine = c.say(words);
    if (mine == null) return c.problem ?? L('ยังไม่ได้ส่งอะไร', 'Nothing was sent.');
    _keep(MissionAnswer._(choice, r, soul, ask, words, mine, DateTime.now()));
    return null;
  }

  /// Only when the person presses it: it may have arrived.
  Future<void> sayAgain(MissionAnswer a) async {
    try {
      await _store.conversation(a.row.id).sendAgain(a._bubble);
    } on DoorTrouble {
      // its bubble says that it was not sent
    }
  }
}
