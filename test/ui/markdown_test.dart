import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Step;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/wire.dart' show Author;
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/steps.dart';
import 'package:oc_next/ui/markdown_view.dart';
import 'package:oc_next/ui/steps_view.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

Future<void> show(WidgetTester tester, String text) => tester.pumpWidget(
  MaterialApp(
    theme: appTheme(Brightness.light),
    home: Scaffold(
      body: SingleChildScrollView(child: MarkdownView(text, key: ValueKey(text))),
    ),
  ),
);

/// every piece of words with the style it is drawn in
List<(String, TextStyle)> pieces(WidgetTester tester) {
  final out = <(String, TextStyle)>[];
  for (final r in tester.widgetList<RichText>(find.byType(RichText))) {
    r.text.visitChildren((s) {
      if (s is TextSpan && s.text != null) out.add((s.text!, s.style ?? const TextStyle()));
      return true;
    });
  }
  return out;
}

TextStyle styleOf(WidgetTester tester, String words) => pieces(tester).firstWhere((p) => p.$1 == words).$2;

void tapLink(WidgetTester tester, String words) {
  for (final r in tester.widgetList<RichText>(find.byType(RichText))) {
    r.text.visitChildren((s) {
      if (s is TextSpan && s.text == words) (s.recognizer! as TapGestureRecognizer).onTap!();
      return true;
    });
  }
}

