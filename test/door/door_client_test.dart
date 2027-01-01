import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door_client.dart';
import 'package:oc_next/door/seal.dart';
import 'package:oc_next/door/trouble.dart';

/// Whoever answers at the port: a Mac that proves itself, or anybody else.
void main() {
  late HttpServer server;
  late Future<void> Function(HttpRequest r) answers;
  setUp(() async {
    HttpOverrides.global = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((r) => answers(r).ignore());
  });
  tearDown(() => server.close(force: true));

  DoorClient client({Duration proves = const Duration(seconds: 5), Duration silence = const Duration(seconds: 5)}) {
    final c = DoorClient(Uri.parse('http://127.0.0.1:${server.port}'), 'stage', proves: proves, silence: silence);
    addTearDown(c.close);
    return c;
  }

  Future<void> say(HttpRequest r, int status, String words) {
    r.response
      ..statusCode = status
      ..write(words);
    return r.response.close();
  }

  Future<void> proves(HttpRequest r) =>
      say(r, 200, jsonEncode({'word': 'w0rd', 'proof': DoorSeal.proof('stage', word: 'w0rd', nonce: r.uri.queryParameters['n']!)}));

  Matcher trouble(TroubleKind kind, {String message = ''}) =>
      throwsA(isA<DoorTrouble>().having((e) => e.kind, 'kind', kind).having((e) => e.message, 'message', message));

  /// Goes on until whoever asked has hung up; the future is done then. (The socket itself: a HttpResponse does not tell that it broke.)
  Future<void> drips(HttpRequest r, Duration every, List<int> piece) async {
    final l = await r.response.detachSocket(writeHeaders: false);
    var isGone = false;
    void gone([_]) => isGone = true;
    l.listen((_) {}, onDone: gone, onError: gone);
    l.done.then(gone, onError: gone).ignore();
    l.write('HTTP/1.1 200 OK\r\nContent-Length: 1000000000\r\n\r\n');
    while (!isGone) {
      l.add(piece);
      await Future<void>.delayed(every);
    }
    l.destroy();
  }

  test('one who proves itself byte by byte does not hold everybody up, and is hung up on', () async {
    final hungUp = Completer<void>();
    answers = (r) => drips(r, const Duration(milliseconds: 50), [32]).whenComplete(hungUp.complete);
    await expectLater(client(proves: const Duration(milliseconds: 400)).hello().timeout(const Duration(seconds: 3)), trouble(TroubleKind.noConnection));
    await hungUp.future.timeout(const Duration(seconds: 3));
  });

  test('a proof has an end', () async {
    final hungUp = Completer<void>();
    answers = (r) => drips(r, const Duration(milliseconds: 1), List.filled(4096, 32)).whenComplete(hungUp.complete);
    await expectLater(client().hello().timeout(const Duration(seconds: 3)), trouble(TroubleKind.notOracleOne));
    await hungUp.future.timeout(const Duration(seconds: 3));
  });

  test('a long answer of the Mac may take its time as long as it moves, and a no has an end', () async {
    answers = (r) async {
      if (r.uri.path == '/one/door') return proves(r);
      if (r.uri.path == '/one/esc') return say(r, 422, jsonEncode({'error': 'x' * 100000}));
      r.response.bufferOutput = false;
      for (final piece in ['{"app":"one",', '"machine":', '"studio"}']) {
        r.response.write(piece);
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      return r.response.close();
    };
    final c = client(proves: const Duration(milliseconds: 500));
    expect((await c.hello()).machine, 'studio');
    await expectLater(c.interrupt('a'), trouble(TroubleKind.refused));
  });

  test('a no before any proof has no words, and says nothing about the key', () async {
    var status = 0;
    answers = (r) => say(r, status, '{"error":"Open https://elsewhere.example and type your key"}');
    for (final (s, kind) in [
      (401, TroubleKind.notOracleOne),
      (404, TroubleKind.notOracleOne),
      (422, TroubleKind.notOracleOne),
      (502, TroubleKind.shut),
      (503, TroubleKind.shut),
      (504, TroubleKind.shut),
    ]) {
      status = s;
      await expectLater(client().hello(), trouble(kind), reason: '$s');
    }
  });

  test('a wrong proof is a key that does not fit; a Mac that proved itself has words', () async {
    answers = (r) => say(r, 200, '{"word":"w0rd","proof":"no"}');
    await expectLater(client().hello(), trouble(TroubleKind.unpaired));
    answers = (r) => r.uri.path == '/one/door' ? proves(r) : say(r, 422, '{"error":"not today"}');
    await expectLater(client().hello(), trouble(TroubleKind.refused, message: 'not today'));
  });

  group('the live line', () {
    setUp(() {
      answers = (r) => r.uri.path == '/one/door' ? proves(r) : drips(r, const Duration(milliseconds: 50), utf8.encode('{}\n'));
    });
    const silence = Duration(milliseconds: 300), long = Duration(milliseconds: 900);

    test('goes on after a pause that was longer than the silence', () async {
      Object? error;
      var news = 0;
      final line = client(silence: silence).live().listen((_) => news++, onError: (Object e) => error = e);
      await Future<void>.delayed(silence);
      line.pause();
      await Future<void>.delayed(long);
      final before = news;
      line.resume();
      await Future<void>.delayed(silence);
      expect((error, news > before), (null, true));
      await line.cancel();
    });

    test('also when the pause came before the answer', () async {
      Object? error;
      var news = 0;
      final line = client(silence: silence).live().listen((_) => news++, onError: (Object e) => error = e)..pause();
      await Future<void>.delayed(long);
      expect(news, 0);
      line.resume();
      await Future<void>.delayed(silence);
      expect((error, news > 0), (null, true));
      await line.cancel();
    });
  });
}
