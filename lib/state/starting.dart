import 'dart:async';

import 'package:flutter/foundation.dart';

import '../door/trouble.dart';
import '../door/wire.dart' show Body, Json;
import '../words.dart';
import 'door_store.dart' show doorWords;
import 'model.dart';
import 'store.dart';

// A new session and a side job, from the press to the first words in it: Opener.swift, Branching.swift and Reach/Starting.swift in oc-next.

/// Every chat there is, the side jobs too.
List<ChatRow> everybody(Store store) => [for (final s in store.listing(jobs: true).all) ...s.chats];

/// A herdr session on a computer, and who is awake in it. Only those with somebody in them: this app is not told of an empty one.
class Crew {
  const Crew({required this.target, required this.user, required this.host, required this.session, required this.rows});
  final String target, user, host, session;
  final List<ChatRow> rows;
  String get id => '$target $session';
}

/// The largest first, and one's own account before any other.
List<Crew> crewsOf(Store store) {
  final by = <String, List<ChatRow>>{}, all = everybody(store);
  for (final r in all) {
    if (r.state != ChatState.asleep && r.body.pane.isNotEmpty && !r.isSilent) (by['${r.body.target} ${r.body.hsession}'] ??= []).add(r);
  }
  final me = all.where((r) => r.body.target.isEmpty).firstOrNull?.body.user;
  return [
    for (final rows in by.values)
      Crew(target: rows[0].body.target, user: rows[0].body.user, host: rows[0].body.host, session: rows[0].body.hsession, rows: rows),
  ]..sort((a, b) => (a.user == me) != (b.user == me) ? (a.user == me ? -1 : 1) : b.rows.length.compareTo(a.rows.length));
}

/// A folder on a computer that an oracle can be opened in.
class Folder {
  const Folder(this.path, this.name, this.used);
  final String path, name;

  /// when Claude Code was used there last, ms; 0: never
  final double used;

  /// the same on every computer: "demo-co/solis-oracle"
  String get soul => Body.soulOf(path);
  bool get isOracle => soul.toLowerCase().endsWith('oracle');

  static List<Folder> read(Object? told) => [
    if (told is List)
      for (final f in told)
        if (f case {'path': final String path})
          Folder(path, f['name'] is String ? f['name'] as String : path.split('/').last, f['used'] is num ? (f['used'] as num).toDouble() : 0),
  ];
}

Future<List<Folder>> foldersOf(Store store, String target) async => Folder.read(await store.ask('/one/folders', query: {'account': target}));

/// Oracles first, and when nobody searches only they, those used lately on top. Every word has to fit somewhere.
List<Folder> findFolders(List<Folder> all, String words) {
  final w = words.toLowerCase().split(' ').where((w) => w.isNotEmpty).toList(), oracles = all.where((f) => f.isOracle);
  if (w.isEmpty) return [...oracles.where((f) => f.used > 0), ...oracles.where((f) => f.used == 0)];
  final hits = all.where((f) => w.every('${f.soul} ${f.name}'.toLowerCase().contains));
  return [...hits.where((f) => f.isOracle), ...hits.where((f) => !f.isOracle)];
}

/// What a side job is called, as the Mac will write it: "Fix the gate!" is "fix-the-gate". Empty: nothing in it can stand in the name of a branch.
String slugOf(String words) {
  final s = words.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceFirst(RegExp('^-'), '');
  return (s.length > 40 ? s.substring(0, 40) : s).replaceFirst(RegExp(r'-$'), '');
}

/// Nobody knows whether it was done: the line to the Mac broke, or the Mac's own one to that computer (503 and 504, in the words of ssh). A Mac
/// that says why not is another thing, and so is an Oracle One that is not open.
bool isLost(DoorTrouble e) =>
    e.mayHaveArrived && e.kind != TroubleKind.shut && (e.status == 503 || e.status == 504 || const {'', 'no connection', 'no answer'}.contains(e.message));

