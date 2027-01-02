import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:oc_next/door/door.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/door/wire.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/store.dart';

// Made-up oracles on made-up computers, in every state a screen has to show. Nothing here waits for a clock.

/// The chats of a [FakeStore], by what they are there for.
abstract final class Who {
  static const menu = 'solis-studio', approval = 'home-attic', working = 'river-studio', failed = 'night-attic';
  static const unread = 'solis-attic', asleep = 'river-attic', silent = 'night-garden', job = 'solis-job', empty = 'home-studio';
}

final Uint8List pngWide = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAEElEQVR42mPQr++DIwacHAAcmg7RT+dqsQAAAABJRU5ErkJggg==');
final Uint8List pngTall = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAMAAAAFCAIAAAAPE8H1AAAAEElEQVR42mM4FF4FQQxEsgBS3Ree4A2qfgAAAABJRU5ErkJggg==');

const solis = SoulLook(id: 'demo-co/solis-oracle', name: 'Solis', color: 0xFFC9A227, letters: 'So');
final river = SoulLook(id: 'demo-co/river-oracle', name: 'River', color: 0xFF2F7F8E, letters: 'Ri', picture: pngWide);
const homekeeper = SoulLook(id: 'demo-co/homekeeper-oracle', name: 'Homekeeper', color: 0xFF8A4F9D, letters: 'Ho');
const nightWatch = SoulLook(id: 'demo-co/night-watch-oracle', name: 'Night Watch', color: 0xFFC2577A, letters: 'NW', emoji: '🦉');

class FakeStore extends ChangeNotifier implements Store {
  FakeStore({DateTime? now}) : now = now ?? DateTime(2026, 12, 31, 18, 40) {
    rows = _rows(this.now);
  }

  /// Nobody is there, and the Mac has told nothing yet.
  FakeStore.empty({DateTime? now}) : now = now ?? DateTime(2026, 12, 31, 18, 40) {
    hosts = [];
    isListed = false;
    link = const Link(LinkState.connecting);
  }

  final DateTime now;

  /// What was called, in order: "pin river-studio true", "sleep solis-attic anyway", "answer solis-studio Choose(2)".
  final List<String> calls = [];

  /// The next call of this name ("sleep", "wake", "pin", "picture", "refresh", "answer", "send", …) ends with this, once.
  final Map<String, DoorTrouble> troubles = {};

  /// While it is set, what is asked of the Mac does not come back: for what a screen shows in the meantime.
  Completer<void>? wait;

  /// What the news told of pages of their own.
  final Map<String, Object> pages = {};
  @override
  Object? told(String page) => pages[page];

  /// What the door answers, by its path: it is given the query and the body. Nothing here: "not here", as an older Mac says.
  final Map<String, FutureOr<Object?> Function(Map<String, String> query, Object? body)> answers = {};
  @override
  Future<Object?> ask(String path, {Map<String, String> query = const {}, Object? body, int wait = 30}) async {
    calls.add('ask $path');
    final a = answers[path];
    if (a == null) throw const DoorTrouble(TroubleKind.refused, status: 404, message: 'not here');
    return a(query, body);
  }

  @override
  Future<Uint8List> bytes(String path, {Map<String, String> query = const {}, Uint8List? body, int wait = 60}) async =>
      await ask(path, query: query, body: body) as Uint8List;

  /// All of these may be set inside [change].
  List<ChatRow> rows = [];
  @override
  ServerKind kind = ServerKind.one;
  @override
  Link link = const Link(LinkState.online);
  @override
  Hello? mac = const Hello(app: 'Oracle One', machine: 'studio', version: 'v26.12.31', lang: 'en');
  @override
  bool isListed = true;
  @override
  List<HostInfo> hosts = const [
    HostInfo(host: 'attic', kind: 'mini', needsYou: true, chats: 4),
    HostInfo(host: 'garden', kind: 'server', isLost: true, failure: 'no answer', chats: 1),
    HostInfo(host: 'studio', kind: 'studio', needsYou: true, working: 1, chats: 4),
  ];

