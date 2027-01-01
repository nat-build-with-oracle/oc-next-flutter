import 'dart:async';

import 'package:flutter/material.dart';

import '../state/model.dart';
import '../state/rooms.dart';
import '../state/store.dart';
import '../words.dart';
import 'chat_row.dart' show sure;
import 'face.dart';
import 'form.dart';
import 'parts.dart';
import 'room_maker.dart';
import 'room_view.dart';
import 'theme.dart';

/// Several chats side by side: who sits in one room, and who is asked into one. RoomsPage.swift in oc-next.
class RoomsPage extends StatelessWidget {
  const RoomsPage({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final rooms = Rooms.of(store), t = T.of(context);
    return Scaffold(
      backgroundColor: t.side,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([store, rooms]),
          builder: (context, _) {
            final all = rooms.all, up = all.where((r) => !r.isAllAsleep).toList(), down = all.where((r) => r.isAllAsleep).toList();
            final canMake = rooms.circles.isNotEmpty;
            return Column(
              children: [
                _head(context, canMake && all.isNotEmpty),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
                    children: [
                      if (all.isEmpty && !store.isListed)
                        const SkeletonRows(count: 3)
                      else if (all.isEmpty)
                        Nothing(
                          Icons.meeting_room_outlined,
                          L('ยังไม่มีห้อง', 'No room yet'),
                          canMake
                              ? L(
                                  'oracle ที่อยู่ใน space เดียวกันของ herdr จะมานั่งด้วยกันที่นี่ เห็นทุกแชทพร้อมกัน',
                                  'Oracles in one space of herdr sit together here: you see all their chats at once',
                                )
                              : L('ต้องมี oracle ที่ตื่นอยู่ใน session เดียวกันของ herdr ตั้งแต่สองตัว', 'It takes two who are awake in one session of herdr'),
                          button: canMake ? Pill(L('สร้างห้อง', 'New room'), () => unawaited(makeRoom(context, store)), kind: PillKind.ink) : null,
                        ),
                      _Cards(up, store),
                      if (down.isNotEmpty) SectionHead(L('หลับอยู่', 'Asleep')),
                      _Cards(down, store),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _head(BuildContext context, bool canMake) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 6, 16, 6),
    child: Row(
      children: [
        if (ModalRoute.of(context)?.canPop ?? false)
          RoundButton(Icons.arrow_back, L('กลับ', 'Back'), () => Navigator.pop(context))
        else
          const SizedBox(width: 12),
        const SizedBox(width: 6),
        Expanded(child: Semantics(header: true, child: Txt(L('ห้อง', 'Rooms'), Role.heading, lines: 1))),
        if (canMake) RoundButton(Icons.add, L('สร้างห้อง', 'New room'), () => unawaited(makeRoom(context, store))),
      ],
    ),
  );
}

/// One under the other, and in two columns where there is room.
class _Cards extends StatelessWidget {
  const _Cards(this.all, this.store);
  final List<Room> all;
  final Store store;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, room) {
      final width = room.maxWidth >= 720 ? (room.maxWidth - 14) / 2 : room.maxWidth;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [for (final r in all) SizedBox(key: ValueKey(r.id), width: width, child: _Card(r, store))],
      );
    },
  );
}

/// One room: its name, and everybody who sits there. A press opens it.
class _Card extends StatelessWidget {
  const _Card(this.room, this.store);
  final Room room;
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), about = '${L('${room.all.length} ตัว', '${room.all.length}')} · ${room.host}';
    final (words, ink) = roomState(room, t);
    return PaperCard(
      padding: EdgeInsets.zero,
      ring: room.all.any((r) => r.state == ChatState.needsYou) ? t.needs.withValues(alpha: 0.7) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Press(
            onTap: () => unawaited(openRoom(context, store, room)),
            label: [L('ห้อง ${room.name}', 'Room ${room.name}'), ...room.all.map((r) => '${r.name} ${stateWords(r.state)}'), room.host, words].join(', '),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt(room.name, Role.name, lines: 2),
                  Txt('$about · $words', Role.small, color: ink),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 16,
                    runSpacing: 10,
                    children: [
                      for (final r in room.all)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 9,
                          children: [
                            Face(r.soul, size: 28, state: isAsleep(r) ? ChatState.asleep : r.state, isSilent: r.isSilent, ground: t.sheet),
                            Flexible(child: Txt(r.name, Role.label, color: isAsleep(r) ? t.text2 : null, lines: 1)),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: RoomDeeds(room, store)),
        ],
      ),
    );
  }
}

/// What there is to say of all of them in one word: who waits for the person comes first.
(String, Color) roomState(Room r, T t) {
  int count(ChatState s) => r.all.where((c) => c.state == s && !isAsleep(c)).length;
  final needs = count(ChatState.needsYou), works = count(ChatState.working);
  if (needs > 0) return (L('$needs ตัวรอคุณ', needs == 1 ? '1 waits for you' : '$needs wait for you'), t.needs);
  if (works > 0) return (L('$works กำลังทำงาน', '$works working'), t.text2);
  if (r.isAllAsleep) return (L('หลับทั้งห้อง', 'all asleep'), t.text2);
  return (L('พร้อม', 'ready'), t.text2);
}

/// What one can do with a room, on its card and in the room itself. What went wrong is said at the foot of the page.
class RoomDeeds extends StatelessWidget {
  const RoomDeeds(this.room, this.store, {super.key, this.onParted, this.isRoom = true});
  final Room room;
  final Store store;
  final VoidCallback? onParted;

  /// false: they sit apart by now, and there is nothing to part
  final bool isRoom;

  Future<void> _wake(BuildContext context) async {
    final bar = ScaffoldMessenger.of(context);
    final why = await Rooms.of(store).wake(room);
    if (why != null) sayAtFoot(bar, why);
  }

  Future<void> _part(BuildContext context) async {
    final bar = ScaffoldMessenger.of(context);
    final yes = await sure(
      context,
      L('แยกห้อง ${room.name}?', 'Part the room ${room.name}?'),
      L('ทุกตัวกลับที่เดิมใน herdr งานไม่หยุด', 'Everybody goes home in herdr. Nobody stops.'),
      L('แยกห้อง', 'Part it'),
    );
    if (!yes) return;
    final why = await Rooms.of(store).part(room);
    sayAtFoot(bar, why ?? L('แยกห้องแล้ว ทุกตัวกลับที่เดิม', '${room.name} is parted, and everybody is back home'));
    if (why == null) onParted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final rooms = Rooms.of(store), down = room.asleep, wakes = down.any((r) => rooms.waking.contains(r.id));
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        if (down.isNotEmpty)
          Pill(
            wakes
                ? L('กำลังปลุก', 'Waking them')
                : room.isAllAsleep
                ? L('ปลุกทั้งห้อง', 'Wake the room')
                : L('ปลุกอีก ${down.length}', 'Wake ${down.length} more'),
            () => unawaited(_wake(context)),
            icon: Icons.light_mode_outlined,
            isBusy: wakes,
          ),
        if (isRoom) Pill(L('แยกห้อง', 'Part it'), rooms.isMoving || wakes ? null : () => unawaited(_part(context))),
      ],
    );
  }
}
