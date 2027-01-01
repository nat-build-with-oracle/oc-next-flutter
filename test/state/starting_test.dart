import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/starting.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

const pane = {
  'account': {'target': ''},
  'session': 'main',
  'workspace': 'w9',
  'pane': 'w9:p1',
  'name': 'solis',
};
Object ready(String id) => {
  'ready': {
    '_0': {'id': id},
  },
};
const folder = Folder('/srv/code/github.com/demo-co/solis-oracle', 'Solis', 1);

void main() {
  setUp(() => lang = Lang.en);
  late FakeStore s;
  late Starting it;
  final bodies = <String, List<Object?>>{};

  /// the door, answering [all] one after the other for each path; the last one again and again
  void answers(Map<String, List<Object?>> all) {
    bodies.clear();
    for (final MapEntry(:key, :value) in all.entries) {
      var i = 0;
      s.answers[key] = (_, body) {
        (bodies[key] ??= []).add(body);
        final a = value[i < value.length - 1 ? i++ : i];
        return a is DoorTrouble ? throw a : a;
      };
    }
  }

  setUp(() {
    s = FakeStore();
    it = Starting(s, patience: const Duration(milliseconds: 50));
  });
  List<String> asked() => [
    for (final c in s.calls)
      if (c.startsWith('ask ')) c.substring(4),
  ];

  test('crews: who is awake and answers, one\'s own account and the largest first', () {
    expect([for (final c in crewsOf(s)) (c.user, c.host, c.rows.length)], [('kim', 'studio', 4), ('kim', 'attic', 2), ('ada', 'attic', 1)]);
  });

  test('folders: oracles used lately on top, others only when they are searched for', () {
    final all = Folder.read([
      {'path': '/x/github.com/demo-co/recipes', 'used': 9, 'name': 'Recipes'},
      {'path': '/x/github.com/demo-co/river-oracle', 'used': 0, 'name': 'River'},
      {'path': '/x/github.com/demo-co/solis-oracle', 'used': 5, 'name': 'Solis'},
      {'name': 'no path'},
      {'path': '/x/github.com/demo-co/attic', 'used': 'never'},
      7,
    ]);
    expect(findFolders(all, '').map((f) => f.name), ['Solis', 'River']);
    expect(findFolders(all, 'demo reci').map((f) => f.name), ['Recipes']);
    expect(all.map((f) => f.soul), contains('demo-co/solis-oracle'));
    expect(all.last.used, 0);
    expect(Folder.read('what?'), isEmpty);
  });

  test('a name for a branch', () {
    expect(slugOf('Fix the gate!'), 'fix-the-gate');
    expect(slugOf('แก้ประตู'), '');
    expect(slugOf('${'a' * 39} b'), 'a' * 39);
  });

  test('opened, it takes its first task along, once', () async {
    answers({
      '/one/open': [pane],
      '/one/settle': [ready(Who.empty)],
    });
    await it.open(crewsOf(s).first, folder, words: ' Look at the gate ');
    expect(bodies['/one/open'], [
      {'account': '', 'session': 'main', 'folder': folder.path},
    ]);
    expect(bodies['/one/settle'], [pane]);
    expect((it.step, it.chat, it.problem), (StartStep.there, Who.empty, null));
    expect(s.calls.where((c) => c.startsWith('send')), ['send ${Who.empty} Look at the gate']);
  });

  test('a folder is trusted only when the person says so', () async {
    answers({
      '/one/open': [pane],
      '/one/settle': [
        {'trust': <String, Object?>{}},
        ready(Who.empty),
      ],
      '/one/trust': [
        {'ok': true},
      ],
    });
    await it.open(crewsOf(s).first, folder);
    expect(it.step, StartStep.trust);
    expect(asked(), isNot(contains('/one/trust')));
    await it.trust();
    expect(bodies['/one/trust'], [pane]);
    expect(it.step, StartStep.there);
  });

  test('closed while it asks, the terminal goes again; also when the question comes after that', () async {
    for (final isEarly in [true, false]) {
      s.calls.clear();
      it = Starting(s);
      final wait = Completer<Object?>();
      answers({
        '/one/open': [pane],
        '/one/settle': [wait.future],
        '/one/discard': [
          {'ok': true},
        ],
      });
      final going = it.open(crewsOf(s).first, folder);
      await pumpEventQueue();
      if (isEarly) it.leave();
      wait.complete({'trust': <String, Object?>{}});
      await going;
      if (!isEarly) it.leave();
      await pumpEventQueue();
      expect(asked().where((a) => a == '/one/discard'), hasLength(1), reason: '$isEarly');
      expect(asked(), isNot(contains('/one/trust')));
    }
  });

  test('a no: it goes, and one may choose again. When it does not go it is not forgotten', () async {
    answers({
      '/one/open': [pane],
      '/one/settle': [
        {
          'asks': {'_0': '──────\n\n What is new\n enter to continue\n'},
        },
      ],
      '/one/discard': [
        const DoorTrouble(TroubleKind.refused, status: 502, message: 'somebody talks there already'),
        {'ok': true},
      ],
    });
    await it.open(crewsOf(s).first, folder);
    expect((it.step, it.screen), (StartStep.asks, ' What is new\n enter to continue'));
    await it.drop();
    expect((it.step, it.problem), (StartStep.asks, 'Somebody talks in it already, so it was not closed.'));
    await it.drop();
    expect((it.step, it.problem), (StartStep.choosing, null));
  });

  test('what may have arrived is not sent again, and it is said', () async {
    answers({
      '/one/open': [DoorTrouble.noConnection],
    });
    await it.open(crewsOf(s).first, folder);
    expect(asked(), ['/one/open']);
    expect(it.step, StartStep.choosing);
    expect(it.problem, contains('may be open by now'));
  });

  test('the line of the Mac to that computer broke, in the words of ssh: it may be open, too', () async {
    for (final e in const [
      DoorTrouble(TroubleKind.refused, status: 503, message: 'client_loop: send disconnect: Broken pipe'),
      DoorTrouble(TroubleKind.refused, status: 504, message: 'no answer'),
    ]) {
      expect(isLost(e), isTrue);
    }
    expect(isLost(const DoorTrouble(TroubleKind.shut, status: 502)), isFalse);
  });

  test('closed while it is made: how it ended is told, and a chat that is there is no trouble', () async {
    for (final (settled, told) in [
      (ready(Who.empty) as Object?, null),
      ({'trust': <String, Object?>{}}, contains('closed again')),
      (['what?'], contains('not ready to talk')),
    ]) {
      final wait = Completer<Object?>(), ends = <String?>[];
      answers({
        '/one/open': [pane],
        '/one/settle': [wait.future],
        '/one/discard': [
          {'ok': true},
        ],
      });
      it = Starting(s, patience: Duration.zero)..onEnd = ends.add;
      final going = it.open(crewsOf(s).first, folder);
      await pumpEventQueue();
      it.leave();
      wait.complete(settled);
      await going;
      expect(ends, [told]);
    }
  });

  test('the list never hears of it: that the task was not sent is said', () async {
    answers({
      '/one/open': [pane],
      '/one/settle': [ready('nobody-knows')],
    });
    await it.open(crewsOf(s).first, folder, words: 'Go');
    expect(it.problem, contains('was not sent'));
    expect(s.conversation('nobody-knows').draft, 'Go');
  });

  test('a Mac that says why not is no lost line', () async {
    answers({
      '/one/open': [const DoorTrouble(TroubleKind.refused, status: 502, message: 'there is no such folder')],
    });
    await it.open(crewsOf(s).first, folder);
    expect(it.problem, 'That folder is not on that computer any more.');
  });

  test('nobody is signed in: the words wait in the text field', () async {
    answers({
      '/one/branch': [pane],
      '/one/settle': [
        {
          'signedOut': {
            '_0': {'id': Who.empty},
          },
        },
      ],
    });
    await it.branch(Who.menu, 'Fix the gate', words: 'Go');
    expect(bodies['/one/branch'], [
      {'id': Who.menu, 'text': 'fix-the-gate'},
    ]);
    expect(it.problem, contains('/login'));
    expect(s.conversation(Who.empty).draft, 'Go');
    expect(s.calls.where((c) => c.startsWith('send')), isEmpty);
  });

  test('the list hears of it later: the words wait for that', () async {
    final row = s.row(Who.empty)!;
    s.rows = [
      for (final r in s.rows)
        if (r.id != Who.empty) r,
    ];
    answers({
      '/one/open': [pane],
      '/one/settle': [ready(Who.empty)],
    });
    it = Starting(s, patience: const Duration(seconds: 5));
    final going = it.open(crewsOf(s).first, folder, words: 'Go');
    await pumpEventQueue();
    expect(it.step, StartStep.making);
    s.change(() => s.rows = [...s.rows, row]);
    await going;
    expect(s.calls.last, 'send ${Who.empty} Go');
  });

  test('an older Mac, and answers of another kind', () async {
    await it.open(crewsOf(s).first, folder);
    expect(it.problem, 'Oracle One on the Mac is too old for this. Update it there first.');
    answers({
      '/one/open': [
        pane,
        ['what?'],
      ],
      '/one/settle': [
        {'dreams': 1},
      ],
      '/one/discard': [
        {'ok': true},
      ],
    });
    await it.open(crewsOf(s).first, folder);
    expect(it.step, StartStep.asks);
    await it.drop();
    await it.open(crewsOf(s).first, folder);
    expect(it.step, StartStep.choosing);
    expect(it.problem, isNotNull);
  });

  test('what would be left in a worktree', () {
    final r = s.row(Who.job)!;
    List<String> facts(Object? told) => [for (final f in factsOf(r, told)) '${f.isOpen ? '!' : ' '} ${f.words}'];
    expect(
      facts({
        'files': 2,
        'commits': 1,
        'beside': 1,
        'branch': 'move-db',
        'ignored': {
          'count': 8,
          'files': 9,
          'bytes': 4200000,
          'things': [
            {'path': '.env', 'bytes': 212, 'files': 1},
          ],
        },
      }),
      [
        '! 2 files are not committed',
        '! 1 commit is only on that computer',
        '! 9 files that git ignores are only in this folder, 4.2 MB: .env (212 bytes) and 7 more',
        '  1 other terminal beside it stays',
      ],
    );
    expect(facts({'files': 0, 'commits': 0, 'beside': 0}), ['! What git ignores in it could not be looked at']);
    expect(
      facts({
        'files': 0,
        'commits': 0,
        'beside': 0,
        'ignored': {'count': 0},
      }),
      ['  Nothing is left over: all of it is somewhere else, too'],
    );
  });
}
