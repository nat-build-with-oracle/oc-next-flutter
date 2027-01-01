import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/door/wire.dart';
import 'package:oc_next/state/pairing.dart';
import 'package:oc_next/ui/connect_page.dart';
import 'package:oc_next/words.dart';

const _link = 'https://studio.example.ts.net:4749/?pair=madeUpKey123', _hello = Hello(app: 'one', machine: 'studio');

/// A camera without a camera.
class _Camera extends MobileScannerPlatform {
  final sees = StreamController<BarcodeCapture?>.broadcast();
  MobileScannerException? fails;
  StartOptions? asked;
  bool isOn = false;
  @override
  Stream<BarcodeCapture?> get barcodesStream => sees.stream;
  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();
  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();
  @override
  Widget buildCameraView() => const SizedBox.expand();
  @override
  Future<MobileScannerViewAttributes> start(StartOptions o) async {
    if (fails case final f?) throw f;
    asked = o;
    isOn = true;
    return const MobileScannerViewAttributes(cameraDirection: CameraFacing.back, currentTorchMode: TorchState.unavailable, size: Size(100, 100));
  }

  @override
  Future<void> stop() async => isOn = false;
  @override
  Future<void> dispose() async => isOn = false;
  void shows(String words) => sees.add(
    BarcodeCapture(
      barcodes: [Barcode(rawValue: words, format: BarcodeFormat.qrCode)],
    ),
  );
}