  String? _open;
  bool isDisposed = false;
  final Map<String, FakeConversation> _talks = {};

  void change(VoidCallback what) {
    what();
    notifyListeners();
  }

  /// One chat as it was, but for this. Without [work] one that no longer works loses its work.
  void changeRow(String id, {ChatState? state, String? line, Work? work, bool? isUnread, bool? isPinned, double? talked, bool? isSilent, FailKind? failure}) =>
      change(() {
        rows = [
          for (final r in rows)
            r.id != id
                ? r
                : ChatRow(
                    body: r.body,
                    soul: r.soul,
                    name: r.name,
                    place: r.place,
                    state: state ?? r.state,
                    line: line ?? r.line,
                    lineAuthor: r.lineAuthor,
                    work: work ?? ((state ?? r.state) == ChatState.working ? r.work : null),
                    isUnread: isUnread ?? r.isUnread,
                    isPinned: isPinned ?? r.isPinned,
                    talked: talked ?? r.talked,
                    at: r.at,
                    isSilent: isSilent ?? r.isSilent,
                    failure: failure ?? r.failure,
                  ),
        ];
      });

  Future<void> _ask(String name, String rest) async {
    calls.add('$name $rest'.trim());
    if (wait case final w?) await w.future;
    if (troubles.remove(name) case final trouble?) throw trouble;
  }

  /// Side jobs are left out unless [jobs], but for the open one and those that wait.
  @override
  Listing listing({String? host, String words = '', bool jobs = false}) {
    final here = rows.where((r) => host == null || r.body.host == host).toList();
    final asked = words.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    if (asked.isNotEmpty) {
      return Listing(
        found: [
          for (final r in here)
            if (asked.every('${r.name} ${r.place} ${r.line}'.toLowerCase().contains)) r,
        ],
      );
    }
    bool isShown(ChatRow r) => jobs || r.body.worktree == null || r.id == open;
    final recent = here.where((r) => r.state != ChatState.needsYou && isShown(r) && (r.talked > 0 || r.isPinned || r.id == open)).toList()
      ..sort((a, b) => a.isPinned != b.isPinned ? (a.isPinned ? -1 : 1) : b.talked.compareTo(a.talked));
    final souls = {for (final r in here) r.soul.id: r.soul}.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    return Listing(
      needs: here.where((r) => r.state == ChatState.needsYou).toList(),
      recent: recent,
      all: [
        for (final s in souls) SoulRow(look: s, chats: here.where((r) => r.soul.id == s.id && isShown(r)).toList()),
      ].where((s) => s.chats.isNotEmpty).toList(),
    );
  }

  @override
  ChatRow? row(String id) => rows.where((r) => r.id == id).firstOrNull;

  @override
  String? get open => _open;
  @override
  set open(String? id) {
    if (id == _open) return;
    calls.add('open $id');
    change(() => _open = id);
  }

  @override
  FakeConversation conversation(String id) => _talks[id] ??= _talk(this, id);

  /// "wide.png" and "tall.png" are there; any other one cannot be had.
  @override
  Future<Uint8List> picture(String src) async {
    await _ask('picture', src);
    return switch (src) {
      'wide.png' => pngWide,
      'tall.png' => pngTall,
      _ => throw const DoorTrouble(TroubleKind.refused, status: 404, message: 'no such picture'),
    };
  }

  @override
  Future<void> pin(String id, bool on) async {
    await _ask('pin', '$id $on');
    changeRow(id, isPinned: on);
  }

  @override
  Future<void> wake(String id) async {
    await _ask('wake', id);
    changeRow(id, state: ChatState.awake);
  }

  @override
  Future<void> sleep(String id, {bool anyway = false}) async {
    await _ask('sleep', anyway ? '$id anyway' : id);
    if (row(id)?.state == ChatState.working && !anyway) throw const DoorTrouble(TroubleKind.refused, status: 409, message: 'it stirs: works');
    changeRow(id, state: ChatState.asleep);
  }

