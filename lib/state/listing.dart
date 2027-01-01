import 'dart:convert';
import 'dart:typed_data';

import '../door/herd.dart';
import '../door/wire.dart';
import '../words.dart';
import 'model.dart';
import 'steps.dart';
import 'transcript.dart';

// Who is in the list, in which order, and how they look: Souls.swift, Spots.swift, Places.swift and Unread.swift in oc-next. Pure: it is
// made anew out of what the Mac has told, and remembers nothing.

/// One oracle and everywhere it is, before it has a face.
class Soul {
  const Soul(this.id, this.name, this.bodies);
  final String id, name;
  final List<Body> bodies;
}

// ── names, colours, letters ──

const _palette = [0xFFC9A227, 0xFF3F8F6B, 0xFF4A6FD0, 0xFFB5702A, 0xFF8A4F9D, 0xFFB23A48, 0xFF2F7F8E, 0xFF6B7A2F, 0xFFC2577A, 0xFF5B6472];

/// The same colour for the same name, on every device and in every start.
int colorOf(String name) => _palette[utf8.encode(name).fold(7, (h, b) => (h * 31 + b) & 0xFFFFFFFF) % _palette.length];

/// "#C9A227" as a number. null: it is none.
int? colorFrom(String hex) {
  final s = hex.replaceAll(RegExp('[# ]'), ''), v = int.tryParse(s.length == 3 ? s.split('').map((c) => '$c$c').join() : s, radix: 16);
  return v == null || v < 0 || v > 0xFFFFFF ? null : 0xFF000000 | v;
}

final _ending = RegExp(r'[ -][Oo]racle$');

/// "night-watch-oracle" is Night Watch.
String titleOf(String slug) => slug.replaceFirst(_ending, '').split('-').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase() + p.substring(1)).join(' ');

/// Two letters tell more than one: Homekeeper is Ho, Night Watch is NW.
String lettersOf(String name) {
  final w = name.split(' ').where((p) => p.isNotEmpty).toList();
  if (w.length > 1) return w.take(2).map((p) => cut(p, 1).toUpperCase()).join();
  final two = cut(name, 2), one = cut(two, 1);
  return one.toUpperCase() + two.substring(one.length).toLowerCase();
}

final _parts = RegExp(r'\d+|\D+');

/// As the Finder sorts: "River 9" stands before "River 10", and capitals count for nothing.
int compareNames(String a, String b) {
  final x = _parts.allMatches(a.toLowerCase()).map((m) => m[0]!).toList(), y = _parts.allMatches(b.toLowerCase()).map((m) => m[0]!).toList();
  for (var i = 0; i < x.length && i < y.length; i++) {
    final m = BigInt.tryParse(x[i]), n = BigInt.tryParse(y[i]), c = m != null && n != null ? m.compareTo(n) : x[i].compareTo(y[i]);
    if (c != 0) return c;
  }
  return x.length != y.length ? x.length - y.length : a.compareTo(b);
}

/// The first two that differ decide.
int _by(List<Comparable<Object>> a, List<Comparable<Object>> b) {
  for (var i = 0; i < a.length; i++) {
    final c = a[i].compareTo(b[i]);
    if (c != 0) return c;
  }
  return 0;
}

/// Every oracle of these bodies, by name. A worktree of herdr says only "solis-oracle": it goes to the one repo of that name.
List<Soul> soulsOf(Iterable<Body> bodies, [Map<String, String> names = const {}]) {
  final by = <String, List<Body>>{};
  for (final b in bodies) {
    (by[b.soul] ??= []).add(b);
  }
  for (final k in by.keys.where((k) => !k.contains('/')).toList()) {
    final of = by.keys.where((o) => o.endsWith('/$k')).toList();
    if (of.length == 1) by[of.first]!.addAll(by.remove(k)!);
  }
  List<Comparable<Object>> seat(Body b) => [b.worktree == null ? 0 : 1, b.target.isEmpty ? 0 : 1, b.host, b.place, b.pane, b.id];
  return [for (final MapEntry(:key, :value) in by.entries) Soul(key, names[key] ?? titleOf(key.split('/').last), value..sort((a, b) => _by(seat(a), seat(b))))]
    ..sort((a, b) => _by([a.name.toLowerCase(), a.id], [b.name.toLowerCase(), b.id]));
}

