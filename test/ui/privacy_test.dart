import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/ui/connect_page.dart';
import 'package:oc_next/ui/privacy_page.dart';
import 'package:oc_next/words.dart';

void main() {
  tearDown(() => lang = Lang.en);

  test('the app says what the page on the web says, in both languages', () {
    final web = File('site/app/content.ts').readAsStringSync();
    for (lang in Lang.values) {
      expect(web, contains(PrivacyPage.title));
      expect(web, contains(PrivacyPage.lead));
      for (final p in PrivacyPage.parts) {
        expect(web, contains(p.head));
        expect(web, contains(p.text));
      }
    }
    // and nothing is missing here
    final there = web.substring(web.indexOf('export const privacy = ['));
    expect('head: both('.allMatches(there.substring(0, there.indexOf('\n]'))).length, PrivacyPage.parts.length);
  });

  testWidgets('it is one tap away from the first page, and back leads there', (t) async {
    lang = Lang.en;
    await t.pumpWidget(MaterialApp(home: ConnectPage(onPaired: (_) async {})));
    await t.ensureVisible(find.text('Privacy policy'));
    await t.tap(find.text('Privacy policy'));
    await t.pumpAndSettle();
    expect(find.text('What Google gets on Android'), findsOneWidget);
    expect(find.text(PrivacyPage.onTheWeb), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(find.text('Connect'), findsOneWidget);
  });
}