  @override
  void rest() => calls.add('rest');
  @override
  void comeBack() => calls.add('comeBack');
  @override
  Future<void> refresh() => _ask('refresh', '');

  @override
  void dispose() {
    isDisposed = true;
    for (final c in _talks.values) {
      c.dispose();
    }
    super.dispose();
  }
}

class FakeConversation extends ChangeNotifier implements Conversation {
  FakeConversation(this.store, this.id, {this.bubbles = const [], this.work, this.ask, this.newFrom, this.hasOlder = false});
  final FakeStore store;
  @override
  final String id;

  /// All of these may be set inside [change].
  @override
  List<Bubble> bubbles;
  @override
  Work? work;
  @override
  AskCard? ask;
  @override
  String? newFrom;
  @override
  bool hasOlder, isLoading = false;
  @override
  String? problem;
  @override
  List<Draft> files = [];

  /// what [loadOlder] brings
  List<Bubble> older = const [];

  /// How a message that is sent stands there afterwards.
  Delivery sendsAs = Delivery.sent;
  final List<AskAnswer> answers = [];
  String _draft = '';
  int _made = 0;

  void change(VoidCallback what) {
    what();
    notifyListeners();
  }

  /// false: it went wrong, and [problem] says so
  Future<bool> _ask(String name, [String rest = '']) async {
    try {
      await store._ask(name, '$id $rest'.trim());
      return true;
    } on DoorTrouble catch (e) {
      change(() => problem = e.message.isEmpty ? e.kind.name : e.message);
      return false;
    }
  }

  @override
  void clearProblem() => change(() => problem = null);

  @override
  Future<void> loadOlder() async {
    if (!await _ask('loadOlder')) return;
    change(() {
      bubbles = [...older, ...bubbles];
      older = const [];
      hasOlder = false;
    });
  }

  @override
  Future<void> answer(AskCard card, AskAnswer a) async {
    answers.add(a);
    final words = switch (a) {
      Allow(:final always) => always ? 'Allow(always)' : 'Allow',
      Deny(:final reason) => reason == null ? 'Deny' : 'Deny($reason)',
      Choose(:final option, :final text) => text == null ? 'Choose($option)' : 'Choose($option, $text)',
      ChooseSeveral(:final options, :final text) => text == null ? 'ChooseSeveral($options)' : 'ChooseSeveral($options, $text)',
      CancelAsk() => 'CancelAsk',
    };
    if (!await _ask('answer', words)) return;
    change(() => ask = null);
    store.changeRow(id, state: ChatState.awake);
  }

  @override
  String get draft => _draft;
  @override
  set draft(String words) {
    if (words != _draft) change(() => _draft = words);
  }

  @override
  void addFile(String name, Uint8List bytes, {required bool isPicture}) {
    store.calls.add('addFile $id $name');
    change(() => files = [...files, Draft(id: 'file-${_made++}', name: name, bytes: bytes, isPicture: isPicture)]);
  }

  @override
  void addPath(String name, String path, int size, {required bool isPicture, bool isCopy = false}) {
    store.calls.add('addPath $id $name $size${isCopy ? ' copy' : ''}');
    change(() => files = [...files, Draft.at(path, id: 'file-${_made++}', name: name, size: size, isPicture: isPicture, isCopy: isCopy)]);
  }

  @override
  bool sendsWhenUp = false;

  @override
  void removeFile(String file) {
    store.calls.add('removeFile $id $file');
    change(() => files = files.where((f) => f.id != file).toList());
  }

  @override
  String? say(String words) {
    final id = 'sent-${_made++}';
    change(() => bubbles = [...bubbles, Bubble(id: id, author: Author.me, text: words, at: store.now, delivery: Delivery.sending)]);
    unawaited(() async {
      _deliver(id, await _ask('send', words) ? sendsAs : Delivery.notSent);
    }());
    return id;
  }