/// The Mac's words for why it did not do this, in words for a person.
String startWords(DoorTrouble e) => switch (e.message) {
  'not here' || "the Mac's app is too old" => L(
    'Oracle One บน Mac เก่าเกินไปสำหรับเรื่องนี้ อัปเดตที่ Mac ก่อน',
    'Oracle One on the Mac is too old for this. Update it there first.',
  ),
  'there is no such folder' => L('โฟลเดอร์นี้ไม่อยู่บนเครื่องนั้นแล้ว', 'That folder is not on that computer any more.'),
  'there is no repository' => L('โฟลเดอร์ของตัวนี้ไม่ใช่ git จึงแยก worktree ไม่ได้', 'Its folder is no git repository, so it can have no worktree.'),
  'there is one of that name already' => L('มีงานชื่อนี้อยู่แล้ว ตั้งชื่ออื่น', 'There is one of that name already. Give it another one.'),
  'this is not a worktree' => L('นี่คือแชทหลักของมัน ปิดจากแอปไม่ได้', 'This is its own chat. It is not closed from an app.'),
  'its shell did not start' => L(
    'สร้างโฟลเดอร์แล้ว แต่เทอร์มินัลไม่ตอบ ดูที่ herdr บนเครื่องนั้น',
    'Its folder is there, but its terminal does not answer. Look at herdr on that computer.',
  ),
  'no answer' => L('เครื่องนั้นไม่ตอบ ลองอีกครั้ง', 'That computer did not answer. Try again.'),
  'its folder is not there any more' => L('โฟลเดอร์ของงานนี้ไม่อยู่แล้ว', 'The folder of this work is not there any more.'),
  'no such place' => L('ทีมนี้ปิดไปแล้วบนเครื่องนั้น เลือกใหม่', 'That team is not open there any more. Pick another one.'),
  'somebody talks there already' => L('มีคนคุยในนั้นแล้ว จึงไม่ได้ปิด', 'Somebody talks in it already, so it was not closed.'),
  'it does not ask any more' => L('มันไม่ได้ถามแล้ว ดูอีกครั้ง', 'It does not ask any more. Look again.'),
  'its conversation is not there any more' => L('ไฟล์บทสนทนานี้ไม่อยู่บนเครื่องนั้นแล้ว', 'Its conversation is not on that computer any more.'),
  'its herdr session does not run' => L(
    'herdr ของทีมนี้ไม่ได้เปิดอยู่บนเครื่องนั้น เปิดก่อนแล้วค่อยปลุก',
    'The herdr of its team does not run on that computer. Start it there, then wake it.',
  ),
  'it did not wake' => L('มีอะไรรอคำตอบอยู่บนจอของมัน ตอบที่เทอร์มินัลก่อน', 'Something on its screen waits for an answer. Answer it in its terminal first.'),
  'they are not in one session of herdr' => L(
    'อยู่คนละ session ของ herdr นั่งด้วยกันไม่ได้',
    'They are in different sessions of herdr and cannot sit together.',
  ),
  'nobody was moved' => L('ยังไม่ได้ย้ายตัวไหน ลองอีกครั้ง', 'Nobody was moved. Try again.'),
  'not everybody could be moved' => L('มีบางตัวย้ายไม่ได้ ตัวที่เหลืออยู่ในห้องแล้ว', 'Not everybody could be moved. The others are in the room.'),
  _ => doorWords(e),
};

/// [trust]: Claude Code asks whether it may trust the files of its folder. [asks]: something else stands on its screen, or nobody could look.
/// [there]: it can be talked to, or somebody has to sign in first ([Starting.problem]).
enum StartStep { choosing, making, trust, asks, there }

/// One new session or side job. The form shows it; closed in the meantime it goes on alone as far as nobody has to say yes to anything.
class Starting extends ChangeNotifier {
  Starting(this.store, {this.patience = const Duration(seconds: 5)});
  final Store store;

  /// so long the list is given to hear of a new chat: the news tell of it a moment later
  final Duration patience;

  StartStep step = StartStep.choosing;
  String? problem;

  /// what stands on its screen, while it asks something
  String screen = '';

  /// the chat, when it is there
  String? chat;
  String _words = '';

  /// the terminal that was made for it, as the Mac has named it
  Json? _pane;
  bool _isLeft = false;

  /// How it ended after the form was closed: nobody sees [problem] then. null: its chat is there, and nothing is wrong
  void Function(String? why)? onEnd;

  /// the folder of the worktree that was made for it
  String? get made => _pane?['made'] is String ? _pane!['made'] as String : null;

  bool get isFixed => step != StartStep.choosing;

  /// [words]: its first task. They go out by themselves as soon as it can be talked to.
  Future<void> open(Crew to, Folder folder, {String words = ''}) =>
      _make('/one/open', {'account': to.target, 'session': to.session, 'folder': folder.path}, words);

  /// A worktree beside the folder of this chat. Without a name the Mac makes one up.
  Future<void> branch(String from, String name, {String words = ''}) => _make('/one/branch', {'id': from, 'text': slugOf(name)}, words);

