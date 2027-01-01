import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/markdown_view.dart' show CodeBlock;
import 'package:oc_next/ui/mission_view.dart';
import 'package:oc_next/ui/parts.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

Map<String, Object?> _step(String title, String state, [Map<String, Object?> more = const {}]) => {'title': title, 'state': state, ...more};

Map<String, Object?> _sun({bool asks = true, List<String> choices = const ['Yes, Friday', 'No, tomorrow']}) => {
  'title': 'Run the house on the sun',
  'at': 1798000000000,
  'milestones': [
    _step('A reading every 5 minutes', 'done'),
    _step('A report every week', 'done'),
    _step('Forecast the sun', 'now', {
      'flow': [_step('Read', 'done'), _step('Reckon', 'now')],
      'steps': [
        _step('Read 90 days of sun', 'done', {
          'detail': 'All **90** days are read. [here](https://example.org)',
          'proof': [
            {'title': 'mybank.example', 'link': 'https://git.example/commit/4f1c2a9'},
            {'title': 'What the check said', 'code': r'$ check-days'},
          ],
        }),
        _step('Hold it against the clouds', 'now', {
          'afk': true,
          'steps': [_step('Fetch the clouds', 'done'), _step('Pair them', 'now')],
        }),
        _step('Give the numbers to Homekeeper', 'next', {'afk': false}),
      ],
    }),
    _step('Wash when the sun is out', 'next'),
  ],
  if (asks) 'ask': {'words': 'Wash on Friday?', 'choices': choices},
};

Map<String, Object?> _small(String title, String state) => {
  'title': title,
  'at': 1,
  'milestones': [_step('$title, all of it', state)],
};

