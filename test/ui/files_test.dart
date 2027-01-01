import 'dart:io';

// (the packages of the app bring it: here it stands in for the window of the system)
// ignore: depend_on_referenced_packages
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/wire.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/bubble.dart';
import 'package:oc_next/ui/chat_page.dart';
import 'package:oc_next/ui/picking.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

class _Window extends FileSelectorPlatform {
  List<XFile> picks = const [];
  Object? fails;
  final asked = <List<XTypeGroup>?>[];
  @override
  Future<List<XFile>> openFiles({List<XTypeGroup>? acceptedTypeGroups, String? initialDirectory, String? confirmButtonText}) async {
    asked.add(acceptedTypeGroups);
    if (fails case final e?) throw e;
    return picks;
  }
}

void main() {
  late FakeStore store;
  late _Window window;
  setUp(() {
    lang = Lang.en;
    store = FakeStore();
    FileSelectorPlatform.instance = window = _Window();
  });
  tearDown(() => store.dispose());

  Future<void> show(WidgetTester tester, {Size size = const Size(800, 700), double words = 1, Brightness by = Brightness.light}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(by),
        builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: true, textScaler: TextScaler.linear(words)),
          child: w!,
        ),
        home: Builder(
          builder: (context) => ChatPage(store: store, id: Who.job, onPick: (c) => pickInto(context, c)),
        ),
      ),
    );
    await tester.pump();
  }

  Draft film({double? progress, String? sent, bool hasFailed = false}) => Draft.at(
    '/made/up/the gate at night.mov',
    id: 'film',
    name: 'the gate at night.mov',
    size: 1400000000,
    isPicture: false,
    progress: progress,
    sent: sent,
    hasFailed: hasFailed,
  );

  testWidgets('the + offers photos and files, over the button, and files of any kind', (tester) async {
    final c = store.conversation(Who.job);
    window.picks = [
      XFile.fromData(Uint8List.fromList([1, 2]), path: ''),
    ];
    await show(tester);
    final plus = tester.getTopLeft(find.byIcon(Icons.add)).dy;
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Photos and videos'), findsOneWidget);
    expect(tester.getBottomLeft(find.text('Files')).dy, lessThan(plus));
    expect(tester.getSize(find.ancestor(of: find.text('Files'), matching: find.byType(InkWell)).first).height, greaterThanOrEqualTo(44));
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(window.asked.single, isEmpty, reason: 'any kind');
    expect(c.files, hasLength(1));
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('whoever closes the choice picks nothing', (tester) async {
    await show(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(400, 100));
    await tester.pumpAndSettle();
    expect(window.asked, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a file that cannot be opened is said as a file', (tester) async {
    window.fails = Exception('no');
    await show(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(find.text('That file could not be opened. Pick it again.'), findsOneWidget);
  });

  test('a small one is read, a large one stays where it lies, and of several that fail none is taken', () async {
    final folder = Directory.systemTemp.createTempSync('picks');
    addTearDown(() => folder.deleteSync(recursive: true));
    final small = File('${folder.path}/notes.pdf')..writeAsBytesSync([1, 2, 3]);
    // (closed again: Windows deletes nothing that is still open)
    File sized(String name, int size) {
      final f = File('${folder.path}/$name');
      f.openSync(mode: FileMode.write)
        ..truncateSync(size)
        ..closeSync();
      return f;
    }

    final large = sized('gate.mov', (8 << 20) + 1);
    final c = store.conversation(Who.job);
    await putInto(c, [XFile(small.path), XFile(large.path)], isCopy: true);
    expect(c.files[0].bytes, [1, 2, 3]);
    expect((c.files[1].bytes, c.files[1].path, c.files[1].size, c.files[1].isCopy), (null, large.path, (8 << 20) + 1, true));
    // what a phone copied for this app goes when it is not needed, and the large one is needed still
    for (var i = 0; i < 100 && small.existsSync(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect((small.existsSync(), large.existsSync()), (false, true));
    small.writeAsBytesSync([1]);
    await expectLater(putInto(c, [XFile(small.path), XFile('${folder.path}/none')], isCopy: false), throwsA(isA<PickTrouble>()));
    expect(c.files, hasLength(2));
    await putInto(c, [XFile(small.path)], isCopy: false);
    expect(small.existsSync(), isTrue, reason: 'on a desktop it is the person\'s own');
    final huge = sized('night.mov', (2 << 30) + 1);
    await expectLater(
      putInto(c, [XFile(huge.path), XFile(small.path)], isCopy: false),
      throwsA(isA<PickTrouble>().having((e) => e.words, 'why', contains('2 GB'))),
    );
    expect(c.files, hasLength(3));
  });

  testWidgets('why nothing was picked is seen without a line, too', (tester) async {
    window.fails = Exception('no');
    store.change(() => store.link = const Link(LinkState.offline));
    await show(tester);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Files'));
    await tester.pumpAndSettle();
    expect(find.text('That file could not be opened. Pick it again.'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Close'));
    await tester.pump();
    expect(find.textContaining('No connection to your Mac'), findsOneWidget);
  });

  for (final (size, words) in const [(Size(320, 568), 2.0), (Size(800, 700), 1.0)]) {
    for (final by in Brightness.values) {
      testWidgets('how far a film is, at $size, ${by.name}', (tester) async {
        final c = store.conversation(Who.job);
        c.change(() => c.files = [film(progress: 0.405)]);
        await show(tester, size: size, words: words, by: by);
        expect(tester.takeException(), isNull);
        expect(find.textContaining('40 %'), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(r'the gate at night\.mov, 1\.4 GB · 40 %, on its way')), findsOneWidget);
        c.change(() => c.files = [film(hasFailed: true)]);
        await tester.pump();
        expect(find.textContaining('Not at the Mac'), findsOneWidget);
        c.change(() => c.files = [film(sent: 'x')]);
        await tester.pump();
        expect(find.text('1.4 GB'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('Remove the gate at night.mov'));
        await tester.pump();
        expect(c.files, isEmpty);
      });
    }
  }

  testWidgets('Send while it is on its way: the words stay, and the button says what it waits for', (tester) async {
    final c = store.conversation(Who.job);
    c.change(() => c.files = [film(progress: 0.1)]);
    await show(tester);
    await tester.enterText(find.byType(TextField), 'Who came in?');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pump();
    expect(find.bySemanticsLabel('Goes out when the file is ready'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsNothing);
    expect(find.text('Who came in?'), findsOneWidget);
  });

  testWidgets('a picture out of the keyboard of a phone goes along', (tester) async {
    await show(tester);
    final field = tester.widget<TextField>(find.byType(TextField));
    field.contentInsertionConfiguration!.onContentInserted(KeyboardInsertedContent(mimeType: 'image/png', uri: 'content://x', data: pngWide));
    await tester.pump();
    expect(store.conversation(Who.job).files.single.name, 'picture.png');
  });

  testWidgets('files in a transcript: the name and the kind', (tester) async {
    final c = store.conversation(Who.job);
    c.change(
      () => c.bubbles = [
        Bubble(
          id: 'f',
          author: Author.me,
          at: store.now,
          files: const [
            Attached(name: 'gate.mov', progress: 0.5),
            Attached(name: 'PDF'),
            Attached(name: 'sun.csv'),
            Attached(name: 'LICENSE'),
          ],
        ),
      ],
    );
    await show(tester, size: const Size(320, 700), words: 2);
    expect(tester.takeException(), isNull);
    for (final words in ['gate.mov', 'Video · MOV · 50 %', 'PDF', 'Table · CSV', 'File']) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
  });

  test('how large, in the words of the systems', () {
    expect(
      [
        for (final n in [12, 640000, 4200000, 1400000000]) sizeWords(n),
      ],
      ['12 B', '640 KB', '4.2 MB', '1.4 GB'],
    );
    expect(
      [
        for (final n in ['a.PDF', 'a.tar.gz', 'a', '.env', 'a.somethinglong']) kindOf(n).words,
      ],
      ['PDF', 'Archive · GZ', 'File', 'File · ENV', 'File'],
    );
  });
}