final _dated = RegExp(r'-\d{1,2}[a-z]{3}-[a-z]{3}\d{4}$'), _issue = RegExp(r'^issue(\d+)$');

/// What is done in a worktree: "move-db-solis-issue7-26dec-sat2026" is "move db #7". Where that is only a made-up name, what the pane is called.
/// null: the oracle's own folder. [me]: the account one sits at.
String? jobOf(Body b, String me) {
  final folder = b.worktree;
  if (folder == null) return null;
  final known = {...b.soul.split('/').last.toLowerCase().split('-'), 'oracle', me};
  String words(String s) => s
      .replaceFirst(_dated, '')
      .split('-')
      .where((w) => w.isNotEmpty && !known.contains(w.toLowerCase()))
      .map((w) => w.replaceFirstMapped(_issue, (m) => '#${m[1]}'))
      .join(' ');
  final own = folder.startsWith('worktree-') ? '' : words(folder);
  if (own.isNotEmpty) return own;
  final name = words(b.name ?? '');
  if (name.isNotEmpty) return name;
  final about = b.title.contains(' ') ? b.title : words(b.title);
  return about.isEmpty ? L('งานแยก', 'Side job') : about;
}

// ── unread ──

/// Has it something for the person that nobody has read? [mark]: how far it was read; null: never in an app, and then [began] counts, when
/// the first app came that knows marks. Agents talk to each other all day: news is only what answers the person.
bool isNews(SavedLast l, String? mark, double? began) {
  if (l.last.author == Author.me) return false;
  final ids = l.ids ?? const [], at = l.reply == null ? -1 : ids.lastIndexOf(l.reply!);
  bool answers(String mark) {
    final read = ids.lastIndexWhere(mark.startsWith);
    return at >= 0 && (at > read || at == read && at == ids.length - 1);
  }

  if (mark != null) return mark != l.last.id && answers(mark);
  if (began == null || !answers('')) return false;
  return (l.hand ?? 0) > began || (l.at ?? 0) > began && l.last.id.startsWith(l.reply!);
}

// ── why a computer does not answer ──

/// What ssh says of it, in words for a person.
String whySilent(String why) {
  final w = why.toLowerCase();
  bool has(List<String> any) => any.any(w.contains);
  if (has(const ['refused by peer', 'banner exchange', 'no answer', 'kex_exchange', 'connection reset', 'closed by remote'])) {
    return L('เครื่องเปิดอยู่ แต่ยุ่งจนไม่ทันตอบ กำลังลองใหม่ให้เอง', 'It is on, but too busy to answer. It is asked again by itself.');
  }
  if (has(const ['permission denied', 'host key', 'too many authentication'])) {
    return L('เครื่องไม่ยอมให้เข้า ดูกุญแจ ssh ของมัน', 'It does not let the Mac in: look at its ssh key.');
  }
  if (has(const ['timed out', 'no route', 'host is down', 'could not resolve', 'connection refused', 'network is unreachable'])) {
    return L('ต่อไม่ถึงเครื่อง อาจปิดอยู่ หรือ Tailscale บนเครื่องนั้นปิดอยู่', 'It cannot be reached: it may be off, or its Tailscale is off.');
  }
  if (has(const ['herdr is not installed'])) {
    return L('เครื่องนี้ยังไม่มี herdr จึงยังไม่เห็น AI ที่นั่น', 'It has no herdr yet, so its agents cannot be seen.');
  }
  return why;
}

// ── the list ──

/// An oracle on one computer in one account: the chat in its own folder, and its side jobs there.
class _Spot {
  _Spot(this.host);
  final String host;
  ChatRow? main;
  final List<ChatRow> jobs = [];
}

/// Everything the list says at one moment.
class Lister {
  Lister(
    this.herd, {
    this.asks = const {},
    this.open,
    this.isReading = false,
    this.drafts = const {},
    this.mine = const {},
    this.readHere = const {},
    this.pictures = const {},
    this.grace = const Duration(seconds: 45),
    DateTime? now,
  }) : _now = (now ?? DateTime.now()).millisecondsSinceEpoch.toDouble();

