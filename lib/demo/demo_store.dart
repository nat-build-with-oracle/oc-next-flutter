import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../door/door.dart';
import '../door/trouble.dart';
import '../door/wire.dart';
import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';
import 'demo_mac.dart';

/// A few made-up oracles on made-up computers, for whoever wants to look around and has no Mac yet. All of it lives in this memory:
/// nothing is read from anywhere, nothing goes out, nothing is kept.
class DemoStore extends ChangeNotifier implements Store {
  DemoStore({DateTime? now}) : now = now ?? DateTime.now() {
    _rows = _people(this.now);
  }

  final DateTime now;
  late List<ChatRow> _rows;
  late final DemoMac _mac = DemoMac(this);
  final Map<String, DemoConversation> _talks = {};
  final Set<Timer> _timers = {};
  String? _open;

  @override
  final ServerKind kind = ServerKind.one;
  @override
  final Link link = const Link(LinkState.online);
  @override
  final Hello mac = const Hello(app: 'Oracle One', machine: 'studio');
  @override
  final bool isListed = true;

  @override
  List<HostInfo> get hosts => [
    for (final (h, kind) in const [('attic', 'mini'), ('studio', 'studio')])
      HostInfo(
        host: h,
        kind: kind,
        needsYou: _rows.any((r) => r.body.host == h && r.state == ChatState.needsYou),
        working: _rows.where((r) => r.body.host == h && r.state == ChatState.working).length,
        chats: _rows.where((r) => r.body.host == h).length,
      ),
  ];

  @override
  Listing listing({String? host, String words = '', bool jobs = false}) {
    final here = _rows.where((r) => host == null || r.body.host == host).toList();
    final asked = words.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    if (asked.isNotEmpty) {
      return Listing(found: here.where((r) => asked.every('${r.name} ${r.place} ${r.line}'.toLowerCase().contains)).toList());
    }
    bool isShown(ChatRow r) => jobs || r.body.worktree == null || r.id == _open;
    final souls = {for (final r in here) r.soul.id: r.soul}.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    return Listing(
      needs: here.where((r) => r.state == ChatState.needsYou).toList(),
      recent: here.where((r) => r.state != ChatState.needsYou && isShown(r) && (r.talked > 0 || r.isPinned || r.id == _open)).toList()
        ..sort((a, b) => a.isPinned != b.isPinned ? (a.isPinned ? -1 : 1) : b.talked.compareTo(a.talked)),
      all: [
        for (final s in souls) SoulRow(look: s, chats: here.where((r) => r.soul.id == s.id && isShown(r)).toList()),
      ].where((s) => s.chats.isNotEmpty).toList(),
    );
  }

  @override
  ChatRow? row(String id) => _rows.where((r) => r.id == id).firstOrNull;

  @override
  String? get open => _open;
  @override
  set open(String? id) {
    if (id == _open) return;
    _open = id;
    if (id != null) _set(id, isUnread: false);
    notifyListeners();
  }

  void _set(String id, {ChatState? state, String? line, Author? lineAuthor, bool? isUnread, bool? isPinned, double? talked, Body? body}) {
    _rows = [
      for (final r in _rows)
        r.id != id
            ? r
            : ChatRow(
                body: body ?? r.body,
                soul: r.soul,
                name: r.name,
                place: r.place,
                state: state ?? r.state,
                line: line ?? r.line,
                lineAuthor: lineAuthor ?? r.lineAuthor,
                work: (state ?? r.state) == ChatState.working ? r.work ?? const Work(kind: DoingKind.write) : null,
                isUnread: isUnread ?? r.isUnread,
                isPinned: isPinned ?? r.isPinned,
                talked: talked ?? r.talked,
                at: line == null ? r.at : demoMs(DateTime.now()),
              ),
    ];
    notifyListeners();
  }

  void _after(Duration wait, VoidCallback what) {
    late final Timer t;
    t = Timer(wait, () {
      _timers.remove(t);
      what();
    });
    _timers.add(t);
  }

  @override
  DemoConversation conversation(String id) => _talks[id] ??= _talk(this, id);

  // ── what its Mac does with them ──

  void news() => notifyListeners();

  void add(String id, SoulLook soul, String target, String pane, String? job) {
    final now = DateTime.now();
    _rows = [..._rows, _row(id, soul, target.isEmpty ? 'studio' : target.split('@').last, pane, ChatState.awake, '', now, talked: now, job: job)];
    notifyListeners();
  }

  void remove(String id) {
    _rows = _rows.where((r) => r.id != id).toList();
    if (_open == id) _open = null;
    notifyListeners();
  }

  /// [pane]: '' for one that sleeps
  void seat(String id, String pane, String? room) {
    final r = row(id)!;
    _set(
      id,
      body: _body(id, r.soul, r.body.host, pane, r.state, job: r.body.worktree, room: room),
    );
  }

