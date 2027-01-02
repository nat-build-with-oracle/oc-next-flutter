import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/door.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/purr/purr_door.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/model.dart';
import 'package:oc_next/state/starting.dart';
import 'package:oc_next/door/wire.dart';

import '../support/fake_door.dart' show until;
import '../support/fake_purr.dart';

Matcher trouble(TroubleKind k) => throwsA(isA<DoorTrouble>().having((e) => e.kind, 'kind', k));

/// The same store as with a Mac, and a purrclaws server behind it.
void main() {
  late FakePurr purr;
  late MemoryKeep keep;
  final stores = <DoorStore>[];
  setUp(() async {
    purr = await FakePurr.open();
    keep = MemoryKeep();
  });
  tearDown(() async {
    for (final s in stores) {
      s.dispose();
    }
    stores.clear();
    await purr.close();
  });
  PurrDoor door([String key = 'pairKey']) => PurrDoor(purr.address, key, keep: keep, soon: const Duration(milliseconds: 20));
  Future<DoorStore> store([String line = 'All done.']) async {
    final s = DoorStore(door: door(), keep: keep, firstWait: const Duration(milliseconds: 40), tooSoon: Duration.zero);
    stores.add(s);
    await until(
      () => s.link.state == LinkState.online && s.row('s1')?.line == line,
      'the list "$line"',
    ).catchError((Object e) => throw StateError('$e: ${s.link.state} ${s.row('s1')?.line}'));
    return s;
  }

  Future<DoorStore> openChat() async {
    final s = await store();
    s.open = 's1';
    await until(() => !s.conversation('s1').isLoading, 'the chat');
    return s;
  }

  group('who answers', () {
    test('a purrclaws server, with its key and for the owner of the tailnet without one', () async {
      expect((await door().hello()).machine, 'purrclaws');
      purr.key = '';
      expect((await door('').hello()).version, '26.12.31');
    });
    test('a key that is wrong, and one that is missing', () async {
      await expectLater(door('other').hello(), trouble(TroubleKind.unpaired));
      await expectLater(door('').hello(), trouble(TroubleKind.unpaired));
    });
    test('somebody else never gets to see the key', () async {
      purr.isOther = true;
      await expectLater(door().hello(), trouble(TroubleKind.notOracleOne));
      expect(purr.keys, isEmpty);
    });
  });

  test('cats stand in the list as oracles, and a cat without a chat does too', () async {
    final s = await store(), r = s.row('s1')!;
    expect(s.kind, ServerKind.purr);
    expect((r.name, r.place, r.state, r.talked, r.isUnread), ('Mali', 'Garden', ChatState.awake, 1000, false));
    expect(s.row('new:garden/g-dao')!.name, 'Dao');
    expect(s.hosts.map((h) => h.host), ['Garden']);
    await until(() => s.row('s1')!.soul.color == 0xFFC9A227, 'its colour');
  });

  test('what is new is unread, and read once it was looked at, also after a new start', () async {
    final s = await store();
    purr.talks['s1']!.add(FakePurr.said('assistant', 'a2', 'The roses, too.', 3000));
    purr.sessions.first['lastModified'] = 3000;
    // (as another device would cause it: the server tells no time of its own here)
    purr.tell({'type': 'turn.ended', 'id': 's1'});
    await until(() => s.row('s1')!.isUnread, 'the news');
    s.open = 's1';
    await until(() => s.conversation('s1').bubbles.isNotEmpty && !s.row('s1')!.isUnread, 'read');
    s.open = null;
    await until(() => keep.all['purr']?.contains('"s1":3000') ?? false, 'it is kept');
    expect(s.row('s1')!.isUnread, isFalse);
    final again = await store('All done. The roses, too.');
    expect(again.row('s1')!.isUnread, isFalse);
  });

  test('a message goes out, its answer grows on the screen, and ends as the transcript has it', () async {
    final s = await openChat(), c = s.conversation('s1')..draft = 'And the roses?';
    unawaited(c.send());
    await until(() => purr.turn != null, 'the turn');
    expect(c.bubbles.last.delivery, Delivery.sending);
    final t = purr.turns.single;
    expect((t['prompt'], t['sessionId'], t['workspace'], t['bot']), ('And the roses?', 's1', 'garden', 'g-mali'));
    purr.talks['s1']!.add(FakePurr.said('user', 'u2', 'And the roses?', DateTime.now().millisecondsSinceEpoch));
    await purr.write({'type': 'recall', 'hits': <Object>[]});
    await purr.write({'type': 'init', 'sessionId': 's1'});
    await purr.write({'type': 'phase', 'phase': 'tool', 'tool': 'bash'});
    await until(() => c.work?.tool == 'Bash', 'what it does');
    await purr.write({'type': 'delta', 'text': 'They are '});
    await until(() => c.bubbles.last.text == 'They are', 'the first words');
    await purr.write({'type': 'delta', 'text': 'wet.'});
    await until(() => c.bubbles.last.text == 'They are wet.', 'the rest');
    expect(c.bubbles.where((b) => b.text == 'And the roses?').single.delivery, Delivery.sent);
    purr.talks['s1']!.add(FakePurr.said('assistant', 'a2', 'They are wet.', DateTime.now().millisecondsSinceEpoch));
    await purr.write({'type': 'result', 'isError': false});
    await purr.turn!.close();
    await until(() => c.work == null && c.bubbles.last.id == 'a2', 'the end');
    expect(c.bubbles.where((b) => b.text == 'They are wet.').length, 1);
  });

  test('while another one writes there the words wait, and go out after it', () async {
    final s = await openChat(), c = s.conversation('s1')..draft = 'Me too';
    purr.refusals.add((
      409,
      {
        'error': 'being written',
        'writer': {'by': 'chat'},
      },
    ));
    unawaited(c.send());
    await until(() => purr.turns.length == 2, 'the second try');
    expect(c.bubbles.last.delivery, Delivery.sending);
  });

  test('a clear no stands at the message, in its own words', () async {
    final s = await openChat(), c = s.conversation('s1')..draft = 'Hello';
    purr.refusals.add((429, {'error': 'the limit for today is reached'}));
    await c.send();
    expect((c.bubbles.last.delivery, c.problem), (Delivery.notSent, 'the limit for today is reached'));
  });

  test('a card that waits for a yes, and the answer to it', () async {
    final s = await openChat();
    purr.asks = [
      {
        'id': 'ask1',
        'session': 's1',
        'cwd': '/home/purr/team/mali',
        'tool': 'bash',
        'input': {'command': 'rm -r build'},
        'at': 5000,
      },
    ];
    purr.tell({
      'type': 'approvals.changed',
      'ids': ['s1'],
    });
    await until(() => s.conversation('s1').ask != null, 'the card');
    final card = s.conversation('s1').ask!;
    expect((card.tool, card.detail, s.row('s1')!.state), ('Bash', 'rm -r build', ChatState.needsYou));
    await s.conversation('s1').answer(card, const Deny('keep it'));
    expect((purr.verdicts.single['id'], purr.verdicts.single['allow']), ('ask1', false));
    expect(purr.verdicts.single['reason'], contains('keep it'));
    await until(() => s.row('s1')!.state != ChatState.needsYou, 'it is gone');
  });

  test('a new chat: it stands open at once, and stays the same one when the server names it', () async {
    final s = await store();
    await newChat(s, folder: '/home/purr/team/mali', account: 'garden');
    final id = s.open!;
    expect(id, startsWith('new-'));
    expect(s.row(id)!.name, 'Mali');
    final c = s.conversation(id)..draft = 'Plant a tree';
    unawaited(c.send());
    await until(() => purr.turn != null, 'the turn');
    expect(purr.turns.single.containsKey('sessionId'), isFalse);
    purr.talks['s2'] = [FakePurr.said('user', 'u9', 'Plant a tree', DateTime.now().millisecondsSinceEpoch)];
    await purr.write({'type': 'init', 'sessionId': 's2'});
    await until(() => c.work != null && c.bubbles.single.delivery == Delivery.sent, 'it is at work');
    expect((s.open, s.row('s2')), (id, null));
    await c.interrupt();
    expect((purr.turns.last['stop'] as Json)['sessionId'], 's2');
  });

  test('a pin is of the chat, and is there again after a new start', () async {
    final s = await store();
    await s.pin('s1', true);
    await until(() => keep.all['purr']?.contains('"pins":["s1"]') ?? false, 'it is kept');
    final again = await store();
    await until(() => again.row('s1')!.isPinned, 'the pin');
  });

  test('a new chat before the first list: the cats are fetched, and without a line it says so at once', () async {
    final d = door();
    expect(await d.ask('/one/folders'), hasLength(2));
    await expectLater(d.ask('/one/open', body: {'folder': '/home/purr/team/mali', 'account': 'garden'}), trouble(TroubleKind.noConnection));
    d.close();
  });

  test('whoever still waits for a store that was left does no harm', () async {
    final s = DoorStore(door: door(), keep: keep)..dispose();
    await untilNews(s, () => false, const Duration(milliseconds: 20));
  });
}
