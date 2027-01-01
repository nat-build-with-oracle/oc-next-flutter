// What a Mac's Oracle One and this app say to each other. The shapes of DoorWire.swift, Wire.swift, Places.swift, Types.swift and
// Shared.swift in oc-next, as far as this app shows them.
//
// A field that may be missing is nullable here, and one that is of another kind counts as missing: a newer Mac must not take the
// whole list away from an older app.

typedef Json = Map<String, dynamic>;

String? _s(Object? v) => v is String ? v : null;
double? _d(Object? v) => v is num ? v.toDouble() : null;
int? _i(Object? v) => v is num && v.isFinite ? v.toInt() : null;
bool? _b(Object? v) => v is bool ? v : null;
Json? _o(Object? v) => v is Map<String, dynamic> ? v : null;
List<String>? _ss(Object? v) => v is List ? v.whereType<String>().toList() : null;
List<T>? _list<T>(Object? v, T? Function(Json) read) => v is List
    ? [
        for (final e in v)
          if (_o(e) case final o?) ?read(o),
      ]
    : null;
Map<String, T>? _map<T>(Object? v, T? Function(Object?) read) {
  final o = _o(v);
  if (o == null) return null;
  return {for (final e in o.entries) e.key: ?read(e.value)};
}

/// GET /one/hello
class Hello {
  const Hello({required this.app, required this.machine, this.version, this.lang});
  final String app, machine;
  final String? version, lang;
  static Hello? read(Json j) => switch ((_s(j['app']), _s(j['machine']))) {
    (final app?, final machine?) => Hello(app: app, machine: machine, version: _s(j['version']), lang: _s(j['lang'])),
    _ => null,
  };
}

/// One session of an oracle, where it runs.
class Body {
  const Body({
    required this.id,
    required this.session,
    required this.target,
    required this.user,
    required this.host,
    required this.hsession,
    required this.pane,
    required this.title,
    required this.agent,
    required this.status,
    required this.cwd,
    this.name,
    this.size = 0,
    this.changed = 0,
    this.slept,
    this.seat,
    this.room,
    this.isTwin = false,
  });

  final String id, session;

  /// The account it runs under, as ssh is given it. '' is the Mac itself.
  final String target;
  final String user, host, hsession, pane, title, agent;

  /// herdr's word: working, idle, done, blocked, unknown
  final String status;
  final String cwd;
  final String? name;

  /// the transcript: bytes, and ms since epoch
  final double size, changed;

  /// it sleeps since then, ms
  final double? slept;
  final int? seat;
  final String? room;
  final bool isTwin;

  static Body? read(Json j) {
    final id = _s(j['id']), cwd = _s(j['cwd']);
    if (id == null || cwd == null) return null;
    return Body(
      id: id,
      session: _s(j['session']) ?? id,
      target: _s(_o(j['account'])?['target']) ?? '',
      user: _s(j['user']) ?? '',
      host: _s(j['host']) ?? '',
      hsession: _s(j['hsession']) ?? '',
      pane: _s(j['pane']) ?? '',
      name: _s(j['name']),
      title: _s(j['title']) ?? '',
      agent: _s(j['agent']) ?? '',
      status: _s(j['status']) ?? 'unknown',
      cwd: cwd,
      size: _d(j['size']) ?? 0,
      changed: _d(j['changed']) ?? 0,
      slept: _d(j['slept']),
      seat: _i(j['seat']),
      room: _s(j['room']),
      isTwin: _b(j['isTwin']) ?? false,
    );
  }

  String get place => '$user@$host/$hsession';
  String get computer => '$user@$host';

  /// the name under which marks and pins know this chat
  String get chat => 's:$id';

  /// the oracle itself, "demo-co/solis-oracle": the same on every computer
  String get soul => soulOf(cwd);

