import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:oc_next/door/wire.dart';

/// A made-up purrclaws server that speaks its API for real, over http on this computer.
class FakePurr {
  FakePurr._(this._server) {
    _server.listen(_answer);
  }
  static Future<FakePurr> open() async {
    HttpOverrides.global = null;
    return FakePurr._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
  }

  final HttpServer _server;
  Uri get address => Uri.parse('http://127.0.0.1:${_server.port}');

  /// '' : whoever asks is the owner of the tailnet
  String key = 'pairKey';

  /// another program stands there
  bool isOther = false;
  final List<String> asked = [], keys = [];
  final List<Json> turns = [], verdicts = [];
  final List<HttpResponse> _events = [];

  List<Json> sessions = [
    {
      'sessionId': 's1',
      'summary': 'Water the garden',
      'firstPrompt': 'Water the garden',
      'cwd': '/home/purr/team/mali',
      'lastModified': 2000,
      'humanAt': 1000,
      'tag': 'purrbot:garden:g-mali',
      'engine': 'omp',
    },
  ];
  final Map<String, List<Json>> talks = {
    's1': [said('user', 'u1', 'Water the garden', 1000), said('assistant', 'a1', 'All **done**.', 2000)],
  };
  List<Json> asks = [];
  List<String> busy = [];

  /// the answer to the next turn, held open until the test closes it
  HttpResponse? turn;

  /// and its refusals first
  final List<(int, Json)> refusals = [];

  static Json said(String role, String id, String text, int at) => {
    'role': role,
    'uuid': id,
    'at': at,
    'blocks': [
      {'type': 'text', 'text': text},
    ],
  };

  void tell(Json event) {
    for (final e in _events) {
      e.write('data: ${jsonEncode(event)}\n\n');
      unawaited(e.flush());
    }
  }

  Future<void> write(Json line) async {
    turn!.write('${jsonEncode(line)}\n');
    await turn!.flush();
  }

  Future<void> _answer(HttpRequest q) async {
    final r = q.response, path = q.uri.path, auth = q.headers.value('authorization');
    asked.add('${q.method} $path');
    if (auth != null) keys.add(auth);
    void json(Object? v, [int status = 200]) {
      r
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(v));
      unawaited(r.close());
    }

    final body = utf8.decode(await q.fold(<int>[], (a, b) => a..addAll(b)), allowMalformed: true);
    if (isOther) {
      r
        ..statusCode = 401
        ..write('<html>who are you</html>');
      return unawaited(r.close());
    }
    if (key.isNotEmpty && auth != 'Bearer $key') return json({'error': 'sign in'}, 401);
    final parts = q.uri.pathSegments;
    switch ((q.method, parts)) {
      case (_, ['api', 'info']):
        json({'machine': 'purrclaws', 'version': '26.12.31', 'claudeVersion': 'thClaws'});
      case (_, ['api', 'events']):
        r
          ..bufferOutput = false
          ..headers.contentType = ContentType('text', 'event-stream');
        _events.add(r);
        r.write('data: {"type":"hello"}\n\n');
      case (_, ['api', 'workspaces']):
        json([
          {'id': 'local', 'name': 'This computer', 'kind': 'local'},
          {'id': 'garden', 'name': 'Garden', 'kind': 'team'},
        ]);
      case (_, ['api', 'workspaces', 'garden']):
        json({
          'id': 'garden',
          'name': 'Garden',
          'bots': [
            {'id': 'g-mali', 'name': 'Mali', 'cwd': '/home/purr/team/mali'},
            {'id': 'g-dao', 'name': 'Dao', 'cwd': '/home/purr/team/dao'},
          ],
        });
      case (_, ['api', 'sessions']):
        json(sessions);
      case (_, ['api', 'sessions', final id, 'tail']):
        json({'messages': talks[id] ?? []});
      case (_, ['api', 'sessions', final id]):
        final t = talks[id], tag = '"${jsonEncode(t).length}"';
        if (t == null) return json({'error': 'no such session'}, 404);
        r.headers.set('etag', tag);
        if (q.headers.value('if-none-match') == tag) {
          r.statusCode = 304;
          return unawaited(r.close());
        }
        json(t);
      case (_, ['api', 'session-states']):
        json([
          for (final b in busy) {'session': b, 'state': 'work'},
        ]);
      case ('GET', ['api', 'approvals']):
        json(asks);
      case ('POST', ['api', 'approvals', final id]):
        verdicts.add({'id': id, ...jsonDecode(body) as Json});
        asks = asks.where((a) => a['id'] != id).toList();
        json({'ok': true});
      case (_, ['api', 'bots', 'identities']):
        json({
          '/home/purr/team/mali': {'color': '#C9A227'},
        });
      case ('POST', ['api', 'turn']):
        turns.add(jsonDecode(body) as Json);
        if (refusals.isNotEmpty) {
          final (status, why) = refusals.removeAt(0);
          return json(why, status);
        }
        r
          ..bufferOutput = false
          ..headers.contentType = ContentType('application', 'x-ndjson');
        turn = r;
      case (_, ['api', 'turn', 'stop']):
        turns.add({'stop': jsonDecode(body)});
        json({'stopped': true});
      case _:
        json({'error': 'not found'}, 404);
    }
  }

  Future<void> close() => _server.close(force: true);
}