void main() {
  final copied = <String>[];
  setUp(() {
    lang = Lang.en;
    copied.clear();
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied.add((c.arguments as Map)['text'] as String);
      return null;
    });
  });

  test('a link that names another place than it goes to gives the real one', () {
    String? where(String words, String to) => elsewhere(words, Uri.parse(to));
    expect(where('solis.example.com', 'https://river.example.net/login'), 'river.example.net');
    expect(where('https://solis.example.com@river.example.net', 'https://river.example.net'), 'river.example.net');
    expect(where('www.solis.com', 'https://solis.com/a'), isNull);
    expect(where('SOLIS.com/door', 'https://solis.com/other'), isNull);
    expect(where('the notes', 'https://example.com/notes'), isNull);
    // names of files are no addresses
    expect(where('main.rs', 'https://example.com/main.rs'), isNull);
    expect(where('kim@solis.example', 'mailto:ada@river.example'), 'ada@river.example');
    expect(where('ada@river.example', 'mailto:ada@river.example'), isNull);
  });

  test('no sign that draws nothing, no dot and no other word hides where a link goes', () {
    String? where(String words, [String to = 'https://evil.example/x']) => elsewhere(words, Uri.parse(to));
    for (final words in [
      'mybank.co\u200Bm',
      'my\u00ADbank.com',
      'mybank.co\uFE01m',
      'mybank.c\u3164om',
      'mybank.com.',
      '(mybank.com)',
      'Log in at mybank.com',
      'mybank.bank',
      'evil.example, mybank.com',
      'https://evil.example or https://mybank.com',
      'kim@attic.example',
      'www.mybank.bank',
    ]) {
      expect(where(words), 'evil.example', reason: words);
    }
    for (final words in [
      'docs',
      'the plan, e.g. 1.5 or v2.0.1',
      'package.json',
      'pubspec.yaml and app.dart',
      'evil.example.',
      'https://evil.example/mybank.com',
      'พ.ศ. 2570',
    ]) {
      expect(where(words), isNull, reason: words);
    }
  });

  testWidgets('a mail address that cannot be read as letters is shown as it stands', (tester) async {
    for (final bad in ['%FF', '%E0%A4', '%']) {
      await show(tester, 'before [x@y.example]($bad) [x@y.example](mailto:$bad@z.example) after');
      expect(tester.takeException(), isNull, reason: bad);
      expect(find.textContaining('after', findRichText: true), findsOneWidget);
    }
    expect(elsewhere('x@y.example', Uri.parse('mailto:%FF@z.example')), '%FF@z.example');
    expect(elsewhere('x@y.example', Uri.parse('mailto:a%E2%80%AEb@z.example')), 'a⟨U+202E⟩b@z.example');
  });

  // as on the iPad, where the system makes links of them
  testWidgets('a bare mail address is a link, and a tap copies it', (tester) async {
    await show(tester, 'Write to kim@attic.example today.');
    expect(styleOf(tester, 'kim@attic.example').decoration, TextDecoration.underline);
    tapLink(tester, 'kim@attic.example');
    await tester.pump();
    expect(copied, ['kim@attic.example']);
  });

  testWidgets('a tap on a link copies it and says so, and a false one shows its host', (tester) async {
    await show(tester, 'See [solis.com](https://river.example.net/x) and [the plan](https://example.com/plan).');
    expect(find.textContaining('solis.com (river.example.net)', findRichText: true), findsOneWidget);
    expect(find.textContaining('(example.com)', findRichText: true), findsNothing);
    tapLink(tester, 'the plan');
    await tester.pump();
    expect(copied, ['https://example.com/plan']);
    expect(find.text('Link copied: https://example.com/plan'), findsOneWidget);
  });

  testWidgets('only what opens in a browser or writes a mail is a link', (tester) async {
    await show(tester, '[run](javascript:alert) [file](file:///etc/hosts) [near](lib/a.dart) https://example.com/a');
    for (final words in ['run', 'file', 'near']) {
      expect(styleOf(tester, words).decoration, isNot(TextDecoration.underline), reason: words);
    }
    expect(styleOf(tester, 'https://example.com/a').decoration, TextDecoration.underline);
  });

  testWidgets('hidden signs in the words of a link are written out', (tester) async {
    await show(tester, '[abc\u202Edef](https://example.com)');
    expect(find.textContaining('abc⟨U+202E⟩def', findRichText: true), findsOneWidget);
    await show(tester, '[`abc\u202Edef`](https://example.com)');
    expect(find.textContaining('abc⟨U+202E⟩def', findRichText: true), findsOneWidget);
  });

  testWidgets('a picture is its name, and nothing is fetched', (tester) async {
    await show(tester, '![the gate](https://example.com/gate.png) <img src="https://example.com/b.png">');
    expect(find.byType(Image), findsNothing);
    expect(find.textContaining('the gate', findRichText: true), findsOneWidget);
    expect(find.textContaining('<img src=', findRichText: true), findsOneWidget);
  });

  testWidgets('code stands as it is, and its button copies all of it', (tester) async {
    await show(tester, '```dart\nfinal a = 1;\n\n  print("**a**");\n```');
    expect(find.text('dart'), findsOneWidget);
    expect(find.text('final a = 1;\n\n  print("**a**");'), findsOneWidget);
    await tester.tap(find.byType(CopyButton));
    await tester.pump();
    expect(copied, ['final a = 1;\n\n  print("**a**");']);
    expect(find.byIcon(Icons.check), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('a wide table is moved sideways and does not break the page', (tester) async {
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cells = List.generate(8, (i) => 'computer number $i').join(' | ');
    await show(tester, '| $cells |\n|${' ---: |' * 8}\n| $cells |');
    expect(tester.takeException(), isNull);
    final last = find.text('computer number 7', findRichText: true).last;
    expect(tester.getTopLeft(last).dx, greaterThan(360));
    await tester.dragFrom(tester.getTopLeft(find.byType(Table)) + const Offset(40, 20), const Offset(-3000, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopRight(last).dx, lessThanOrEqualTo(360));
    expect(tester.widget<RichText>(last).textAlign, TextAlign.right);
  });

  testWidgets('a table of very many cells is its own text, and no table', (tester) async {
    String table(int columns, int rows) => '|${'a|' * columns}\n|${'-|' * columns}\n${'|b|\n' * rows}';
    final clock = Stopwatch()..start();
    for (final (columns, rows) in [(200, 200), (6, 3000), (61, 1)]) {
      await show(tester, '${table(columns, rows)}\nafter **it**');
      expect(find.byType(Table), findsNothing, reason: '$columns x $rows');
      expect(tester.widget<CodeBlock>(find.byType(CodeBlock)).code, table(columns, rows).trim());
      expect(find.textContaining('after', findRichText: true), findsOneWidget);
    }
    // many small ones are as much work as a big one
    await show(tester, '${table(20, 40)}\n' * 8);
    expect(find.byType(Table), findsNWidgets(3));
    expect(find.byType(CodeBlock), findsNWidgets(5));
    expect(tester.takeException(), isNull);
    expect(clock.elapsed, lessThan(const Duration(seconds: 20)));
    await show(tester, table(6, 40));
    expect(find.byType(Table), findsOneWidget);
  });

  testWidgets('a message of very many small pieces is one piece of words', (tester) async {
    for (final piece in ['- a\n', 'a\n\n', '```\na\n```\n', '[a](http://a.example/) ']) {
      final all = piece * 6000;
      await show(tester, all);
      expect(find.byType(RichText).evaluate().length, lessThan(5), reason: piece);
    }
  });

  testWidgets('lists: numbers go on from where they begin, boxes are ticked or not, and one list may hold another', (tester) async {
    await show(tester, '3. three\n4. four\n   - inside\n\n- [x] done\n- [ ] open');
    for (final w in ['3.', '4.', '•']) {
      expect(find.text(w), findsOneWidget, reason: w);
    }
    expect(tester.getTopLeft(find.text('inside', findRichText: true)).dx, greaterThan(tester.getTopLeft(find.text('four', findRichText: true)).dx));
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
    expect(find.text('done', findRichText: true), findsOneWidget);
  });

  testWidgets('headings, quotes, single line ends, and a line under words that is a line', (tester) async {
    await show(tester, '# Big\n\nfirst\nsecond\n---\n\n> said');
    expect(styleOf(tester, 'Big').fontSize, greaterThan(Role.chat.size));
    expect(find.text('first\nsecond', findRichText: true), findsOneWidget);
    expect(styleOf(tester, 'first\nsecond').fontSize, Role.chat.size);
    expect(find.byType(Divider), findsOneWidget);
    expect(styleOf(tester, 'said').color, T.light.text2);
  });

  testWidgets('Thai words do not lean, they get heavier', (tester) async {
    await show(tester, '*สวัสดี* and *hello*');
    expect(styleOf(tester, 'สวัสดี').fontStyle, isNot(FontStyle.italic));
    expect(styleOf(tester, 'สวัสดี').fontWeight, FontWeight.w600);
    expect(styleOf(tester, 'hello').fontStyle, FontStyle.italic);
  });

  testWidgets('what is made to break it is still shown', (tester) async {
    await show(tester, '${'>' * 400} deep');
    expect(tester.takeException(), isNull);
    expect(find.textContaining('deep', findRichText: true), findsOneWidget);
    await show(tester, '${'- ' * 200}x\n\n${'*' * 999}a\n\n```\nopen');
    expect(tester.takeException(), isNull);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('a step that was cut says so, folded and open', (tester) async {
    const steps = [
      CutStep(id: '1', kind: StepKind.tool, tool: 'Bash', title: 'ls', input: 'a\na\na\na\na\na\na\na\na\na\na', isInputCut: true, output: 'ok'),
      CutStep(id: '2', kind: StepKind.think, text: 'hm', isTextCut: true),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: StepsFold(
              const Bubble(id: 'x', author: Author.oracle, steps: steps),
              picture: (_) async => Uint8List(0),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(StepsFold));
    await tester.pump();
    final cut = find.text('Only the first 4000 letters are here');
    await tester.tap(find.text('Ran ls'));
    await tester.pump();
    expect(cut, findsOneWidget);
    await tester.tap(find.text('Show all'));
    await tester.pump();
    expect(cut, findsOneWidget);
    await tester.ensureVisible(find.text('Thought'));
    await tester.pump();
    await tester.tap(find.text('Thought'));
    await tester.pump();
    expect(cut, findsNWidgets(2));
  });

  test('where a link really goes', () {
    final evil = Uri.parse('https://evil.example');
    for (final w in ['mybank\u2024com', 'mybank\uFF0Ecom', 'bca.co.id', 'see mybank.com']) {
      expect(elsewhere(w, evil), 'evil.example', reason: w);
    }
    for (final w in ['main.cpp', 'notes.docx', 'README.adoc', 'the guide']) {
      expect(elsewhere(w, evil), null, reason: w);
    }
    for (final a in ['https://a.example/x?q=b.example,c.example', 'https://a.example/a,b.example/z']) {
      expect(elsewhere(a, Uri.parse(a)), null, reason: a);
    }
    expect(elsewhere('https://mybank.com@evil.example', Uri.parse('https://mybank.com@evil.example')), 'evil.example');
  });

  testWidgets('a picture that names a place does not hide where its link goes', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: const Scaffold(body: MarkdownView('[![mybank.com](https://x.example/a.png)](https://evil.example)')),
      ),
    );
    expect(find.textContaining('(evil.example)', findRichText: true), findsOneWidget);
  });
}
