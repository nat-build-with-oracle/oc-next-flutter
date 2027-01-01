import 'dart:math';

import 'package:flutter/foundation.dart';

import '../door/trouble.dart';
import '../words.dart';
import 'model.dart';
import 'starting.dart';
import 'store.dart';

// A room: a few who sit side by side in one space of herdr. Room.swift, RoomMaker.swift and Reach/{Gather,Dens}.swift in oc-next.

class Room {
  const Room({required this.id, required this.name, required this.host, required this.all});

  /// the space in herdr: "kim@studio/home w26". Woken together they are in another one
  final String id;
  final String name, host;

  /// those who are awake in the order of their panes, so they sit where they were put; then those who sleep
  final List<ChatRow> all;
  List<ChatRow> get asleep => all.where(isAsleep).toList();
  bool get isAllAsleep => all.every(isAsleep);
}

bool isAsleep(ChatRow r) => r.state == ChatState.asleep || r.body.pane.isEmpty;

/// Those who can sit together: everybody awake in one session of herdr. No terminal can leave its session.
class Circle {
  const Circle(this.id, this.session, this.host, this.all);
  final String id, session, host;
  final List<ChatRow> all;
}

/// herdr counts p1 … p9, pA … pZ, p11 …
int _byPane(ChatRow a, ChatRow b) {
  final x = a.body.pane.split(':').last, y = b.body.pane.split(':').last;
  return x.length != y.length ? x.length.compareTo(y.length) : x.compareTo(y);
}

/// One conversation that is open twice is no company.
List<ChatRow> _once(Iterable<ChatRow> all) {
  final seen = <String>{};
  return [
    for (final r in all)
      if (seen.add(r.body.session)) r,
  ];
}

/// All rooms of one Mac, and what is done with them. The same object as long as the store lives: it remembers who sat where, for the news
/// do not tell this app the room of one that sleeps.
class Rooms extends ChangeNotifier {
  Rooms._(this.store);
  final Store store;
  static final Expando<Rooms> _all = Expando();
  static Rooms of(Store store) => _all[store] ??= Rooms._(store);

  /// the most that herdr puts on one page, and the longest name of a room
  static const most = 12, longest = 40;

  /// how long the news may take to tell of a room that was made
  static const patience = Duration(seconds: 8);

  /// session -> the room it was seen in last
  final Map<String, ({String id, String name})> _sat = {};

  /// who is on the way up, by chat; and whether a room is being made or parted
  final Set<String> waking = {};
  bool isMoving = false;

  List<Room> get all {
    final by = <String, List<ChatRow>>{}, every = everybody(store), rows = _once([...every.where((r) => !r.body.isTwin), ...every]);
    for (final r in rows.where((r) => !isAsleep(r))) {
      final i = r.body.pane.indexOf(':');
      if (i > 0) (by['${r.body.place} ${r.body.pane.substring(0, i)}'] ??= []).add(r);
    }
    for (final MapEntry(:key, value: them) in by.entries) {
      them.sort(_byPane);
      final name = them.map((r) => r.body.room).nonNulls.firstOrNull;
      for (final r in them) {
        // (one who is left alone while the others sleep is still in the room)
        if (them.length > 1) {
          _sat[r.body.session] = (id: key, name: name ?? them.first.name);
        } else if (_sat[r.body.session]?.id != key) {
          _sat.remove(r.body.session);
        }
      }
    }
    for (final r in rows.where(isAsleep)) {
      if (_sat[r.body.session] case final was?) (by[was.id] ??= []).add(r);
    }
    return [
      for (final MapEntry(:key, value: them) in by.entries)
        if (them.length > 1) Room(id: key, name: _sat[them.first.body.session]?.name ?? them.first.name, host: them.first.body.host, all: them),
    ]..sort((a, b) => a.isAllAsleep != b.isAllAsleep ? (a.isAllAsleep ? 1 : -1) : '${a.name} ${a.id}'.compareTo('${b.name} ${b.id}'));
  }

  List<Circle> get circles {
    final by = <String, List<ChatRow>>{};
    for (final r in _once(everybody(store).where((r) => !isAsleep(r) && !r.isSilent))) {
      (by[r.body.place] ??= []).add(r);
    }
    double heard(ChatRow r) => max(r.talked, r.at ?? 0);
    return [
      for (final MapEntry(:key, value: them) in by.entries)
        if (them.length > 1) Circle(key, them.first.body.hsession, them.first.body.host, them..sort((a, b) => heard(b).compareTo(heard(a)))),
    ]..sort((a, b) => heard(b.all.first).compareTo(heard(a.all.first)));
  }

