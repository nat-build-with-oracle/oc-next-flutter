import 'dart:async';

import 'package:flutter/foundation.dart';

import '../door/trouble.dart';
import '../door/wire.dart';
import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';

/// A few made-up oracles on made-up computers, for whoever wants to look around and has no Mac yet. All of it lives in this memory:
/// nothing is read from anywhere, nothing goes out, nothing is kept.
class DemoStore extends ChangeNotifier implements Store {
  DemoStore({DateTime? now}) : now = now ?? DateTime.now() {
    _rows = _people(this.now);
  }

  final DateTime now;
  late List<ChatRow> _rows;
  final Map<String, DemoConversation> _talks = {};
  final Set<Timer> _timers = {};
  String? _open;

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
    final souls = {for (final r in here) r.soul.id: r.soul}.values.toList()..sort((a, b) => a.name.compareTo(b.name));
    return Listing(
      needs: here.where((r) => r.state == ChatState.needsYou).toList(),
      recent: here.where((r) => r.state != ChatState.needsYou && (r.talked > 0 || r.isPinned || r.id == _open)).toList()
        ..sort((a, b) => a.isPinned != b.isPinned ? (a.isPinned ? -1 : 1) : b.talked.compareTo(a.talked)),
      all: [for (final s in souls) SoulRow(look: s, chats: here.where((r) => r.soul.id == s.id).toList())],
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

  void _set(String id, {ChatState? state, String? line, Author? lineAuthor, bool? isUnread, bool? isPinned, double? talked}) {
    _rows = [
      for (final r in _rows)
        r.id != id
            ? r
            : ChatRow(
                body: r.body,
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
                at: line == null ? r.at : _ms(DateTime.now()),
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

  static const _notHere = DoorTrouble(TroubleKind.refused, status: 404, message: 'not here');

  /// The screens take it as they take an older Mac: what needs more is not offered, or says so.
  @override
  Object? told(String page) => null;
  @override
  Future<Object?> ask(String path, {Map<String, String> query = const {}, Object? body, int wait = 30}) async => throw _notHere;
  @override
  Future<Uint8List> bytes(String path, {Map<String, String> query = const {}, Uint8List? body, int wait = 60}) async => throw _notHere;
  @override
  Future<Uint8List> picture(String src) async => throw _notHere;

  @override
  Future<void> pin(String id, bool on) async => _set(id, isPinned: on);
  @override
  Future<void> wake(String id) async => _set(id, state: ChatState.awake);
  @override
  Future<void> sleep(String id, {bool anyway = false}) async {
    if (row(id)?.state == ChatState.working && !anyway) throw const DoorTrouble(TroubleKind.refused, status: 409, message: 'it stirs: works');
    conversation(id)._stop();
    _set(id, state: ChatState.asleep);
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
      _change(() => problem = L('ไฟล์ใหญ่ส่งได้เมื่อต่อกับ Mac แล้ว', 'A large file needs a real Mac'));

  @override
  void removeFile(String file) => _change(() => files = files.where((f) => f.id != file).toList());

  @override
  String? say(String words) => _mine(words, const []);

  @override
  Future<void> send() async {
    final words = _draft.trim(), own = files;
    if (words.isEmpty && own.isEmpty) return;
    _draft = '';
    files = [];
    _mine(words, [for (final f in own) Attached(name: f.name, bytes: f.bytes, isPicture: f.isPicture)]);
  }

  String _mine(String words, List<Attached> own) {
    final it = 'sent-${_made++}', now = DateTime.now();
    _change(() => bubbles = [...bubbles, Bubble(id: it, author: Author.me, text: words, at: now, files: own)]);
    _store._set(id, line: words.isEmpty ? own.first.name : words, lineAuthor: Author.me, talked: _ms(now));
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

const _solis = SoulLook(id: 'demo-co/solis-oracle', name: 'Solis', color: 0xFFC9A227, letters: 'So');
const _river = SoulLook(id: 'demo-co/river-oracle', name: 'River', color: 0xFF2F7F8E, letters: 'Ri');
const _home = SoulLook(id: 'demo-co/homekeeper-oracle', name: 'Homekeeper', color: 0xFF8A4F9D, letters: 'Ho');
const _night = SoulLook(id: 'demo-co/night-watch-oracle', name: 'Night Watch', color: 0xFFC2577A, letters: 'NW', emoji: '🦉');

double _ms(DateTime d) => d.millisecondsSinceEpoch.toDouble();

String get _which => L('ประตูสวนควรเป็นสีอะไรดีครับ?', 'Which colour should the garden gate have?');

List<ChatRow> _people(DateTime now) {
  double ago(int minutes) => _ms(now.subtract(Duration(minutes: minutes)));
  ChatRow row(String id, SoulLook soul, String host, ChatState state, String line, int said, {Work? work, bool isUnread = false, bool isPinned = false}) =>
      ChatRow(
        body: Body(
          id: id,
          session: 'demo-$id',
          target: host == 'studio' ? '' : 'kim@$host',
          user: 'kim',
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
          cwd: '/srv/code/${soul.id}',
        ),
        soul: soul,
        name: soul.name,
        place: host,
        state: state,
        line: line,
        work: work,
        isUnread: isUnread,
        isPinned: isPinned,
        talked: ago(said + 2),
        at: ago(said),
      );
  return [
    row(_menu, _solis, 'studio', ChatState.needsYou, _which, 2),
    row(_approval, _home, 'attic', ChatState.needsYou, 'Bash: rm -r build', 1),
    row(
      _works,
      _river,
      'studio',
      ChatState.working,
      L('กำลังทดสอบ', 'Running the tests'),
      3,
      work: Work(kind: DoingKind.tool, tool: 'Bash', detail: 'flutter test', since: ago(1)),
    ),
    row(_done, _solis, 'attic', ChatState.awake, L('เสร็จแล้วครับ ตารางอยู่ในแชทนี้', 'Done. The table is in this chat'), 20, isUnread: true, isPinned: true),
    row(_sleeps, _night, 'attic', ChatState.asleep, L('ราตรีสวัสดิ์ครับ', 'Good night'), 600),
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
          approval: Approval(id: 'approval', tool: 'Bash', at: _ms(ago(1)), input: const {'command': 'rm -r build'}),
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
    default:
      return DemoConversation._(
        s,
        id,
        bubbles: [me(L('วันนี้พอแค่นี้ ขอบคุณนะ', 'That is all for today, thank you'), 602), it(L('ราตรีสวัสดิ์ครับ', 'Good night'), 600)],
      );
  }
}
