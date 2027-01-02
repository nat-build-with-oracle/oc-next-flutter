import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/ui/arrows.dart';
import 'package:oc_next/ui/connect_page.dart';
import 'package:oc_next/ui/home.dart';
import 'package:oc_next/ui/theme.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

/// Somebody on a sofa with a remote control: five keys, and no way to touch.
void main() {
  setUp(() => lang = Lang.en);
  final tv = TargetPlatformVariant.only(TargetPlatform.android);

  Future<void> show(WidgetTester t, Widget page) async {
    t.view
      ..physicalSize = const Size(960, 540)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(theme: appTheme(Brightness.light), home: page));
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, LogicalKeyboardKey key) async {
    await t.sendKeyEvent(key);
    await t.pumpAndSettle();
  }

  bool isInField() => primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() != null || primaryFocus?.context?.widget is EditableText;

  testWidgets('from the first press the arrows lead to a chat, past the search, and OK opens it', (t) async {
    final s = FakeStore();
    await show(t, Home(store: s, onDisconnect: () {}, chat: (_, id, ways) => Text('chat $id')));
    expect(s.open, isNull);
    final been = <FocusNode>[];
    for (var i = 0; i < 6; i++) {
      await press(t, LogicalKeyboardKey.arrowDown);
      been.add(primaryFocus!);
    }
    // each press goes on (the list moves along under the last row), and nobody stays in the field
    for (var i = 1; i < been.length; i++) {
      expect(been[i], isNot(been[i - 1]), reason: 'press ${i + 1}');
    }
    expect(isInField(), isFalse);
    await press(t, LogicalKeyboardKey.select);
    expect(s.open, isNotNull);
  }, variant: tv);

  testWidgets('from the chat beside the list an arrow leads back to the list', (t) async {
    final s = FakeStore();
    await show(
      t,
      Home(
        store: s,
        onDisconnect: () {},
        chat: (_, id, ways) => Center(
          child: TextButton(onPressed: () {}, child: Text('in $id')),
        ),
      ),
    );
    await press(t, LogicalKeyboardKey.arrowDown);
    await press(t, LogicalKeyboardKey.select);
    final button = find.byType(TextButton);
    bool isInChat() => t.getRect(button).contains(primaryFocus!.rect.center);
    await press(t, LogicalKeyboardKey.arrowRight);
    expect(isInChat(), isTrue);
    await press(t, LogicalKeyboardKey.arrowLeft);
    expect(isInChat(), isFalse);
    expect(primaryFocus, isNot(isA<FocusScopeNode>()));
    expect(primaryFocus!.rect.right, lessThan(t.getRect(button).left));
  }, variant: tv);

  testWidgets('the first screen can be walked through, its fields too', (t) async {
    isTelevision = true;
    addTearDown(() => isTelevision = false);
    await show(t, ConnectPage(onPaired: (_) async {}));
    expect(find.text('Scan the code'), findsNothing);
    final been = <FocusNode>{};
    for (var i = 0; i < 8; i++) {
      await press(t, LogicalKeyboardKey.arrowDown);
      been.add(primaryFocus!);
    }
    expect(been.length, greaterThanOrEqualTo(3));
    expect(isInField(), isFalse);
  }, variant: tv);

  testWidgets('elsewhere an arrow in a field stays with the caret', (t) async {
    final s = FakeStore();
    await show(t, Home(store: s, onDisconnect: () {}, chat: (_, id, ways) => Text('chat $id')));
    await t.tap(find.byType(TextField).first);
    await t.pumpAndSettle();
    await press(t, LogicalKeyboardKey.arrowDown);
    expect(isInField(), isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