  @override
  Future<void> send() async {
    if (!files.every((f) => f.isReady)) return change(() => sendsWhenUp = true);
    final sent = 'sent-${_made++}', words = _draft;
    final bubble = Bubble(
      id: sent,
      author: Author.me,
      text: words,
      at: store.now,
      files: [for (final f in files) Attached(name: f.name, bytes: f.bytes, isPicture: f.isPicture)],
      delivery: Delivery.sending,
    );
    change(() {
      bubbles = [...bubbles, bubble];
      _draft = '';
      files = [];
    });
    _deliver(sent, await _ask('send', words) ? sendsAs : Delivery.notSent);
  }

  @override
  Future<void> sendAgain(String bubble) async {
    _deliver(bubble, Delivery.sending);
    _deliver(bubble, await _ask('sendAgain', bubble) ? sendsAs : Delivery.notSent);
  }

  void _deliver(String bubble, Delivery how) => change(() {
    bubbles = [for (final b in bubbles) b.id != bubble ? b : Bubble(id: b.id, author: b.author, text: b.text, at: b.at, files: b.files, delivery: how)];
  });

  @override
  void drop(String bubble) {
    store.calls.add('drop $id $bubble');
    change(() => bubbles = bubbles.where((b) => b.id != bubble).toList());
  }

  @override
  Future<void> interrupt() async {
    if (!await _ask('interrupt')) return;
    change(() => work = null);
    store.changeRow(id, state: ChatState.awake);
  }
}

// ── what is there at the start ──

double _ms(DateTime d) => d.millisecondsSinceEpoch.toDouble();

List<ChatRow> _rows(DateTime now) {
  ChatRow row(
    String id,
    SoulLook soul,
    String host,
    ChatState state,
    String line, {
    String user = 'kim',
    String? job,
    Author author = Author.oracle,
    Work? work,
    bool isUnread = false,
    bool isPinned = false,
    bool isSilent = false,
    int? talked,
    int said = 5,
  }) => ChatRow(
    body: Body(
      id: id,
      session: 'session-$id',
      target: host == 'studio' ? '' : '$user@$host',
      user: user,
      host: host,
      hsession: 'main',
      pane: state == ChatState.asleep ? '' : 'w1:$id',
      title: soul.name,
      agent: 'claude',
      status: switch (state) {
        ChatState.needsYou => 'blocked',
        ChatState.working => 'working',
        ChatState.asleep => 'asleep',
        _ => 'idle',
      },
      cwd: '/srv/code/github.com/${soul.id}${job == null ? '' : '/wt/$job'}',
    ),
    soul: soul,
    name: soul.name,
    place: [user == 'kim' ? host : '$host $user', ?job].join(' · '),
    state: state,
    line: line,
    lineAuthor: author,
    work: work,
    isUnread: isUnread,
    isPinned: isPinned,
    isSilent: isSilent,
    talked: talked == null ? 0 : _ms(now.subtract(Duration(minutes: talked))),
    at: _ms(now.subtract(Duration(minutes: said))),
  );
  return [
    row(Who.menu, solis, 'studio', ChatState.needsYou, 'Which colour should the door have?', talked: 12, said: 2),
    row(Who.approval, homekeeper, 'attic', ChatState.needsYou, 'Bash: rm -r build', user: 'ada', talked: 30, said: 1),
    row(Who.working, river, 'studio', ChatState.working, 'flutter test', work: _work(now), talked: 3, said: 1),
    row(Who.failed, nightWatch, 'attic', ChatState.failed, 'The usage limit is reached', talked: 95, said: 90),
    row(Who.unread, solis, 'attic', ChatState.awake, 'เสร็จแล้วครับ ตารางกับรูปอยู่ในแชทนี้ ลองดูได้เลย', isUnread: true, isPinned: true, talked: 60, said: 20),
    row(Who.asleep, river, 'attic', ChatState.asleep, 'good night', author: Author.me, talked: 3000, said: 3000),
    row(
      Who.silent,
      nightWatch,
      'garden',
      ChatState.working,
      'Reading the logs of last night',
      work: const Work(kind: DoingKind.think),
      isSilent: true,
      talked: 400,
      said: 300,
    ),
    row(Who.job, solis, 'studio', ChatState.awake, 'The login page is ready to look at', job: 'fix-login', said: 200),
    row(Who.empty, homekeeper, 'studio', ChatState.awake, ''),
  ];
}