  @override
  Object? told(String page) => switch (page) {
    'missions' => _mac.missions,
    'canvases' => _mac.canvases,
    _ => null,
  };
  @override
  Future<Object?> ask(String path, {Map<String, String> query = const {}, Object? body, int wait = 30}) => _mac.ask(path, query, body);
  @override
  Future<Uint8List> bytes(String path, {Map<String, String> query = const {}, Uint8List? body, int wait = 60}) => _mac.bytes(path, query, body);
  @override
  Future<Uint8List> picture(String src) async => throw const DoorTrouble(TroubleKind.refused, status: 404, message: 'no such picture');

  @override
  Future<void> pin(String id, bool on) async => _set(id, isPinned: on);
  @override
  Future<void> wake(String id) async {
    _set(id, state: ChatState.awake);
    // (in a place of its own)
    seat(id, 'w${_woken++}:p1', null);
  }

  int _woken = 50;
  @override
  Future<void> sleep(String id, {bool anyway = false}) async {
    if (row(id)?.state == ChatState.working && !anyway) throw const DoorTrouble(TroubleKind.refused, status: 409, message: 'it stirs: works');
    conversation(id)._stop();
    _set(id, state: ChatState.asleep);
    seat(id, '', null);
  }

  @override
  void rest() {}
  @override
  void comeBack() {}
  @override
  Future<void> refresh() async {}

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    for (final c in _talks.values) {
      c.dispose();
    }
    super.dispose();
  }
}

class DemoConversation extends ChangeNotifier implements Conversation {
  DemoConversation._(this._store, this.id, {this.bubbles = const [], this.work, this.ask});
  final DemoStore _store;
  @override
  final String id;
  @override
  List<Bubble> bubbles;
  @override
  Work? work;
  @override
  AskCard? ask;
  @override
  final bool isLoading = false, hasOlder = false, sendsWhenUp = false;
  @override
  final String? newFrom = null;
  @override
  String? problem;
  @override
  List<Draft> files = [];
  String _draft = '';

  /// which answer is on its way: a later one, or Stop, takes its place
  int _made = 0, _turn = 0;

  void _change(VoidCallback what) {
    what();
    notifyListeners();
  }

  @override
  void clearProblem() => _change(() => problem = null);
  @override
  Future<void> loadOlder() async {}

  @override
  String get draft => _draft;
  @override
  set draft(String words) {
    if (words != _draft) _change(() => _draft = words);
  }

  @override
  void addFile(String name, Uint8List bytes, {required bool isPicture}) =>
      _change(() => files = [...files, Draft(id: 'file-${_made++}', name: name, bytes: bytes, isPicture: isPicture)]);

  @override
  void addPath(String name, String path, int size, {required bool isPicture, bool isCopy = false}) =>
      _change(() => files = [...files, Draft.at(path, id: 'file-${_made++}', name: name, size: size, isPicture: isPicture, isCopy: isCopy, sent: name)]);

  /// What the picker of a phone made for this app alone goes again.
  static void _clean(Draft f) {
    if (f.isCopy && f.path != null) File(f.path!).delete().ignore();
  }

  @override
  void removeFile(String file) {
    files.where((f) => f.id == file).forEach(_clean);
    _change(() => files = files.where((f) => f.id != file).toList());
  }

  @override
  String? say(String words) => _mine(words, const []);

  @override
  Future<void> send() async {
    final words = _draft.trim(), own = files;
    if (words.isEmpty && own.isEmpty) return;
    _draft = '';
    files = [];
    own.forEach(_clean);
    _mine(words, [for (final f in own) Attached(name: f.name, bytes: f.bytes, isPicture: f.isPicture)]);
  }

  String _mine(String words, List<Attached> own) {
    final it = 'sent-${_made++}', now = DateTime.now();
    _change(() => bubbles = [...bubbles, Bubble(id: it, author: Author.me, text: words, at: now, files: own)]);
    _store._mac.hears(_store.row(id)!.soul.id, words);
    _store._set(id, line: words.isEmpty ? own.first.name : words, lineAuthor: Author.me, talked: demoMs(now));
    _answers(
      L(
        'ได้รับข้อความแล้วครับ นี่คือ **ตัวอย่าง** ผมเป็น oracle สมมติ คำตอบนี้เขียนไว้ล่วงหน้า และไม่มีอะไรถูกส่งออกจากเครื่องนี้\n\n'
            'เมื่อต่อกับ Mac ของคุณ oracle ตัวจริงจะตอบตรงนี้',
        'I have your message. This is an **example**: I am a made-up oracle, this answer was written beforehand, and nothing left this device.\n\n'
            'Once you connect your Mac, your real oracle answers here.',
      ),
    );
    return it;
  }

