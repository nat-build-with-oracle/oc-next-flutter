import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/canvas.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/ui/canvas_layout.dart';
import 'package:oc_next/ui/canvas_pictures.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';

// The rows are as a Mac writes them (test/live/canvas_check.dart).

const _ask = {
  'id': 'k3f7', 'of': 'solis-oracle', 'title': 'Poster', 'ask': 'Which one?', 'at': 300, 'changed': 300, //
  'things': [
    {'id': 'k3f7a', 'sum': 'aa', 'w': 400, 'h': 600, 'title': 'The sun'},
    {
      'id': 'k3f7b', 'sum': 'b3', 'w': 400, 'h': 600, 'title': 'Leaves', //
      'was': [
        {'sum': 'b2', 'w': 400, 'h': 500},
        {'sum': 'b1', 'w': 400, 'h': 400},
      ],
    },
  ],
};
const _note = {
  'id': 'w5n2', 'of': 'solis-oracle', 'at': 200, 'changed': 200, //
  'things': [
    {'id': 'w5n2a', 'words': 'No photo'},
  ],
};
const _old = {
  'id': 'a111', 'of': 'solis-oracle', 'at': 100, 'changed': 100, 'mine': {'touched': 5, 'seen': 100}, //
  'things': [
    {
      'id': 'a111a',
      'list': [
        {'words': 'Read', 'done': true},
        {'words': 'Wipe'},
      ],
    },
  ],
};
const _soul = 'demo-co/solis-oracle';