Work _work(DateTime now) => Work(kind: DoingKind.tool, tool: 'Bash', detail: 'flutter test', since: _ms(now.subtract(const Duration(seconds: 75))));

FakeConversation _talk(FakeStore s, String id) {
  DateTime ago(int minutes) => s.now.subtract(Duration(minutes: minutes));
  final ask = Bubble(id: '$id-1', author: Author.me, text: 'How far are you?', at: ago(12));
  return switch (id) {
    Who.menu => FakeConversation(
      s,
      id,
      bubbles: [ask],
      ask: menuAsk(at: ago(2)),
    ),
    Who.approval => FakeConversation(
      s,
      id,
      bubbles: [ask],
      ask: approvalAsk(at: ago(1), until: s.now.add(const Duration(minutes: 9))),
    ),
    Who.working => FakeConversation(s, id, work: _work(s.now), bubbles: [ask, _steps(id, ago(1))]),
    Who.failed => FakeConversation(
      s,
      id,
      bubbles: [
        ask,
        Bubble(id: '$id-2', author: Author.oracle, at: ago(90), failure: const Failure(FailKind.limit, 'You have reached the limit. It resets at 21:00.')),
      ],
    ),
    Who.unread => _long(s, id, ago),
    Who.silent => FakeConversation(
      s,
      id,
      work: const Work(kind: DoingKind.think),
      bubbles: [ask],
    ),
    Who.asleep || Who.job => FakeConversation(
      s,
      id,
      bubbles: [
        ask,
        Bubble(id: '$id-2', author: Author.oracle, text: 'It is done.', at: ago(11)),
      ],
    ),
    _ => FakeConversation(s, id),
  };
}

/// [isSeveral]: with boxes to tick
AskCard menuAsk({String chat = Who.menu, bool isSeveral = false, DateTime? at}) {
  final options = [
    MenuOption(n: 1, label: 'Green', sub: 'like the garden gate', on: isSeveral ? true : null),
    MenuOption(n: 2, label: 'Blue', on: isSeveral ? false : null),
    const MenuOption(n: 3, label: 'Type something', isText: true),
  ];
  const question = 'Which colour should the door have?';
  return AskCard(
    id: 'menu-$chat',
    kind: AskKind.menu,
    chat: chat,
    question: question,
    options: options,
    at: at,
    menu: Menu(question: const [question], options: options, raw: const {}),
  );
}

AskCard approvalAsk({String chat = Who.approval, DateTime? at, DateTime? until}) => AskCard(
  id: 'approval-$chat',
  kind: AskKind.approval,
  chat: chat,
  tool: 'Bash',
  detail: 'rm -r build\n# all that was built goes, the code stays',
  at: at,
  until: until,
  approval: Approval(id: 'approval-$chat', tool: 'Bash', at: at == null ? 0 : _ms(at), input: const {'command': 'rm -r build'}),
);

const _plan = [Todo('Read the old pages', TodoState.done), Todo('Write the new list', TodoState.doing), Todo('ลองบนเครื่องจริง', TodoState.todo)];