  void _answers(String words) {
    final turn = ++_turn;
    _change(() => work = const Work(kind: DoingKind.write));
    _store._set(id, state: ChatState.working);
    _store._after(const Duration(milliseconds: 1600), () {
      if (turn != _turn) return;
      _change(() {
        work = null;
        bubbles = [...bubbles, Bubble(id: 'said-${_made++}', author: Author.oracle, text: words, at: DateTime.now())];
      });
      _store._set(id, state: ChatState.awake, line: words.split('\n').first.replaceAll('**', ''), lineAuthor: Author.oracle, isUnread: _store.open != id);
    });
  }

  @override
  Future<void> answer(AskCard card, AskAnswer a) async {
    if (ask?.id != card.id) return;
    _change(() => ask = null);
    _answers(switch (a) {
      Allow() => L(
        'ขอบคุณครับ ทำเสร็จแล้ว โฟลเดอร์ build หายไป ตัวโค้ดยังอยู่ครบ (ตัวอย่าง: ไม่มีไฟล์จริงถูกลบ)',
        'Thank you, done. The folder build is gone, the code is all there. (An example: no real file was touched.)',
      ),
      Deny() || CancelAsk() => L('ได้ครับ ผมจะไม่ทำ', 'All right, I leave it.'),
      Choose(:final option, :final text) => L('ได้เลย เอา **${text ?? _label(card, option)}** ครับ', 'Good, **${text ?? _label(card, option)}** it is.'),
      ChooseSeveral(:final options, :final text) => L('ได้เลยครับ: ', 'Good: ') + [for (final o in options) _label(card, o), ?text].join(', '),
    });
  }

  static String _label(AskCard card, int n) => card.options.where((o) => o.n == n).firstOrNull?.label ?? '$n';

  @override
  Future<void> sendAgain(String bubble) async {}
  @override
  void drop(String bubble) => _change(() => bubbles = bubbles.where((b) => b.id != bubble).toList());

  void _stop() {
    _turn++;
    _change(() => work = null);
  }

  @override
  Future<void> interrupt() async {
    _stop();
    _store._set(id, state: ChatState.awake);
  }
}

// ── who is there ──

const _menu = 'solis-studio', _approval = 'homekeeper-attic', _works = 'river-studio', _done = 'solis-attic', _sleeps = 'night-watch-attic';

String get _which => L('ประตูสวนควรเป็นสีอะไรดีครับ?', 'Which colour should the garden gate have?');

Body _body(String id, SoulLook soul, String host, String pane, ChatState state, {String? job, String? room}) => Body(
  id: id,
  session: 'demo-$id',
  target: host == 'studio' ? '' : 'kim@$host',
  user: 'kim',
  host: host,
  hsession: 'main',
  pane: pane,
  title: soul.name,
  agent: 'claude',
  room: room,
  status: switch (state) {
    ChatState.needsYou => 'blocked',
    ChatState.working => 'working',
    ChatState.asleep => 'asleep',
    _ => 'idle',
  },
  cwd: '/srv/code/${soul.id}${job == null ? '' : '/wt/$job'}',
);

ChatRow _row(
  String id,
  SoulLook soul,
  String host,
  String pane,
  ChatState state,
  String line,
  DateTime at, {
  required DateTime talked,
  Work? work,
  String? job,
  String? room,
  bool isUnread = false,
  bool isPinned = false,
}) => ChatRow(
  body: _body(id, soul, host, pane, state, job: job, room: room),
  soul: soul,
  name: soul.name,
  place: [host, ?job].join(' · '),
  state: state,
  line: line,
  work: work,
  isUnread: isUnread,
  isPinned: isPinned,
  talked: demoMs(talked),
  at: demoMs(at),
);

List<ChatRow> _people(DateTime now) {
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
  ChatRow row(String id, SoulLook soul, String host, String pane, ChatState state, String line, int said, {Work? work, String? room, bool isNew = false}) =>
      _row(id, soul, host, pane, state, line, ago(said), talked: ago(said + 2), work: work, room: room, isUnread: isNew, isPinned: isNew);
  final [solis, river, home, night] = demoSouls;
  final garden = L('ห้องสวน', 'Garden');
  return [
    row(_menu, solis, 'studio', 'w2:p1', ChatState.needsYou, _which, 2, room: garden),
    row(_approval, home, 'attic', 'w1:p1', ChatState.needsYou, 'Bash: rm -r build', 1),
    row(
      _works,
      river,
      'studio',
      'w2:p2',
      ChatState.working,
      L('กำลังทดสอบ', 'Running the tests'),
      3,
      work: Work(kind: DoingKind.tool, tool: 'Bash', detail: 'flutter test', since: demoMs(ago(1))),
      room: garden,
    ),
    row(_done, solis, 'attic', 'w2:p1', ChatState.awake, L('เสร็จแล้วครับ ตารางอยู่ในแชทนี้', 'Done. The table is in this chat'), 20, isNew: true),
    row(_sleeps, night, 'attic', '', ChatState.asleep, L('ราตรีสวัสดิ์ครับ', 'Good night'), 600),
  ];
}