void main() {
  setUp(() => lang = Lang.en);

  Future<List<Pairing>> show(WidgetTester t, {Future<Hello> Function(Pairing)? tries, Future<void> Function(Pairing)? onPaired, Uri? again}) async {
    final paired = <Pairing>[];
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: ConnectPage(tries: tries ?? (_) async => _hello, onPaired: onPaired ?? (p) async => paired.add(p), again: again),
      ),
    );
    return paired;
  }

  final address = find.byType(TextField).first, key = find.byType(TextField).last;
  String words(WidgetTester t, Finder f) => t.widget<TextField>(f).controller!.text;
  Future<void> connect(WidgetTester t) async {
    await t.ensureVisible(find.text('Connect'));
    await t.tap(find.text('Connect'));
    await t.pump();
  }

  testWidgets('a pasted link is taken apart, and its key stands nowhere in the open', (t) async {
    final paired = await show(t);
    await t.enterText(address, 'Here: $_link');
    await t.pump();
    expect(words(t, address), 'https://studio.example.ts.net:4749');
    expect(words(t, key), 'madeUpKey123');
    expect(t.widget<TextField>(key).obscureText, isTrue);
    expect(find.textContaining('madeUpKey123', findRichText: true).evaluate().where((e) => e.widget is Text || e.widget is RichText), isEmpty);
    await connect(t);
    expect(paired.single.key, 'madeUpKey123');
  });

  testWidgets('a link typed letter by letter is left alone until it is finished', (t) async {
    final paired = await show(t);
    const begun = 'https://studio.example.ts.net:4749/?pair=';
    await t.enterText(address, begun);
    await t.enterText(address, '${begun}m');
    expect(words(t, address), '${begun}m');
    expect(words(t, key), isEmpty);
    await connect(t);
    expect(paired.single.key, 'm');
    expect(words(t, address), 'https://studio.example.ts.net:4749');
  });

  testWidgets('the paste button connects by itself, and does not show what is no link', (t) async {
    String lies = 'a secret of somebody';
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async => c.method == 'Clipboard.getData' ? {'text': lies} : null);
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final paired = await show(t);
    await t.tap(find.byTooltip('Paste the link'));
    await t.pump();
    expect(find.textContaining('That is not an address'), findsOneWidget);
    expect(words(t, address), isEmpty);
    lies = _link;
    await t.tap(find.byTooltip('Paste the link'));
    await t.pump();
    expect(paired.single.address.host, 'studio.example.ts.net');
  });

  testWidgets('an address and a key by hand; without the key nobody is asked', (t) async {
    final asked = <Pairing>[];
    final paired = await show(
      t,
      tries: (p) async {
        asked.add(p);
        return _hello;
      },
    );
    await t.enterText(address, 'studio.example.ts.net');
    await connect(t);
    expect(find.textContaining('The key is missing'), findsOneWidget);
    expect(asked, isEmpty);
    await t.enterText(key, ' madeUpKey123 ');
    await connect(t);
    expect((asked.single.key, '${asked.single.address}'), ('madeUpKey123', 'https://studio.example.ts.net:4749'));
    expect(paired, hasLength(1));
  });

  testWidgets('each trouble has words of its own in both languages, and nothing is paired', (t) async {
    final seen = <String>{};
    for (final l in Lang.values) {
      lang = l;
      for (final k in TroubleKind.values) {
        seen.add(connectWords(DoorTrouble(k)));
      }
    }
    expect(seen, hasLength(TroubleKind.values.length * 2));
    lang = Lang.en;
    var kind = TroubleKind.shut;
    final paired = await show(t, tries: (_) async => throw DoorTrouble(kind));
    await t.enterText(address, _link);
    for (kind in TroubleKind.values) {
      await connect(t);
      await t.pump();
      expect(find.text(connectWords(DoorTrouble(kind))), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);
    }
    expect(paired, isEmpty);
    expect(connectWords(const DoorTrouble(TroubleKind.refused, message: 'not today')), contains('not today'));
  });

  testWidgets('while it asks nothing can be pressed twice; whoever left is not paired', (t) async {
    final answer = Completer<Hello>();
    var asked = 0;
    final paired = await show(
      t,
      tries: (_) {
        asked++;
        return answer.future;
      },
    );
    await t.enterText(address, _link);
    await connect(t);
    expect(find.text('Connecting…'), findsOneWidget);
    await t.tap(find.text('Connecting…'), warnIfMissed: false);
    expect(asked, 1);
    expect(t.widget<TextField>(key).enabled, isFalse);
    await t.pumpWidget(const SizedBox());
    answer.complete(_hello);
    await t.pump();
    expect(paired, isEmpty);
  });

  testWidgets('a device that cannot keep the key says so, without the key', (t) async {
    await show(t, onPaired: (_) async => throw const VaultTrouble());
    await t.enterText(address, _link);
    await connect(t);
    await t.pump();
    expect(find.textContaining('could not keep the key'), findsOneWidget);
  });

  testWidgets('a Mac that forgot this device', (t) async {
    await show(t, again: Uri.parse('https://studio.example.ts.net:4749'));
    expect(words(t, address), 'https://studio.example.ts.net:4749');
    expect(find.textContaining('does not know this device'), findsOneWidget);
  });

  testWidgets('back without a new key, also with the back of the system, and not while it asks', (t) async {
    var backs = 0;
    final answer = Completer<Hello>();
    await t.pumpWidget(
      MaterialApp(
        home: ConnectPage(onPaired: (_) async {}, tries: (_) => answer.future, again: Uri.parse('https://studio.example.ts.net:4749'), onBack: () => backs++),
      ),
    );
    await t.tap(find.byTooltip('Back'));
    await t.binding.handlePopRoute();
    expect(backs, 2);
    await t.enterText(key, 'madeUpKey123');
    await connect(t);
    await t.tap(find.byTooltip('Back'));
    await t.binding.handlePopRoute();
    expect(backs, 2);
    answer.complete(_hello);
    await t.pump();
  });

  testWidgets('the camera only where there is one for it', (t) async {
    await show(t);
    final has = const {TargetPlatform.iOS, TargetPlatform.android, TargetPlatform.macOS}.contains(defaultTargetPlatform);
    expect(find.text('Scan the code'), has ? findsOneWidget : findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  group('scanning', () {
    late _Camera camera;
    setUp(() => MobileScannerPlatform.instance = camera = _Camera());
    Future<void> scan(WidgetTester t) async {
      await t.tap(find.text('Scan the code'));
      await t.pumpAndSettle();
    }

    testWidgets('takes the code of the Mac, leaves any other alone, and lets go of the camera', (t) async {
      final paired = await show(t);
      await scan(t);
      expect(camera.isOn, isTrue);
      expect(camera.asked!.formats, [BarcodeFormat.qrCode]);
      camera.shows('https://garden.example/menu');
      await t.pump();
      await t.pump();
      expect(find.textContaining('That code is not from Oracle One'), findsOneWidget);
      expect(paired, isEmpty);
      camera.shows(_link);
      camera.shows(_link);
      await t.pumpAndSettle();
      expect(paired.single.key, 'madeUpKey123');
      expect(camera.isOn, isFalse);
    });

    testWidgets('the camera is off while nobody looks', (t) async {
      await show(t);
      await scan(t);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump();
      expect(camera.isOn, isFalse);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pump();
      expect(camera.isOn, isTrue);
    });

    testWidgets('a camera that may not be used says what to do', (t) async {
      camera.fails = const MobileScannerException(errorCode: MobileScannerErrorCode.permissionDenied);
      await show(t);
      await scan(t);
      expect(find.textContaining('Allow the camera in Settings'), findsOneWidget);
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      expect(find.text('Connect'), findsOneWidget);
    });
  });

  for (final l in Lang.values) {
    testWidgets('fits the smallest window with large letters: ${l.name}', (t) async {
      lang = l;
      t.view.physicalSize = const Size(380, 560);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await show(t, again: Uri.parse('https://studio.example.ts.net:4749'));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('after a wrong key another one can be typed, and it goes in', (t) async {
    final tried = <String>[];
    final paired = await show(
      t,
      tries: (p) async {
        tried.add(p.key);
        if (p.key != 'stage') throw const DoorTrouble(TroubleKind.unpaired, status: 401);
        return _hello;
      },
    );
    await t.enterText(find.byType(TextField).first, 'https://studio.example.ts.net:4749');
    for (final k in ['wrong', 'stage']) {
      await t.enterText(find.byType(TextField).last, k);
      await t.tap(find.text('Connect'));
      await t.pumpAndSettle();
    }
    expect(tried, ['wrong', 'stage']);
    expect(paired.single.key, 'stage');
  });
}