void main() {
  setUp(() => lang = Lang.en);

  Future<void> show(WidgetTester t, Widget child, {Size size = const Size(390, 1600), double words = 1, Brightness by = Brightness.light}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme(by),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(words)),
          child: child!,
        ),
        home: Scaffold(body: child),
      ),
    );
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 600));
  }

  Future<void> tap(WidgetTester t, String words) async {
    final f = find.text(words).last;
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  FakeStore store([Map<String, Object?>? of]) => FakeStore()..pages['missions'] = {solis.id: of ?? _sun()};
  List<String> sent(FakeStore s) => s.calls.where((c) => c.startsWith('send')).toList();
  Pill pill(WidgetTester t, String words) => t.widget<Pill>(find.widgetWithText(Pill, words));

  testWidgets('without missions there is no card, and the page says why', (t) async {
    final s = FakeStore();
    expect(hasMissions(s), isFalse);
    await show(t, MissionCard(store: s, soul: solis.id));
    expect(find.byType(PaperCard), findsNothing);
    await show(t, MissionsPage(store: s));
    expect(find.text('Update Oracle One on the Mac first.'), findsOneWidget);
    s.change(() => s.link = const Link(LinkState.offline, DoorTrouble.noConnection));
    await t.pump();
    expect(find.text('They come as soon as your Mac answers.'), findsOneWidget);
    s.change(() => s.pages['missions'] = <String, Object>{});
    await t.pump();
    expect(find.text('No missions yet'), findsOneWidget);
    s.change(() => s.pages['missions'] = {solis.id: _sun()});
    await t.pump();
    expect(hasMissions(s), isTrue);
    expect(find.text('Run the house on the sun'), findsOneWidget);
  });

  testWidgets('the card says how far it is and what it asks, and opens all of it', (t) async {
    final s = store();
    await show(t, MissionCard(store: s, soul: solis.id));
    for (final w in ['Run the house on the sun', '2 of 4 milestones', 'Forecast the sun', 'Waits for your word: Wash on Friday?']) {
      expect(find.text(w), findsOneWidget, reason: w);
    }
    final through = find.byType(FractionallySizedBox), whole = find.ancestor(of: through, matching: find.byType(ClipRRect)).first;
    expect(t.getSize(whole).width, 390 - 2 * 14);
    expect(t.getSize(find.descendant(of: through, matching: find.byType(SizedBox))).width, (390 - 2 * 14) / 2);
    await tap(t, 'Run the house on the sun');
    expect(find.text('Hold it against the clouds'), findsOneWidget);
    await t.tap(find.byTooltip('Close'));
    await t.pumpAndSettle();
    expect(find.text('Hold it against the clouds'), findsNothing);
  });

  testWidgets('those that ask or are stuck stand first, and one opens', (t) async {
    final s = FakeStore()
      ..pages['missions'] = {
        river.id: _small('Flowing', 'now'),
        nightWatch.id: _small('Finished', 'done'),
        homekeeper.id: _small('Stuck', 'blocked'),
        solis.id: _sun(),
      };
    await show(t, MissionsPage(store: s));
    final at = [
      for (final w in ['Run the house on the sun', 'Stuck', 'Flowing', 'Finished']) t.getTopLeft(find.text(w)).dy,
    ];
    expect(at, [...at]..sort());
    expect(find.text('Wash when the sun is out'), findsNothing);
    await tap(t, 'Run the house on the sun');
    expect(find.text('Wash when the sun is out'), findsOneWidget);
  });

  testWidgets('steps open to their details; what is through is folded; words stay words, and a link shows where it goes', (t) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    await show(t, MissionsPage(store: store()));
    expect(find.text('A report every week'), findsNothing);
    await tap(t, '2 milestones done');
    expect(find.text('A report every week'), findsOneWidget);
    expect(find.text('no time'), findsWidgets);
    expect(find.text('1 of 2 smaller steps'), findsOneWidget);
    await tap(t, '1 step done');
    await tap(t, 'Hold it against the clouds');
    expect(find.text('Pair them'), findsOneWidget);
    await tap(t, 'Read 90 days of sun');
    expect(find.text('All **90** days are read. [here](https://example.org)'), findsOneWidget);
    expect(find.text('git.example'), findsOneWidget);
    expect(find.byType(CodeBlock), findsOneWidget);
    await tap(t, 'mybank.example');
    expect(copied, 'https://git.example/commit/4f1c2a9');
    expect(find.text('Link copied: https://git.example/commit/4f1c2a9'), findsOneWidget);
  });

  testWidgets('in several places the person says first where the answer goes', (t) async {
    final s = store();
    await show(t, MissionsPage(store: s));
    expect(pill(t, 'Yes, Friday').onTap, isNull);
    expect(find.text('Choose first where it goes.'), findsOneWidget);
    // it asks something else there
    await tap(t, 'studio');
    expect(pill(t, 'Yes, Friday').onTap, isNull);
    expect(find.textContaining('Answer that first'), findsOneWidget);
    await tap(t, 'attic');
    expect(find.text('A press says it in the chat of Solis, attic.'), findsOneWidget);
    s.conversation(Who.unread).draft = 'half a sen';
    final yes = pill(t, 'Yes, Friday').onTap!;
    yes();
    yes();
    await t.pumpAndSettle();
    expect(sent(s), ['send ${Who.unread} [mission] On “Wash on Friday?” I take: Yes, Friday']);
    expect(s.conversation(Who.unread).draft, 'half a sen');
    expect(find.text('You said: Yes, Friday'), findsOneWidget);
    expect(find.text('It is in the chat of Solis · attic'), findsOneWidget);
    expect(find.widgetWithText(Pill, 'No, tomorrow'), findsNothing);
    await tap(t, 'Open the chat');
    expect(s.open, Who.unread);
  });

  testWidgets('beside an open chat the answer goes there; when it did not arrive that is said, and only a press sends it again', (t) async {
    final s = store()
      ..open = Who.unread
      ..troubles['send'] = const DoorTrouble(TroubleKind.noConnection, message: 'The line broke.');
    await show(t, MissionsPage(store: s));
    await tap(t, 'No, tomorrow');
    expect(find.text('The line broke.'), findsOneWidget);
    await t.pump(const Duration(minutes: 5));
    expect(sent(s), hasLength(1));
    await tap(t, 'Send again');
    expect(find.text('It is in the chat of Solis · attic'), findsOneWidget);
  });

  testWidgets('a press meant for what stood there before answers nothing', (t) async {
    final s = store()..open = Who.unread;
    await show(t, MissionsPage(store: s));
    pill(t, 'Yes, Friday');
    s.change(
      () => s.pages['missions'] = {
        solis.id: _sun(choices: const ['Sell it', 'Keep it']),
      },
    );
    await t.pump();
    pill(t, 'Sell it').onTap!();
    await t.pump();
    expect(sent(s), isEmpty);
    await t.pump(const Duration(milliseconds: 600));
    pill(t, 'Sell it').onTap!();
    await t.pumpAndSettle();
    expect(sent(s), hasLength(1));
  });

  testWidgets('when the chosen place is gone, no other one takes its place', (t) async {
    final s = FakeStore()..pages['missions'] = {river.id: _sun()};
    s.changeRow(Who.asleep, state: ChatState.awake);
    await show(t, MissionsPage(store: s));
    await tap(t, 'attic');
    expect(pill(t, 'Yes, Friday').onTap, isNotNull);
    s.changeRow(Who.asleep, state: ChatState.asleep);
    await t.pumpAndSettle();
    expect(pill(t, 'Yes, Friday').onTap, isNull);
    expect(find.text('Choose first where it goes.'), findsOneWidget);
    await tap(t, 'studio');
    expect(find.text('A press says it in the chat of River, studio.'), findsOneWidget);
  });

  testWidgets('what was chosen stays when its oracle writes the lines around the question anew', (t) async {
    final s = store();
    await show(t, MissionsPage(store: s));
    await tap(t, 'attic');
    final now = _sun(), all = now['milestones']! as List;
    s.change(
      () => s.pages['missions'] = {
        solis.id: {...now, 'say': 'All from the roof', 'milestones': all.sublist(0, 3)},
      },
    );
    await t.pumpAndSettle();
    expect(find.text('All from the roof'), findsOneWidget);
    expect(pill(t, 'Yes, Friday').onTap, isNotNull);
  });

  testWidgets('the chat is not opened behind the details the card stands in', (t) async {
    final s = store(_sun(choices: const []))..open = Who.unread;
    await show(
      t,
      Builder(
        builder: (c) => Pill(
          'Details',
          () => showModalBottomSheet<void>(
            context: c,
            builder: (_) => Center(
              child: MissionCard(store: s, soul: solis.id),
            ),
          ),
        ),
      ),
    );
    await tap(t, 'Details');
    await tap(t, 'Run the house on the sun');
    await tap(t, 'Open the chat');
    expect(find.byType(MissionCard), findsNothing);
    expect(find.text('Details'), findsOneWidget);
  });

  testWidgets('a question without choices leads to the chat', (t) async {
    final s = store(_sun(choices: const []))..open = Who.unread;
    await show(t, MissionsPage(store: s));
    expect(find.text('Write your answer in its chat.'), findsOneWidget);
    expect(find.widgetWithText(Pill, 'Open the chat'), findsOneWidget);
  });

  testWidgets('earlier missions are looked at, and ask nothing', (t) async {
    final s = store()
      ..pages['oldMissions'] = {
        solis.id: [_small('The first one', 'done'), _small('The second one', 'done')],
      };
    await show(t, MissionsPage(store: s));
    expect(find.text('Mission 3 of 3'), findsOneWidget);
    await t.tap(find.byTooltip('The one before'));
    await t.pumpAndSettle();
    expect(find.text('Mission 2 of 3 · kept'), findsOneWidget);
    expect(find.text('The second one'), findsOneWidget);
    expect(find.text('Wash on Friday?'), findsNothing);
    await t.tap(find.byTooltip('The next one'));
    await t.pumpAndSettle();
    expect(find.text('Wash on Friday?'), findsOneWidget);
  });

  testWidgets('a small phone with large letters, in the dark, in Thai', (t) async {
    lang = Lang.th;
    final s = store()
      ..pages['oldMissions'] = {
        solis.id: [_small('The first one', 'done')],
      };
    await show(
      t,
      MissionsPage(store: s),
      size: const Size(320, 640),
      words: 2,
      by: Brightness.dark,
    );
    await tap(t, 'เสร็จแล้ว 1 ขั้น');
    await tap(t, 'Read 90 days of sun');
    await tap(t, 'Hold it against the clouds');
    await show(
      t,
      SingleChildScrollView(
        child: MissionCard(store: s, soul: solis.id),
      ),
      size: const Size(280, 600),
      words: 2,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('a finger and a screen reader find everything', (t) async {
    final handle = t.ensureSemantics();
    await show(t, MissionsPage(store: store()));
    await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(t, meetsGuideline(textContrastGuideline));
    expect(find.bySemanticsLabel(RegExp('at it\nForecast the sun')), findsOneWidget);
    handle.dispose();
  });
}