Bubble _steps(String id, DateTime at) => Bubble(
  id: '$id-work',
  author: Author.oracle,
  at: at,
  plan: _plan,
  steps: const [
    Step(id: 'think', kind: StepKind.think, text: 'The list has to be quick. I look at how it is drawn now.'),
    Step(id: 'read', kind: StepKind.tool, tool: 'Read', title: 'lib/list.dart', input: 'lib/list.dart', output: 'class RiverList {}'),
    Step(id: 'say', kind: StepKind.say, text: 'I found it. Now the tests.'),
    Step(id: 'edit', kind: StepKind.tool, tool: 'Edit', title: 'lib/list.dart', state: StepState.failed, output: 'The text was not found.'),
    Step(id: 'ask', kind: StepKind.tool, tool: 'Bash', title: 'rm -r build', state: StepState.denied),
    Step(id: 'shot', kind: StepKind.tool, tool: 'mcp__camera__shot', title: 'garden gate', pictures: ['tall.png']),
    Step(id: 'test', kind: StepKind.tool, tool: 'Bash', title: 'flutter test', input: 'flutter test', state: StepState.running),
  ],
);

/// A talk with everything in it that a message can have.
FakeConversation _long(FakeStore s, String id, DateTime Function(int) ago) => FakeConversation(
  s,
  id,
  hasOlder: true,
  newFrom: '$id-table',
  bubbles: [
    Bubble(
      id: '$id-ask',
      author: Author.me,
      text: 'ช่วยดูรูปนี้หน่อย แล้วทำตารางว่าแต่ละเครื่องใช้เวลาเท่าไหร่',
      at: ago(60),
      files: [
        const Attached(name: 'wide.png', src: 'wide.png', isPicture: true),
        const Attached(name: 'notes.pdf'),
      ],
    ),
    Bubble(id: '$id-note', author: Author.note, text: 'The talk was made shorter', at: ago(50)),
    Bubble(id: '$id-agent', author: Author.me, name: 'River', text: 'I have put my numbers into the shared folder.', at: ago(40)),
    Bubble(
      id: '$id-thai',
      author: Author.oracle,
      text: _thai,
      at: ago(30),
      took: const Duration(minutes: 4, seconds: 12),
      plan: _plan,
      steps: _steps(id, s.now).steps.take(3).toList(),
    ),
    Bubble(
      id: '$id-table',
      author: Author.oracle,
      text: _table,
      at: ago(20),
      files: const [Attached(name: 'tall.png', src: 'tall.png', isPicture: true)],
    ),
    Bubble(id: '$id-lost', author: Author.me, text: 'Thank you! And what about the garden?', at: ago(1), delivery: Delivery.notSent),
  ],
)..older = [Bubble(id: '$id-old', author: Author.me, text: 'Good morning', at: ago(2000))];

const _thai =
    '## ผลที่ได้\n\n'
    'ดูครบทั้งสามเครื่องแล้ว เครื่องที่ช้าที่สุดคือ **attic** เพราะต้องอ่านไฟล์เก่าทั้งหมดก่อนเริ่มงาน ส่วน studio เร็วขึ้นจากเมื่อวานเกือบเท่าตัว '
    'ที่น้ำหนักไฟล์ลดลงก็เพราะเก็บรูปแบบใหม่ ผู้ที่เปิดดูบนมือถือจะรู้สึกได้ทันที\n\n'
    '- ไม่มีไฟล์ไหนหาย\n- ทดสอบซ้ำสองรอบแล้ว ได้ผลเท่าเดิม\n- garden ไม่ตอบ จึงยังไม่มีตัวเลข';

const _table =
    'Here is the table. The times are from *this morning*, and the last one is a guess.\n\n'
    '| Computer | Before | Now |\n| --- | ---: | ---: |\n| studio | 41 s | 22 s |\n| attic | 97 s | 80 s |\n| garden | 60 s | ? |\n\n'
    'It is measured with this, and you can run it yourself:\n\n'
    '```dart\nfinal watch = Stopwatch()..start();\nawait readEverything(from: "/srv/garden/a/rather/long/path/that/does/not/fit/on/a/phone");\nprint(watch.elapsed);\n```\n\n'
    'See `lib/list.dart` or [the notes](https://example.com/notes) for more.';