  /// what runs in a worktree, "fix-login"
  String? get worktree {
    for (final mark in const ['/wt/', '/.claude/worktrees/', '/.herdr/worktrees/']) {
      final i = cwd.indexOf(mark);
      if (i < 0) continue;
      final parts = cwd.substring(i + mark.length).split('/').where((p) => p.isNotEmpty);
      return parts.isEmpty ? null : parts.last;
    }
    return null;
  }

  /// Where somebody is, whatever session goes on there: a pin outlives a /clear.
  String get spot => '$soul@$place${worktree == null ? '' : '#$worktree'}';

  static String soulOf(String cwd) {
    final parts = cwd.split('/').where((p) => p.isNotEmpty).toList();
    final g = parts.lastIndexOf('github.com');
    if (g >= 0 && parts.length > g + 2) return '${parts[g + 1]}/${parts[g + 2]}';
    final w = parts.indexOf('worktrees');
    if (w > 0 && parts[w - 1] == '.herdr' && parts.length > w + 1) return parts[w + 1];
    for (final mark in const ['/wt/', '/.claude/worktrees/']) {
      final i = cwd.indexOf(mark);
      if (i > 0) return soulOf(cwd.substring(0, i));
    }
    return parts.isEmpty ? '/' : parts.last;
  }
}

/// How one account answered the last time it was asked.
class AccountState {
  const AccountState({
    required this.target,
    required this.user,
    required this.host,
    required this.isOk,
    this.isAsking = false,
    this.failure,
    this.silent,
    this.kind,
    this.sessions,
    this.lines,
  });
  final String target, user, host;
  final bool isOk, isAsking;
  final String? failure;

  /// it does not answer now, and did so last at this time, ms
  final double? silent;

  /// laptop, mini, studio, imac, macpro, pc, server
  final String? kind;
  final List<String>? sessions;

  /// herdr session -> where it stands at the side of herdr, and what the person calls it
  final Map<String, ({int at, String name})>? lines;
  String get computer => '$user@$host';

  static AccountState? read(Json j) {
    // Swift writes an enum with a value as {"failed":{"_0":"…"}}, and one without as {"ok":{}}
    final answer = _o(j['answer']) ?? const {};
    final failed = _o(answer['failed']);
    return AccountState(
      target: _s(_o(j['account'])?['target']) ?? '',
      user: _s(j['user']) ?? '',
      host: _s(j['host']) ?? '',
      isOk: answer.containsKey('ok'),
      isAsking: answer.containsKey('asking'),
      failure: failed == null ? null : _s(failed['_0']) ?? '',
      silent: _d(j['silent']),
      kind: _s(j['kind']),
      sessions: _ss(j['sessions']),
      lines: _map(
        j['lines'],
        (v) => switch ((_i(_o(v)?['at']), _s(_o(v)?['name']))) {
          (final at?, final name?) => (at: at, name: name),
          _ => null,
        },
      ),
    );
  }

  AccountState silentSince(double ms) => AccountState(
    target: target,
    user: user,
    host: host,
    isOk: isOk,
    isAsking: isAsking,
    failure: failure,
    silent: ms,
    kind: kind,
    sessions: sessions,
    lines: lines,
  );
}

/// An oracle's look. Its picture comes apart (GET /one/face).
class Face {
  const Face({required this.emoji, required this.color});
  final String emoji;

  /// "#C9A227"
  final String color;
  static Face? read(Object? v) => switch (_o(v)) {
    final j? => Face(emoji: _s(j['emoji']) ?? '', color: _s(j['color']) ?? ''),
    _ => null,
  };
}

enum DoingKind { think, write, tool }

/// What somebody does at this moment.
class Work {
  const Work({this.kind, this.tool, this.detail, this.since});
  final DoingKind? kind;
  final String? tool, detail;
  final double? since;
  static Work? read(Object? v) {
    final j = _o(v);
    if (j == null) return null;
    final doing = _o(j['doing']);
    return Work(
      kind: switch (_s(doing?['kind'])) {
        'think' => DoingKind.think,
        'write' => DoingKind.write,
        'tool' => DoingKind.tool,
        _ => null,
      },
      tool: _s(doing?['tool']),
      detail: _s(doing?['detail']),
      since: _d(j['since']),
    );
  }
}