DemoConversation _talk(DemoStore s, String id) {
  DateTime ago(int minutes) => s.now.subtract(Duration(minutes: minutes));
  Bubble me(String words, int minutes) => Bubble(id: '$id-me-$minutes', author: Author.me, text: words, at: ago(minutes));
  Bubble it(String words, int minutes, {List<Step> steps = const [], List<Todo> plan = const [], Duration? took}) =>
      Bubble(id: '$id-it-$minutes', author: Author.oracle, text: words, at: ago(minutes), steps: steps, plan: plan, took: took);
  switch (id) {
    case _menu:
      final options = [
        MenuOption(n: 1, label: L('เขียว', 'Green'), sub: L('เหมือนต้นไม้รอบ ๆ', 'like the trees around it')),
        MenuOption(n: 2, label: L('ฟ้า', 'Blue'), sub: L('เห็นชัดจากถนน', 'easy to see from the road')),
        MenuOption(n: 3, label: L('พิมพ์เอง', 'Type something'), isText: true),
      ];
      return DemoConversation._(
        s,
        id,
        bubbles: [me(L('ช่วยวางแผนทาสีประตูสวนหน่อย', 'Please plan the painting of the garden gate'), 4)],
        ask: AskCard(
          id: 'menu',
          kind: AskKind.menu,
          chat: id,
          question: _which,
          options: options,
          at: ago(2),
          menu: Menu(question: [_which], options: options, raw: const {}),
        ),
      );
    case _approval:
      return DemoConversation._(
        s,
        id,
        bubbles: [me(L('เก็บกวาดโฟลเดอร์ให้หน่อย', 'Please tidy up the folder'), 3)],
        ask: AskCard(
          id: 'approval',
          kind: AskKind.approval,
          chat: id,
          tool: 'Bash',
          detail: 'rm -r build',
          at: ago(1),
          approval: Approval(id: 'approval', tool: 'Bash', at: demoMs(ago(1)), input: const {'command': 'rm -r build'}),
        ),
      );
    case _works:
      return DemoConversation._(
        s,
        id,
        work: s.row(id)?.work,
        bubbles: [
          me(L('ทำให้รายการเปิดเร็วขึ้นได้ไหม', 'Can you make the list open faster?'), 5),
          it(
            '',
            3,
            plan: [
              Todo(L('อ่านโค้ดเดิม', 'Read the old code'), TodoState.done),
              Todo(L('เขียนรายการใหม่', 'Write the new list'), TodoState.done),
              Todo(L('ทดสอบ', 'Run the tests'), TodoState.doing),
            ],
            steps: [
              const Step(id: 'read', kind: StepKind.tool, tool: 'Read', title: 'lib/list.dart', input: 'lib/list.dart', output: 'class RiverList {}'),
              Step(id: 'say', kind: StepKind.say, text: L('เจอแล้ว ต่อไปทดสอบ', 'I found it. Now the tests.')),
              const Step(id: 'test', kind: StepKind.tool, tool: 'Bash', title: 'flutter test', input: 'flutter test', state: StepState.running),
            ],
          ),
        ],
      );
    case _done:
      return DemoConversation._(
        s,
        id,
        bubbles: [
          me(L('แต่ละเครื่องใช้เวลาเท่าไหร่ ทำตารางให้หน่อย', 'How long does each computer take? Please make a table'), 24),
          it(
            L(
              'เสร็จแล้วครับ วัดเมื่อเช้านี้\n\n| เครื่อง | ก่อน | ตอนนี้ |\n| --- | ---: | ---: |\n| studio | 41 วิ | 22 วิ |\n| attic | 97 วิ | 80 วิ |\n\nเครื่องที่ช้าที่สุดคือ **attic** เพราะต้องอ่านไฟล์เก่าก่อน',
              'Done. Measured this morning:\n\n| Computer | Before | Now |\n| --- | ---: | ---: |\n| studio | 41 s | 22 s |\n| attic | 97 s | 80 s |\n\nThe slowest is **attic**: it reads all the old files first.',
            ),
            20,
            took: const Duration(minutes: 3, seconds: 40),
          ),
        ],
      );
    case _sleeps:
      return DemoConversation._(
        s,
        id,
        bubbles: [me(L('วันนี้พอแค่นี้ ขอบคุณนะ', 'That is all for today, thank you'), 602), it(L('ราตรีสวัสดิ์ครับ', 'Good night'), 600)],
      );
    default:
      return DemoConversation._(s, id);
  }
}