  Future<void> _make(String path, Json body, String words) async {
    if (isFixed) return;
    _words = words.trim();
    _be(StartStep.making);
    try {
      _pane = await store.ask(path, body: body, wait: 110) as Json;
    } on DoorTrouble catch (e) {
      return _be(StartStep.choosing, isLost(e) ? _lost : startWords(e));
    } on TypeError {
      return _be(StartStep.choosing, _lost);
    }
    await _settle();
  }

  static String get _lost =>
      L('สายหลุดกลางทาง อาจเปิดไปแล้ว ดูในรายชื่อก่อนลองอีกครั้ง', 'The line broke on the way. It may be open by now: look at the list before you try again.');

  /// The person said that the files there may be trusted.
  Future<void> trust() => _step('/one/trust', _settle);

  /// Only looks.
  Future<void> again() async {
    if (_pane == null || step == StartStep.making) return;
    _be(StartStep.making);
    await _settle();
  }

  /// What was made for it goes again, and one is back at the choices.
  Future<void> drop() => _step('/one/discard', () async {
    _pane = null;
    _be(StartStep.choosing);
  });

  Future<void> _step(String path, Future<void> Function() then) async {
    if (_pane == null || step == StartStep.making) return;
    _be(StartStep.making);
    try {
      await store.ask(path, body: _pane, wait: 30);
    } on DoorTrouble catch (e) {
      // (the terminal is still there, or may be: it is not forgotten for that)
      screen = '';
      return _be(StartStep.asks, startWords(e));
    }
    await then();
  }

  Future<void> _settle() async {
    Object? now;
    screen = '';
    try {
      now = await store.ask('/one/settle', body: _pane, wait: 90);
    } on DoorTrouble catch (e) {
      return _be(StartStep.asks, startWords(e));
    }
    // (Swift writes an enum with a value as {"ready":{"_0":…}}, and one without as {"trust":{}})
    switch (now) {
      case {'trust': _}:
        _be(StartStep.trust);
        if (_isLeft) await _refuse();
      case {'asks': {'_0': final String s}}:
        screen = s.split('\n').where((l) => l.replaceAll(RegExp(r'[\s─━]'), '').isNotEmpty).toList().reversed.take(8).toList().reversed.join('\n');
        _be(StartStep.asks);
      case {'ready': {'_0': {'id': final String id}}}:
        await _arrive(id);
      case {'signedOut': {'_0': {'id': final String id}}}:
        await _arrive(
          id,
          L(
            'ยังไม่มีใคร login Claude บนเครื่องนั้น พิมพ์ /login ในเทอร์มินัลของมันก่อน',
            'Nobody is signed in to Claude on that computer. Type /login in its terminal first.',
          ),
        );
      case _:
        _be(StartStep.asks);
    }
  }

  Future<void> _arrive(String id, [String? why]) async {
    await _meet(() => store.row(id) != null);
    if (_words.isNotEmpty) {
      final talk = store.conversation(id)..draft = _words;
      _words = '';
      // (where nobody can hear them yet, they wait in its text field. What goes wrong with them on the way is said in the chat)
      if (why == null && store.row(id) != null) {
        unawaited(talk.send());
      } else {
        why ??= L('งานแรกยังไม่ได้ส่ง รออยู่ในช่องพิมพ์ของแชท', 'Its first task was not sent. It waits in the text field of the chat.');
      }
    }
    chat = id;
    _be(StartStep.there, why);
  }

  Future<void> _meet(bool Function() isThere) => untilNews(store, isThere, patience);

  /// The form is closed. A question that nobody answers is a no: the terminal that waits there is closed again.
  void leave() {
    _isLeft = true;
    if (step == StartStep.trust) unawaited(_refuse());
  }

  Future<void> _refuse() async {
    try {
      await store.ask('/one/discard', body: _pane);
    } on DoorTrouble {
      // (it waits there without a yes, and does nothing)
    }
  }

  void _be(StartStep now, [String? why]) {
    step = now;
    problem = why;
    if (!_isLeft) return notifyListeners();
    switch (now) {
      case StartStep.making:
        break;
      case StartStep.choosing || StartStep.there:
        onEnd?.call(why);
      case StartStep.trust:
        onEnd?.call(
          L(
            'Claude ถามว่าเชื่อไฟล์ในโฟลเดอร์นั้นไหม แต่ไม่มีใครตอบ จึงปิดทิ้งแล้ว',
            'Claude asked whether to trust the files in that folder, and nobody was there to answer. It was closed again.',
          ),
        );
      case StartStep.asks:
        onEnd?.call(
          L('session ใหม่เปิดแล้ว แต่ยังไม่พร้อมคุย ไปดูที่เทอร์มินัลของมัน', 'The new session is open, but not ready to talk. See to it in its terminal.'),
        );
    }
  }
}