  final Herd herd;

  /// what waits for the person, by chat
  final Map<String, List<AskCard>> asks;
  final String? open;

  /// the open one is before the person's eyes
  final bool isReading;

  /// by chat: words in its text field, and words on their way
  final Map<String, String> drafts, mine;

  /// by chat: the last line the Mac knew when all of it was read here. Its list is some seconds behind a chat that stands open
  final Map<String, String> readHere;
  final Map<String, Uint8List> pictures;
  final Duration grace;
  final double _now;

  static const most = 8;

  late final Map<String, AccountState> _accounts = {for (final a in herd.accounts) a.target: a};
  late final String _me = _accounts['']?.user ?? '';
  late final List<Soul> souls = soulsOf(herd.bodies.values, herd.names);
  late final Map<String, ChatRow> rows = {
    for (final s in souls)
      for (final b in s.bodies) b.id: _row(s, b, _looks[s.id] ??= _look(s)),
  };
  final Map<String, SoulLook> _looks = {};

  bool _isMute(AccountState? a) => a?.silent != null && _now - a!.silent! >= grace.inMilliseconds;

  /// The accounts that do not answer for too long: whoever shows the list looks whether this is another set by now.
  late final Set<String> silent = {
    for (final a in herd.accounts)
      if (_isMute(a)) a.target,
  };

  SoulLook _look(Soul s) => SoulLook(
    id: s.id,
    name: s.name,
    color: colorFrom(herd.faces[s.id]?.color ?? '') ?? colorOf(s.name),
    letters: lettersOf(s.name),
    picture: herd.pictures.containsKey(s.id) ? pictures[s.id] : null,
  );

  /// "attic", "garden ada": the same name on another computer is the same person, only other names are told.
  String _base(Body b) => [b.pane.isEmpty || b.user == _me ? b.host : '${b.host} ${b.user}', ?jobOf(b, _me)].join(' · ');

  String _place(Body b, Soul s) {
    final base = _base(b), same = s.bodies.where((o) => o.id != b.id && _base(o) == base).toList();
    if (same.isEmpty) return base;
    // two in one place: by the herdr session, and in the same one by the pane
    final told = same.any((o) => o.hsession == b.hsession) ? b.pane : b.hsession;
    return told.isEmpty ? base : '$base · $told';
  }

  double _talked(Body b, Soul s) {
    final said = herd.lasts[b.id]?.direct ?? 0, kept = herd.talked[b.spot] ?? 0;
    // of two panes in one place the memory belongs to the one that was written in
    if (said > 0 && s.bodies.any((o) => o.id != b.id && o.spot == b.spot)) return said;
    return said > kept ? said : kept;
  }

  ChatRow _row(Soul s, Body b, SoulLook look) {
    final asked = asks[b.id] ?? const <AskCard>[], l = herd.lasts[b.id], work = b.status == 'working' ? herd.works[b.id] ?? const Work() : null;
    final state = switch (b.status) {
      _ when asked.isNotEmpty => ChatState.needsYou,
      'blocked' => ChatState.needsYou,
      'working' => ChatState.working,
      _ when l?.last.failed ?? false => ChatState.failed,
      _ => b.pane.isEmpty ? ChatState.asleep : ChatState.awake,
    };
    final (line, author) = _line(b, state, asked.firstOrNull, work, l);
    final isOpen = isReading && open == b.id, isRead = l != null && readHere[b.id] == l.last.id;
    return ChatRow(
      body: b,
      soul: look,
      name: s.name,
      place: _place(b, s),
      state: state,
      line: line,
      lineAuthor: author,
      work: work,
      isUnread: l != null && !isOpen && !isRead && state != ChatState.working && isNews(l, herd.marks[b.chat], double.tryParse(herd.marks['s:start'] ?? '')),
      isPinned: herd.pins.contains(b.spot),
      talked: _talked(b, s),
      at: l?.at ?? (b.changed > 0 ? b.changed : null),
      isSilent: silent.contains(b.target),
      failure: state == ChatState.failed ? failureOf(l!.last.text).kind : null,
    );
  }

