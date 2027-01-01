import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/wire.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/model.dart';

import '../support/fake_door.dart';

void main() {
  late FakeDoor mac;
  late MemoryKeep keep;
  final stores = <DoorStore>[];
  Future<DoorStore> store({bool isOnline = true, Duration tooSoon = Duration.zero, Duration lookAgain = const Duration(milliseconds: 100)}) async {
    final s = DoorStore(
      door: mac.client(),
      keep: keep,
      firstWait: const Duration(milliseconds: 40),
      longestWait: const Duration(milliseconds: 160),
      lookAgain: lookAgain,
      tooSoon: tooSoon,
    );
    stores.add(s);
    await s.ready;
    if (isOnline) await until(() => s.link.state == LinkState.online, 'the line');
    return s;
  }

  Json solis({String status = 'idle', double size = 100, double changed = 1000}) => body('1', 'solis-oracle', status: status, size: size, changed: changed);
  Future<void> quiet([int ms = 150]) => Future<void>.delayed(Duration(milliseconds: ms));
  Future<DoorConversation> opened(DoorStore s) async {
    s.open = '1';
    final c = s.conversation('1');
    await until(() => !c.isLoading, 'the chat');
    return c;
  }

  /// what the Mac does when a transcript has grown
  var size = 100.0;
  void grows({String status = 'idle'}) => mac.push({
    'bodies': [solis(status: status, size: size += 50, changed: 1000 + size)],
  });
  void writes(String role, String id, String text) => mac.talks['1']!.add(message(role, id, text));
  List<String> texts(DoorConversation c) => [for (final b in c.bubbles) b.text];
  int talks() => mac.times('/one/talk');

  setUp(() async {
    mac = await FakeDoor.open();
    keep = MemoryKeep();
    size = 100;
    mac.list = {
      'isAll': true,
      'accounts': [account('')],
      'bodies': [solis(), body('2', 'river-oracle')],
      'marks': {'s:start': '0'},
    };
    mac.talks['1'] = [message('user', 'q', 'How much sun?', at: 1000), message('assistant', 'a', 'Plenty.', at: 2000)];
  });
  tearDown(() async {
    for (final s in stores) {
      s.dispose();
    }
    stores.clear();
    await mac.close();
  });

  group('reading', () {
    test('only what is new comes, and it is put where it belongs', () async {
      final c = await opened(await store());
      expect(texts(c), ['How much sun?', 'Plenty.']);
      writes('user', 'q2', 'And tomorrow?');
      grows();
      await until(() => c.bubbles.length == 3);
      expect(mac.asked.lastWhere((a) => a.contains('/one/talk')), contains('after=a'));
      expect(texts(c), ['How much sun?', 'Plenty.', 'And tomorrow?']);
    });

    test('one reader at a time, and once more for all that came meanwhile', () async {
      final c = await opened(await store());
      final n = talks(), slow = Completer<void>();
      mac.holds['/one/talk'] = slow.future;
      grows();
      await until(() => talks() == n + 1);
      grows();
      grows();
      await quiet(80);
      expect(talks(), n + 1);
      writes('assistant', 'b', 'More.');
      mac.holds.clear();
      slow.complete();
      await until(() => c.bubbles.last.text.contains('More.'));
      await quiet(900);
      expect(talks(), n + 2);
    });

    test('a chat that nobody has open is not read when it grows', () async {
      final s = await store();
      await opened(s);
      s.open = null;
      await quiet(50);
      final n = talks();
      grows();
      await quiet();
      expect(talks(), n);
    });

    test('twenty at first, sixty more, and then a longer piece of the transcript', () async {
      mac.talks['1'] = [for (var i = 0; i < 120; i++) message('user', 'm$i', 'Line $i')];
      mac.list!['bodies'] = [solis(size: 12000000)];
      final c = await opened(await store());
      expect([c.bubbles.length, texts(c).first], [20, 'Line 100']);
      expect(c.hasOlder, isTrue);
      await c.loadOlder();
      expect([c.bubbles.length, texts(c).first], [40, 'Line 80'], reason: 'all that the first reading brought');
      await c.loadOlder();
      expect(mac.asked.last, contains('bytes=16000000'));
      expect([c.bubbles.length, texts(c).first], [100, 'Line 20']);
      await c.loadOlder();
      expect([c.bubbles.length, texts(c).first, c.hasOlder], [120, 'Line 0', false]);
    });

    test('older ones that do not come: what is there stays, and it can be tried again', () async {
      mac.talks['1'] = [for (var i = 0; i < 60; i++) message('user', 'm$i', 'Line $i')];
      mac.list!['bodies'] = [solis(size: 12000000)];
      final c = await opened(await store());
      await c.loadOlder();
      mac.refuses['/one/talk'] = (500, 'no', null);
      await c.loadOlder();
      expect(c.problem, isNotNull);
      expect([c.bubbles.length, c.hasOlder], [40, true]);
      mac.refuses.clear();
      await c.loadOlder();
      expect([c.bubbles.length, c.problem], [60, null]);
    });

    test('a chat that opens without a line comes with it', () async {
      mac.isShut = true;
      final s = await store(isOnline: false);
      s.open = '1';
      await quiet(50);
      expect(s.conversation('1').isLoading, isTrue);
      mac.isShut = false;
      await until(() => !s.conversation('1').isLoading);
    });

    test('why it could not be read is said in words for a person', () async {
      mac.refuses['/one/talk'] = (404, 'it is not there any more', null);
      final s = await store();
      s.open = '1';
      await until(() => s.conversation('1').problem != null);
      expect(s.conversation('1').problem, 'This chat is not there any more.');
    });
  });

  group('read', () {
    Future<List<Object?>> marks() async {
      await quiet();
      return [
        for (final d in mac.posts('/one/done'))
          if (d['marks'] != null) d['marks'],
      ];
    }

    test('only while it is open and the app in front', () async {
      final s = await store();
      s.isFront = false;
      await opened(s);
      expect(await marks(), isEmpty);
      s.isFront = true;
      expect(await marks(), [
        {'s:1': 'a·7'},
      ]);
    });

    test('not before the answer is through', () async {
      mac.list!['bodies'] = [solis(status: 'working')];
      await opened(await store());
      expect(await marks(), isEmpty);
      grows();
      expect(await marks(), [
        {'s:1': 'a·7'},
      ]);
    });

    test('the news begin behind the mark', () async {
      mac.talks['1']!.addAll([message('user', 'q2', 'And tomorrow?'), message('assistant', 'b', 'Clouds.')]);
      mac.list!['marks'] = {'s:1': 'a·7'};
      final c = await opened(await store());
      expect(c.newFrom, 'b');
    });
  });

  group('sending', () {
    test('it shows at once, and goes when the transcript has it', () async {
      final s = await store(), c = await opened(s), slow = Completer<void>();
      mac.holds['/one/say'] = slow.future;
      c.draft = ' Water the garden \n';
      unawaited(c.send());
      expect((c.bubbles.last.text, c.bubbles.last.delivery, c.draft), ('Water the garden', Delivery.sending, ''));
      expect(s.row('1')!.line, 'Water the garden');
      mac.holds.clear();
      slow.complete();
      await until(() => c.bubbles.last.id == 'u2');
      expect(texts(c), ['How much sun?', 'Plenty.', 'Water the garden']);
      await until(() => mac.posts('/one/done').any((d) => d['written'] != null));
    });

    test('one delivery at a time, and what was written meanwhile goes out together', () async {
      final c = await opened(await store()), slow = Completer<void>();
      mac.holds['/one/say'] = slow.future;
      for (final w in ['one', 'two', 'three']) {
        c.draft = w;
        unawaited(c.send());
      }
      await quiet(50);
      expect(mac.times('/one/say'), 1);
      mac.holds.clear();
      slow.complete();
      await until(() => mac.posts('/one/say').length == 2);
      expect([for (final p in mac.posts('/one/say')) p['text']], ['one', 'two\n\nthree']);
      await until(() => c.bubbles.every((b) => b.delivery == Delivery.sent && !b.id.startsWith('mine')));
    });

    test('a lost answer: it is never sent twice, and goes when the transcript has it after all', () async {
      final s = await store(), c = await opened(s), slow = Completer<void>();
      mac.loses.add('/one/say');
      // (the transcript is not there yet when it is read after the loss)
      c.draft = 'Open the gate';
      await c.send();
      mac.talks['1']!.removeLast();
      mac.holds['/one/talk'] = slow.future;
      expect(c.bubbles.last.delivery, Delivery.notSent);
      expect(c.problem, contains('may have arrived'));
      mac.loses.clear();
      await mac.restart();
      await until(() => s.link.state == LinkState.offline);
      await until(() => s.link.state == LinkState.online);
      await quiet(200);
      expect(mac.times('/one/say'), 1);
      writes('user', 'u2', 'Open the gate');
      mac.holds.clear();
      slow.complete();
      grows();
      await until(() => c.bubbles.last.id == 'u2');
      expect([c.bubbles.length, c.problem], [3, null]);
    });

    test('words lost between the Mac and the computer of the oracle are lost words, too', () async {
      final c = await opened(await store());
      mac.refuses['/one/say'] = (504, 'no connection', 0);
      c.draft = 'Open the gate';
      await c.send();
      await quiet();
      expect(c.bubbles.last.delivery, Delivery.notSent);
      expect(c.problem, contains('may have arrived'));
      expect(mac.times('/one/say'), 1);
    });

    test('the same words said before prove nothing', () async {
      mac.talks['1']!.add(message('user', 'old', 'yes'));
      final c = await opened(await store());
      mac.refuses['/one/say'] = (502, '', null);
      c.draft = 'yes';
      await c.send();
      grows();
      await quiet();
      expect([for (final b in c.bubbles) b.delivery], [Delivery.sent, Delivery.sent, Delivery.sent, Delivery.notSent]);
    });

    test('a clear no puts it back with the reason, and what was to follow it waits for the person, too', () async {
      final c = await opened(await store()), slow = Completer<void>();
      mac.holds['/one/say'] = slow.future;
      mac.refuses['/one/say'] = (422, 'half-written words stand in its field', null);
      c.draft = 'one';
      unawaited(c.send());
      c.draft = 'two';
      unawaited(c.send());
      await quiet(50);
      slow.complete();
      await until(() => c.problem?.startsWith('Half-written words') ?? false);
      await quiet();
      expect(mac.times('/one/say'), 1);
      expect([for (final b in c.bubbles.skip(2)) b.delivery], [Delivery.notSent, Delivery.notSent]);
      mac
        ..refuses.clear()
        ..holds.clear();
      c.drop(c.bubbles.last.id);
      await c.sendAgain(c.bubbles.last.id);
      await until(() => c.bubbles.last.id == 'u2');
      expect([c.bubbles.length, c.problem], [3, null]);
    });

    test('while a menu stands in its terminal nothing is typed into it', () async {
      mac.list!['bodies'] = [solis(status: 'blocked')];
      mac.menus['1'] = menu('Which gate?', ['North', 'South']);
      final s = await store(), c = await opened(s);
      await until(() => c.ask != null);
      c.draft = 'Wait for me';
      await c.send();
      await quiet();
      expect(mac.times('/one/say'), 0);
      expect(c.problem, isNotNull);
      mac.menus['1'] = null;
      grows();
      await until(() => mac.times('/one/say') == 1);
      expect(c.problem, null);
    });

    test('written without a line it waits for one', () async {
      final s = await store(), c = await opened(s);
      mac.isShut = true;
      await mac.drop();
      await until(() => s.link.state == LinkState.offline);
      c.draft = 'Later';
      await c.send();
      expect(c.bubbles.last.delivery, Delivery.sending);
      mac.isShut = false;
      await until(() => mac.posts('/one/say').length == 1);
    });

    /// Written one after the other without a line, so that all of it goes out as one message.
    Future<DoorConversation> together(List<String?> all) async {
      final s = await store(), c = await opened(s);
      mac.isShut = true;
      await mac.drop();
      await until(() => s.link.state == LinkState.offline);
      for (final w in all) {
        w == null ? c.addFile('gate.png', Uint8List.fromList([1, 2, 3]), isPicture: true) : c.draft = w;
        await c.send();
      }
      expect(s.row('1')!.line, all.last ?? 'Picture');
      mac.isShut = false;
      await until(() => c.bubbles.any((b) => b.id == 'u2'));
      await quiet();
      return c;
    }

    for (final (what, all) in const [
      ('a picture and then words', [null, 'What is this?']),
      ('words and then a picture', ['What is this?', null]),
      ('two pictures', [null, null]),
    ]) {
      test('$what that went out together are one message, and nothing of it stays behind', () async {
        final c = await together(all);
        expect(mac.times('/one/say'), 1);
        expect([for (final b in c.bubbles) b.id], ['q', 'a', 'u2']);
      });
    }

    group('written without a line, and the app was ended', () {
      Future<DoorStore> again({bool isFileLost = false}) async {
        final first = await store(), c = await opened(first);
        mac.isShut = true;
        await mac.drop();
        await until(() => first.link.state == LinkState.offline);
        c.addFile('gate.png', Uint8List.fromList([1, 2, 3]), isPicture: true);
        c.draft = 'Later';
        await c.send();
        first.dispose();
        stores.clear();
        await quiet(20);
        if (isFileLost) keep.all.removeWhere((k, _) => k.startsWith('file-'));
        mac.isShut = false;
        return store();
      }

      test('it goes by itself at the next start, once and with its file', () async {
        final s = await again();
        await until(() => mac.posts('/one/say').length == 1);
        expect(mac.posts('/one/say').single, {
          'id': '1',
          'text': 'Later',
          'files': ['20270101-gate.png'],
        });
        await until(() => s.conversation('1').bubbles.last.id == 'u2');
        await quiet();
        expect(mac.times('/one/say'), 1);
      });

      test('but not without its file', () async {
        final s = await again(isFileLost: true), c = s.conversation('1');
        await quiet();
        expect([mac.times('/one/say'), c.bubbles.last.delivery], [0, Delivery.notSent]);
        expect(c.problem, contains('file'));
      });
    });

    group('the same words were typed at the Mac a moment ago', () {
      setUp(() => mac.talks['1']!.add(message('user', 'old', 'ok', at: DateTime.now().millisecondsSinceEpoch - 30000.0)));

      for (final isRead in const [true, false]) {
        test(isRead ? 'the chat is read before they go' : 'and the chat cannot be read', () async {
          final s = await store(), slow = Completer<void>(), c = s.conversation('1');
          mac.holds['/one/talk'] = slow.future;
          if (!isRead) mac.refuses['/one/talk'] = (500, 'no', null);
          mac.refuses['/one/say'] = (422, 'half-written words stand in its field', null);
          s.open = '1';
          c.draft = 'ok';
          final sent = c.send();
          await quiet(50);
          expect(mac.times('/one/say'), 0);
          slow.complete();
          await sent;
          mac.refuses.remove('/one/talk');
          grows();
          await until(() => !c.isLoading);
          await quiet();
          expect((c.bubbles.last.text, c.bubbles.last.delivery), ('ok', Delivery.notSent));
          expect(c.problem, startsWith('Half-written words'));
        });
      }

      test('and once more while ours is refused: ours stands there again', () async {
        final c = await opened(await store()), slow = Completer<void>();
        mac.holds['/one/say'] = slow.future;
        mac.refuses['/one/say'] = (422, 'half-written words stand in its field', null);
        c.addFile('gate.png', Uint8List.fromList([1, 2, 3]), isPicture: true);
        c.draft = 'ok';
        final sent = c.send();
        await until(() => mac.times('/one/say') == 1);
        writes('user', 'new', 'ok');
        grows();
        await until(() => c.bubbles.last.id == 'new');
        slow.complete();
        await sent;
        await quiet();
        expect((c.bubbles.last.text, c.bubbles.last.delivery), ('ok', Delivery.notSent));
        expect(c.problem, startsWith('Half-written words'));
        expect(keep.all.keys.where((k) => k.startsWith('file-')), hasLength(1));
      });
    });

    test('a file goes ahead of the words that name it, and one that does not get there sends nothing', () async {
      final c = await opened(await store());
      mac.refuses['/one/file'] = (502, '', null);
      c.addFile('gate.png', Uint8List.fromList([1, 2, 3]), isPicture: true);
      c.draft = 'Look';
      await c.send();
      expect([c.bubbles.last.delivery, mac.times('/one/say')], [Delivery.notSent, 0]);
      expect(c.problem, contains('nothing was sent'));
      mac.refuses.clear();
      await c.sendAgain(c.bubbles.last.id);
      expect(mac.posts('/one/say').single['files'], ['20270101-gate.png']);
      await until(() => !keep.all.keys.any((k) => k.startsWith('file-')));
    });

    test('ended in the middle: the next start shows it as not sent, with its file, and sends nothing by itself', () async {
      final first = await store(), c = await opened(first);
      mac.holds['/one/say'] = Completer<void>().future;
      c.addFile('gate.png', Uint8List.fromList([1, 2, 3]), isPicture: true);
      c.draft = 'Look';
      unawaited(c.send());
      await until(() => mac.times('/one/say') == 1);
      c.draft = 'half a';
      first.dispose();
      stores.clear();
      mac.holds.clear();
      final s = await store(), again = s.conversation('1');
      await quiet();
      expect((again.draft, again.bubbles.last.text, again.bubbles.last.delivery), ('half a', 'Look', Delivery.notSent));
      expect(again.bubbles.last.files.single.bytes, [1, 2, 3]);
      expect(mac.times('/one/say'), 1);
    });

    test('words of a page go out alone, and what one is writing stays', () async {
      final s = await store(), c = await opened(s);
      c.draft = 'half a sen';
      c.addFile('gate.png', Uint8List.fromList([1, 2, 3]), isPicture: true);
      expect(c.say('Yes, Friday'), isNotNull);
      await until(() => mac.times('/one/say') == 1);
      expect(mac.posts('/one/say').single['text'], 'Yes, Friday');
      expect(mac.posts('/one/say').single['files'] ?? const [], isEmpty);
      expect((c.draft, c.files.length), ('half a sen', 1));
    });

    test('what was to follow a message that may be lost waits for the person, too', () async {
      final first = await store(), c = await opened(first);
      mac.holds['/one/say'] = Completer<void>().future;
      c.draft = 'Make a copy';
      unawaited(c.send());
      await until(() => mac.times('/one/say') == 1);
      c.draft = 'Delete the folder';
      unawaited(c.send());
      await quiet(50);
      first.dispose();
      stores.clear();
      mac.holds.clear();
      final s = await store(), again = s.conversation('1');
      await quiet();
      expect([for (final b in again.bubbles.skip(2)) (b.text, b.delivery)], [('Make a copy', Delivery.notSent), ('Delete the folder', Delivery.notSent)]);
      expect(mac.times('/one/say'), 1);
    });

    test('a device that can keep nothing any more sends nothing: after a restart it would send it twice', () async {
      keep = _FullKeep();
      final s = await store(), c = await opened(s);
      c.draft = 'Open the gate';
      await c.send();
      await quiet(50);
      expect(mac.times('/one/say'), 0);
      expect(c.problem, isNotNull);
      expect(c.bubbles.last.delivery, Delivery.notSent);
    });

    test('a kept file that nobody can read does not hold the words that follow', () async {
      final first = await store(isOnline: false), c = first.conversation('1');
      mac.holds['/one/say'] = Completer<void>().future;
      await until(() => first.link.state == LinkState.online);
      c.addFile('gate.png', Uint8List.fromList([1, 2, 3]), isPicture: true);
      c.draft = 'Look';
      unawaited(c.send());
      await until(() => mac.times('/one/say') == 1);
      first.dispose();
      stores.clear();
      mac.holds.clear();
      for (final k in keep.all.keys.where((k) => k.startsWith('file-')).toList()) {
        keep.all[k] = 'x';
      }
      final s = await store(), again = s.conversation('1');
      again.draft = 'hello';
      await again.send();
      await until(() => mac.times('/one/say') == 2, 'the words that follow');
    });

    test('and when it had arrived, it is gone', () async {
      final first = await store(), c = await opened(first);
      mac.loses.add('/one/say');
      mac.holds['/one/talk'] = Completer<void>().future;
      c.draft = 'Open the gate';
      await c.send();
      first.dispose();
      stores.clear();
      expect(keep.all['words'], contains('Open the gate'));
      mac.holds.clear();
      final s = await store();
      await until(() => s.conversation('1').bubbles.length == 3);
      await quiet(50);
      expect(s.conversation('1').bubbles.last.id, 'u2');
      expect(keep.all['words'], null);
    });

    test('rest in the middle of a delivery lets it arrive', () async {
      final s = await store(), c = await opened(s), slow = Completer<void>();
      mac.holds['/one/say'] = slow.future;
      c.draft = 'Open the gate';
      unawaited(c.send());
      await until(() => mac.times('/one/say') == 1);
      s.rest();
      slow.complete();
      await until(() => c.bubbles.last.delivery == Delivery.sent);
      s.comeBack();
      await until(() => c.bubbles.last.id == 'u2');
    });
  });

  group('a terminal that asks', () {
    Future<DoorConversation> asking(DoorStore s) async {
      final c = await opened(s);
      await until(() => c.ask != null, 'the question');
      return c;
    }

    setUp(() {
      mac.list!['bodies'] = [solis(status: 'blocked')];
      mac.menus['1'] = menu('One?', ['Yes', 'No']);
    });

    test('while the answer is on its way the question stays away, and no words are typed there', () async {
      final c = await asking(await store()), slow = Completer<void>();
      c.draft = 'then do B';
      await c.send();
      mac.holds['/one/choose'] = slow.future;
      unawaited(c.answer(c.ask!, const Choose(1)));
      await quiet(4200);
      grows(status: 'blocked');
      await quiet();
      expect([c.ask, mac.times('/one/say')], [null, 0]);
      slow.complete();
      await until(() => mac.menus['1'] == null);
      mac.menus['1'] = menu('Two?', ['Yes', 'No']);
      await until(() => c.ask?.question == 'Two?');
      expect(mac.times('/one/say'), 0, reason: 'they would have answered the next question');
      await c.answer(c.ask!, const Choose(1));
      await until(() => mac.times('/one/say') == 1);
      expect(c.problem, null);
    });

    test('the next question comes soon, though nothing else is heard', () async {
      final c = await asking(await store(lookAgain: const Duration(seconds: 8)));
      await c.answer(c.ask!, const Choose(1));
      mac.menus['1'] = menu('Two?', ['Yes', 'No']);
      await quiet(1500);
      expect(c.ask?.question, 'Two?');
    });

    test('the very same question asked anew comes, too', () async {
      final c = await asking(await store(lookAgain: const Duration(seconds: 8)));
      await c.answer(c.ask!, const Choose(1));
      mac.menus['1'] = menu('One?', ['Yes', 'No']);
      await quiet(4600);
      expect(c.ask?.question, 'One?');
    });

    test('a later one comes in a chat that nobody has open', () async {
      final s = await store(), c = await asking(s);
      await c.answer(c.ask!, const Choose(1));
      s.open = null;
      await quiet(1200);
      mac.push({});
      await quiet();
      mac.menus['1'] = menu('Two?', ['Yes', 'No']);
      mac.push({});
      await until(() => c.ask?.question == 'Two?');
    });

    test('nothing is looked at any more once the app is left', () async {
      final s = await store(), c = await asking(s);
      await c.answer(c.ask!, const Choose(1));
      s.rest();
      await quiet(50);
      final n = mac.asked.length;
      await quiet(1200);
      expect(mac.asked.length, n);
    });
  });

  group('answering', () {
    Json approval(String id, {String tool = 'Bash', Object? input}) => {
      'id': id,
      'session': '1',
      'tool': tool,
      'at': 5000,
      'input': input ?? {'command': 'git push'},
    };

    test('a yes goes out once, however often somebody taps', () async {
      mac.list!['asks'] = [approval('x')];
      final s = await store(), c = await opened(s), card = c.ask!;
      expect(s.listing().needs.single.id, '1');
      unawaited(c.answer(card, const Allow()));
      expect(c.ask, null);
      await c.answer(card, const Allow());
      await quiet(50);
      expect(mac.posts('/one/allow'), [
        {'id': 'x', 'allow': true, 'always': false},
      ]);
    });

    test('a tap that was meant for what stood there before does nothing', () async {
      mac.list!['asks'] = [approval('x')];
      final c = await opened(await store(tooSoon: const Duration(milliseconds: 400)));
      await c.answer(c.ask!, const Allow());
      expect([mac.times('/one/allow'), c.ask?.id], [0, 'x']);
      await quiet(400);
      await c.answer(c.ask!, const Deny('Not today'));
      expect(mac.posts('/one/allow').single['reason'], contains('Not today'));
    });

    test('an answer that did not get there brings the question back, and one that came too late does not', () async {
      mac.list!['asks'] = [approval('x')];
      final c = await opened(await store());
      mac.loses.add('/one/allow');
      await c.answer(c.ask!, const Allow());
      expect(c.ask?.id, 'x');
      expect(c.problem, contains('may not have arrived'));
      mac.loses.clear();
      mac.refuses['/one/allow'] = (404, 'answered already', null);
      await c.answer(c.ask!, const Allow());
      expect(c.ask, null);
      expect(c.problem, contains('changed nothing'));
    });

    test('an oracle that asks two things gets both answers together', () async {
      mac.list!['asks'] = [
        approval(
          'x',
          tool: 'AskUserQuestion',
          input: {
            'questions': [
              {
                'question': 'Which gate?',
                'options': [
                  {'label': 'North'},
                  {'label': 'South'},
                ],
              },
              {
                'question': 'When?',
                'options': [
                  {'label': 'Now'},
                ],
              },
            ],
          },
        ),
      ];
      final first = await store();
      var c = await opened(first);
      await c.answer(c.ask!, const Choose(2));
      expect(mac.times('/one/allow'), 0);
      expect(c.ask!.question, contains('When?'));
      // (also when the app is ended in between)
      first.dispose();
      stores.clear();
      await quiet(20);
      c = await opened(await store());
      expect(c.ask!.question, contains('When?'));
      await c.answer(c.ask!, const Choose(1));
      final said = mac.posts('/one/allow').single;
      expect(said['allow'], isFalse);
      expect(said['reason'], allOf(contains('South'), contains('Now')));
    });

    test('a menu is read once when it comes up, and again only in the open chat', () async {
      mac.list!['bodies'] = [solis(status: 'blocked'), body('2', 'river-oracle', status: 'blocked')];
      mac.menus
        ..['1'] = menu('Which gate?', ['North', 'South'])
        ..['2'] = menu('Which pump?', ['Old', 'New']);
      final s = await store();
      await until(() => s.conversation('1').ask != null && s.conversation('2').ask != null);
      for (var i = 0; i < 5; i++) {
        mac.push({});
        await quiet(60);
      }
      expect(mac.times('/one/menu'), 2);
      s.open = '1';
      final card = s.conversation('1').ask;
      await quiet(150);
      mac.push({});
      await quiet(50);
      expect(mac.asked.where((a) => a.contains('/one/menu?id=1')).length, greaterThan(1));
      expect(mac.asked.where((a) => a.contains('/one/menu?id=2')), hasLength(1));
      expect(identical(s.conversation('1').ask, card), isTrue, reason: 'the same question is the same card');
      await quiet(300);
      final n = mac.times('/one/menu');
      await quiet(300);
      expect(mac.times('/one/menu'), n, reason: 'nothing is asked while nothing comes');
    });

    test('a choice names its question, and a terminal that asks something else gets none', () async {
      mac.list!['bodies'] = [solis(status: 'blocked')];
      mac.menus['1'] = menu('Which gate?', ['North', 'South']);
      final c = await opened(await store());
      await until(() => c.ask != null);
      mac.menus['1'] = menu('Delete all?', ['Yes', 'No']);
      await c.answer(c.ask!, const Choose(1));
      expect(mac.menus['1'], isNotNull);
      expect(c.problem, contains('changed nothing'));
      await until(() => c.ask?.question == 'Delete all?');
      await c.answer(c.ask!, const Choose(2));
      expect(mac.posts('/one/choose').last['option'], 2);
      expect(mac.menus['1'], null);
      await quiet(50);
      expect(c.ask, null);
    });
  });

  test('Esc that does not get there is said', () async {
    final c = await opened(await store());
    await c.interrupt();
    expect(c.problem, null);
    mac.refuses['/one/esc'] = (422, 'it is not in that pane any more', null);
    await c.interrupt();
    expect(c.problem, startsWith('Another session runs'));
    c.clearProblem();
    expect(c.problem, null);
  });
}

class _FullKeep extends MemoryKeep {
  @override
  Future<bool> write(String name, String text) async => false;
}