/// me: the person. oracle. note: a line of the system.
enum Author { me, oracle, note }

class LastLine {
  const LastLine({required this.id, required this.author, required this.text, this.name, this.failed = false});
  final String id, text;
  final Author author;
  final String? name;
  final bool failed;
  static LastLine? read(Object? v) {
    final j = _o(v), text = _s(j?['text']);
    if (j == null || text == null) return null;
    return LastLine(
      id: _s(j['id']) ?? '',
      author: switch (_s(j['author'])) {
        'me' => Author.me,
        'note' => Author.note,
        _ => Author.oracle,
      },
      text: text,
      name: _s(j['name']),
      failed: _b(j['failed']) ?? false,
    );
  }
}

/// What the list says of a chat.
class SavedLast {
  const SavedLast({required this.modified, required this.last, this.ids, this.hand, this.reply, this.answer, this.direct, this.at, this.v});
  final double modified;
  final LastLine last;

  /// the newest answers, oldest first
  final List<String>? ids;

  /// when the person wrote there last, ms, and the id of the answer to it
  final double? hand;
  final String? reply;
  final LastLine? answer;
  final double? direct, at;
  final int? v;
  static SavedLast? read(Object? v) {
    final j = _o(v), modified = _d(j?['modified']), last = LastLine.read(j?['last']);
    if (j == null || modified == null || last == null) return null;
    return SavedLast(
      modified: modified,
      last: last,
      ids: _ss(j['ids']),
      hand: _d(j['hand']),
      reply: _s(j['reply']),
      answer: LastLine.read(j['answer']),
      direct: _d(j['direct']),
      at: _d(j['at']),
      v: _i(j['v']),
    );
  }
}

/// A tool that waits for a yes or a no.
class Approval {
  const Approval({required this.id, required this.tool, required this.at, this.session, this.cwd, this.input});
  final String id, tool;
  final double at;
  final String? session, cwd;
  final Object? input;
  static Approval? read(Json j) => switch ((_s(j['id']), _s(j['tool']))) {
    (final id?, final tool?) => Approval(id: id, tool: tool, at: _d(j['at']) ?? 0, session: _s(j['session']), cwd: _s(j['cwd']), input: j['input']),
    _ => null,
  };
}

class MenuOption {
  const MenuOption({required this.n, required this.label, this.sub, this.isText = false, this.on});
  final int n;
  final String label;
  final String? sub;

  /// words of one's own go here
  final bool isText;

  /// a box to tick, and whether it is
  final bool? on;
}

/// A question that stands in a terminal.
class Menu {
  const Menu({required this.question, required this.options, required this.raw, this.left});
  final List<String> question;
  final List<MenuOption> options;

  /// seconds until Claude Code answers it with a no by itself
  final int? left;

  /// As it came: it goes back with the answer, so that the Mac knows which question was meant.
  final Json raw;

  static Menu? read(Object? v) {
    final j = _o(v);
    final options = _list(
      j?['options'],
      (o) => switch ((_i(o['n']), _s(o['label']))) {
        (final n?, final label?) => MenuOption(n: n, label: label, sub: _s(o['sub']), isText: _b(o['text']) ?? false, on: _b(o['on'])),
        _ => null,
      },
    );
    if (j == null || options == null) return null;
    return Menu(question: _ss(j['question']) ?? const [], options: options, left: _i(j['left']), raw: j);
  }

  /// The same question, whatever is ticked by now, and wherever its lines break.
  bool asks(Menu other) => _words == other._words;
  String get _words => [...question, for (final o in options) '${o.n}${o.isText ? '' : o.label}'].join().replaceAll(RegExp(r'[\s✓]'), '');
}

class WireImage {
  const WireImage({this.src, this.note});
  final String? src, note;
}

