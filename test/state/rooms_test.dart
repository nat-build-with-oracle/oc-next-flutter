import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/rooms.dart';
import 'package:oc_next/words.dart';

import '../support/fake_store.dart';
import '../support/seats.dart';

void main() {
  setUp(() => lang = Lang.en);
  late FakeStore s;
  late Rooms rooms;

  /// everybody alone, but for these three on studio
  setUp(() {
    s = FakeStore();
    alone(s);
    sit(s, Who.menu, 'w7:p11', room: 'Lamp');
    sit(s, Who.working, 'w7:p2', room: 'Lamp');
    sit(s, Who.empty, 'w7:pA', room: 'Lamp');
    rooms = Rooms.of(s);
  });
  List<String> ids(Room r) => [for (final c in r.all) c.id];

  test('who sits in one space of herdr is a room, in the order of the panes', () {
    final r = rooms.all.single;
    expect((r.name, r.host, r.id), ('Lamp', 'studio', 'kim@studio/main w7'));
    expect(ids(r), [Who.working, Who.empty, Who.menu]);
  });

  test('the same space on another computer is another one, and one conversation in two panes is no company', () {
    sit(s, Who.unread, 'w7:p1');
    expect(rooms.all, hasLength(1));
    final twin = s.row(Who.unread)!;
    s.rows = [...s.rows, seated(twin, 'w7:p2', id: 'twin', isTwin: true)];
    expect(rooms.all, hasLength(1));
  });

  test('who goes to sleep stays in the room, and so does a room in which all sleep', () {
    rooms.all;
    sit(s, Who.menu, '');
    expect(ids(rooms.all.single), [Who.working, Who.empty, Who.menu]);
    sit(s, Who.working, '');
    sit(s, Who.empty, '');
    expect(rooms.all.single.isAllAsleep, isTrue);
    expect(rooms.all.single.name, 'Lamp');
  });

  test('woken together they are found in another space', () {
    final mine = {for (final r in rooms.all.single.all) r.body.session};
    for (final (i, id) in [Who.menu, Who.working, Who.empty].indexed) {
      sit(s, id, 'w9:p$i');
    }
    expect(rooms.meet(mine)?.id, 'kim@studio/main w9');
    alone(s);
    expect(rooms.meet(mine), isNull);
  });

  test('a circle: awake, in one session of herdr, on a computer that answers', () {
    expect([for (final c in rooms.circles) (c.id, c.all.length)], [('kim@studio/main', 4), ('kim@attic/main', 2)]);
  });

  test('gathered under a name, and done when the news tell of it', () async {
    Object? said;
    s.answers['/one/gather'] = (_, body) {
      said = body;
      Future.microtask(() {
        sit(s, Who.failed, 'w5:p1');
        sit(s, Who.unread, 'w5:p2');
      });
      return {'ok': true};
    };
    expect(await rooms.gather([s.row(Who.failed)!, s.row(Who.unread)!], ' '), isNull);
    expect(said, {
      'ids': [Who.failed, Who.unread],
      'name': 'Night Watch + Solis',
    });
    expect(rooms.all, hasLength(2));
    expect(rooms.isMoving, isFalse);
  });

  test('why not, in words; what may have arrived is not sent again', () async {
    s.answers['/one/gather'] = (_, _) => throw const DoorTrouble(TroubleKind.late, status: 409, message: 'they are not in one session of herdr');
    expect(await rooms.gather(s.rows.take(2).toList(), 'x'), 'They are in different sessions of herdr and cannot sit together.');
    s.answers['/one/part'] = (_, _) => throw DoorTrouble.noConnection;
    expect(await rooms.part(rooms.all.single), contains('before you try again'));
    expect(s.calls, ['ask /one/gather', 'ask /one/part']);
  });

  test('parted are those who sit there now, not who has gone to another room since', () async {
    final was = rooms.all.single;
    sit(s, Who.menu, 'w8:p1', room: 'Gate');
    sit(s, Who.job, 'w8:p2', room: 'Gate');
    Object? said;
    s.answers['/one/part'] = (_, body) {
      said = body;
      sit(s, Who.working, 'w20:p1');
      return {'ok': true};
    };
    expect(await rooms.part(was), isNull);
    expect(said, {
      'ids': [Who.working, Who.empty],
    });
    alone(s);
    s.calls.clear();
    expect(await rooms.part(was), contains('do not sit together'));
    expect(s.calls, isEmpty);
  });

  test('while one room is moved another one is not, and that is said', () async {
    final wait = Completer<Object?>();
    s.answers['/one/gather'] = (_, _) => wait.future;
    final going = rooms.gather([s.row(Who.failed)!, s.row(Who.unread)!], 'x');
    expect(await rooms.part(rooms.all.single), contains('Another room is being moved'));
    wait.completeError(const DoorTrouble(TroubleKind.refused, status: 400, message: 'no'));
    expect(await going, 'no');
  });

  test('woken as one, and who did not come is said', () async {
    rooms.all;
    sit(s, Who.menu, '');
    sit(s, Who.working, '');
    s.answers['/one/room'] = (_, body) {
      expect(body, {
        'ids': [Who.working, Who.menu],
      });
      expect(rooms.waking, {Who.menu, Who.working});
      return {
        'up': {
          Who.menu: {
            'opened': {'trust': <String, Object?>{}},
          },
        },
        'wrong': {Who.working: 'its conversation is not there any more'},
      };
    };
    expect(
      await rooms.wake(rooms.all.single),
      'River: Its conversation is not on that computer any more.\nSolis: Something on its screen waits for an answer. Answer it in its terminal first.',
    );
    expect(rooms.waking, isEmpty);
  });

  test('an older Mac wakes one after the other', () async {
    rooms.all;
    sit(s, Who.menu, '');
    sit(s, Who.working, '');
    expect(await rooms.wake(rooms.all.single), isNull);
    expect(s.calls, ['ask /one/room', 'wake ${Who.working}', 'wake ${Who.menu}']);
    expect(s.row(Who.menu)!.state, ChatState.awake);
  });
}
