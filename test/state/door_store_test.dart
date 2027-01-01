import 'dart:async';
import 'dart:convert';
import 'dart:io' show sleep;

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/trouble.dart';
import 'package:oc_next/door/wire.dart';
import 'package:oc_next/state/door_store.dart';
import 'package:oc_next/state/keep.dart';
import 'package:oc_next/state/model.dart';

import '../support/fake_door.dart';

void main() {
  late FakeDoor mac;
  late MemoryKeep keep;
  late Completer<void> held;
  final stores = <DoorStore>[];
  DoorStore store({String key = FakeDoor.key, Duration grace = const Duration(seconds: 45), Duration slowWait = const Duration(seconds: 45)}) {
    final s = DoorStore(
      door: mac.client(key),
      keep: keep,
      grace: grace,
      firstWait: const Duration(milliseconds: 40),
      longestWait: const Duration(milliseconds: 160),
      slowWait: slowWait,
      lookAgain: const Duration(milliseconds: 100),
      tooSoon: Duration.zero,
    );
    stores.add(s);
    return s;
  }

  setUp(() async {
    mac = await FakeDoor.open();
    keep = MemoryKeep();
    mac.list = {
      'isAll': true,
      'accounts': [account(''), account('kim@attic.example', host: 'attic')],
      'bodies': [
        body('1', 'solis-oracle', title: 'Weekly solar report'),
        body('2', 'river-oracle', host: 'attic', target: 'kim@attic.example', status: 'working'),
      ],
      'works': {
        '2': {
          'doing': {'kind': 'tool', 'tool': 'Read', 'detail': 'gate.log'},
        },
      },
      'lasts': {'1': lastOf('a', direct: 100)},
      'marks': {'s:start': '0'},
    };
  });
  tearDown(() async {
    for (final s in stores) {
      s.dispose();
    }
    stores.clear();
    await mac.close();
  });
  Future<void> online(DoorStore s) => until(() => s.link.state == LinkState.online, 'the line');
  Future<void> quiet([int ms = 150]) => Future<void>.delayed(Duration(milliseconds: ms));

  test('the list comes by itself, and what changes after it', () async {
    final s = store();
    expect(s.link.state, LinkState.connecting);
    await online(s);
    expect(s.isListed, isTrue);
    expect(s.row('2')!.line, 'Reads gate.log');
    expect(s.row('1')!.isUnread, isTrue);
    await until(() => s.mac?.machine == 'studio');
    mac.push({
      'bodies': [body('2', 'river-oracle', host: 'attic', target: 'kim@attic.example')],
      'works': <String, Object>{},
    });
    await until(() => s.row('2')!.state == ChatState.awake);
  });

  test('a transcript that grows while nobody has it open draws nothing anew', () async {
    final s = store();
    await online(s);
    await until(() => s.mac != null);
    var told = 0;
    s.addListener(() => told++);
    mac.push({
      'bodies': [body('1', 'solis-oracle', title: 'Weekly solar report', size: 900, changed: 9000)],
    });
    await quiet();
    expect(told, 0);
    expect(mac.times('/one/talk'), 0);
  });

  test('a Mac that starts anew is asked for its word once, and nobody notices', () async {
    final s = store();
    await online(s);
    expect(mac.times('/one/door'), 1);
    await mac.restart();
    await until(() => s.link.state == LinkState.offline);
    await online(s);
    expect(mac.times('/one/door'), 2);
  });

  test('401 in the middle: the new word is asked for once, and the question comes through', () async {
    final s = store();
    await online(s);
    await until(() => s.mac != null);
    mac.rename();
    await s.wake('1');
    expect(mac.times('/one/door'), 2);
    expect(mac.posts('/one/wake'), [
      {'id': '1'},
    ]);
  });

  test('a key that is not taken: said once, and not tried again in a moment', () async {
    final s = store(key: 'other');
    await until(() => s.link.state == LinkState.offline);
    expect(s.link.trouble!.kind, TroubleKind.unpaired);
    final n = mac.asked.length;
    await quiet(300);
    expect(mac.asked.length, n);
  });

  test('and when the right Mac answers there again, the line comes back by itself', () async {
    mac.own = 'other';
    final s = store(slowWait: const Duration(milliseconds: 100));
    await until(() => s.link.trouble?.kind == TroubleKind.unpaired);
    mac.own = FakeDoor.key;
    await online(s);
  });

  test('an app behind Tailscale that is not open is tried again until it is', () async {
    mac.isShut = true;
    final s = store();
    await until(() => s.link.trouble?.kind == TroubleKind.shut);
    mac.isShut = false;
    await online(s);
  });

  test('a dropped line: what was known stays, and only what is new is sent for', () async {
    final s = store();
    await online(s);
    await mac.drop();
    await until(() => s.link.state == LinkState.offline);
    expect(s.row('1'), isNotNull);
    await online(s);
    expect(mac.posts('/one/live').last['lasts'], {'1': 1000});
  });

  test('after the grace without a line everybody is silent, and the first whole news takes it back', () async {
    final s = store(grace: const Duration(milliseconds: 200));
    await online(s);
    mac.isShut = true;
    await mac.drop();
    await until(() => s.link.state == LinkState.offline);
    expect(s.row('2')!.isSilent, isFalse);
    await until(() => s.row('2')!.isSilent);
    expect(s.conversation('2').work, null, reason: 'nothing turns');
    mac.isShut = false;
    await online(s);
    expect(s.row('2')!.isSilent, isFalse);
    expect(s.conversation('2').work, isNotNull);
  });

  test('while it rests there is no line and no timer, and it comes back without saying so', () async {
    final timers = <Timer>[];
    await runZoned(
      () async {
        final s = store();
        s.open = '1';
        await online(s);
        await until(() => s.mac != null && !s.conversation('1').isLoading);
        s.conversation('1').draft = 'half a';
        expect(timers.where((t) => t.isActive), isNotEmpty, reason: 'else this test sees nothing');
        s.rest();
        await until(() => mac.listeners == 0);
        await quiet(50);
        expect(timers.where((t) => t.isActive), isEmpty);
        expect(s.link.state, LinkState.online);
        expect(keep.all['words'], contains('half a'));
        final n = mac.asked.length;
        await quiet(250);
        expect(mac.asked.length, n);
        final states = <LinkState>{};
        s.addListener(() => states.add(s.link.state));
        s.comeBack();
        await until(() => mac.listeners == 1);
        await quiet(50);
        expect(states, {LinkState.online});
      },
      zoneSpecification: ZoneSpecification(
        createTimer: (self, parent, zone, d, f) {
          final t = parent.createTimer(zone, d, f);
          timers.add(t);
          return t;
        },
        createPeriodicTimer: (self, parent, zone, d, f) {
          final t = parent.createPeriodicTimer(zone, d, f);
          timers.add(t);
          return t;
        },
      ),
    );
  });

  test('it rests also while the line is down: nothing is tried until somebody looks', () async {
    mac.isShut = true;
    final s = store();
    await until(() => s.link.state == LinkState.offline);
    s.rest();
    await quiet(50);
    final n = mac.asked.length;
    await quiet(300);
    expect(mac.asked.length, n);
    mac.isShut = false;
    s.comeBack();
    await online(s);
  });

  group('left in the middle of something', () {
    Json approval() => {
      'id': 'x',
      'session': '1',
      'tool': 'Bash',
      'at': 5000,
      'input': {'command': 'git push'},
    };

    test('an answer, a wake and an Esc still get there when the app is left at once', () async {
      mac.list!['asks'] = [approval()];
      final s = store();
      await online(s);
      await until(() => s.mac != null);
      final c = s.conversation('1');
      // (a line of its own, as after a while on a phone: it takes the longest then)
      s.door.renew();
      final all = [c.answer(c.ask!, const Allow()), s.wake('1'), c.interrupt()];
      expect(s.isSending, isTrue);
      s.rest();
      await Future.wait(all);
      expect(
        [
          for (final p in const ['/one/allow', '/one/wake', '/one/esc']) mac.times(p),
        ],
        [1, 1, 1],
      );
      expect([s.isSending, c.problem], [false, null]);
    });

    Future<DoorStore> leaves() async {
      final s = store();
      await online(s);
      mac.holds['/one/say'] = (held = Completer<void>()).future;
      s.conversation('1').draft = 'Open the gate';
      unawaited(s.conversation('1').send());
      await until(() => mac.times('/one/say') == 1);
      s.rest();
      return s;
    }

    Delivery? state(DoorStore s) => s.conversation('1').bubbles.lastOrNull?.delivery;

    test('words on their way outlast a while in the background', () async {
      final s = await leaves();
      await quiet(4300);
      s.comeBack();
      await online(s);
      await quiet();
      expect(state(s), Delivery.sending);
      held.complete();
      await until(() => state(s) == Delivery.sent);
      expect(mac.times('/one/say'), 1);
    });

    test('a device that slept meanwhile has dead lines: nobody waits for them', () async {
      final s = await leaves();
      await quiet(50);
      sleep(const Duration(milliseconds: 4300));
      s.comeBack();
      await until(() => state(s) == Delivery.notSent);
      expect(s.conversation('1').problem, contains('may have arrived'));
      held.complete();
      await online(s);
      await quiet();
      expect(mac.times('/one/say'), 1);
    });
  });

  group('what the Mac is owed is kept', () {
    Json? owed() => keep.all['words'] == null ? null : (jsonDecode(keep.all['words']!) as Json)['owed'] as Json;
    const spot = 'demo-co/solis-oracle@kim@studio/home';

    test('as soon as it is owed, and no longer than that', () async {
      final s = store();
      await online(s);
      mac.refuses['/one/done'] = (504, 'no connection', 0);
      await s.pin('1', true);
      await until(() => owed()?['pins']?[spot] == true);
      s.rest();
      mac.refuses.clear();
      s.comeBack();
      await until(() => mac.listeners == 1 && mac.posts('/one/done').length > 1);
      await until(() => owed() == null);
    });

    test('also while it is on its way, and when it is paid after the app was left', () async {
      final s = store(), slow = Completer<void>();
      await online(s);
      mac.holds['/one/done'] = slow.future;
      await s.pin('1', true);
      await until(() => mac.times('/one/done') == 1);
      s.rest();
      await quiet(20);
      expect(owed()?['pins'], {spot: true});
      slow.complete();
      await quiet(100);
      expect(owed(), null);
    });
  });

  test('a start without a line shows the list of last time', () async {
    final first = store();
    await online(first);
    first.rest();
    await quiet(20);
    expect(keep.all.values.join(), isNot(contains(FakeDoor.key)));
    mac.isShut = true;
    final s = store();
    await s.ready;
    expect(s.isListed, isTrue);
    expect([for (final o in s.listing().all) o.look.name], ['River', 'Solis']);
    expect(s.row('2')!.state, ChatState.awake, reason: 'nobody knows whether it works now');
  });

  test('something that nobody can read does not keep it from starting', () async {
    keep.all
      ..['list'] = '{"bodies":7'
      ..['words'] = '{"talks":{"1":{"draft":5,"left":"x"}},"owed":{}}';
    await online(store());
  });

  test('news of a page of its own alone reach whoever looks at it', () async {
    final s = store();
    await until(() => s.link.state == LinkState.online, 'the line');
    var told = 0;
    s.addListener(() => told++);
    mac.push({
      'missions': {
        'demo-co/solis-oracle': {'title': 'Run the house on the sun'},
      },
    });
    await until(() => s.told('missions') != null, 'the mission');
    await until(() => told > 0, 'a word of it');
  });

  test('a pin goes to the Mac by the place, and holds against older news of it', () async {
    const spot = 'demo-co/solis-oracle@kim@studio/home';
    final s = store();
    await online(s);
    mac.refuses['/one/done'] = (504, 'no connection', 0);
    await s.pin('1', true);
    await quiet(50);
    mac.push({'pins': <String>[]});
    await quiet(50);
    expect(s.row('1')!.isPinned, isTrue);
    mac.refuses.clear();
    await mac.drop();
    await until(() => s.link.state == LinkState.offline);
    await online(s);
    expect(mac.posts('/one/done').last, {
      'pins': {spot: true},
      'order': [spot],
    });
    final order = mac.asked.where((a) => a.contains('/one/done') || a.contains('/one/live')).toList();
    expect(order.last, contains('/one/live'), reason: 'what is owed is paid before the Mac tells its own');
    await s.pin('1', false);
    await until(() => mac.posts('/one/done').last['pins'][spot] == false);
  });

  test('the face of an oracle comes once, and is there at the next start', () async {
    mac.list!['pictures'] = {'demo-co/solis-oracle': 'one.png'};
    mac.faces['demo-co/solis-oracle'] = [1, 2, 3];
    final first = store();
    await until(() => first.row('1')?.soul.picture?.length == 3);
    first.rest();
    final s = store();
    await until(() => s.row('1')?.soul.picture?.length == 3);
    await online(s);
    await quiet(50);
    expect(mac.times('/one/face'), 1);
  });

  test('whoever is looked at stands in the list of lately, and the Mac hears of it', () async {
    final s = store();
    await online(s);
    s.open = '2';
    expect(s.row('2')!.talked, greaterThan(0));
    await until(() => mac.posts('/one/done').any((d) => d['talked'] != null));
  });

  test('sleep says in the words of the Mac what would stop', () async {
    final s = store();
    await online(s);
    mac.refuses['/one/sleep'] = (409, 'it stirs: works', null);
    await expectLater(s.sleep('2'), throwsA(isA<DoorTrouble>().having((e) => e.message, 'message', 'it stirs: works')));
    mac.refuses.clear();
    await s.sleep('2', anyway: true);
    expect(mac.posts('/one/sleep').last, {'id': '2', 'anyway': true});
  });

  test('pulling the list down asks for all of it again', () async {
    final s = store();
    await online(s);
    await s.refresh();
    expect(mac.posts('/one/live'), hasLength(2));
    mac.isShut = true;
    await s.refresh();
    expect(s.link.state, LinkState.offline);
  });
}
