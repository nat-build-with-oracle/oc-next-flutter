import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/app.dart';
import 'package:oc_next/door/door.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/pairing.dart';
import 'package:oc_next/ui/connect_page.dart';
import 'package:oc_next/ui/home.dart';

/// A safe that can be locked.
class _Vault extends MemoryVault {
  _Vault([super.kept]);
  bool isLocked = false;
  Completer<void>? wait;
  int asked = 0;
  @override
  Future<Pairing?> read() {
    asked++;
    return super.read();
  }

  @override
  Future<void> clear([Uri? at]) async {
    await wait?.future;
    if (isLocked) throw const VaultTrouble();
    await super.clear(at);
  }

  /// it gives what it has, and takes nothing new
  bool isFull = false;
  @override
  Future<void> write(Pairing p, {Uri? instead}) async {
    if (isFull) throw const VaultTrouble();
    await super.write(p, instead: instead);
  }
}

Pairing _mac(String name, [String key = 'old']) => Pairing(address: Uri.parse('https://$name.example.ts.net:4749'), key: key);

/// From the key to the list and back out. Nobody answers here: a test has no network.
void main() {
  late _Vault vault;
  late MemoryKeep keep, looks;
  setUp(() {
    vault = _Vault(_mac('studio'));
    keep = MemoryKeep();
    looks = MemoryKeep();
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> start(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(OneApp(vault: vault, keep: keep, looks: looks));
    await settle(t);
    addTearDown(() => t.pumpWidget(const SizedBox()));
  }

  Home home(WidgetTester t) => t.widget<Home>(find.byType(Home));
  ConnectPage connect(WidgetTester t) => t.widget<ConnectPage>(find.byType(ConnectPage));
  String draft(WidgetTester t) => home(t).store.conversation('a').draft;

  Future<void> pair(WidgetTester t, Pairing p) async {
    unawaited(connect(t).onPaired(p));
    await settle(t);
  }

  Future<void> writeAndPairAgain(WidgetTester t) async {
    await start(t);
    home(t).store.conversation('a').draft = 'half a sentence';
    home(t).onPairAgain!();
    await settle(t);
    expect('${connect(t).again}', 'https://studio.example.ts.net:4749');
  }

  testWidgets('pairing again with the same Mac: what was written here goes on', (t) async {
    await writeAndPairAgain(t);
    await pair(t, _mac('studio', 'new'));
    expect(draft(t), 'half a sentence');
    expect((await vault.read())!.key, 'new');
  });

  testWidgets('a safe that may ask for a password is not opened before the window stands, and the window says what it waits for', (t) async {
    final stands = Completer<void>();
    await t.pumpWidget(OneApp(vault: vault, keep: keep, looks: looks, stands: () => stands.future));
    await settle(t);
    addTearDown(() => t.pumpWidget(const SizedBox()));
    expect(vault.asked, 0);
    expect(find.textContaining('log in to this computer'), findsOneWidget);
    stands.complete();
    await settle(t);
    expect(vault.asked, 1);
    expect(find.byType(Home), findsOneWidget);
  });

  testWidgets('there is a way back without a new key', (t) async {
    await writeAndPairAgain(t);
    await t.tap(find.byTooltip('Back'));
    await settle(t);
    expect(draft(t), 'half a sentence');
    expect((await vault.read())!.key, 'old');
  });

  testWidgets('another Mac gets nothing of it', (t) async {
    await writeAndPairAgain(t);
    await pair(t, _mac('attic'));
    expect(draft(t), isEmpty);
    expect('${keep.of(_mac('attic').address).all}', isNot(contains('half a sentence')));
    // and who comes back to the first one finds it there
    home(t).onPairAgain!();
    await settle(t);
    await pair(t, _mac('studio', 'new'));
    expect(draft(t), 'half a sentence');
  });

  testWidgets('a pairing that was lost: the same Mac goes on, another one gets nothing', (t) async {
    await start(t);
    home(t).store.conversation('a').draft = 'half a sentence';
    await t.pumpWidget(const SizedBox());
    await vault.clear();
    await start(t);
    expect(connect(t).again, isNull);
    await pair(t, _mac('studio', 'new'));
    expect(draft(t), 'half a sentence');
    await t.pumpWidget(const SizedBox());
    await vault.clear();
    await start(t);
    await pair(t, _mac('attic'));
    expect(draft(t), isEmpty);
  });

  testWidgets('disconnected: the key and the words are gone', (t) async {
    await start(t);
    home(t).store.conversation('a').draft = 'half a sentence';
    vault.wait = Completer();
    home(t).onDisconnect();
    await settle(t);
    // (not before it is so)
    expect(find.byType(ConnectPage), findsNothing);
    vault.wait!.complete();
    await settle(t);
    expect((connect(t).onForget, connect(t).onBack, connect(t).again), (null, null, null));
    expect(await vault.read(), isNull);
    expect([
      for (final k in [keep, ...keep.macs.values]) ...k.all.keys,
    ], isEmpty);
    expect(looks.all, isEmpty);
  });

  testWidgets('a key that would not go: it is said, it is not used again, and it can be tried again', (t) async {
    await start(t);
    home(t).store.conversation('a').draft = 'half a sentence';
    vault.isLocked = true;
    home(t).onDisconnect();
    await settle(t);
    final said = find.textContaining('still on this device');
    expect(said, findsOneWidget);
    expect([
      for (final k in [keep, ...keep.macs.values]) ...k.all.keys,
    ], isEmpty);
    // the next start does not connect with it, and says it again
    await start(t);
    expect(find.byType(Home), findsNothing);
    expect(said, findsOneWidget);
    vault.isLocked = false;
    await t.tap(find.text('Try to remove it again'));
    await settle(t);
    expect(said, findsNothing);
    expect(await vault.read(), isNull);
    expect(looks.all, isEmpty);
  });

  testWidgets('after a key that would not go, a new pairing counts', (t) async {
    await start(t);
    vault.isLocked = true;
    home(t).onDisconnect();
    await settle(t);
    await pair(t, _mac('attic', 'new'));
    expect(find.byType(Home), findsOneWidget);
    await start(t);
    expect(find.byType(Home), findsOneWidget);
    expect((await vault.read())!.key, 'new');
  });

  group('a Mac and a purrclaws server', () {
    final cats = Pairing(address: Uri.parse('https://garden.example.ts.net:4748'), key: '', kind: ServerKind.purr);
    Future<void> both(WidgetTester t) async {
      await start(t);
      home(t).onAdd!();
      await settle(t);
      expect((connect(t).again, connect(t).kind), (null, ServerKind.purr));
      await pair(t, cats);
    }

    testWidgets('one press goes there, one more comes back, and each keeps its own words', (t) async {
      await start(t);
      // (with one server there is nothing to switch)
      expect(find.byType(ServerChips), findsNothing);
      home(t).store.conversation('a').draft = 'for the Mac';
      await both(t);
      expect(home(t).store.kind, ServerKind.purr);
      expect(draft(t), isEmpty);
      home(t).store.conversation('a').draft = 'for the cats';
      for (final (name, kind, words) in [
        ('studio', ServerKind.one, 'for the Mac'),
        ('garden', ServerKind.purr, 'for the cats'),
        ('studio', ServerKind.one, 'for the Mac'),
      ]) {
        await t.tap(find.descendant(of: find.byType(ServerChips), matching: find.text(name)));
        await settle(t);
        expect((home(t).store.kind, draft(t)), (kind, words));
        expect((await vault.read())!.address.host, startsWith(name));
      }
      expect((await vault.all()).length, 2);
      // the next start begins where one was
      await start(t);
      expect(home(t).store.kind, ServerKind.one);
      expect(home(t).servers.length, 2);
    });

    testWidgets('back from adding, without a new one', (t) async {
      await start(t);
      home(t).onAdd!();
      await settle(t);
      await t.tap(find.byTooltip('Back'));
      await settle(t);
      expect((home(t).store.kind, home(t).servers.length), (ServerKind.one, 1));
    });

    testWidgets('leaving one takes its words and its key, and the other one stands there', (t) async {
      await start(t);
      home(t).store.conversation('a').draft = 'for the Mac';
      await both(t);
      home(t).store.conversation('a').draft = 'for the cats';
      home(t).onDisconnect();
      await settle(t);
      expect((home(t).store.kind, draft(t)), (ServerKind.one, 'for the Mac'));
      expect((await vault.all()).single.kind, ServerKind.one);
      expect(keep.of(cats.address).all, isEmpty);
    });

    testWidgets('the one that is left goes, also when the vault did not take the last switch', (t) async {
      await both(t);
      vault.isFull = true;
      home(t).onSwitch!(_mac('studio'));
      await settle(t);
      home(t).store.conversation('a').draft = 'for the Mac';
      home(t).onDisconnect();
      await settle(t);
      expect((await vault.all()).single.kind, ServerKind.purr);
      expect(home(t).store.kind, ServerKind.purr);
      expect(keep.of(_mac('studio').address).all, isEmpty);
    });

    testWidgets('a key that goes at the second try: the other server stands there then', (t) async {
      await both(t);
      vault.isLocked = true;
      home(t).onDisconnect();
      await settle(t);
      vault.isLocked = false;
      await t.ensureVisible(find.text('Try to remove it again'));
      await t.tap(find.text('Try to remove it again'));
      await settle(t);
      expect(home(t).store.kind, ServerKind.one);
    });

    testWidgets('one whose key would not go does not come back with the next pairing', (t) async {
      await start(t);
      vault.isLocked = true;
      home(t).onDisconnect();
      await settle(t);
      await pair(t, cats);
      expect((await vault.all()).single.kind, ServerKind.purr);
    });
  });
}
