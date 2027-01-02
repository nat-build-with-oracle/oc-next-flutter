import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:oc_next/app.dart';
import 'package:oc_next/demo/demo_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/pairing.dart';
import 'package:oc_next/ui/home.dart';

/// Walks through the made-up oracles on a real Android and takes the pictures for the store (.github/workflows/pictures.yml).
///   flutter drive --driver=test_driver/pictures.dart --target=integration_test/pictures_test.dart --dart-define=KIND=phone
const _kind = String.fromEnvironment('KIND', defaultValue: 'phone');

void main() {
  final on = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('pictures', (t) async {
    // (not pumpAndSettle: the ring of a working oracle turns)
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 120));
      }
    }

    Future<void> shoot(String name) async {
      await settle();
      await on.takeScreenshot('$_kind-$name');
      expect(t.takeException(), isNull, reason: name);
    }

    await t.pumpWidget(OneApp(vault: MemoryVault(), keep: MemoryKeep(), looks: MemoryKeep()));
    await on.convertFlutterSurfaceToImage();
    await shoot('0-connect');
    final look = find.text('Look around without a Mac');
    await t.ensureVisible(look);
    await settle();
    await t.tap(look);
    await shoot('1-list');
    final store = t.widget<Home>(find.byType(Home)).store;
    expect(store, isA<DemoStore>());

    Future<void> open(String line, String name) async {
      await t.tap(find.textContaining(line).first);
      await shoot(name);
    }

    Future<void> back() async {
      if (_kind != 'phone') return;
      await on.handlePopRoute();
      await settle();
    }

    await open('Which colour', '2-question');
    await t.tap(find.text('Blue').first);
    await settle();
    await back();
    await open('The table is in this chat', '3-answer');
    await back();
    await open('rm -r build', '4-approval');
    await back();
    await open('Running the tests', '5-work');
    await back();
    if (_kind != 'phone') return;
    for (final (i, page) in ['Missions', 'Rooms', 'Your canvas'].indexed) {
      await t.tap(find.byTooltip('More').first);
      await settle();
      await t.tap(find.text(page).last);
      await shoot('${6 + i}-${page.split(' ').last.toLowerCase()}');
      await back();
    }
    // (not for the store: to see them on a real Android)
    await t.tap(find.byTooltip('Settings').first);
    await shoot('9-settings');
    await t.ensureVisible(find.text('Privacy policy'));
    await settle();
    await t.tap(find.text('Privacy policy'));
    await shoot('9-privacy');
  });
}
