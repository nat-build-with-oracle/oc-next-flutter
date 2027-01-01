import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/words.dart';

import '../support/fake_door.dart';

const _mb = 1 << 20, _piece = 8 * _mb;

/// Large files: in pieces, ahead of the words, and never the words without them.
void main() {
  late FakeDoor mac;
  late MemoryKeep keep;
  late Directory folder;
  final stores = <DoorStore>[];
  final began = <int>[];

  Future<DoorStore> store() async {
    final s = DoorStore(
      door: mac.client(),
      keep: keep,
      firstWait: const Duration(milliseconds: 40),
      longestWait: const Duration(milliseconds: 160),
      tooSoon: Duration.zero,
    );
    stores.add(s);
    await s.ready;
    await until(() => s.link.state == LinkState.online, 'the line');
    return s;
  }

  Future<DoorConversation> opened([DoorStore? s]) async {
    final c = ((s ?? await store())..open = '1').conversation('1');
    await until(() => !c.isLoading, 'the chat');
    return c;
  }

  /// each megabyte has a number of its own, so that a piece in a wrong place is seen
  Future<File> film(int mb, [String name = 'gate.mov']) async {
    final f = File('${folder.path}/$name'), out = f.openWrite();
    for (var i = 0; i < mb; i++) {
      out.add(Uint8List(_mb)..fillRange(0, _mb, i + 1));
    }
    await out.close();
    return f;
  }

  Future<File> added(DoorConversation c, int mb, {bool isCopy = false}) async {
    final f = await film(mb);
    c.addPath('gate.mov', f.path, mb * _mb, isPicture: false, isCopy: isCopy);
    return f;
  }

  Future<void> quiet([int ms = 150]) => Future<void>.delayed(Duration(milliseconds: ms));
  int said() => mac.times('/one/say');

  setUp(() async {
    lang = Lang.en;
    mac = await FakeDoor.open();
    keep = MemoryKeep();
    folder = Directory.systemTemp.createTempSync('films');
    began.clear();
    mac
      ..onPiece = began.add
      ..list = {
        'isAll': true,
        'accounts': [account('')],
        'bodies': [body('1', 'solis-oracle')],
      };
    mac.talks['1'] = [message('user', 'q', 'How much sun?', at: 1000)];
  });
  tearDown(() async {
    for (final s in stores) {
      s.dispose();
    }
    stores.clear();
    await mac.close();
    folder.deleteSync(recursive: true);
  });

  test('a film goes ahead in pieces, and the words wait for it', () async {
    final c = await opened(), hold = Completer<void>(), seen = <double>[];
    c.addListener(() => seen.addAll([for (final f in c.files) ?f.progress]));
    mac.holds['/one/piece'] = hold.future;
    final f = await added(c, 21);
    c.draft = 'Who came in?';
    await c.send();
    await quiet();
    expect((c.sendsWhenUp, c.draft, said()), (true, 'Who came in?', 0));
    hold.complete();
    await until(() => said() == 1, 'the words');
    expect(began, [0, _piece, 2 * _piece]);
    expect(mac.whole['20270101-gate.mov'], await f.readAsBytes());
    expect(mac.posts('/one/say').single, {
      'id': '1',
      'text': 'Who came in?',
      'files': ['20270101-gate.mov'],
    });
    // the Mac takes it on to the computer of this chat
    expect(mac.asked.where((a) => a.startsWith('POST /one/piece')), everyElement(contains('&id=1')));
    expect(seen.toSet(), {0, 8 / 21, 16 / 21});
    expect(keep.all.keys.where((k) => k.startsWith('file-')), isEmpty);
    await quiet();
    expect((said(), c.files.length, c.sendsWhenUp, f.existsSync()), (1, 0, false, true));
  });

  test('up to 20 MB it goes in one go', () async {
    final c = await opened();
    await added(c, 9);
    await until(() => c.files.single.isReady);
    expect((mac.times('/one/file'), mac.times('/one/piece')), (1, 0));
  });

  test('a line that breaks loses one piece, and it goes on by itself when the line is back', () async {
    final c = await opened();
    mac.onPiece = (at) {
      began.add(at);
      if (at == _piece && began.length == 2) {
        mac.isShut = true;
        unawaited(mac.drop());
      }
    };
    await added(c, 21);
    c.draft = 'Who came in?';
    await c.send();
    await until(() => began.length == 2);
    await quiet(300);
    expect((said(), c.problem), (0, null));
    mac.isShut = false;
    await until(() => said() == 1, 'the words');
    expect(began, [0, _piece, _piece, 2 * _piece]);
    expect(mac.whole.values.single.length, 21 * _mb);
  });

  test('an answer that was lost after the piece had come: that piece is not sent again', () async {
    final c = await opened();
    mac.onPiece = (at) {
      began.add(at);
      if (began.length == 1) mac.loses.add('/one/piece');
    };
    await added(c, 21);
    await until(() => mac.parts.values.any((p) => p.length == _piece));
    await quiet(60);
    mac.loses.clear();
    await until(() => c.files.single.isReady);
    expect(began, [0, _piece, 2 * _piece]);
  });

  test('after a new start it goes on where the Mac has it, and the words wait for the person', () async {
    final first = await store(), c = await opened(first), stuck = Completer<void>();
    mac.onPiece = (at) {
      began.add(at);
      if (at == 0) mac.holds['/one/piece'] = stuck.future;
    };
    await added(c, 21);
    c.draft = 'Who came in?';
    await c.send();
    await until(() => mac.parts.values.any((p) => p.length == _piece));
    await quiet(50);
    first.dispose();
    stores.clear();
    expect(keep.all.values.every((v) => v.length < 2000), isTrue, reason: 'it is kept by its path');
    mac.holds.clear();
    final again = (await store()).conversation('1');
    await until(() => again.files.firstOrNull?.isReady ?? false, 'the film');
    expect(began, [0, _piece, 2 * _piece]);
    await quiet();
    expect((again.draft, said()), ('Who came in?', 0));
    // and what the Mac has by now is known after the next start, too
    await again.send();
    expect(mac.posts('/one/say').single['files'], ['20270101-gate.mov']);
  });

  for (final isCopy in const [true, false]) {
    test('taken out in the middle it stops, and ${isCopy ? 'the copy goes' : 'the file of the person stays'}', () async {
      final c = await opened(), stuck = Completer<void>();
      mac.holds['/one/piece'] = stuck.future;
      final f = await added(c, 21, isCopy: isCopy);
      await until(() => mac.times('/one/piece') == 1);
      c.draft = 'Look';
      await c.send();
      c.removeFile(c.files.single.id);
      stuck.complete();
      await quiet(300);
      expect((c.files.length, c.problem, c.sendsWhenUp, said(), c.draft), (0, null, false, 0, 'Look'));
      expect(began, isEmpty);
      expect(f.existsSync(), !isCopy);
    });
  }

  test('who writes on takes the wish to send back', () async {
    final c = await opened(), hold = Completer<void>();
    mac.holds['/one/piece'] = hold.future;
    await added(c, 21);
    c.draft = 'Delete';
    await c.send();
    c.draft = 'Delete noth';
    hold.complete();
    await until(() => c.files.single.isReady);
    await quiet();
    expect((c.sendsWhenUp, said()), (false, 0));
  });

  test('a Mac that is too old for it says so, and nothing goes', () async {
    mac.isOld = true;
    final c = await opened();
    await added(c, 21);
    c.draft = 'Look';
    await c.send();
    await until(() => c.files.isEmpty);
    await quiet();
    expect(c.problem, contains('has to be updated'));
    expect((c.draft, said()), ('Look', 0));
  });

  test('a file that is gone is said by its name', () async {
    final c = await opened();
    c.addPath('gate.mov', '${folder.path}/none.mov', 21 * _mb, isPicture: false);
    await until(() => c.files.isEmpty);
    expect(c.problem, contains('gate.mov cannot be opened'));
  });

  test('a full disk: it stays, nothing goes, and Send tries it again', () async {
    mac.refuses['/one/piece'] = (507, 'the disk of that Mac is nearly full', null);
    final c = await opened();
    await added(c, 21);
    c.draft = 'Look';
    await until(() => c.files.single.hasFailed);
    expect(c.problem, contains('nearly full'));
    final n = mac.times('/one/piece');
    await quiet();
    expect((mac.times('/one/piece'), said()), (n, 0));
    mac.refuses.clear();
    await c.send();
    await until(() => said() == 1);
  });

  test('more than 2 GB is not taken at all', () async {
    final c = await opened();
    c.addPath('gate.mov', '${folder.path}/none.mov', (2 << 30) + 1, isPicture: false);
    expect(c.files, isEmpty);
    expect(c.problem, contains('2 GB'));
  });

  for (final odd in const [10 * _piece, -3, 'much']) {
    test('a Mac that says it has $odd of it does not break the chat', () async {
      mac.hasOf = odd;
      final c = await opened();
      await added(c, 21);
      await until(() => c.files.single.isReady || c.files.single.hasFailed, 'an end');
      mac.hasOf = null;
      c.draft = 'Look';
      await c.send();
      await until(() => said() == 1, 'the words');
      expect(mac.whole.values.last.length, 21 * _mb);
    });
  }

  test('for a chat that is gone nothing goes up', () async {
    final first = await store(), c = await opened(first);
    mac.holds['/one/piece'] = Completer<void>().future;
    await added(c, 21);
    await until(() => mac.times('/one/piece') > 0);
    first.dispose();
    stores.clear();
    mac.holds.clear();
    mac.list = {...mac.list!, 'bodies': <Map<String, dynamic>>[]};
    final n = mac.times('/one/piece'), again = (await store()).conversation('1');
    await until(() => again.files.isNotEmpty);
    await quiet(200);
    expect(mac.times('/one/piece'), n);
  });

  group('a draft of the last time whose files are still read from the disk', () {
    late _SlowKeep slow;
    Future<DoorConversation> again() async {
      final first = await store(), c = await opened(first);
      c.addFile('gate.png', Uint8List.fromList([1, 2, 3]), isPicture: true);
      c.draft = 'Look';
      await quiet(20);
      first.dispose();
      stores.clear();
      await quiet(20);
      keep = slow = _SlowKeep(keep.all);
      return (await store()).conversation('1');
    }

    test('Send waits for them, and goes once', () async {
      final c = await again();
      expect((c.draft, c.files.length), ('Look', 0));
      unawaited(c.send());
      unawaited(c.send());
      await quiet();
      expect(said(), 0);
      slow.hold.complete();
      await until(() => said() == 1);
      await quiet();
      expect(
        [for (final p in mac.posts('/one/say')) p['files']],
        [
          ['20270101-gate.png'],
        ],
      );
    });

    test('whoever ends the app meanwhile finds them again', () async {
      await again();
      stores.single.dispose();
      stores.clear();
      await quiet(20);
      keep = MemoryKeep()..all.addAll(keep.all);
      final c = (await store()).conversation('1');
      await until(() => c.files.isNotEmpty, 'the file');
    });

    test('one that is not there any more is said, and the words wait', () async {
      final c = await again();
      unawaited(c.send());
      keep.all.removeWhere((k, _) => k.startsWith('file-'));
      slow.hold.complete();
      await until(() => c.problem != null);
      await quiet();
      expect((c.problem, c.draft, said()), ('An attached file is not here any more. Nothing was sent.', 'Look', 0));
    });
  });

  test('words that were lost with a film are not sent again by themselves', () async {
    final c = await opened();
    mac.loses.add('/one/say');
    mac.holds['/one/talk'] = Completer<void>().future;
    await added(c, 21);
    c.draft = 'Look';
    await c.send();
    await until(() => c.problem != null);
    await quiet(300);
    expect((said(), c.bubbles.last.delivery), (1, Delivery.notSent));
  });

  test('thrown away on the Mac meanwhile: nothing is said, and the next Send brings it anew', () async {
    final c = await opened();
    await added(c, 21);
    await until(() => c.files.single.isReady);
    // (as the Mac says it: 504 on the line, and 0 for what it was)
    mac.refuses['/one/say'] = (504, 'no file', 0);
    c.draft = 'Look';
    await c.send();
    expect(c.bubbles.last.delivery, Delivery.notSent);
    expect(c.problem, contains('nothing was sent'));
    mac.refuses.clear();
    mac.whole.clear();
    await c.sendAgain(c.bubbles.last.id);
    expect(mac.whole, hasLength(1));
    expect(mac.posts('/one/say').last['files'], ['20270101-gate.mov']);
  });
}

/// reads the files only when it is let
class _SlowKeep extends MemoryKeep {
  _SlowKeep(Map<String, String> was) {
    all.addAll(was);
  }
  final hold = Completer<void>();
  @override
  Future<String?> read(String name) async {
    if (name.startsWith('file-')) await hold.future;
    return super.read(name);
  }
}