  /// The room of these by now, by their sessions: where the most of them are. While they come up each stands alone for a moment, and nobody
  /// loses the seat for that. null: they sit together no longer.
  /// [at]: of two halves it is the one that stayed there
  Room? meet(Set<String> sessions, {String? at}) {
    Room? best;
    var n = 0;
    for (final r in all) {
      final own = r.all.where((r) => sessions.contains(r.body.session)).length;
      if (own > n || own == n && r.id == at) (best, n) = (r, own);
    }
    return n > 1 ? best : null;
  }

  /// What a room is called when nobody says a name: who sits there.
  static String nameOf(List<ChatRow> who) {
    final name = who.take(3).map((r) => r.name).join(' + ');
    // (by whole letters: half of an emoji is none)
    return String.fromCharCodes(name.runes.take(longest)) + (who.length > 3 ? ' +${who.length - 3}' : '');
  }

  /// Their terminals come onto one page of herdr. null: it went well.
  Future<String?> gather(List<ChatRow> who, String name) => _move(() async {
    final called = name.trim().isEmpty ? nameOf(who) : name.trim();
    await store.ask(
      '/one/gather',
      body: {
        'ids': [for (final r in who) r.id],
        'name': called,
      },
      wait: 80,
    );
    final mine = {for (final r in who) r.body.session};
    await untilNews(store, () => all.any((r) => {for (final o in r.all) o.body.session}.containsAll(mine)), patience);
  });

  /// Everybody goes home again, to a space that is called as before. Only who sits there at this moment: whoever has left since [room] was
  /// drawn may sit in another one, and would be taken out of that.
  Future<String?> part(Room room) async {
    final now = meet({for (final r in room.all) r.body.session}, at: room.id);
    if (now == null) return L('ไม่ได้นั่งด้วยกันแล้ว', 'They do not sit together any more.');
    return _move(() async {
      await store.ask(
        '/one/part',
        body: {
          'ids': [for (final r in now.all) r.id],
        },
        wait: 80,
      );
      for (final r in now.all) {
        _sat.remove(r.body.session);
      }
      await untilNews(store, () => meet({for (final r in now.all) r.body.session}) == null, patience);
    });
  }

  Future<String?> _move(Future<void> Function() deed) async {
    if (isMoving) return L('กำลังย้ายห้องอื่นอยู่ รอสักครู่แล้วลองอีกครั้ง', 'Another room is being moved. Wait a moment, then try again.');
    isMoving = true;
    notifyListeners();
    try {
      await deed();
      return null;
    } on DoorTrouble catch (e) {
      return isLost(e) ? L('สายหลุดกลางทาง ดูห้องก่อนลองอีกครั้ง', 'The line broke on the way. Look at the rooms before you try again.') : startWords(e);
    } finally {
      isMoving = false;
      notifyListeners();
    }
  }

  /// Those of a room who sleep come up together, and sit as they sat. What comes back: who did not, and why.
  Future<String?> wake(Room room) async {
    final who = room.asleep.where((r) => !waking.contains(r.id)).toList(), wrong = <String>[];
    if (who.isEmpty) return null;
    waking.addAll(who.map((r) => r.id));
    notifyListeners();
    try {
      final told = await store.ask(
        '/one/room',
        body: {
          'ids': [for (final r in who) r.id],
        },
        wait: 240,
      );
      final up = told is Map && told['up'] is Map ? told['up'] as Map : const {}, no = told is Map && told['wrong'] is Map ? told['wrong'] as Map : const {};
      for (final r in who) {
        final opened = up[r.id] is Map ? (up[r.id] as Map)['opened'] : null;
        if (no[r.id] case final String why) {
          wrong.add('${r.name}: ${startWords(DoorTrouble(TroubleKind.refused, message: why))}');
        } else if (opened is Map && !opened.containsKey('ready')) {
          wrong.add('${r.name}: ${startWords(const DoorTrouble(TroubleKind.refused, message: 'it did not wake'))}');
        }
      }
    } on DoorTrouble catch (e) {
      // (an older Mac knows no rooms: one after the other, each to a place of its own)
      if (e.status != 404) return startWords(e);
      for (final r in who) {
        try {
          await store.wake(r.id);
        } on DoorTrouble catch (e) {
          wrong.add('${r.name}: ${startWords(e)}');
        }
      }
    } finally {
      waking.removeAll(who.map((r) => r.id));
      notifyListeners();
    }
    return wrong.isEmpty ? null : wrong.join('\n');
  }
}
