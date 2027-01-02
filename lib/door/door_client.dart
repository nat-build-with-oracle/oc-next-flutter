import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import 'door.dart';
import 'seal.dart';
import 'trouble.dart';
import 'wire.dart';

/// A copy that was made for this app alone is not needed any more.
void throwAway(String path) => File(path).delete().ignore();

/// For whoever lets a file go: the person took it out again, and it stops at once, also in the middle of a piece.
class Halt {
  bool isAsked = false;
  void Function()? _end;
  void call() {
    isAsked = true;
    _end?.call();
  }
}

/// The device's side of the door: FarReach.swift and HTTPPurr in oc-next, in Dart.
///
/// The key never leaves this object. What goes out is a seal made with it, over the method, the path and the body; and nothing at all
/// is asked before the Mac has proved that it has the same key.
class DoorClient implements Door {
  DoorClient(
    Uri address,
    this._key, {
    this.proves = const Duration(seconds: 12),
    this.silence = const Duration(seconds: 35),
    this.again = const Duration(seconds: 1),
  }) : base = Uri(scheme: address.scheme, host: address.host, port: address.hasPort ? address.port : null);

  /// so long may whoever answers take to prove that it is the Mac, from the first byte to the last
  final Duration proves;

  /// so long without a sign of life, and the live line counts as dead
  final Duration silence;

  /// so long after a broken line a file is tried again, and twice as long each time
  final Duration again;

  @override
  ServerKind get kind => ServerKind.one;
  final Uri base;
  final String _key;
  String? _word;
  Future<String>? _asking;
  HttpClient _http = _fresh();
  bool _isClosed = false;

