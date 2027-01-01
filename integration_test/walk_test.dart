// ignore_for_file: avoid_print
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:oc_next/app.dart';
import 'package:oc_next/door/wire.dart' show Json;
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/pairing.dart';
import 'package:oc_next/words.dart';

import '../test/support/fake_door.dart';

/// Walks through the whole app on a real system, against a made-up Mac (tool/made-up-mac.sh), and takes pictures.
///   flutter test integration_test -d macos --dart-define=DOOR=http://127.0.0.1:47993
/// Never against a real Mac: it writes to an oracle there. The pictures lie in the folder it prints, or in SHOTS.
///
/// Where no Mac can be, on Windows and Linux, it brings one along: a door in Dart that tells what the made-up Mac once told.
///   flutter test integration_test -d linux --dart-define=FIXTURES=\$PWD/test/fixtures
const _door = String.fromEnvironment('DOOR'), _fixtures = String.fromEnvironment('FIXTURES'), _shots = String.fromEnvironment('SHOTS');

/// A Mac that answers every message, and where Homekeeper asks something.
Future<String> _bringMac() async {
  Json read(String name) => jsonDecode(File('$_fixtures/$name.json').readAsStringSync()) as Json;
  const river = '00000000-0000-4000-8000-000000000004', keeper = '00000000-0000-4000-8000-000000000006';
  final mac = await FakeDoor.open(), news = read('news');
  mac.list = news;
  for (final id in [river, keeper]) {
    mac.talks[id] = (read('talk${id[id.length - 1]}')['messages'] as List).cast<Json>().take(2).toList();
  }
  mac.menus[keeper] = menu('What goes up first?', ["Only today's changes", 'Everything', 'Nothing yet']);
  final who = (news['bodies'] as List).cast<Json>().firstWhere((b) => b['id'] == river);
  var answered = 0;
  Timer.periodic(const Duration(milliseconds: 300), (_) {
    while (answered < mac.posts('/one/say').length) {
      answered++;
      final now = DateTime.now().millisecondsSinceEpoch.toDouble();
      // (what was said the door has written down itself)
      mac.talks[river]!.add(message('assistant', 'a$answered', 'Got it. The gate is shut.', at: now));
      mac.push({
        'bodies': [
          {...who, 'size': (who['size'] as num) + answered, 'changed': now},
        ],
      });
    }
  });
  return '${mac.client().base}';
}

