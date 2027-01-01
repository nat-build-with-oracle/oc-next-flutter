import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/door/wire.dart' show Author;
import 'package:oc_next/state/missions.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/mission_times.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

const _yes = MissionAsk('Clouds tomorrow. Wash on Friday?', ['Yes, Friday', 'No, tomorrow']);
const _words = '[mission] On “Clouds tomorrow. Wash on Friday?” I take: Yes, Friday';

Mission _mission(List<MissionState> all, {MissionAsk? ask, double at = 1}) => Mission(
  title: 'x',
  at: at,
  ask: ask,
  milestones: [for (final s in all) MissionItem(title: s.name, state: s)],
);

void main() {
  setUp(() => lang = Lang.en);

  group('reading', () {
    test('takes what can be understood, and never throws', () {
      for (final v in [
        null,
        3,
        'x',
        [],
        {},
        {'title': 'x'},
        {'title': 'x', 'milestones': 4},
        {
          'title': 4,
          'milestones': [
            {'title': 'a'},
          ],
        },
      ]) {
        expect(Mission.read(v), isNull, reason: '$v');
      }
      final m = Mission.read({
        'title': 'Run \u202Ethe\nhouse',
        'at': 'soon',
        'ask': {
          'words': 'Now?',
          'choices': ['Yes', 7, '', 'Yes'],
        },
        'milestones': [
          7,
          {'title': ''},
          {'title': 'One', 'state': 'flying', 'steps': 'none', 'proof': 5, 'told': [], 'afk': 'yes'},
          {
            'title': 'Two',
            'state': 'done',
            'detail': 'a\n  b\u200B',
            'told': {'began': 1e99, 'ended': 5},
          },
        ],
      })!;
      expect(m.title, 'Run the house');
      expect(m.ask!.choices, ['Yes']);
      expect([for (final x in m.milestones) (x.title, x.state)], [('One', MissionState.next), ('Two', MissionState.done)]);
      expect(m.milestones.last.detail, 'a\n  b');
      expect((m.milestones.last.told!.began, m.milestones.last.told!.ended), (null, 5));
      expect((m.done, m.current!.title), (1, 'One'));
    });

    test('only an https page is a link', () {
      Uri? link(String to) => Mission.read({
        'title': 'x',
        'milestones': [
          {
            'title': 'a',
            'proof': [
              {'title': 'p', 'link': to},
            ],
          },
        ],
      })!.milestones.single.proof.single.link;
      expect(link('https://example.com/a?b=1').toString(), 'https://example.com/a?b=1');
      for (final bad in ['http://example.com', 'javascript:alert(1)', 'file:///etc/passwd', 'https://', 'https://mybank.example@example.com/', 'https://[']) {
        expect(link(bad), isNull, reason: bad);
      }
    });

    test('an older Mac tells of none', () {
      final s = FakeStore();
      expect(missionsOf(s), isNull);
      expect(oldMissionsOf(s, solis.id), isEmpty);
      s.pages['missions'] = {'a/b': 'broken'};
      expect(missionsOf(s), isEmpty);
    });
  });

  test('those that ask stand first, then the stuck ones, and last what is done', () {
    const st = MissionState.values;
    final all = {
      'done': _mission([st[0]], at: 9),
      'old': _mission([st[1]]),
      'new': _mission([st[1]], at: 5),
      'stuck': _mission([st[0], st[3]]),
      'asks': _mission([st[1]], ask: _yes),
    };
    expect(missionOrder(all), ['asks', 'stuck', 'new', 'old', 'done']);
  });

  group('times', () {
    final now = DateTime(2026, 12, 31, 18, 40);
    double at(int day, int h, int m) => DateTime(2026, 12, day, h, m).millisecondsSinceEpoch.toDouble();
    String? clock(MissionState s, {Stamps? told, Stamps? seen}) => clockWords(
      MissionItem(title: 'x', state: s, told: told, seen: seen),
      now: now,
    );

    test('say when, and how long', () {
      expect(
        clock(
          MissionState.done,
          told: Stamps(began: at(31, 9, 0), ended: at(31, 9, 17)),
        ),
        '09:00 – 09:17 · 17 min',
      );
      expect(
        clock(
          MissionState.done,
          told: Stamps(began: at(30, 23, 0), ended: at(31, 1, 5)),
        ),
        'Yesterday 23:00 – 01:05 · 2 h 5 min',
      );
      expect(clock(MissionState.now, told: Stamps(began: at(31, 18, 0))), 'at it for 40 min · since 18:00');
      expect(clock(MissionState.next, told: Stamps(asked: at(21, 8, 5))), 'asked 21 Dec 08:05');
      expect(clock(MissionState.next, seen: Stamps(added: at(31, 8, 5))), 'added 08:05');
      expect(clock(MissionState.done), isNull);
      // two clocks that contradict each other make no span
      expect(
        clock(
          MissionState.done,
          told: Stamps(began: at(31, 9, 0)),
          seen: Stamps(ended: at(31, 8, 0)),
        ),
        'since 09:00',
      );
    });

    test('a day that is missed is late, and nothing that is done is', () {
      final told = Stamps(due: at(31, 12, 0));
      expect(
        dueWords(
          MissionItem(title: 'x', told: told),
          now: now,
        ),
        (words: 'was due 12:00', isLate: true),
      );
      expect(
        dueWords(
          MissionItem(title: 'x', state: MissionState.done, told: told),
          now: now,
        ),
        isNull,
      );
      expect(minutesApart(Stamps(began: at(31, 12, 0)), Stamps(began: at(31, 12, 10))), isNull);
      expect(minutesApart(Stamps(began: at(31, 12, 0)), Stamps(began: at(31, 12, 11))), 11);
    });
  });

  group('an answer', () {
    Future<void> settle() => Future<void>.delayed(Duration.zero);
    late FakeStore s;
    late MissionAnswers all;
    late ChatRow to;
    setUp(() {
      s = FakeStore();
      all = MissionAnswers.of(s);
      to = s.row(Who.unread)!;
    });

    test('goes out once, and what the person had written stays', () async {
      final c = s.conversation(to.id)..draft = 'half a sen';
      expect(all.say(solis.id, _yes, 'Yes, Friday', to), isNull);
      expect(c.draft, 'half a sen');
      expect(all.say(solis.id, _yes, 'No, tomorrow', to), isNull);
      await settle();
      expect(s.calls.where((c) => c.startsWith('send')), ['send ${to.id} $_words']);
      expect((all.to(solis.id, _yes)!.choice, all.to(solis.id, _yes)!.delivery), ('Yes, Friday', Delivery.sent));
      expect(c.draft, 'half a sen');
      expect(all.waits(solis.id, _mission([MissionState.now], ask: _yes)), isFalse);
      // the next question is another one
      expect(all.waits(solis.id, _mission([MissionState.now], ask: const MissionAsk('And now?', []))), isTrue);
    });

    test('that did not get there waits for the person, and may be sent again', () async {
      s.troubles['send'] = DoorTrouble.noConnection;
      all.say(solis.id, _yes, 'Yes, Friday', to);
      await settle();
      final a = all.to(solis.id, _yes)!;
      expect(a.delivery, Delivery.notSent);
      expect(all.waits(solis.id, _mission([MissionState.now], ask: _yes)), isTrue);
      expect(s.calls.where((c) => c.startsWith('send')), hasLength(1));
      await all.sayAgain(a);
      expect(all.to(solis.id, _yes)!.delivery, Delivery.sent);
    });

    test('that was dropped in the chat is open again; one that turned up is there', () async {
      s.troubles['send'] = DoorTrouble.noConnection;
      all.say(solis.id, _yes, 'Yes, Friday', to);
      await settle();
      expect(all.to(solis.id, _yes)!.delivery, Delivery.notSent);
      final c = s.conversation(to.id), mine = c.bubbles.last;
      c.change(() => c.bubbles = [...c.bubbles.take(c.bubbles.length - 1), Bubble(id: 'real', author: mine.author, text: mine.text, at: DateTime.now())]);
      expect(all.to(solis.id, _yes)!.delivery, Delivery.sent);

      const other = MissionAsk('And the towels?', ['Too']);
      s.troubles['send'] = DoorTrouble.noConnection;
      all.say(solis.id, other, 'Too', to);
      await settle();
      expect(all.to(solis.id, other)!.delivery, Delivery.notSent);
      c.drop(c.bubbles.last.id);
      expect(all.to(solis.id, other), isNull);
    });

    Map<String, Object?> told(String? words, {double at = 1}) => {
      solis.id: {
        'title': 'x',
        'at': at,
        'milestones': [
          {'title': 'a', 'state': 'now'},
        ],
        if (words != null) 'ask': {'words': words, 'choices': _yes.choices},
      },
    };

    test('is known to have arrived also when nobody looked, and the transcript is forgotten since', () async {
      all.say(solis.id, _yes, 'Yes, Friday', to);
      await settle();
      final c = s.conversation(to.id);
      c.change(() => c.bubbles = []);
      expect(all.to(solis.id, _yes)?.delivery, Delivery.sent);
    });

    test('belongs to its question: the same one asked again later is a new one', () async {
      s.pages['missions'] = told(_yes.words);
      all.say(solis.id, _yes, 'Yes, Friday', to);
      await settle();
      expect(all.to(solis.id, _yes), isNotNull);
      s.change(() => s.pages['missions'] = told(null));
      final later = DateTime.now().millisecondsSinceEpoch + 60000.0;
      s.change(() => s.pages['missions'] = told(_yes.words, at: later));
      expect(all.to(solis.id, _yes), isNull);
    });

    test('does not go to a question that is not asked any more', () {
      s.pages['missions'] = told('Something else?');
      expect(all.say(solis.id, _yes, 'Yes, Friday', to), contains('Nothing was sent'));
      expect(s.calls.where((c) => c.startsWith('send')), isEmpty);
    });

    test('of the last run of the app is found again, on its way or there', () {
      final c = s.conversation(to.id);
      Bubble mine(Delivery how) => Bubble(id: 'kept', author: Author.me, text: 'hello\n\n$_words', at: s.now, delivery: how);
      c.bubbles = [...c.bubbles, mine(Delivery.notSent)];
      expect((all.to(solis.id, _yes)!.choice, all.to(solis.id, _yes)!.delivery), ('Yes, Friday', Delivery.notSent));
      expect(all.say(solis.id, _yes, 'No, tomorrow', to), isNull);
      expect(s.calls.where((c) => c.startsWith('send')), isEmpty);
      c.drop('kept');
      expect(all.to(solis.id, _yes), isNull);
      // one in the transcript counts only when the mission was not written anew since
      c.bubbles = [...c.bubbles, mine(Delivery.sent)];
      final said = s.now.millisecondsSinceEpoch.toDouble();
      s.pages['missions'] = told(_yes.words, at: said + 1);
      expect(all.to(solis.id, _yes), isNull);
      s.pages['missions'] = told(_yes.words, at: said - 1);
      expect(all.to(solis.id, _yes)!.delivery, Delivery.sent);
    });

    test('does not go where something stands in its way', () {
      expect(all.say(solis.id, _yes, 'Yes', s.row(Who.menu)!), contains('Answer that first'));
      expect(all.say(solis.id, _yes, 'Yes', s.row(Who.silent)!), 'garden does not answer.');
      s.link = const Link(LinkState.offline);
      expect(all.say(solis.id, _yes, 'Yes', to), contains('no connection'));
      expect(s.calls.where((c) => c.startsWith('send')), isEmpty);
      expect(all.to(solis.id, _yes), isNull);
    });
  });

  test('the places of an oracle are those where it is awake', () {
    final s = FakeStore();
    expect([for (final r in placesOf(s, river.id)) r.id], [Who.working]);
    expect([for (final r in placesOf(s, solis.id)) r.id], [Who.menu, Who.unread, Who.job]);
    s.changeRow(Who.working, state: ChatState.asleep);
    expect([for (final r in placesOf(s, river.id)) r.id], [Who.working, Who.asleep]);
    expect(placesOf(s, 'demo-co/nobody'), isEmpty);
    // and the one the person has open, for that is the one that is meant
    s
      ..changeRow(Who.working, state: ChatState.awake)
      ..open = Who.asleep;
    expect([for (final r in placesOf(s, river.id)) r.id], [Who.working, Who.asleep]);
  });
}