  (String, Author) _line(Body b, ChatState state, AskCard? ask, Work? work, SavedLast? l) {
    if (ask != null) return (askLine(ask), Author.oracle);
    if (state == ChatState.needsYou) return (L('รอคุณตอบ', 'Waiting for you'), Author.oracle);
    if (work != null) return (workLine(work), Author.oracle);
    if (drafts[b.id] case final d? when open != b.id) return (L('ร่าง: ', 'Draft: ') + oneLine(d, 80), Author.note);
    if (mine[b.id] case final m?) return (oneLine(m), Author.me);
    if (l == null) return (b.title, Author.note);
    if (state == ChatState.failed) return (_failed(failureOf(l.last.text).kind), Author.oracle);
    // what it told the person, and not what agents have said to each other since
    final say = l.answer ?? l.last;
    final text = say.author == Author.me && say.text == 'image' ? L('รูป', 'Picture') : say.text;
    return ((say.name ?? '').isEmpty ? text : '${say.name}: $text', say.author);
  }

  String _failed(FailKind k) => switch (k) {
    FailKind.limit => L('โควตาหมดแล้ว', 'Usage limit reached'),
    FailKind.login => L('ต้องล็อกอินใหม่', 'Needs a new login'),
    FailKind.model => L('ใช้โมเดลนี้ไม่ได้', 'This model is not available'),
    FailKind.stopped => L('คุณหยุดไว้', 'You stopped this'),
    FailKind.offline => L('ต่อไม่ติด', 'No connection'),
    FailKind.other => L('ตอบไม่สำเร็จ', 'No answer'),
  };

  /// One chat speaks for each place, and the side jobs stay out. Where there are side jobs only, all of them do.
  List<ChatRow> _spots(Soul s, String? host, {required bool jobs}) {
    final by = <String, _Spot>{};
    for (final b in s.bodies.where((b) => host == null || b.host == host)) {
      final p = by[b.pane.isEmpty ? '${b.host}/asleep' : b.place] ??= _Spot(b.host), r = rows[b.id]!;
      b.worktree == null && p.main == null ? p.main = r : p.jobs.add(r);
    }
    final here = _accounts['']?.host, all = by.values.indexed.toList();
    List<Comparable<Object>> at((int, _Spot) p) => [p.$2.host == here ? 0 : 1, p.$2.host, p.$1];
    all.sort((a, b) => _by(at(a), at(b)));
    return [
      for (final (_, p) in all) ...[?p.main, ...p.jobs.where((r) => jobs || p.main == null || r.id == open)],
    ];
  }

  Listing list({String? host, String words = '', bool jobs = false}) {
    final here = [
      for (final s in souls)
        if (host == null || s.bodies.any((b) => b.host == host)) s,
    ];
    final all = [
      for (final s in here)
        for (final b in s.bodies)
          if (host == null || b.host == host) rows[b.id]!,
    ];
    final w = words.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (w.isNotEmpty) return Listing(found: _find(all, w));

    final needs = all.where((r) => r.state == ChatState.needsYou).toList();
    List<Comparable<Object>> since(ChatRow r) => [asks[r.id]?.firstOrNull?.at?.millisecondsSinceEpoch ?? double.maxFinite, r.id];
    needs.sort((a, b) => _by(since(a), since(b)));

    final chats = {for (final s in here) s.id: _spots(s, host, jobs: jobs)};
    final shown = {for (final c in chats.values) ...c.map((r) => r.id)}, talk = herd.bodies[open]?.session, seen = <String>{};
    final talked =
        all
            .where(
              (r) =>
                  r.state != ChatState.needsYou && (r.talked > 0 || r.isPinned || r.id == open) && (jobs || shown.contains(r.id) || r.isPinned || r.id == open),
            )
            .toList()
          ..sort((a, b) => _by([a.isPinned ? 0 : 1, -a.talked, a.id], [b.isPinned ? 0 : 1, -b.talked, b.id]));
    // one conversation that is open in two panes is one chat
    talked.removeWhere((r) => r.id != open && r.body.isTwin && (r.body.session == talk || !seen.add(r.body.session)));
    final pinned = talked.where((r) => r.isPinned).length, top = pinned > most ? pinned : most;
    return Listing(
      needs: needs,
      // the open one stands there however long ago that talk was: one has to see where one is
      recent: [
        for (final (i, r) in talked.indexed)
          if (i < top || r.id == open) r,
      ],
      all: [for (final s in here..sort((a, b) => compareNames(a.name, b.name))) SoulRow(look: _looks[s.id]!, chats: chats[s.id]!)],
    );
  }