  static HttpClient _fresh() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 12)
    // the door keeps a silent line for 100 seconds
    ..idleTimeout = const Duration(seconds: 60)
    ..userAgent = null;

  /// Reads what a person typed. https everywhere; http only to this very computer, and to the computer around an Android emulator when
  /// [allowEmulator] is set.
  static Uri address(String typed, {bool allowEmulator = false}) {
    var t = typed.trim();
    if (!t.contains('://')) t = 'https://$t';
    final u = Uri.tryParse(t);
    const bad = DoorTrouble(TroubleKind.badAddress);
    if (u == null || u.host.isEmpty || u.userInfo.isNotEmpty) throw bad;
    final isHere = const {'localhost', '127.0.0.1', '::1'}.contains(u.host) || allowEmulator && u.host == '10.0.2.2';
    if (u.scheme != 'https' && !(u.scheme == 'http' && isHere)) throw bad;
    return Uri(scheme: u.scheme, host: u.host, port: u.hasPort ? u.port : null);
  }

  /// Who answers there, and does it take this key?
  @override
  Future<Hello> hello() async {
    final h = Hello.read(await _object('/one/hello', wait: 12));
    if (h == null || h.app != 'one') throw const DoorTrouble(TroubleKind.notOracleOne);
    return h;
  }

  /// What comes by itself, over one line that stays open. It ends with an error when [silence] passes without a sign of life, and when
  /// whoever listens stops, the line is closed at once: nothing goes on in the background.
  ///
  /// [every]: news no more often than that, in seconds, for a device on a phone's line.
  @override
  Stream<DoorNews> live({Map<String, double> known = const {}, double? every}) =>
      _lines('/one/live', {'lasts': known, 'every': ?every}, silence: silence).map(DoorNews.read);

  /// The end of a chat. [had] and [after]: what is here already, so that only what is new has to come.
  @override
  Future<Talk> talk(String id, {int? bytes, String? had, String? after}) async => Talk.read(
    await _object(
      _path('/one/talk', {'id': id, if (bytes != null) 'bytes': '$bytes', 'had': ?had, 'after': ?after}),
      wait: 50,
      // (the Mac reads up to 200 MB when nobody says how much, and JSON makes it longer)
      most: bytes == null ? 256 << 20 : max(64 << 20, bytes * 4),
    ),
  );

  /// Words for a chat. [files]: as [upload] and [carry] named them. [sleeps]: it has to be woken first, and that takes long. [isLarge]: one of
  /// the files is, and the Mac may still be bringing it to the computer of the chat.
  @override
  Future<void> say(String id, String text, {List<String> files = const [], bool sleeps = false, bool isLarge = false}) => _post(
    '/one/say',
    {'id': id, 'text': text, if (files.isNotEmpty) 'files': files},
    wait: sleeps
        ? 280
        : files.isEmpty
        ? 40
        : isLarge
        ? 1800
        : 180,
  );

  /// A picture or a file goes to the Mac first; the words that take it along name what comes back here.
  @override
  Future<String> upload(Uint8List bytes, String name) => _upload(bytes, name, null);
  Future<String> _upload(Uint8List bytes, String name, Halt? halt) async {
    final j = _decode((await _send('POST', _path('/one/file', {'name': name}), bytes, 180, type: 'application/octet-stream', halt: halt)));
    return switch (j['path']) {
      final String p => p,
      _ => throw const DoorTrouble(TroubleKind.refused),
    };
  }

  /// Up to [most] bytes a file goes in one go. A larger one goes in pieces, up to [big].
  static const most = 20 << 20, big = 2 << 30;
  static const _piece = 8 << 20;

  /// what [carry] says when the file is not there, or not as long as it was; and when the Mac is too old for pieces
  static const noFile = 'no file', oldMac = "the Mac's app is too old";

  /// A file of any size, straight from the disk: BigFile.swift in oc-next. The Mac says how much of a large one it has, and it goes on from
  /// there, after a broken line and after a new start of the app. To send a piece twice does no harm: it only counts where the last one
  /// ended. [chat]: whose computer it is for, so that the Mac takes it there ahead of the words. [tells]: how much is there, 0 to 1.
  @override
  Future<String> carry(String path, String name, {String? chat, void Function(double)? tells, Halt? halt}) async {
    final file = File(path), f = await file.stat();
    if (f.type != FileSystemEntityType.file || f.size == 0) throw const DoorTrouble(TroubleKind.refused, status: 404, message: noFile);
    final size = f.size;
    if (size > big) throw const DoorTrouble(TroubleKind.refused, status: 413, message: 'file over 2 GB');
    // the same file for the same chat is the same key, on whichever try
    final key = '${sha256.convert(utf8.encode('$chat|$name|$size|${f.modified.millisecondsSinceEpoch}'))}'.substring(0, 32);
    var at = 0, misses = 0;
    while (true) {
      try {
        if (size <= most) return await _upload(await _part(file, 0, size), name, halt);
        at = (await _had(key, halt)).clamp(0, size);
        while (true) {
          tells?.call(at / size);
          final query = {'key': key, 'at': '$at', 'of': '$size', 'name': name, 'id': ?chat};
          final d = await _part(file, at, min(_piece, size - at));
          final j = _decode(await _send('POST', _path('/one/piece', query), d, 150, type: 'application/octet-stream', halt: halt));
          if (j['path'] case final String p) return p;
          final now = switch (j['at']) {
            final num n => n.toInt().clamp(0, size),
            _ => throw const DoorTrouble(TroubleKind.notOracleOne),
          };
          // (a Mac that never gets on: nobody sends it the same for ever)
          if (now <= at && ++misses > 9) throw DoorTrouble.noConnection;
          if (now > at) misses = 0;
          at = now;
        }
      } on DoorTrouble catch (e) {
        final passes = e.mayHaveArrived || e.kind == TroubleKind.shut || const {0, 408}.contains(e.status) || e.status >= 500 && e.status != 507;
        if (!passes || e.kind == TroubleKind.notOracleOne || (halt?.isAsked ?? false) || _isClosed || ++misses > (size <= most ? 3 : 9)) rethrow;
      }
      // the line is away for a moment, or the Mac's app is
      final rest = Completer<void>(), clock = Timer(again * min(20, 1 << (misses - 1)), rest.complete);
      halt?._end = rest.complete;
      await rest.future;
      halt?._end = null;
      clock.cancel();
      if (halt?.isAsked ?? false) throw DoorTrouble.noConnection;
    }
  }

  Future<int> _had(String key, Halt? halt) async {
    try {
      final j = _decode(await _send('GET', _path('/one/piece', {'key': key}), null, 20, halt: halt));
      return switch (j['at']) {
        final num n => n.toInt(),
        null => 0,
        _ => throw const DoorTrouble(TroubleKind.notOracleOne),
      };
    } on DoorTrouble catch (e) {
      throw e.status == 404 && e.message == 'not here' ? const DoorTrouble(TroubleKind.refused, status: 404, message: oldMac) : e;
    }
  }

  static Future<Uint8List> _part(File file, int at, int length) async {
    try {
      final f = await file.open();
      try {
        await f.setPosition(at);
        final d = Uint8List(length);
        for (var has = 0; has < length;) {
          final n = await f.readInto(d, has);
          if (n == 0) throw const FileSystemException('shorter than it was');
          has += n;
        }
        return d;
      } finally {
        await f.close();
      }
    } on FileSystemException {
      throw const DoorTrouble(TroubleKind.refused, status: 404, message: noFile);
    }
  }

  @override
  Future<Menu?> menu(String id) async => Menu.read((await _object(_path('/one/menu', {'id': id}), wait: 15))['ask']);

  @override
  Future<void> choose(String id, Menu menu, {int? option, List<int>? several, String? text, bool cancel = false}) =>
      _post('/one/choose', {'id': id, 'menu': menu.raw, 'option': ?option, 'several': ?several, 'text': ?text, 'cancel': cancel}, wait: 28);

  @override
  Future<void> allow(String id, {required bool yes, bool always = false, String? reason}) =>
      _post('/one/allow', {'id': id, 'allow': yes, 'always': always, 'reason': ?reason}, wait: 20);

  @override
  Future<void> interrupt(String id) => _post('/one/esc', {'id': id}, wait: 20);
  @override
  Future<void> wake(String id) => _post('/one/wake', {'id': id}, wait: 240);

  /// Without [anyway] the Mac refuses when something would stop with it.
  @override
  Future<void> sleep(String id, {bool anyway = false}) => _post('/one/sleep', {'id': id, if (anyway) 'anyway': true}, wait: 75);

  /// What was read, pinned or written here. [marks]: "s:" and the id -> the last answer that was read.
  @override
  Future<void> done({Map<String, String>? marks, Map<String, bool>? pins, List<String>? order, Map<String, double>? talked, Map<String, double>? written}) =>
      _post('/one/done', {'marks': ?marks, 'pins': ?pins, 'order': ?order, 'talked': ?talked, 'written': ?written});

  /// Anything else the door knows: GET without a [body], POST with one. 404 "not here" is a Mac that is older than the page that asks.
  @override
  Future<Object?> ask(String path, {Map<String, String> query = const {}, Object? body, int wait = 30}) async {
    final to = query.isEmpty ? path : _path(path, query);
    final d = await _send(body == null ? 'GET' : 'POST', to, body == null ? null : utf8.encode(jsonEncode(body)), wait);
    try {
      return jsonDecode(utf8.decode(d));
    } on FormatException {
      throw const DoorTrouble(TroubleKind.notOracleOne);
    }
  }

  /// The same for what is no JSON; [body]: bytes that go there.
  @override
  Future<Uint8List> bytes(String path, {Map<String, String> query = const {}, Uint8List? body, int wait = 60}) =>
      _send(body == null ? 'GET' : 'POST', query.isEmpty ? path : _path(path, query), body, wait, type: 'application/octet-stream');

  @override
  Future<Uint8List> face(String soul) => _send('GET', _path('/one/face', {'id': soul}), null, 30);

  /// A picture of a transcript, by the `src` of its block: "shot:ID/AT.png" and "disk:ID|PATH".
  @override
  Future<Uint8List> picture(String src) {
    if (src.startsWith('disk:')) {
      final i = src.indexOf('|');
      if (i > 0) return _send('GET', _path('/one/disk', {'id': src.substring(5, i), 'path': src.substring(i + 1)}), null, 90);
    }
    final i = src.lastIndexOf('/');
    if (!src.startsWith('shot:') || i < 0) throw const DoorTrouble(TroubleKind.refused, status: 404);
    return _send('GET', _path('/one/shot', {'id': src.substring(5, i), 'at': src.substring(i + 1).split('.').first}), null, 90);
  }

  /// Another network, or back from the background: every open line is dropped, and the Mac has to prove itself again.
  @override
  void renew() {
    doubt();
    final old = _http;
    if (!_isClosed) _http = _fresh();
    old.close(force: true);
  }

  /// Whoever answers next has to prove who it is before it is asked for anything.
  void doubt() {
    _word = null;
    _asking = null;
  }

  @override
  void close() {
    _isClosed = true;
    renew();
  }

  // ── sealing ──

  Future<String> _now() {
    if (_word case final w?) return Future.value(w);
    if (_asking case final a?) return a;
    late final Future<String> mine;
    mine = _askWord().then(
      (w) {
        if (identical(_asking, mine)) {
          _word = w;
          _asking = null;
        }
        return w;
      },
      onError: (Object e, StackTrace s) {
        if (identical(_asking, mine)) _asking = null;
        Error.throwWithStackTrace(e, s);
      },
    );
    return _asking = mine;
  }

  Future<String> _askWord() async {
    final random = Random.secure(), nonce = [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    final uri = base.resolve('/one/door?n=$nonce'), since = Stopwatch()..start();
    final a = await _open('GET', uri, null, const {}, proves);
    if (!_isOk(a)) {
      a.listen(null).cancel().ignore();
      // (anybody may have written what it says: only a Mac that has proved itself has words on the screen)
      throw DoorTrouble(const {502, 503, 504}.contains(a.statusCode) ? TroubleKind.shut : TroubleKind.notOracleOne, status: a.statusCode);
    }
    final j = _decode(await _whole(a, proves - since.elapsed, most: _few, isDeadline: true));
    final word = j['word'], proof = j['proof'];
    if (word is! String || proof is! String) throw const DoorTrouble(TroubleKind.notOracleOne);
    if (!DoorSeal.same(proof, DoorSeal.proof(_key, word: word, nonce: nonce))) throw const DoorTrouble(TroubleKind.unpaired, status: 401);
    return word;
  }

  static final _none = Uint8List(0);

  /// A piece of a film takes a phone a tenth of a second to add up: that is done beside the screen, or it would stand still each time.
  static FutureOr<String> _sum(Uint8List d) => d.length < 1 << 20 ? DoorSeal.sum(d) : Isolate.run(() => DoorSeal.sum(d));

  /// 401: the Mac's app was started anew, and has another word by now. Asked for once more; a second no is a no.
  Future<T> _sealed<T>(String method, String path, Uint8List? body, String type, Future<T> Function(Uri, Map<String, String>) go) async {
    final uri = base.resolve(path), asked = uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path, sum = await _sum(body ?? _none);
    Future<T> once() async {
      final word = await _now();
      return go(uri, {
        'X-Door-Body': sum,
        HttpHeaders.authorizationHeader: 'Door $word ${DoorSeal.seal(_key, word: word, method: method, path: asked, body: sum)}',
        if (body != null) HttpHeaders.contentTypeHeader: type,
      });
    }

    try {
      return await once();
    } on DoorTrouble catch (e) {
      if (e.kind != TroubleKind.unpaired) rethrow;
      doubt();
      return once();
    }
  }

  // ── http ──

  static String _path(String path, Map<String, String> query) => '$path?${query.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';

  static Json _decode(List<int> d) {
    try {
      if (jsonDecode(utf8.decode(d)) case final Json j) return j;
    } on FormatException {
      // (said below)
    }
    throw const DoorTrouble(TroubleKind.notOracleOne);
  }

  Future<Json> _object(String path, {int wait = 30, int most = _many}) async => _decode(await _send('GET', path, null, wait, most: most));
  Future<void> _post(String path, Json body, {int wait = 30}) => _send('POST', path, utf8.encode(jsonEncode(body)), wait);

  Future<Uint8List> _send(String method, String path, Uint8List? body, int wait, {String type = 'application/json', int most = _many, Halt? halt}) {
    final w = Duration(seconds: wait);
    return _sealed(method, path, body, type, (uri, headers) async => _whole(await _open(method, uri, body, headers, w, halt), w, most: most));
  }

  Future<HttpClientResponse> _open(String method, Uri uri, Uint8List? body, Map<String, String> headers, Duration most, [Halt? halt]) async {
    if (_isClosed || (halt?.isAsked ?? false)) throw DoorTrouble.noConnection;
    HttpClientRequest? r;
    try {
      return await () async {
        final q = r = await _http.openUrl(method, uri);
        halt?._end = q.abort;
        if (halt?.isAsked ?? false) q.abort();
        // whoever answers there may not send a sealed request on to somebody else
        q.followRedirects = false;
        headers.forEach(q.headers.set);
        // the door wants to be told the length, and takes nothing in chunks
        q.contentLength = body?.length ?? 0;
        if (body != null) q.add(body);
        return q.close();
      }().timeout(most);
    } on DoorTrouble {
      rethrow;
    } catch (_) {
      r?.abort();
      throw DoorTrouble.noConnection;
    } finally {
      halt?._end = null;
    }
  }

  static bool _isOk(HttpClientResponse a) => a.statusCode >= 200 && a.statusCode < 300;

  /// The most bytes of an answer: of a proof or a no, and of anything else.
  static const _few = 16 << 10, _many = 64 << 20;

  /// All of an answer, or the reason why there is none. [wait] is for the silence between two pieces, because a long talk on a slow line
  /// still moves; with [isDeadline] it is for all of it.
  Future<Uint8List> _whole(HttpClientResponse a, Duration wait, {int most = _many, bool isDeadline = false}) {
    final all = BytesBuilder(copy: false), done = Completer<Uint8List>(), isOk = _isOk(a);
    late final StreamSubscription<List<int>> line;
    Timer? clock;
    // whoever stops early closes the line with it
    void end(DoorTrouble? why) {
      if (done.isCompleted) return;
      clock?.cancel();
      line.cancel().ignore();
      why == null ? done.complete(all.takeBytes()) : done.completeError(why);
    }

    void wind() {
      clock?.cancel();
      clock = Timer(wait, () => end(DoorTrouble.noConnection));
    }

    line = a.listen(
      (d) {
        if (!isDeadline) wind();
        all.add(d);
        if (all.length > (isOk ? most : _few)) end(isOk ? const DoorTrouble(TroubleKind.notOracleOne) : _refusal(a.statusCode, const []));
      },
      onError: (_) => end(DoorTrouble.noConnection),
      onDone: () => end(isOk ? null : _refusal(a.statusCode, all.takeBytes())),
    );
    wind();
    return done.future;
  }

  static DoorTrouble _refusal(int status, List<int> d) {
    String message = '';
    int? was;
    try {
      if (jsonDecode(utf8.decode(d)) case final Json j) {
        if (j['error'] case final String e) message = e;
        if (j['was'] case final num w) was = w.toInt();
      }
    } on FormatException {
      // (Tailscale answers in words of its own)
    }
    return DoorTrouble(
      switch (status) {
        401 => TroubleKind.unpaired,
        409 => TroubleKind.late,
        502 when message.isEmpty => TroubleKind.shut,
        _ => TroubleKind.refused,
      },
      status: was ?? status,
      message: message,
    );
  }

  /// An answer that comes line by line, each one a JSON value.
  Stream<Json> _lines(String path, Json body, {required Duration silence}) {
    late final StreamController<Json> out;
    StreamSubscription<List<int>>? line;
    Timer? hush;
    var isOver = false;
    void end([Object? error]) {
      if (isOver) return;
      isOver = true;
      hush?.cancel();
      line?.cancel();
      doubt();
      if (error != null) out.addError(error);
      out.close();
    }

    void alive() {
      hush?.cancel();
      hush = Timer(silence, () => end(DoorTrouble.noConnection));
    }

    // (while nobody takes the news, the silence is ours and not the Mac's)
    void hold() {
      hush?.cancel();
      line?.pause();
    }

    void goOn() {
      if (isOver || line == null) return;
      line!.resume();
      alive();
    }

    Future<void> start() async {
      try {
        final data = utf8.encode(jsonEncode(body));
        final a = await _sealed('POST', path, data, 'application/json', (uri, headers) async {
          final a = await _open('POST', uri, data, headers, silence);
          if (a.statusCode != 200) throw _refusal(a.statusCode, await _whole(a, silence).then<List<int>>((d) => d, onError: (_) => const <int>[]));
          return a;
        });
        if (isOver) {
          // whoever listened has gone meanwhile
          a.listen(null).cancel();
          return;
        }
        // at the line feed alone: a LineSplitter also breaks at a carriage return
        final rest = BytesBuilder();
        line = a.listen(
          (d) {
            alive();
            var from = 0;
            for (var i = d.indexOf(10); i >= 0; i = d.indexOf(10, from)) {
              rest.add(Uint8List.sublistView(Uint8List.fromList(d), from, i));
              from = i + 1;
              final l = rest.takeBytes();
              try {
                if (jsonDecode(utf8.decode(l)) case final Json j) out.add(j);
              } on FormatException {
                // one line that nobody understands does not end the others
              }
            }
            if (from < d.length) rest.add(from == 0 ? d : d.sublist(from));
          },
          onError: (_) => end(DoorTrouble.noConnection),
          onDone: () => end(DoorTrouble.noConnection),
          cancelOnError: true,
        );
        alive();
        if (out.isPaused) hold();
      } catch (e) {
        end(e is DoorTrouble ? e : DoorTrouble.noConnection);
      }
    }

    out = StreamController(onListen: start, onPause: hold, onResume: goOn, onCancel: end);
    return out.stream;
  }
}
