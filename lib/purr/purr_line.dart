import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../door/trouble.dart';
import '../door/wire.dart';

/// A no of a purrclaws server. [writer]: who writes in that chat at the moment: chat, terminal or herdr.
class PurrTrouble extends DoorTrouble {
  const PurrTrouble(super.kind, {super.status, super.message, this.writer});
  final String? writer;
}

/// http to a purrclaws server: HTTPPurr in its iPad app. Its key goes along as it is, so only over https, or to this very computer
/// (Pairing.read sees to that), and never on to another address.
class PurrLine {
  PurrLine(Uri address, this._key, {this.silence = const Duration(seconds: 45)})
    : base = Uri(scheme: address.scheme, host: address.host, port: address.hasPort ? address.port : null);
  final Uri base;
  final String _key;

  /// the server gives a sign of life every 15 seconds: so long without one, and the line counts as dead
  final Duration silence;
  HttpClient _http = _fresh();
  bool _isClosed = false;

  static HttpClient _fresh() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 12)
    ..userAgent = null;

  void renew() {
    final old = _http;
    if (!_isClosed) _http = _fresh();
    old.close(force: true);
  }

  void close() {
    _isClosed = true;
    renew();
  }

  Future<HttpClientResponse> _open(String method, String path, List<int>? body, String type, {String? etag, bool isNaked = false}) async {
    if (_isClosed) throw DoorTrouble.noConnection;
    final q = await _http.openUrl(method, base.resolve(path));
    q.followRedirects = false;
    if (_key.isNotEmpty && !isNaked) q.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_key');
    if (etag != null) q.headers.set(HttpHeaders.ifNoneMatchHeader, etag);
    if (body != null) q.headers.set(HttpHeaders.contentTypeHeader, type);
    q.contentLength = body?.length ?? 0;
    if (body != null) q.add(body);
    return q.close();
  }

  static const _most = 256 << 20;

  Future<({Uint8List data, String? etag, bool isSame})> _send(
    String method,
    String path, {
    List<int>? body,
    String type = 'application/json',
    int wait = 30,
    String? etag,
    bool isNaked = false,
  }) async {
    try {
      final w = Duration(seconds: wait), a = await _open(method, path, body, type, etag: etag, isNaked: isNaked).timeout(w), all = BytesBuilder(copy: false);
      await for (final d in a.timeout(w)) {
        all.add(d);
        if (all.length > _most) throw const DoorTrouble(TroubleKind.notOracleOne);
      }
      final isSame = a.statusCode == 304;
      if (!isSame && (a.statusCode < 200 || a.statusCode > 299)) throw _refusal(a.statusCode, all.takeBytes());
      return (data: all.takeBytes(), etag: a.headers.value(HttpHeaders.etagHeader), isSame: isSame);
    } on DoorTrouble {
      rethrow;
    } catch (_) {
      throw DoorTrouble.noConnection;
    }
  }

  static Object? _json(List<int> d) {
    try {
      return jsonDecode(utf8.decode(d));
    } on FormatException {
      throw const DoorTrouble(TroubleKind.notOracleOne);
    }
  }

  static PurrTrouble _refusal(int status, List<int> d) {
    String message = '';
    String? writer;
    try {
      if (jsonDecode(utf8.decode(d)) case final Json j) {
        if (j['error'] case final String e) message = e;
        if (j['writer'] case {'by': final String by}) writer = by;
      }
    } on FormatException {
      // (Tailscale, or a page for people)
    }
    return PurrTrouble(
      switch (status) {
        // (whoever says it without a word of its own is somebody else)
        401 when message.isNotEmpty => TroubleKind.unpaired,
        401 => TroubleKind.notOracleOne,
        502 when message.isEmpty => TroubleKind.shut,
        _ when message.isEmpty && status < 500 => TroubleKind.notOracleOne,
        _ => TroubleKind.refused,
      },
      status: status,
      message: message,
      writer: writer,
    );
  }

  static String path(String path, Map<String, String> query) => '$path?${query.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&')}';

  /// [isNaked]: without the key
  Future<Object?> get(String path, {int wait = 30, bool isNaked = false}) async => _json((await _send('GET', path, wait: wait, isNaked: isNaked)).data);

  /// null: it is still the one of [etag]
  Future<({Object? told, String? etag})?> fresh(String path, {String? etag, int wait = 60}) async {
    final a = await _send('GET', path, wait: wait, etag: etag);
    return a.isSame ? null : (told: _json(a.data), etag: a.etag);
  }

  Future<Object?> post(String path, Object body, {int wait = 30}) async {
    final d = (await _send('POST', path, body: utf8.encode(jsonEncode(body)), wait: wait)).data;
    return d.isEmpty ? null : _json(d);
  }

  Future<Object?> put(String path, Uint8List data) async => _json((await _send('POST', path, body: data, type: 'application/octet-stream', wait: 180)).data);
  Future<Uint8List> bytes(String path) async => (await _send('GET', path, wait: 30)).data;

  /// An answer that comes line by line. Whoever stops listening closes it. [silence]: so long without a byte and it counts as dead; null: a turn
  /// may be quiet for as long as a command runs.
  Stream<String> lines(String method, String path, {Object? body, Duration? silence}) {
    late final StreamController<String> out;
    StreamSubscription<List<int>>? line;
    Timer? hush;
    var isOver = false;
    void end([Object? why]) {
      if (isOver) return;
      isOver = true;
      hush?.cancel();
      line?.cancel().ignore();
      if (why != null) out.addError(why is DoorTrouble ? why : DoorTrouble.noConnection);
      out.close();
    }

    void alive() {
      hush?.cancel();
      if (silence != null && !isOver) hush = Timer(silence, () => end(DoorTrouble.noConnection));
    }

    Future<void> start() async {
      try {
        final a = await _open(method, path, body == null ? null : utf8.encode(jsonEncode(body)), 'application/json');
        if (isOver) return a.listen(null).cancel().ignore();
        if (a.statusCode != 200) {
          final all = BytesBuilder();
          await a.timeout(const Duration(seconds: 30)).forEach(all.add);
          return end(_refusal(a.statusCode, all.takeBytes()));
        }
        final rest = BytesBuilder();
        alive();
        line = a.listen(
          (d) {
            alive();
            // at the line feed alone: a LineSplitter also breaks at other signs, and those may stand in JSON as they are
            var from = 0;
            for (var i = d.indexOf(10); i >= 0 && !isOver; i = d.indexOf(10, from)) {
              rest.add(d.sublist(from, i));
              from = i + 1;
              out.add(utf8.decode(rest.takeBytes(), allowMalformed: true));
            }
            if (from < d.length) rest.add(d.sublist(from));
          },
          onError: (_) => end(DoorTrouble.noConnection),
          onDone: end,
          cancelOnError: true,
        );
      } catch (e) {
        end(e is DoorTrouble ? e : DoorTrouble.noConnection);
      }
    }

    out = StreamController(onListen: start, onCancel: end);
    return out.stream;
  }
}