  /// Every word has to fit somewhere: "river attic" is River on attic. Names come first, and what was only said comes last.
  List<ChatRow> _find(List<ChatRow> all, List<String> words) {
    int? rank(ChatRow r) {
      final name = r.name.toLowerCase(), b = r.body, l = herd.lasts[b.id];
      final about = [r.name, r.soul.id, b.place, r.place, b.title, b.name ?? ''].join(' ').toLowerCase();
      if (words.every(about.contains)) return name.startsWith(words.first) ? 0 : (name.contains(words.first) ? 1 : 2);
      final said = '$about ${l?.answer?.text ?? ''} ${l?.last.text ?? ''}'.toLowerCase();
      return words.every(said.contains) ? 3 : null;
    }

    final found = [
      for (final r in all)
        if (rank(r) case final n?) (n, r),
    ]..sort((a, b) => _by([a.$1, -a.$2.talked, a.$2.name, a.$2.id], [b.$1, -b.$2.talked, b.$2.name, b.$2.id]));
    return [for (final (_, r) in found) r];
  }

  /// The Mac names them in its own order, itself first; whoever has no account there stands behind, by name.
  late final List<HostInfo> hosts = () {
    final by = <String, List<ChatRow>>{};
    for (final r in rows.values) {
      (by[r.body.host] ??= []).add(r);
    }
    final names = {...herd.accounts.map((a) => a.host), ...by.keys.toList()..sort()}..remove('');
    return [
      for (final h in names)
        _host(h, [
          for (final a in herd.accounts)
            if (a.host == h) a,
        ], by[h] ?? const []),
    ];
  }();

  HostInfo _host(String host, List<AccountState> accounts, List<ChatRow> all) {
    bool isGone(AccountState a) => a.failure != null || _isMute(a);
    final gone = accounts.where(isGone).firstOrNull, min = gone?.silent == null ? 0 : (_now - gone!.silent!) ~/ 60000;
    return HostInfo(
      host: host,
      kind: accounts.map((a) => a.kind).nonNulls.firstOrNull,
      isLost: accounts.isNotEmpty && accounts.every(isGone),
      failure: switch (gone?.failure) {
        _ when gone == null => null,
        final why? => whySilent(why),
        _ => min < 1 ? L('ไม่ตอบมาครู่หนึ่งแล้ว', 'No answer for a moment') : L('เงียบมา $min นาที', 'Silent for $min min'),
      },
      needsYou: all.any((r) => r.state == ChatState.needsYou),
      working: all.where((r) => r.state == ChatState.working && !r.isSilent).length,
      chats: all.length,
    );
  }
}

/// "Wants to run git push", "Pick one: …"
String askLine(AskCard a) {
  if (a.kind == AskKind.menu) return (a.isSeveral ? L('ให้เลือก: ', 'Pick: ') : L('ให้เลือก: ', 'Pick one: ')) + oneLine(a.question, 80);
  final tool = a.tool ?? '', p = tool.split('__'), name = p.length > 2 && p.first == 'mcp' ? '${p.skip(2).join(' ').replaceAll('_', ' ')} (${p[1]})' : tool;
  final verb = switch (tool) {
    'Bash' => L('ขอรัน', 'Wants to run'),
    'Edit' || 'MultiEdit' || 'NotebookEdit' => L('ขอแก้ไฟล์', 'Wants to edit'),
    'Write' => L('ขอเขียนไฟล์', 'Wants to write'),
    'Read' => L('ขออ่าน', 'Wants to read'),
    'WebFetch' || 'WebSearch' => L('ขอเปิดเว็บ', 'Wants to open'),
    _ => L('ขอใช้ $name', 'Wants to use $name'),
  };
  return '$verb ${oneLine(a.detail.split('\n').first, 80)}'.trim();
}
