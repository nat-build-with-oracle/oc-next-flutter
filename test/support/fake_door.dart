import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:oc_next/door/door_client.dart';
import 'package:oc_next/door/seal.dart';
import 'package:oc_next/door/wire.dart';

/// A made-up Mac that speaks the door for real, over http on this computer. Everybody in it is made up.
class FakeDoor {
  FakeDoor._(this._server) {
    _server.listen(_answer);
  }

  static Future<FakeDoor> open() async {
    HttpOverrides.global = null;
    return FakeDoor._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
  }

  static const key = 'stage';

  /// the key this Mac has itself
  String own = key;
  final HttpServer _server;
  final List<Socket> _lines = [];
  DoorClient client([String key = key]) => DoorClient(Uri.parse('http://127.0.0.1:${_server.port}'), key, again: const Duration(milliseconds: 20));

  int _starts = 1;
  String get word => 'w0rd$_starts';

  // ── what there is ──

  /// the first line of the stream. null: this Mac has not looked around itself yet
  Json? list = {
    'isAll': true,
    'bodies': <Json>[],
    'accounts': [account('')],
  };
  final Map<String, List<Json>> talks = {};
  final Map<String, Json?> menus = {};
  final Map<String, List<int>> faces = {};

  /// what is here of a large file, by its key; and those that are whole, by the name they got
  final Map<String, BytesBuilder> parts = {};
  final Map<String, Uint8List> whole = {};

  // ── how it behaves ──

  /// called before each piece is taken, with where it begins
  void Function(int at)? onPiece;

  /// how much it says it has of a large file, instead of the truth
  Object? hasOf;

  /// older than pieces
  bool isOld = false;

  /// takes questions and never answers
  bool isSilent = false;

  /// the app behind Tailscale is not open
  bool isShut = false;

  /// does what is asked there, and the line breaks before it can say so
  final Set<String> loses = {};

  /// says no there: status, its words, and the number it had where it went wrong
  final Map<String, (int, String, int?)> refuses = {};

  /// an answer there waits for this
  final Map<String, Future<void>> holds = {};

  // ── what it was asked ──

  /// "GET /one/talk?id=…", in order
  final List<String> asked = [];

  /// the bodies of what was posted, by path
  final Map<String, List<Json>> got = {};
  int times(String path) => asked.where((a) => a.split(' ').last.split('?').first == path).length;
  List<Json> posts(String path) => got[path] ?? const [];
  int get listeners => _lines.length;

  void push(Json news) {
    for (final l in _lines) {
      _chunk(l, utf8.encode('${jsonEncode(news)}\n'));
    }
  }

  /// A new start of the app: another word, and every line is gone.
  Future<void> restart() async {
    _starts++;
    await drop();
  }

  /// Another word, and the lines do not know it yet.
  void rename() => _starts++;

  Future<void> drop() async {
    final all = [..._lines];
    _lines.clear();
    for (final l in all) {
      l.destroy();
    }
  }

  Future<void> close() => _server.close(force: true);

  // ── answers ──

  Future<void> _answer(HttpRequest r) async {
    final List<int> body;
    try {
      body = await r.fold(<int>[], (all, d) => all..addAll(d));
    } on HttpException {
      // whoever asked has hung up in the middle, as an app does that is closed (seen on Windows)
      return;
    }
    final path = r.uri.path, q = r.uri.queryParameters;
    asked.add('${r.method} ${r.uri}');
    if (isSilent) return;
    void no(int status, String why, [int? was]) => _say(r, {'error': why, 'was': ?was}, status);
    if (isShut) {
      r.response.statusCode = 502;
      return r.response.close().ignore();
    }
    if (path == '/one/door') {
      return _say(r, {'word': word, 'proof': DoorSeal.proof(own, word: word, nonce: q['n']!)});
    }
    final sum = r.headers.value('x-door-body') ?? '';
    final seal = 'Door $word ${DoorSeal.seal(own, word: word, method: r.method, path: r.uri.toString(), body: sum)}';
    if (r.headers.value('authorization') != seal) return no(401, 'not paired');
    if (DoorSeal.sum(body) != sum) return no(400, 'not understood');
    final said = r.method == 'POST' && !const {'/one/file', '/one/piece'}.contains(path) ? jsonDecode(utf8.decode(body)) as Json : const <String, dynamic>{};
    if (r.method == 'POST') (got[path] ??= []).add(said);
    await holds[path];
    if (refuses[path] case (final status, final why, final was)) return no(status, why, was);
    if (path == '/one/live') return _live(r);

    final Json answer;
    switch (path) {
      case '/one/hello':
        answer = {'app': 'one', 'machine': 'studio'};
      case '/one/talk':
        answer = _talk(q);
      case '/one/menu':
        answer = {'ask': menus[q['id']]};
      case '/one/file':
        answer = {'path': '20270101-${q['name']}'};
      case '/one/piece' when !isOld:
        final part = parts[q['key']!] ??= BytesBuilder();
        if (r.method == 'GET') {
          answer = {'at': hasOf ?? part.length};
          break;
        }
        final at = int.parse(q['at']!), of = int.parse(q['of']!);
        onPiece?.call(at);
        if (isShut) return (await r.response.detachSocket(writeHeaders: false)).destroy();
        if (part.length == at) part.add(body);
        final isWhole = part.length == of, name = '20270101-${q['name']}';
        if (isWhole) whole[name] = parts.remove(q['key'])!.takeBytes();
        answer = {'at': isWhole ? of : part.length, if (isWhole) 'path': name};
      case '/one/say':
        final t = talks[said['id']] ??= [];
        final m = message('user', 'u${t.length}', said['text'] as String), pictures = said['files'] as List? ?? const [];
        t.add({
          ...m,
          'blocks': [
            if (said['text'] != '') ...m['blocks'] as List,
            for (final _ in pictures) {'type': 'image'},
          ],
        });
        answer = const {'ok': true};
      case '/one/choose':
        final now = Menu.read(menus[said['id']]);
        if (now == null || !now.asks(Menu.read(said['menu'])!)) return no(409, 'it does not ask any more');
        menus[said['id'] as String] = null;
        answer = const {'ok': true};
      case '/one/allow' || '/one/done' || '/one/esc' || '/one/wake' || '/one/sleep':
        answer = const {'ok': true};
      case '/one/face':
        final f = faces[q['id']];
        if (f == null) return no(404, 'no picture');
        r.response.add(f);
        return r.response.close().ignore();
      default:
        return no(404, 'not here');
    }
    if (loses.contains(path)) return (await r.response.detachSocket(writeHeaders: false)).destroy();
    _say(r, answer);
  }

