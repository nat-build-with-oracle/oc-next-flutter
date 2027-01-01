import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:oc_next/app.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/pairing.dart';
import 'package:oc_next/ui/rooms_page.dart';
import 'package:oc_next/words.dart';

/// Oracle Desk against a made-up Mac, as walk_test.dart does it with Oracle One; never against a real one.
const _door = String.fromEnvironment('DOOR'), _shots = String.fromEnvironment('SHOTS');

Finder words(String s) => find.textContaining(s, findRichText: true);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final shots = Directory(_shots.isEmpty ? '${Directory.systemTemp.path}/oc-next-walk' : _shots)..createSync(recursive: true);

  Future<void> shot(WidgetTester t, String name) async {
    await t.pump(const Duration(milliseconds: 300));
    final view = RendererBinding.instance.renderViews.first;
    // ignore: invalid_use_of_protected_member
    final layer = view.layer! as OffsetLayer;
    final image = await layer.toImage(Offset.zero & (view.size * view.flutterView.devicePixelRatio));
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('${shots.path}/desk-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
  }

  Future<void> until(WidgetTester t, Finder what) async {
    for (var i = 0; i < 300; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (what.evaluate().isNotEmpty) return;
    }
    fail('not there: $what');
  }

  testWidgets('from the one number to a chat', (t) async {
    expect(_door, isNotEmpty, reason: 'DOOR says which made-up Mac');
    SystemChannels.lifecycle.setMessageHandler((_) async => null);
    // ignore: invalid_use_of_protected_member
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(
      OneApp(
        vault: MemoryVault(Pairing(address: Uri.parse(_door), key: 'stage')),
        keep: MemoryKeep(),
        looks: MemoryKeep(),
        isDesk: true,
      ),
    );
    lang = Lang.en;
    await until(t, words('computers'));
    await until(t, words('Petkeeper'));
    await shot(t, '1-computers');
    await t.tap(find.text('attic').last);
    await shot(t, '2-unfolded');
    await t.tap(find.byIcon(Icons.group_outlined));
    await shot(t, '3-teams');
    await t.tap(find.byIcon(Icons.work_outline));
    await shot(t, '4-works');
    await t.tap(words('Homekeeper').first);
    await until(t, words('asks you to pick'));
    await shot(t, '5-chat');
    await t.tap(find.byTooltip('Rooms'));
    await until(t, find.byType(RoomsPage));
    await t.pump(const Duration(milliseconds: 600));
    await shot(t, '6-rooms');
    await t.tap(find.byTooltip('Back').last);
    await until(t, words('asks you to pick'));
    // (a page that still slides away takes no press)
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final task = find.byType(TextField).evaluate().length;
    await t.tap(find.byTooltip('New session').first);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(TextField).evaluate().length, greaterThan(task), reason: 'the form of a new session stands there');
    await shot(t, '7-new');
  });
}