class Block {
  const Block({this.type, this.text, this.id, this.name, this.input, this.toolUseId, this.isError = false, this.images, this.src});
  final String? type, text, id, name, toolUseId, src;
  final Object? input;
  final bool isError;
  final List<WireImage>? images;
  static Block? read(Json j) => Block(
    type: _s(j['type']),
    text: _s(j['text']),
    id: _s(j['id']),
    name: _s(j['name']),
    input: j['input'],
    toolUseId: _s(j['toolUseId']),
    isError: _b(j['isError']) ?? false,
    images: _list(j['images'], (i) => WireImage(src: _s(i['src']), note: _s(i['note']))),
    src: _s(j['src']),
  );
}

class Message {
  const Message({required this.role, required this.blocks, this.uuid, this.model, this.effort, this.at});
  final String role;
  final String? uuid;

  /// `<synthetic>`: a line Claude Code wrote itself (a usage limit, a login error)
  final String? model;
  final String? effort;
  final double? at;
  final List<Block> blocks;
  static Message? read(Json j) => switch (_s(j['role'])) {
    final role? => Message(
      role: role,
      uuid: _s(j['uuid']),
      model: _s(j['model']),
      effort: _s(j['effort']),
      at: _d(j['at']),
      blocks: _list(j['blocks'], Block.read) ?? const [],
    ),
    _ => null,
  };
}

/// The end of a transcript. [from]: only what came after this message. [same]: nothing did.
class Talk {
  const Talk({this.same = false, this.etag, this.from, this.messages = const []});
  final bool same;
  final String? etag, from;
  final List<Message> messages;
  static Talk read(Json j) =>
      Talk(same: _b(j['same']) ?? false, etag: _s(j['etag']), from: _s(j['from']), messages: _list(j['messages'], Message.read) ?? const []);
}

/// One line of the stream POST /one/live. The first tells everything, each one after it only what has changed; one without
/// anything says that the line is alive.
class DoorNews {
  const DoorNews({
    this.isAll = false,
    this.isEmpty = false,
    this.bodies,
    this.gone,
    this.names,
    this.accounts,
    this.faces,
    this.pictures,
    this.rest,
    this.asks,
    this.lasts,
    this.works,
    this.marks,
    this.pins,
    this.talked,
    this.titles,
    this.written,
    this.more = const {},
  });

  final bool isAll;

  /// What only some pages show, as it came: they read it themselves ([pages]). Each comes whole whenever it is another one.
  final Map<String, Object> more;
  static const pages = ['missions', 'oldMissions', 'canvases'];

  /// nothing in it at all: a sign of life
  final bool isEmpty;
  final List<Body>? bodies;
  final List<String>? gone;
  final Map<String, String>? names;
  final List<AccountState>? accounts;
  final Map<String, Face>? faces;

  /// oracle -> which picture it is
  final Map<String, String>? pictures;

  /// those that can be woken or put to sleep
  final List<String>? rest;
  final List<Approval>? asks;
  final Map<String, SavedLast>? lasts;
  final Map<String, Work>? works;
  final Map<String, String>? marks;
  final List<String>? pins;
  final Map<String, double>? talked;
  final Map<String, String>? titles;
  final Map<String, double>? written;

  static DoorNews read(Json j) => DoorNews(
    isAll: _b(j['isAll']) ?? false,
    isEmpty: j.isEmpty,
    bodies: _list(j['bodies'], Body.read),
    gone: _ss(j['gone']),
    names: _map(j['names'], _s),
    accounts: _list(j['accounts'], AccountState.read),
    faces: _map(j['faces'], Face.read),
    pictures: _map(j['pictures'], _s),
    rest: _ss(j['rest']),
    asks: _list(j['asks'], Approval.read),
    lasts: _map(j['lasts'], SavedLast.read),
    works: _map(j['works'], Work.read),
    marks: _map(j['marks'], _s),
    pins: _ss(j['pins']),
    talked: _map(j['talked'], _d),
    titles: _map(j['titles'], _s),
    written: _map(j['written'], _d),
    more: {for (final p in pages) p: ?j[p]},
  );
}
