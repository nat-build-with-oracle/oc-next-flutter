import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../door/trouble.dart';
import '../state/model.dart';
import '../words.dart';
import 'demo_store.dart';

/// The Mac behind the made-up oracles: it answers what the pages for rooms, missions, canvases and new sessions ask, as the door of a real one
/// would. All of it lives in this memory.
class DemoMac {
  DemoMac(this._store);
  final DemoStore _store;
  static const _notHere = DoorTrouble(TroubleKind.refused, status: 404, message: 'not here');
  static const _ok = {'ok': true};

  Future<Object?> ask(String path, Map<String, String> query, Object? body) async {
    final said = body is Map ? body : const <String, Object?>{}, ids = [for (final i in said['ids'] as List? ?? const []) '$i'];
    switch (path) {
      // ── a new session, or a side job ──
      case '/one/folders':
        return [
          for (final (i, s) in demoSouls.indexed) {'path': '/srv/code/${s.id}', 'name': s.name, 'used': 100 - i},
        ];
      case '/one/open':
        return _makes(said['folder'] as String, said['account'] as String, null);
      case '/one/branch':
        final from = _store.row('${said['id']}');
        if (from == null) throw _notHere;
        final name = said['text'] == '' ? 'job-${++_count}' : '${said['text']}';
        return _makes(from.body.cwd.split('/wt/').first, from.body.target, name);
      case '/one/settle':
        final id = _made[said['pane']];
        if (id == null) throw const DoorTrouble(TroubleKind.refused, status: 404, message: 'no such place');
        return {
          'ready': {
            '_0': {'id': id},
          },
        };
      case '/one/trust' || '/one/allow' || '/one/choose':
        return _ok;
      case '/one/discard':
        if (_made.remove(said['pane']) case final id?) _store.remove(id);
        return _ok;
      case '/one/unsaved':
        return {
          'files': 0,
          'commits': 0,
          'beside': 0,
          'ignored': {'count': 0},
        };
      case '/one/close':
        _store.remove('${said['id']}');
        return _ok;
      case '/one/talk':
        return {'messages': <Object?>[]};

      // ── rooms ──
      case '/one/gather':
        final w = 'w${20 + ++_count}';
        for (final (i, id) in ids.indexed) {
          _store.seat(id, '$w:p${i + 1}', '${said['name']}');
        }
        return _ok;
      case '/one/part':
        for (final id in ids) {
          _store.seat(id, 'w${20 + ++_count}:p1', null);
        }
        return _ok;
      case '/one/room':
        for (final id in ids) {
          await _store.wake(id);
        }
        return {
          'up': {
            for (final id in ids)
              id: {
                'opened': {'ready': <String, Object?>{}},
              },
          },
        };

      // ── canvases ──
      case '/one/canvas':
        return {'rows': _rows[query['of'] ?? ''] ?? const <Object?>[]};
      case '/one/canvas/put':
        final of = '${said['of']}', sum = '${said['file']}', d = _pictures[sum];
        if (d == null) throw _notHere;
        final ui.Image i;
        try {
          i = (await (await ui.instantiateImageCodec(d)).getNextFrame()).image;
        } catch (_) {
          throw const DoorTrouble(TroubleKind.refused, status: 422, message: 'no picture');
        }
        final id = 'own${++_count}', now = demoMs(DateTime.now());
        (_rows[of] ??= []).add({
          'id': id,
          'of': of,
          'isMine': true,
          'at': now,
          'things': [
            {'id': '${id}a', 'sum': sum, 'w': i.width, 'h': i.height},
          ],
          'mine': {'seen': now},
        });
        i.dispose();
        _tell();
        return _ok;
      case '/one/done':
        for (final d in said['deeds'] as List? ?? const []) {
          _does(d as Map);
        }
        _tell();
        return _ok;
    }
    throw _notHere;
  }

  Future<Uint8List> bytes(String path, Map<String, String> query, Uint8List? body) async {
    switch (path) {
      case '/one/file':
        final name = 'demo-${++_count}';
        _pictures[name] = body!;
        return utf8.encode(jsonEncode({'path': name}));
      case '/one/canvas/picture':
        if (_pictures[query['sum']] case final d?) return d;
    }
    throw _notHere;
  }

  int _count = 0;

  /// what was made, by its pane
  final Map<String, String> _made = {};
  final Map<String, Uint8List> _pictures = {};

  Map<String, Object?> _makes(String folder, String target, String? job) {
    final n = ++_count, pane = 'w${20 + n}:p1', id = 'demo-new-$n';
    final soul = demoSouls.firstWhere((s) => folder.endsWith(s.id), orElse: () => demoSouls.first);
    _store.add(id, soul, target, pane, job);
    _made[pane] = id;
    return {'session': 'main', 'pane': pane};
  }

  // ── missions ──

