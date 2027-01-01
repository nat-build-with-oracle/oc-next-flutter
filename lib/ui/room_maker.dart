import 'dart:async';

import 'package:flutter/material.dart';

import '../state/model.dart';
import '../state/rooms.dart';
import '../state/store.dart';
import '../words.dart';
import 'face.dart';
import 'form.dart';
import 'parts.dart';
import 'room_view.dart';
import 'theme.dart';

/// Who shall sit together, what it is called, one press. RoomMaker.swift in oc-next. The room opens when it is there.
Future<void> makeRoom(BuildContext context, Store store) async {
  Room? made;
  await showForm(context, _Maker(store, (r) => made = r));
  if (made case final r? when context.mounted) await openRoom(context, store, r);
}

class _Maker extends StatefulWidget {
  const _Maker(this.store, this.onMade);
  final Store store;
  final ValueChanged<Room> onMade;
  @override
  State<_Maker> createState() => _MakerState();
}

class _MakerState extends State<_Maker> {
  final _name = TextEditingController();

  /// by their sessions, in the order in which they were pressed: so they sit
  final List<String> _picked = [];
  String? _problem;
  late final Rooms _rooms = Rooms.of(widget.store);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// (somebody who went to sleep meanwhile, or is gone, cannot come along)
  List<ChatRow> _who(List<Circle> circles) {
    final all = {
      for (final c in circles) ...{for (final r in c.all) r.body.session: r},
    };
    return [for (final s in _picked) ?all[s]];
  }

  Future<void> _make() async {
    final who = _who(_rooms.circles);
    if (who.length < 2 || _rooms.isMoving) return;
    setState(() => _problem = null);
    final bar = ScaffoldMessenger.maybeOf(context);
    final why = await _rooms.gather(who, _name.text);
    // (the form may be closed by now, and it is said all the same)
    if (why != null && !mounted) return sayAtFoot(bar, why);
    if (why != null) return setState(() => _problem = why);
    final room = _rooms.meet({for (final r in who) r.body.session});
    if (room == null) sayAtFoot(bar, L('ย้ายแล้ว ห้องจะขึ้นมาในอีกสักครู่', 'They were moved. The room shows up in a moment.'));
    if (!mounted) return;
    if (closeForm(context) && room != null) widget.onMade(room);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.store, _rooms]),
    builder: (context, _) {
      final t = T.of(context),
          circles = _rooms.circles,
          who = _who(circles),
          n = who.length,
          sits = {
            for (final r in _rooms.all)
              for (final o in r.all) o.body.session: r.name,
          };
      final mine = circles.where((c) => c.all.any(who.contains)).firstOrNull?.id, isMoving = _rooms.isMoving;
      return FormPage(L('สร้างห้อง', 'New room'), onGo: _make, [
        Txt(L('ใครนั่งด้วยกัน เห็นทุกแชทพร้อมกัน', 'Who sits together, all their chats at once'), Role.preview, color: t.text2),
        WordsBox(L('ชื่อห้อง', 'What it is called'), n > 1 ? Rooms.nameOf(who) : '', _name, isPlain: true, onDone: _make),
        if (circles.isEmpty)
          FormProblem(L('ต้องมี oracle ที่ตื่นอยู่ใน session เดียวกันของ herdr ตั้งแต่สองตัว', 'It takes two who are awake in one session of herdr')),
        for (final c in circles) ...[
          FormLabel(
            '${c.session} · ${c.host}${mine != null && mine != c.id ? L(' · คนละ session นั่งด้วยกันไม่ได้', ' · another session, they cannot sit together') : ''}',
          ),
          PaperCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final r in c.all)
                  _line(r, sits[r.body.session], isOff: isMoving || mine != null && mine != c.id || n >= Rooms.most && !_picked.contains(r.body.session)),
              ],
            ),
          ),
        ],
        if (_problem case final why?) FormProblem(why),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 14),
          child: Txt(
            L(
              'เทอร์มินัลย้ายมาอยู่หน้าเดียวกันใน herdr งานไม่หยุด และแยกกลับได้',
              'Their terminals come onto one page of herdr. Nobody stops, and you can part them again',
            ),
            Role.small,
            color: t.text2,
          ),
        ),
        Pill(
          isMoving
              ? L('กำลังย้าย', 'Moving them')
              : n < 2
              ? L('สร้างห้อง', 'Make it')
              : L('สร้างห้อง $n ตัว', 'Make it, with $n'),
          n < 2 ? null : () => unawaited(_make()),
          kind: PillKind.ink,
          isWide: true,
          isBusy: isMoving,
        ),
      ]);
    },
  );

  Widget _line(ChatRow r, String? room, {required bool isOff}) {
    final t = T.of(context), key = r.body.session, isOn = _picked.contains(key), about = r.place;
    final says = room != null ? L('อยู่ห้อง $room', 'sits in $room') : stateWords(r.state);
    return Press(
      onTap: isOff ? null : () => setState(() => isOn ? _picked.remove(key) : _picked.add(key)),
      isOn: isOn,
      radius: 0,
      label: [r.name, about, says].join(', '),
      child: Opacity(
        opacity: isOff ? 0.4 : 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Row(
              children: [
                Sign(isOn ? Icons.check_circle : Icons.circle_outlined, 22, color: isOn ? t.accentText : t.text2),
                const SizedBox(width: 12),
                Face(r.soul, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(r.name, Role.body, lines: 1),
                      Txt('$about · $says', Role.small, color: t.text2, lines: 2),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