/// Another chat with the same cat of a purrclaws server, empty until somebody writes in it. It stands open when it is there.
Future<void> newChat(Store store, {required String folder, required String account}) async {
  final told = await store.ask('/one/open', body: {'folder': folder, 'account': account});
  if (told case {'id': final String id}) {
    await untilNews(store, () => store.row(id) != null, const Duration(seconds: 5));
    if (store.row(id) != null) store.open = id;
  }
}

/// Waits for the news that make this true, and no longer than [most].
Future<void> untilNews(Store store, bool Function() isTrue, Duration most) async {
  if (isTrue()) return;
  final done = Completer<void>();
  void look() {
    if (!done.isCompleted && isTrue()) done.complete();
  }

  final clock = Timer(most, () => done.isCompleted ? null : done.complete());
  store.addListener(look);
  await done.future;
  clock.cancel();
  store.removeListener(look);
}

/// What lies in a worktree and nowhere else, one line for each thing. [isOpen]: one to think about before it is closed.
typedef Fact = ({String words, bool isOpen});

/// GET /one/unsaved
List<Fact> factsOf(ChatRow row, Object? told) {
  final out = <Fact>[];
  if (row.state == ChatState.working) out.add((words: L('กำลังทำงานอยู่', 'It is at work'), isOpen: true));
  if (told is! Map) return out;
  int n(Map<dynamic, dynamic> from, String key) => from[key] is num ? (from[key] as num).toInt() : 0;
  final files = n(told, 'files'), commits = n(told, 'commits'), beside = n(told, 'beside'), ignored = told['ignored'];
  if (files > 0) {
    out.add((words: L('มี $files ไฟล์ที่ยังไม่ commit', files == 1 ? '1 file is not committed' : '$files files are not committed'), isOpen: true));
  }
  if (commits > 0) {
    out.add((
      words: L(
        'มี $commits commit ที่อยู่บนเครื่องนี้ที่เดียว',
        commits == 1 ? '1 commit is only on that computer' : '$commits commits are only on that computer',
      ),
      isOpen: true,
    ));
  }
  if (ignored is! Map) {
    out.add((words: L('ดูไม่ได้ว่ามีไฟล์ที่ git ไม่เก็บอยู่ในนั้นไหม', 'What git ignores in it could not be looked at'), isOpen: true));
  } else if (n(ignored, 'count') > 0) {
    final many = n(ignored, 'files'), size = _size(n(ignored, 'bytes'));
    final things = ignored['things'] is List ? (ignored['things'] as List).whereType<Map<dynamic, dynamic>>() : const <Map<dynamic, dynamic>>[];
    final names = [for (final t in things.take(6)) '${t['path']} (${_size(n(t, 'bytes'))})'], rest = n(ignored, 'count') - names.length;
    out.add((
      words:
          '${L('มี $many ไฟล์ที่ git ไม่เก็บ และอยู่ในโฟลเดอร์นี้ที่เดียว $size', many == 1 ? '1 file that git ignores is only in this folder, $size' : '$many files that git ignores are only in this folder, $size')}: '
          '${names.join(', ')}${rest > 0 ? L(' และอีก $rest รายการ', ' and $rest more') : ''}',
      isOpen: true,
    ));
  } else if (files == 0 && commits == 0) {
    out.add((words: L('ไม่มีอะไรค้าง ทุกอย่างอยู่ที่อื่นแล้วด้วย', 'Nothing is left over: all of it is somewhere else, too'), isOpen: false));
  }
  if (beside > 0) {
    out.add((
      words: L('เทอร์มินัลอื่นข้าง ๆ อีก $beside จะยังอยู่', beside == 1 ? '1 other terminal beside it stays' : '$beside other terminals beside it stay'),
      isOpen: false,
    ));
  }
  return out;
}

String _size(int b) {
  if (b < 1000) return L('$b ไบต์', b == 1 ? '1 byte' : '$b bytes');
  final (n, unit) = b < 999500 ? (b / 1e3, 'KB') : (b < 999500000 ? (b / 1e6, 'MB') : (b / 1e9, 'GB'));
  return '${n.toStringAsFixed(n < 9.95 ? 1 : 0)} $unit';
}