  late Map<String, Object?> missions = {
    demoSouls[0].id: {
      'title': L('ทาสีประตูสวนใหม่', 'Paint the garden gate'),
      'say': L('เหลือเลือกวัน แล้วลงมือได้เลย', 'One day to choose, then it can begin'),
      'at': demoMs(_store.now.subtract(const Duration(minutes: 6))),
      'ask': {
        'words': L('เริ่มวันไหนดีครับ?', 'Which day shall it begin?'),
        'choices': [L('วันเสาร์', 'Saturday'), L('วันอาทิตย์', 'Sunday')],
      },
      'milestones': [
        {'title': L('วัดขนาดประตู', 'Measure the gate'), 'state': 'done', 'say': L('กว้าง 1.2 เมตร สูง 1.5 เมตร', '1.2 m wide, 1.5 m high')},
        {'title': L('ซื้อสี', 'Buy the paint'), 'state': 'done'},
        {
          'title': L('ลงมือทา', 'Paint it'),
          'state': 'now',
          'steps': [
            {'title': L('ขัดผิวเก่า', 'Sand the old coat'), 'state': 'now'},
            {'title': L('ทาสองรอบ', 'Two coats'), 'state': 'next'},
          ],
        },
        {'title': L('ถ่ายรูปผลงาน', 'Take a picture of it'), 'state': 'next'},
      ],
    },
    demoSouls[1].id: {
      'title': L('รายการเปิดเร็วขึ้นสองเท่า', 'The list opens twice as fast'),
      'at': demoMs(_store.now.subtract(const Duration(minutes: 30))),
      'milestones': [
        {'title': L('วัดก่อนแก้', 'Measure it as it is'), 'state': 'done'},
        {'title': L('เขียนใหม่', 'Write it anew'), 'state': 'done'},
        {'title': L('ทดสอบ', 'Run the tests'), 'state': 'now'},
      ],
    },
  };

  /// Words that answer the question of a mission: it goes on, and asks no more.
  void hears(String soul, String words) {
    final m = missions[soul];
    if (m is! Map || m['ask'] is! Map || !words.contains('“${(m['ask'] as Map)['words']}”')) return;
    missions = {
      ...missions,
      soul: {
        for (final MapEntry(:key, :value) in m.entries)
          if (key != 'ask') key: value,
        'say': L('ได้วันแล้ว', 'The day is set'),
        'at': demoMs(DateTime.now()),
      },
    };
  }

  // ── canvases ──

  late final Map<String, List<Map<String, Object?>>> _rows = {
    'solis-oracle': [
      {
        'id': 'k3f7',
        'of': 'solis-oracle',
        'at': _ago(15),
        'title': L('ป้ายหน้าสวน', 'The sign at the garden'),
        'ask': L('เอาข้อความไหนดีครับ?', 'Which words shall it have?'),
        'things': [
          {'id': 'k3f7a', 'words': L('ยินดีต้อนรับ เข้ามาได้เลย', 'Welcome, come in')},
          {'id': 'k3f7b', 'words': L('ระวังแมว (แมวใจดี)', 'Beware of the cat (it is kind)')},
        ],
      },
      {
        'id': 'h5v8',
        'of': 'solis-oracle',
        'at': _ago(90),
        'title': L('ต้องเตรียม', 'To prepare'),
        'things': [
          {
            'id': 'h5v8a',
            'list': [
              {'words': L('แปรงสองอัน', 'Two brushes'), 'done': true},
              {'words': L('กระดาษทราย', 'Sandpaper'), 'done': true},
              {'words': L('ผ้าเก่า', 'An old cloth')},
            ],
          },
        ],
      },
    ],
    '': [],
  };

  double _ago(int minutes) => demoMs(_store.now.subtract(Duration(minutes: minutes)));

  /// each canvas in a few words, as the news tell it
  late Map<String, Object?> canvases = _heads();
  Map<String, Object?> _heads() => {
    for (final MapEntry(key: of, value: rows) in _rows.entries)
      if (rows.isNotEmpty)
        of: {
          'at': rows.map((r) => r['at'] as double).reduce((a, b) => a > b ? a : b),
          'asks': rows.any((r) => r['ask'] != null && _mine(r)['took'] == null && _mine(r)['none'] == null && _mine(r)['isDown'] != true),
          'isNew': rows.any((r) => r['isMine'] != true && (r['at'] as double) > (_mine(r)['seen'] as num? ?? 0)),
          'mark': '$_count-${++_marks}',
        },
  };
  int _marks = 0;

  void _tell() {
    canvases = _heads();
    _store.news();
  }

  static Map<Object?, Object?> _mine(Map<String, Object?> row) => row['mine'] as Map? ?? const {};

  void _does(Map<Object?, Object?> d) {
    final [of, id] = '${d['row']}'.split('/');
    final row = _rows[of]?.where((r) => r['id'] == id).firstOrNull;
    if (row == null) return;
    final m = {..._mine(row)};
    if (d['takes'] != null) m.addAll({'took': d['takes'], 'none': null});
    if (d['none'] != null) m.addAll({'none': d['none'], 'took': null});
    if (d['says'] != null) {
      m['said'] = {
        ...m['said'] as Map? ?? const {},
        d['to']: {
          'words': d['says'],
          'sum': (row['things'] as List).cast<Map<Object?, Object?>>().where((t) => t['id'] == d['to']).firstOrNull?['sum'],
          if (d['at'] != null) 'at': [d['at']],
        },
      };
    }
    if (d['seen'] != null) m['seen'] = d['seen'];
    if (d['top'] != null) m['top'] = d['top'] == true ? demoMs(DateTime.now()) : null;
    if (d['isDown'] != null) m['isDown'] = d['isDown'];
    row['mine'] = m;
  }
}

/// who there is, the one with the most to show first
const demoSouls = [
  SoulLook(id: 'demo-co/solis-oracle', name: 'Solis', color: 0xFFC9A227, letters: 'So'),
  SoulLook(id: 'demo-co/river-oracle', name: 'River', color: 0xFF2F7F8E, letters: 'Ri'),
  SoulLook(id: 'demo-co/homekeeper-oracle', name: 'Homekeeper', color: 0xFF8A4F9D, letters: 'Ho'),
  SoulLook(id: 'demo-co/night-watch-oracle', name: 'Night Watch', color: 0xFFC2577A, letters: 'NW', emoji: '🦉'),
];

double demoMs(DateTime d) => d.millisecondsSinceEpoch.toDouble();
