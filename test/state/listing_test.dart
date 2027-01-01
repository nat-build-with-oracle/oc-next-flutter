import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/herd.dart';
import 'package:oc_next/door/wire.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/listing.dart';
import 'package:oc_next/state/model.dart';

import '../support/fake_door.dart' as f;

Herd herd(List<Json> bodies, {Json more = const {}}) => Herd()
  ..take(
    DoorNews.read({
      'isAll': true,
      'bodies': bodies,
      'accounts': [f.account(''), f.account('kim@attic.example', host: 'attic'), f.account('ada@garden.example', user: 'ada', host: 'garden')],
      ...more,
    }),
  );
Json attic(
  String id,
  String repo, {
  String pane = 'w1:p1',
  String status = 'idle',
  String hsession = 'home',
  String? cwd,
  String? session,
  bool isTwin = false,
}) => f.body(id, repo, host: 'attic', target: 'kim@attic.example', pane: pane, status: status, hsession: hsession, cwd: cwd, session: session, isTwin: isTwin);
List<String> ids(List<ChatRow> rows) => [for (final r in rows) r.id];

void main() {
  const repos = '/home/kim/Code/github.com/demo-co';

  group('faces', () {
    test('names out of folders', () {
      expect(titleOf('night-watch-oracle'), 'Night Watch');
      expect(titleOf('homekeeper'), 'Homekeeper');
    });
    test(
      'two letters',
      () => expect(
        [
          for (final n in ['Homekeeper', 'Night Watch', 'X']) lettersOf(n),
        ],
        ['Ho', 'NW', 'X'],
      ),
    );
    test('the colour that OracleStore.colour gives the name', () {
      // worked out by hand: 7, then times 31 plus each byte, in 32 bits; the rest of a division by ten says which of the ten
      var h = 7;
      for (final b in utf8.encode('Night Watch')) {
        h = (h * 31 + b) % 4294967296;
      }
      const ten = ['C9A227', '3F8F6B', '4A6FD0', 'B5702A', '8A4F9D', 'B23A48', '2F7F8E', '6B7A2F', 'C2577A', '5B6472'];
      expect(colorOf('Night Watch').toRadixString(16).toUpperCase(), 'FF${ten[h % 10]}');
      expect(colorOf('River'), isNot(colorOf('Solis')));
    });
    test('the colour of the Mac counts before it, and nonsense does not', () {
      final h = herd(
        [f.body('1', 'solis-oracle'), f.body('2', 'river-oracle')],
        more: {
          'faces': {
            'demo-co/solis-oracle': {'emoji': '', 'color': '#102030'},
            'demo-co/river-oracle': {'emoji': '', 'color': 'blue'},
          },
        },
      );
      final l = Lister(h);
      expect(l.rows['1']!.soul.color, 0xFF102030);
      expect(l.rows['2']!.soul.color, colorOf('River'));
    });
  });

  group('whose folder', () {
    test('a worktree of herdr joins the one repo of its name', () {
      final s = soulsOf(herd([f.body('1', 'solis-oracle'), f.body('2', '', cwd: '/home/kim/.herdr/worktrees/solis-oracle/fix-gate')]).bodies.values);
      expect([for (final x in s) (x.id, x.bodies.length)], [('demo-co/solis-oracle', 2)]);
    });
    test('and stays alone when two have that name', () {
      final s = soulsOf(
        herd([
          f.body('1', 'solis-oracle'),
          f.body('3', '', cwd: '/x/github.com/other/solis-oracle'),
          f.body('2', '', cwd: '/home/kim/.herdr/worktrees/solis-oracle/fix-gate'),
        ]).bodies.values,
      );
      expect(s, hasLength(3));
    });
    test('what is done in a worktree', () {
      Body at(String cwd, {String title = ''}) => Body.read(f.body('1', '', cwd: cwd, title: title))!;
      expect(jobOf(at('$repos/solis-oracle'), 'kim'), null);
      expect(jobOf(at('$repos/solis-oracle/wt/move-db-solis-issue7-26dec-sat2026'), 'kim'), 'move db #7');
      expect(jobOf(at('$repos/solis-oracle/.claude/worktrees/worktree-abc', title: 'Moving the database'), 'kim'), 'Moving the database');
    });
  });

  test('where a chat is: the account only when it is another one, and the pane only where nothing else tells two apart', () {
    final l = Lister(
      herd([
        f.body('1', 'solis-oracle'),
        f.body('2', 'solis-oracle', host: 'garden', user: 'ada', target: 'ada@garden.example'),
        attic('3', 'solis-oracle', pane: 'w1:p1'),
        attic('4', 'solis-oracle', pane: 'w2:p1'),
        f.body('5', 'solis-oracle', cwd: '$repos/solis-oracle/wt/fix-gate'),
      ]),
    );
    expect([for (final i in '12345'.split('')) l.rows[i]!.place], ['studio', 'garden ada', 'attic · w1:p1', 'attic · w2:p1', 'studio · fix gate']);
  });

  group('the order', () {
    test('what waits, the longest first; lately, pins first; everybody by name', () {
      final h = herd(
        [
          for (final i in ['1', '2', '3', '4', '5']) f.body(i, 'river-${i == '5' ? 10 : i}-oracle', status: i == '1' || i == '2' ? 'blocked' : 'idle'),
        ],
        more: {
          'lasts': {'3': f.lastOf('a', direct: 300), '4': f.lastOf('a', direct: 400), '5': f.lastOf('a', direct: 200)},
          'pins': ['demo-co/river-10-oracle@kim@studio/home'],
        },
      );
      AskCard card(String chat, int at) =>
          AskCard(id: 'x$chat', kind: AskKind.approval, chat: chat, tool: 'Bash', detail: 'git push', at: DateTime.fromMillisecondsSinceEpoch(at));
      final l = Lister(
        h,
        asks: {
          '1': [card('1', 20)],
          '2': [card('2', 10)],
        },
      ).list();
      expect(ids(l.needs), ['2', '1']);
      expect(l.needs.first.line, 'Wants to run git push');
      expect(ids(l.recent), ['5', '4', '3']);
      expect([for (final s in l.all) s.look.name], ['River 1', 'River 2', 'River 3', 'River 4', 'River 10']);
    });
    test('at most eight of lately, and the open one always', () {
      final h = herd(
        [for (var i = 10; i < 22; i++) f.body('$i', 'n$i-oracle')],
        more: {
          'lasts': {for (var i = 10; i < 21; i++) '$i': f.lastOf('a', direct: 100.0 * i)},
        },
      );
      expect(ids(Lister(h).list().recent), ['20', '19', '18', '17', '16', '15', '14', '13']);
      expect(ids(Lister(h, open: '21').list().recent).last, '21', reason: 'nobody has talked to it, and it stands open');
      expect(Lister(h, open: '21').list().recent, hasLength(9));
    });
    test('one talk that is open in two panes is one chat, and the open pane is the one', () {
      final h = herd(
        [attic('7', 'solis-oracle', session: 's', isTwin: true), attic('7b', 'solis-oracle', session: 's', pane: 'w1:p2', hsession: 'side', isTwin: true)],
        more: {
          'lasts': {'7': f.lastOf('a', direct: 9), '7b': f.lastOf('a', direct: 9)},
        },
      );
      expect(ids(Lister(h).list().recent), ['7']);
      expect(ids(Lister(h, open: '7b').list().recent), ['7b']);
    });
    test('side jobs stay out until somebody wants them, or where there is nothing else', () {
      final h = herd(
        [
          f.body('1', 'solis-oracle'),
          f.body('2', 'solis-oracle', cwd: '$repos/solis-oracle/wt/fix-gate'),
          attic('3', '', cwd: '$repos/solis-oracle/wt/move-db'),
        ],
        more: {
          'lasts': {
            for (final i in ['1', '2', '3']) i: f.lastOf('a', direct: double.parse(i)),
          },
        },
      );
      expect(ids(Lister(h).list().recent), ['3', '1']);
      expect(ids(Lister(h).list().all.single.chats), ['1', '3']);
      expect(ids(Lister(h, open: '2').list().recent), ['3', '2', '1']);
      expect(ids(Lister(h).list(jobs: true).all.single.chats), ['1', '2', '3']);
      expect(ids(Lister(h).list(host: 'attic').all.single.chats), ['3']);
    });
    test('the time of a talk outlives its session, and of two panes in one place belongs to the one that was written in', () {
      const spot = 'demo-co/solis-oracle@kim@studio/home';
      expect(
        Lister(
          herd(
            [f.body('1', 'solis-oracle')],
            more: {
              'talked': {spot: 50},
            },
          ),
        ).rows['1']!.talked,
        50,
      );
      final two = Lister(
        herd(
          [f.body('1', 'solis-oracle'), f.body('2', 'solis-oracle', pane: 'w1:p2')],
          more: {
            'talked': {spot: 50},
            'lasts': {'1': f.lastOf('a', direct: 40)},
          },
        ),
      );
      expect([two.rows['1']!.talked, two.rows['2']!.talked], [40, 50]);
    });
  });

  test('a search: every word somewhere, names first, what was only said last', () {
    final h = herd(
      [attic('1', 'river-oracle'), f.body('2', 'river-oracle'), f.body('3', 'solis-oracle', title: 'The river camera'), f.body('4', 'homekeeper-oracle')],
      more: {
        'lasts': {'4': f.lastOf('a', text: 'The river is high')},
      },
    );
    expect(ids(Lister(h).list(words: 'river').found!), ['1', '2', '3', '4']);
    expect(ids(Lister(h).list(words: ' River  attic').found!), ['1']);
    expect(Lister(h).list(words: 'moon').found, isEmpty);
  });

  group('unread', () {
    SavedLast l(Json j) => SavedLast.read(j)!;
    test('an answer after the mark is news, and one that was read is not', () {
      final two = l(f.lastOf('b', ids: ['a', 'b']));
      expect(isNews(two, 'a·5', null), isTrue);
      expect(isNews(two, two.last.id, null), isFalse);
      expect(isNews(two, 'b·3', null), isTrue, reason: 'it has grown since');
    });
    test('what agents say to each other after it is none', () => expect(isNews(l(f.lastOf('a', last: 'c·9', ids: ['a', 'c'])), 'a·11', null), isFalse));
    test('words of the person are none', () => expect(isNews(l(f.lastOf('a', by: 'me')), '', null), isFalse));
    test('without a mark only what was said after the first app came', () {
      expect(isNews(l(f.lastOf('a', direct: 100)), null, 50), isTrue);
      expect(isNews(l(f.lastOf('a', direct: 100)), null, 500), isFalse);
      expect(isNews(l(f.lastOf('a', direct: 100)), null, null), isFalse);
    });
  });

  test('a computer counts as silent after the grace, not with the first look it missed', () {
    final h = herd([attic('1', 'river-oracle', status: 'working')])..hush(1000);
    Lister at(int ms) => Lister(h, now: DateTime.fromMillisecondsSinceEpoch(ms));
    expect(at(40000).rows['1']!.isSilent, isFalse);
    final late = at(46000);
    expect(late.rows['1']!.isSilent, isTrue);
    expect(late.rows['1']!.state, ChatState.working, reason: 'it is shown as it was');
    expect(late.list().all.single.isWorking, isFalse);
    expect(late.hosts.firstWhere((h) => h.host == 'attic').isLost, isTrue);
  });

  test('the computers, as the Mac names them, and why one does not answer', () {
    final h = Herd()..take(DoorNews.read(jsonDecode(File('test/fixtures/news.json').readAsStringSync()) as Json));
    final all = Lister(h).hosts;
    expect([for (final x in all) x.host], ['studio', 'attic', 'barn', 'garden']);
    expect(all[2].isLost, isTrue);
    expect(all[2].failure, startsWith('It cannot be reached'));
    expect([for (final x in all) x.chats], [3, 4, 0, 2]);
    expect([for (final x in all) x.needsYou], [false, false, false, true]);
    expect([for (final x in all) x.working], [1, 2, 0, 0]);
  });

  test('a list that was kept is the same list, and nobody works or asks in it', () {
    final h = Herd()..take(DoorNews.read(jsonDecode(File('test/fixtures/news.json').readAsStringSync()) as Json)), again = Herd();
    expect(herdFromText(again, herdToText(h)), isTrue);
    final a = Lister(h).list(), b = Lister(again).list();
    expect([for (final s in b.all) s.look.name], [for (final s in a.all) s.look.name]);
    expect(again.known, h.known);
    expect(again.bodies.values.map((b) => b.status).toSet(), {'idle', 'done'});
    expect(Lister(again).hosts[2].failure, Lister(h).hosts[2].failure);
    expect(herdFromText(Herd(), '{"isAll":tru'), isFalse);
  });

  test('a file for each name, also for one with a slash, and an empty text takes it away', () async {
    final folder = await Directory.systemTemp.createTemp('keep');
    addTearDown(() => folder.delete(recursive: true));
    final k = FileKeep(folder);
    await Future.wait([k.write('face-demo-co/solis', 'one'), k.write('face-demo-co/solis', 'two')]);
    expect(await k.read('face-demo-co/solis'), 'two');
    await k.write('face-demo-co/solis', '');
    expect(await k.read('face-demo-co/solis'), null);
    expect(folder.listSync(), isEmpty);
  });
}