void main() {
  late FakeStore s;
  late List<Map<Object?, Object?>> told;
  late int reads;
  var rows = <Object?>[];
  FutureOr<Object?> Function()? door;
  void mark(String m) => s.change(
    () => s.pages['canvases'] = {
      'solis-oracle': {'at': 300, 'asks': true, 'mark': m},
    },
  );
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 5));
  List<Object?> ids() => [for (final d in told) d['id']];

  setUp(() {
    lang = Lang.en;
    s = FakeStore();
    told = [];
    reads = 0;
    rows = [
      _note,
      _ask,
      _old,
      7,
      {'id': 'broken'},
    ];
    door = null;
    s.answers['/one/canvas'] = (q, _) {
      reads++;
      expect(q, {'of': 'solis-oracle'});
      return {'mark': 'm', 'rows': rows};
    };
    s.answers['/one/done'] = (_, body) async {
      final deeds = ((body as Map)['deeds'] as List).cast<Map<Object?, Object?>>();
      await door?.call();
      told.addAll(deeds);
      return {'ok': true};
    };
    s.pages['canvases'] = {
      'solis-oracle': {'at': 300, 'asks': true, 'mark': 'm1'},
    };
  });
  tearDown(() => s.dispose());

  Future<Canvases> open() async {
    final c = Canvases.at(s)..look(_soul);
    await settle();
    return c;
  }

  test('rows come when somebody looks, the one that asks first, and what nobody can read is passed over', () async {
    final c = Canvases.at(s);
    expect(c.rows(_soul), isNull);
    expect(s.calls, isEmpty);
    c.look(_soul);
    await settle();
    expect([for (final r in c.rows(_soul)!) r.id], ['k3f7', 'w5n2', 'a111']);
    final b = c.rows(_soul)!.first.things[1];
    expect([for (final v in b.versions) v.sum], ['b1', 'b2', 'b3']);
    expect(c.rows(_soul)!.last.things.first.list, [(words: 'Read', isDone: true), (words: 'Wipe', isDone: false)]);
    expect(c.rows(_soul)!.last.isNew, isFalse);
    expect(canvasHead(s, _soul)?.asks, isTrue);
  });

  test('another mark and it is read again, and only while somebody looks', () async {
    final c = await open();
    s.change(() {});
    await settle();
    expect(reads, 1);
    mark('m2');
    await settle();
    expect(reads, 2);
    c.leave(_soul);
    mark('m3');
    await settle();
    expect(reads, 2);
  });

  test('an older Mac is asked for nothing', () async {
    s.pages.clear();
    final c = await open();
    expect(knowsCanvases(s), isFalse);
    expect(c.rows(_soul), isNull);
    expect(s.calls, isEmpty);
  });

  test('a choice shows at once and goes in the words of SlateDeed', () async {
    final c = await open(), r = c.rows(_soul)!.first;
    c.take(r, r.things[1]);
    expect(c.rows(_soul)!.firstWhere((x) => x.id == 'k3f7').took, 1);
    await settle();
    expect(told.single..remove('id'), {'row': 'solis-oracle/k3f7', 'thai': false, 'takes': 'k3f7b'});
    expect(c.waiting, 0);
  });

  test('a word about an older version says so, and a place on it is not kept', () async {
    final c = await open(), r = c.rows(_soul)!.first, b = r.things[1];
    c.say(r, b, 'more green', at: [0.5, 0.25], about: 'b1');
    var now = c.rows(_soul)!.first;
    expect(now.said(now.things[1]), (words: 'Version 1: more green', at: null, sum: 'b3'));
    c.say(r, b, 'here', at: [0.5, 0.25], about: 'b3');
    now = c.rows(_soul)!.first;
    expect(now.said(now.things[1])!.at, [0.5, 0.25]);
    await settle();
    expect([for (final d in told) d['about']], ['b1', 'b3']);
    expect(told.first['at'], [0.5, 0.25]);
  });

  test('deeds wait for the line, and go in their order', () async {
    final c = await open(), r = c.rows(_soul)!.first;
    door = () => throw DoorTrouble.noConnection;
    c.say(r, r.things[0], 'one');
    await settle();
    c.none(r, 'too loud');
    await settle();
    expect(c.waiting, 2);
    expect(c.isStuck, isTrue);
    expect(told, isEmpty);
    // (the next bit of news is not enough: the last try was a moment ago)
    s.change(() {});
    await settle();
    expect(told, isEmpty);
    door = null;
    s.change(() => s.link = const Link(LinkState.connecting));
    s.change(() => s.link = const Link(LinkState.online));
    await settle();
    expect([for (final d in told) d['says'] ?? d['none']], ['one', 'too loud']);
    expect(c.isStuck, isFalse);
  });

  test('one that is on its way is not overtaken', () async {
    final c = await open(), r = c.rows(_soul)!.first, gate = Completer<void>();
    door = () => gate.future;
    c.take(r, r.things[0]);
    c.take(r, r.things[1]);
    await settle();
    expect(s.calls.where((x) => x == 'ask /one/done'), hasLength(1));
    gate.complete();
    await settle();
    expect([for (final d in told) d['takes']], ['k3f7a', 'k3f7b']);
    expect(ids().toSet(), hasLength(2));
  });

  test('what the Mac does not understand is dropped alone, taken back and said', () async {
    final c = await open(), r = c.rows(_soul)!.first, note = c.rows(_soul)![1];
    s.change(() => s.link = const Link(LinkState.offline));
    c
      ..top(note, true)
      ..take(r, r.things[0])
      ..none(r, 'after all');
    final taken = <Object?>[];
    s.answers['/one/done'] = (_, body) {
      final deeds = ((body as Map)['deeds'] as List).cast<Map<Object?, Object?>>();
      if (deeds.any((d) => d['takes'] != null)) throw const DoorTrouble(TroubleKind.refused, status: 400, message: 'not understood');
      taken.addAll([for (final d in deeds) d['top'] ?? d['none']]);
      return {'ok': true};
    };
    s.change(() => s.link = const Link(LinkState.online));
    await settle();
    expect(taken, [true, 'after all']);
    expect(c.waiting, 0);
    expect(c.isTurnedDown, isTrue);
    expect(reads, 2);
  });

  test('what was read before the Mac had a deed does not undo it', () async {
    final c = await open(), r = c.rows(_soul)!.first, gate = Completer<void>();
    s.answers['/one/canvas'] = (_, _) async {
      await gate.future;
      return {'mark': 'm2', 'rows': rows};
    };
    mark('m2');
    c.take(r, r.things[0]);
    await settle();
    expect(told, hasLength(1));
    gate.complete();
    await settle();
    expect(c.rows(_soul)!.firstWhere((x) => x.id == 'k3f7').mine.took, 'k3f7a');
  });

  test('taken down and put back, also when the Mac has forgotten it meanwhile; a question is answered with it', () async {
    final c = await open(), r = c.rows(_soul)!.first;
    c.takeDown(r);
    expect(c.rows(_soul)!.any((x) => x.id == r.id), isFalse);
    await settle();
    rows = [_note];
    mark('m2');
    await settle();
    c.putBack(r);
    expect(c.rows(_soul)!.any((x) => x.id == r.id), isTrue);
    await settle();
    expect(told.first, containsPair('none', ''));
    expect([for (final d in told) d['isDown']], [true, false]);
  });

  test('it was seen: said once, and never as something that waits', () async {
    final c = await open(), r = c.rows(_soul)![1];
    door = () => throw DoorTrouble.noConnection;
    c
      ..seen(r)
      ..seen(r);
    await settle();
    expect(c.waiting, 0);
    expect(c.isStuck, isFalse);
    expect(c.rows(_soul)!.firstWhere((x) => x.id == r.id).isNew, isFalse);
    door = null;
    await c.sendNow();
    expect(told.single, containsPair('seen', 200));
  });

  test('a canvas that cannot be read says why, and is read with the next line', () async {
    s.answers['/one/canvas'] = (_, _) => throw DoorTrouble.noConnection;
    final c = await open();
    expect(c.unread(_soul)?.kind, TroubleKind.noConnection);
    final n = s.calls.length;
    s.change(() {});
    await settle();
    expect(s.calls, hasLength(n));
    s.answers['/one/canvas'] = (_, _) => {'mark': 'm1', 'rows': rows};
    s.change(() => s.link = const Link(LinkState.offline));
    s.change(() => s.link = const Link(LinkState.online));
    await settle();
    expect(c.unread(_soul), isNull);
    expect(c.rows(_soul), hasLength(3));
  });

  test('what fails on the old line after a new one has begun is read again by itself', () async {
    final gate = Completer<void>();
    s.answers['/one/canvas'] = (_, _) async {
      await gate.future;
      throw DoorTrouble.noConnection;
    };
    final c = await open();
    s.change(() => s.link = const Link(LinkState.offline));
    s.change(() => s.link = const Link(LinkState.online));
    s.answers['/one/canvas'] = (_, _) => {'mark': 'm1', 'rows': rows};
    gate.complete();
    await settle();
    expect(c.unread(_soul), isNull);
    expect(c.rows(_soul), hasLength(3));
  });

  test('pictures: each once, four at a time, and no more bytes than the shelf has room for', () async {
    final gate = Completer<void>(), p = CanvasPictures.at(s);
    var busy = 0, most = 0;
    s.answers['/one/canvas/picture'] = (q, _) async {
      most = most > ++busy ? most : busy;
      await gate.future;
      busy--;
      return q['sum'] == '3' ? throw DoorTrouble.noConnection : pngWide;
    };
    final all = [for (var i = 0; i < 9; i++) p.get('$i').then<Object>((d) => d, onError: (Object e) => e)];
    unawaited(p.get('0'));
    await settle();
    expect(busy, 4);
    gate.complete();
    expect((await Future.wait(all)).whereType<DoorTrouble>(), hasLength(1));
    expect(most, 4);
    expect(s.calls.where((c) => c == 'ask /one/canvas/picture'), hasLength(9));
    final shelf = Shelf(pngWide.length * 2)
      ..put('a', pngWide)
      ..put('b', pngWide);
    shelf.get('a');
    shelf.put('c', pngWide);
    expect(
      [
        for (final k in ['a', 'b', 'c']) shelf.get(k) != null,
      ],
      [true, false, true],
    );
  });

  test('a picture of the person goes once, and a broken line is said as what it is', () async {
    Object? said;
    s.answers['/one/file'] = (q, b) => utf8.encode('{"path":"x-gate.png"}');
    s.answers['/one/canvas/put'] = (_, body) {
      said = body;
      throw DoorTrouble.noConnection;
    };
    expect(await putOnCanvas(s, _soul, 'gate.png', pngWide), contains('nobody knows'));
    expect(said, {'of': 'solis-oracle', 'file': 'x-gate.png', 'thai': false});
    expect(s.calls.where((c) => c.contains('put')), hasLength(1));
    s.answers['/one/canvas/put'] = (_, _) => {'id': 'x'};
    expect(await putOnCanvas(s, '', 'gate.png', pngWide), isNull);
  });

  test('the plan: nothing is wider than there is room, nothing overlaps, and everything is there', () {
    LayThing p(double a) => (isPicture: true, size: a);
    LayThing b(double w) => (isPicture: false, size: w);
    final all = [
      LayRow([p(0.7), p(0.7), p(0.7)], asks: true),
      LayRow([p(1.6)]),
      LayRow([b(168)]),
      LayRow([p(1.5), p(1.5), p(1.5), p(1.5), p(1.5), p(1.5)]),
      LayRow([b(320), b(240), b(168), p(1)]),
      LayRow([p(0.66), p(0.66)], took: 1),
      for (var i = 0; i < 20; i++) LayRow([p(0.5 + i / 10)]),
    ];
    for (final room in [296.0, 351.0, 700.0, 1200.0]) {
      final plan = layCanvas(all, room), got = <(int, int)>[];
      for (final l in plan.lines) {
        var x = 0.0;
        for (final q in l.pieces) {
          expect(q.x, greaterThanOrEqualTo(x - 0.01));
          x = q.x + q.width;
          for (var k = 0; k < q.sizes.length; k++) {
            got.add((q.row, q.from + k));
          }
        }
        expect(x, lessThanOrEqualTo(room + 0.51), reason: '$room');
      }
      expect(got.toSet(), {
        for (var i = 0; i < all.length; i++)
          for (var k = 0; k < all[i].things.length; k++) (i, k),
      });
      expect(got, hasLength(got.toSet().length));
      expect(plan.lines.first.pieces.first.row, 0);
    }
    // in numbers, as the iPad has them: the first line is the largest
    final two = layCanvas([
      LayRow([p(1)]),
      LayRow([p(3)]),
    ], 400);
    expect([for (final l in two.lines) l.height], [300, 110]);
  });
}
