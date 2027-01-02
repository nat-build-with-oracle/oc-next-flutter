import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/pairing.dart';

const _key = 'madeUpKey123', _link = 'https://studio.example.ts.net:4749/?pair=$_key';
final _bad = throwsA(isA<DoorTrouble>().having((e) => e.kind, 'kind', TroubleKind.badAddress).having((e) => '$e', 'words', isNot(contains(_key))));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('the code of the Mac', () {
    for (final s in [
      'https://studio.example.ts.net:4749/?pair=$_key',
      '  open https://studio.example.ts.net:4749/?pair=$_key\n',
      'studio.example.ts.net?pair=$_key',
    ]) {
      final p = Pairing.code(s)!;
      expect('${p.address}', 'https://studio.example.ts.net:4749');
      expect(p.key, _key);
    }
  });

  test('an address alone gets the usual port, and keeps one of its own', () {
    String read(String s) => '${Pairing.read(s).address}';
    expect(read('studio.example.ts.net'), 'https://studio.example.ts.net:4749');
    expect(read('studio.example.ts.net:5000'), 'https://studio.example.ts.net:5000');
    expect(Pairing.read('https://studio.example.ts.net:443/').address.port, 443);
    expect(read('127.0.0.1:47993'), 'http://127.0.0.1:47993');
    expect(Pairing.read('studio.example.ts.net').key, isNull);
    expect(Pairing.read('https://studio.example.ts.net/?pair=').key, isNull);
  });

  test('what ends the sentence is not in the link', () {
    for (final s in ['Use $_link.', '($_link)', '"$_link"', '“$_link”,', '[$_link].', '<$_link>!']) {
      final p = Pairing.code(s);
      expect((p?.key, '${p?.address}'), (_key, 'https://studio.example.ts.net:4749'), reason: s);
    }
    for (final s in ['Use https://studio.example.ts.net:4749.', 'see https://studio.example.ts.net.']) {
      expect('${Pairing.read(s).address}', 'https://studio.example.ts.net:4749', reason: s);
    }
    expect(Pairing.read('https://[::1]').address.host, '::1');
  });

  test('this very computer is asked at the port without https', () {
    for (final s in ['localhost', '127.0.0.1', 'http://localhost/']) {
      expect(Pairing.read(s).address.port, 4750, reason: s);
    }
    expect(Pairing.read('10.0.2.2', allowEmulator: true).address.port, 4750);
    expect(Pairing.read('https://localhost').address.port, 4749);
  });

  test('what is no address, and never with the key in the words', () {
    for (final s in [
      '',
      'hello',
      'hello there',
      'http://studio.example.ts.net:4749/?pair=$_key',
      'https://kim@studio.example.ts.net/?pair=$_key',
      'ftp://studio.example.ts.net/?pair=$_key',
      'https://studio.example.ts.net/?pair=$_key%ff',
    ]) {
      expect(() => Pairing.read(s), _bad, reason: s);
      expect(Pairing.code(s), isNull, reason: s);
    }
    expect(Pairing.code('https://studio.example.ts.net:4749/'), isNull);
  });

  test('the emulator only when asked for', () {
    expect(() => Pairing.read('http://10.0.2.2:47993'), _bad);
    expect(Pairing.read('10.0.2.2:47993', allowEmulator: true).address.host, '10.0.2.2');
  });

  test('whose port it is: a Mac stands over what was chosen, for its key is never sent', () {
    expect(Pairing.code(_link, kind: ServerKind.purr)!.kind, ServerKind.one);
    expect(Pairing.code('https://garden.example.ts.net:4748/?pair=$_key')!.kind, ServerKind.purr);
    expect(Pairing.code('https://garden.example.ts.net:4851/?pair=$_key', kind: ServerKind.purr)!.kind, ServerKind.purr);
    expect(Pairing.read('garden.example.ts.net', kind: ServerKind.purr).address.port, 4748);
  });

  test('the key is in no words', () => expect('${Pairing.code('https://studio.example.ts.net/?pair=$_key')}', isNot(contains(_key))));

  test('MemoryVault', () async {
    final v = MemoryVault();
    expect(await v.read(), isNull);
    await v.write(Pairing(address: Uri.parse('https://studio.example.ts.net:4749'), key: _key));
    expect((await v.read())!.key, _key);
    await v.clear();
    expect(await v.read(), isNull);
  });

  group('SecureVault', () {
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final kept = <String, String>{};
    Object? fails;
    Map<Object?, Object?> options = const {};
    setUp(() {
      kept.clear();
      fails = null;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        if (fails case final f?) throw f;
        final a = call.arguments as Map<Object?, Object?>;
        options = a['options']! as Map<Object?, Object?>;
        final name = a['key']! as String;
        switch (call.method) {
          case 'write':
            kept[name] = a['value']! as String;
          case 'read':
            return kept[name];
          case 'delete':
            kept.remove(name);
        }
        return null;
      });
    });
    tearDown(() => binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    test('several in one entry, the newest first, and one that an older app wrote', () async {
      const v = SecureVault();
      kept['pairing'] = '{"address":"https://studio.example.ts.net:4749","key":"$_key"}';
      final cats = Pairing(address: Uri.parse('https://garden.example.ts.net:4748'), key: '', kind: ServerKind.purr);
      await v.write(cats);
      expect(kept.length, 1);
      expect([for (final p in await v.all()) (p.name, p.kind, p.key)], [('garden', ServerKind.purr, ''), ('studio', ServerKind.one, _key)]);
      await v.clear();
      expect((await v.read())!.name, 'studio');
      await v.clear();
      expect(kept, isEmpty);
    });

    test('keeps both, and forgets both', () async {
      const v = SecureVault();
      expect(await v.read(), isNull);
      await v.write(Pairing(address: Uri.parse('https://studio.example.ts.net:4749'), key: _key));
      final p = (await v.read())!;
      expect(('${p.address}', p.key), ('https://studio.example.ts.net:4749', _key));
      await v.clear();
      expect(kept, isEmpty);
    });

    test('what nobody can read is none', () async {
      const v = SecureVault();
      await v.write(Pairing(address: Uri.parse('https://studio.example.ts.net:4749'), key: _key));
      for (final odd in ['{"key":"$_key', '[]', '{"address":"https://studio.example.ts.net","key":""}']) {
        kept.updateAll((_, _) => odd);
        expect(await v.read(), isNull, reason: odd);
      }
    });

    test('an unsigned Mac app can use its keychain', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await const SecureVault().read();
      expect(options['usesDataProtectionKeychain'], 'false');
    });

    test('a safe that fails says nothing of what it was given', () async {
      fails = PlatformException(code: 'x', message: _key);
      const v = SecureVault();
      final quiet = throwsA(isA<VaultTrouble>().having((e) => '$e', 'words', isNot(contains(_key))));
      await expectLater(v.write(Pairing(address: Uri.parse('https://studio.example.ts.net'), key: _key)), quiet);
      await expectLater(v.read(), quiet);
      await expectLater(v.clear(), quiet);
    });
  });
}