  void _say(HttpRequest r, Json j, [int status = 200]) {
    final d = utf8.encode(jsonEncode(j));
    r.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..contentLength = d.length
      ..add(d);
    r.response.close().ignore();
  }

  /// The socket itself, so that it can break.
  Future<void> _live(HttpRequest r) async {
    final l = await r.response.detachSocket(writeHeaders: false);
    _lines.add(l);
    void gone() {
      _lines.remove(l);
      l.destroy();
    }

    l.listen((_) {}, onDone: gone, onError: (_) => gone());
    l.done.ignore();
    l.write('HTTP/1.1 200 OK\r\nContent-Type: application/x-ndjson\r\nTransfer-Encoding: chunked\r\n\r\n');
    // in two pieces, as a line of a phone brings it
    final d = utf8.encode('${jsonEncode(list ?? const {})}\n'), half = d.length ~/ 2;
    _chunk(l, d.sublist(0, half));
    await l.flush();
    _chunk(l, d.sublist(half));
  }

  void _chunk(Socket l, List<int> d) => l
    ..write('${d.length.toRadixString(16)}\r\n')
    ..add(d)
    ..write('\r\n');

  Json _talk(Map<String, String> q) {
    final all = talks[q['id']] ?? const [], etag = '${jsonEncode(all).length}-${all.length}-${q['bytes']}';
    if (q['had'] == etag) return {'same': true};
    // the end of it: a message counts as 100 000 bytes here, so the first reading has forty
    final most = int.parse(q['bytes'] ?? '4000000') ~/ 100000, end = all.length > most ? all.sublist(all.length - most) : all;
    final at = end.lastIndexWhere((m) => m['uuid'] == q['after']);
    return {'etag': etag, if (at >= 0) 'from': q['after'], 'messages': end.sublist(at + 1)};
  }
}

// ── made-up people ──

Json account(String target, {String user = 'kim', String host = 'studio', String? failed, double? silent, String? kind}) => {
  'account': {'target': target},
  'user': user,
  'host': host,
  'answer': failed == null
      ? {'ok': <String, Object>{}}
      : {
          'failed': {'_0': failed},
        },
  'silent': ?silent,
  'kind': ?kind,
};

Json body(
  String id,
  String repo, {
  String host = 'studio',
  String user = 'kim',
  String target = '',
  String hsession = 'home',
  String pane = 'w1:p1',
  String title = '',
  String status = 'idle',
  String? cwd,
  String? session,
  double size = 100,
  double changed = 1000,
  bool isTwin = false,
  double? slept,
}) => {
  'id': id,
  'session': session ?? id,
  'account': {'target': target},
  'user': user,
  'host': host,
  'hsession': hsession,
  'pane': pane,
  'title': title,
  'agent': 'claude',
  'status': status,
  'cwd': cwd ?? '/home/kim/Code/github.com/demo-co/$repo',
  'size': size,
  'changed': changed,
  'isTwin': isTwin,
  'slept': ?slept,
};

/// The answer [answer] to words that were written at [direct], and what was said last: the same, unless there is [last].
Json lastOf(String answer, {double direct = 0, String text = 'It is done.', String? last, String by = 'oracle', bool failed = false, List<String>? ids}) => {
  'modified': 1000,
  'last': {'id': last ?? '$answer·${text.length}', 'author': by, 'text': text, 'failed': failed},
  'answer': {'id': '$answer·${text.length}', 'author': 'oracle', 'text': text},
  'ids': ids ?? [answer],
  'reply': answer,
  'direct': direct,
  'hand': direct,
  'at': direct + 1,
  'v': 3,
};

Json message(String role, String uuid, String text, {double? at}) => {
  'role': role,
  'uuid': uuid,
  'at': at ?? DateTime.now().millisecondsSinceEpoch.toDouble(),
  'blocks': [
    {'type': 'text', 'text': text},
  ],
};

Json menu(String question, List<String> options) => {
  'question': [question],
  'options': [
    for (final (i, o) in options.indexed) {'n': i + 1, 'label': o},
  ],
};

/// Waits for something that comes in its own time, and not a moment longer.
Future<void> until(bool Function() isSo, [String what = 'it']) async {
  for (var i = 0; i < 500; i++) {
    if (isSo()) return;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  throw StateError('$what did not come');
}