/// also where a name and its place stand in one text
Finder words(String s) => find.textContaining(s, findRichText: true);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final shots = Directory(_shots.isEmpty ? '${Directory.systemTemp.path}/oc-next-walk' : _shots)..createSync(recursive: true);

  Future<void> shot(WidgetTester t, String name) async {
    await t.pump(const Duration(milliseconds: 400));
    if (Platform.isIOS || Platform.isAndroid) {
      // whoever runs this takes the picture from outside, with the bars of the system on it
      print('SHOT $name');
      for (var i = 0; i < 15; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      return;
    }
    final view = RendererBinding.instance.renderViews.first;
    // ignore: invalid_use_of_protected_member
    final layer = view.layer! as OffsetLayer;
    final image = await layer.toImage(Offset.zero & (view.size * view.flutterView.devicePixelRatio));
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('${shots.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  }

  /// A ring that turns never settles, so this looks again and again until it is there.
  Future<void> until(WidgetTester t, Finder f, {int seconds = 20}) async {
    for (var i = 0; i < seconds * 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (f.evaluate().isNotEmpty) return;
    }
    await shot(t, 'not-there');
    fail('not there after $seconds s: $f');
  }

  /// Straight into the field: a window behind others gets no keys, not even those of a test.
  Future<void> write(WidgetTester t, Finder field, String words) async {
    final f = t.widget<TextField>(field);
    f.controller!.text = words;
    f.onChanged?.call(words);
    await t.pump(const Duration(milliseconds: 200));
  }

  testWidgets('from the address to an answer', (t) async {
    expect(_door + _fixtures, isNotEmpty, reason: 'DOOR says which made-up Mac, or FIXTURES what one tells');
    final door = _door.isEmpty ? await _bringMac() : _door;
    // on a desktop the window may lie behind others: the system calls it hidden then, and nothing would be drawn
    SystemChannels.lifecycle.setMessageHandler((_) async => null);
    // ignore: invalid_use_of_protected_member
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final vault = MemoryVault(), isWide = t.view.physicalSize.width / t.view.devicePixelRatio >= 640;
    await t.pumpWidget(OneApp(vault: vault, keep: MemoryKeep(), looks: MemoryKeep()));
    lang = Lang.en;
    await until(t, find.byType(TextField));
    await shot(t, '1-connect');

    // a wrong key says so, and nothing is kept
    await write(t, find.byType(TextField).first, door);
    await write(t, find.byType(TextField).last, 'not-the-key');
    await t.tap(find.text('Connect'));
    await until(t, words('does not know this device'));
    await shot(t, '2-wrong-key');
    expect(await vault.read(), isNull);

    await write(t, find.byType(TextField).last, 'stage');
    await t.tap(find.text('Connect'));
    await until(t, words('Petkeeper'));
    await shot(t, '3-list');

    await t.tap(words('River').first);
    await until(t, words('4 cm'));
    await until(t, find.byType(TextField));
    await shot(t, '4-chat');

    await write(t, find.byType(TextField).last, 'Is the gate shut?');
    await shot(t, '5-words');
    await t.tap(find.byIcon(Icons.arrow_upward));
    await until(t, words('Is the gate shut?'));
    await shot(t, '6-sent');
    await until(t, words('Got it.'));
    await t.pump(const Duration(seconds: 2));
    await shot(t, '7-answer');
    // once, and only once
    expect(words('Is the gate shut?'), findsOneWidget);

    if (!isWide) {
      await t.binding.handlePopRoute();
      // (until the chat has moved away a tap lands on it)
      await t.pump(const Duration(milliseconds: 200));
      await t.pump(const Duration(seconds: 1));
    }
    await until(t, words('Homekeeper'));
    await t.tap(words('Homekeeper').first);
    await until(t, words('asks you to pick'));
    await shot(t, '8-question');

    // the pages beside the chats. A made-up door without them (Windows, Linux) has less to show, and the walk goes where there is a way
    Future<void> settle() async {
      await t.pump(const Duration(milliseconds: 200));
      await t.pump(const Duration(seconds: 1));
    }

    Future<void> back() async {
      if (isWide) return;
      await t.binding.handlePopRoute();
      await settle();
    }

    Future<bool> goTo(String way) async {
      if (!isWide) {
        await t.tap(find.byTooltip('More').first);
        await settle();
      }
      final there = isWide ? find.byTooltip(way) : find.text(way);
      if (there.evaluate().isEmpty) {
        await back();
        return false;
      }
      await t.tap(there.first);
      await settle();
      return true;
    }

    await back();
    for (final (name, way) in [('9-missions', 'Missions'), ('10-rooms', 'Rooms'), ('11-canvas', 'Your canvas')]) {
      if (!await goTo(way)) continue;
      await t.pump(const Duration(seconds: 2));
      await shot(t, name);
      await back();
    }
    await t.tap(find.byTooltip('Show as a tree, by computer'));
    await settle();
    await shot(t, '12-tree');
    await t.tap(find.byTooltip('Show as a list'));
    await settle();
    await t.tap(words('Pigment').first);
    await settle();
    // (where there is room they stand there already)
    if (words('Folder').evaluate().isEmpty) {
      // (a slim head has no button for them: one taps the name)
      final button = find.byTooltip('Details');
      await t.tap(button.evaluate().isNotEmpty ? button.first : words('Pigment').hitTestable().first);
    }
    await until(t, words('Folder'));
    await settle();
    await shot(t, '13-details');
    final canvas = find.text('Pigment’s canvas');
    if (canvas.evaluate().isNotEmpty) {
      await t.ensureVisible(canvas.first);
      await settle();
      await t.tap(canvas.first);
      await t.pump(const Duration(seconds: 3));
      await shot(t, '15-canvas-pigment');
      await back();
    }
    for (var i = 0; i < 4 && find.byTooltip('New session').hitTestable().evaluate().isEmpty; i++) {
      await back();
    }
    await t.tap(find.byTooltip('New session'));
    await t.pump(const Duration(seconds: 3));
    await shot(t, '14-new');
    expect(t.takeException(), isNull);
    print('PICTURES ${shots.path}');
  });
}
