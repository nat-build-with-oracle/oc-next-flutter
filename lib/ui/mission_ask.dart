import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../state/missions.dart';
import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';
import 'mission_parts.dart';
import 'parts.dart';
import 'theme.dart';

/// What a mission asks the person. A press on a choice says it in a chat of its oracle, as words and once. Where it goes stands there before
/// that, and how it went afterwards.
class MissionAskView extends StatefulWidget {
  const MissionAskView({super.key, required this.store, required this.soul, required this.ask});
  final Store store;
  final String soul;
  final MissionAsk ask;
  @override
  State<MissionAskView> createState() => _MissionAskViewState();
}

class _MissionAskViewState extends State<MissionAskView> {
  String? _to, _problem;

  /// It came up this moment: nobody can have read it yet, and a press was meant for what stood there before.
  Timer? _isFresh;

  @override
  void initState() {
    super.initState();
    _comesUp();
  }

  @override
  void didUpdateWidget(MissionAskView old) {
    super.didUpdateWidget(old);
    if (listEquals(old.ask.choices, widget.ask.choices)) return;
    _problem = null;
    _comesUp();
  }

  @override
  void dispose() {
    _isFresh?.cancel();
    super.dispose();
  }

  void _comesUp() {
    _isFresh?.cancel();
    _isFresh = Timer(const Duration(milliseconds: 500), () => _isFresh = null);
  }

  Store get _store => widget.store;
  MissionAnswers get _answers => MissionAnswers.of(_store);

  /// The one that was chosen here; else the chat that stands open, or the only one there is. null: nobody has said which. When the chosen one
  /// is gone the person chooses anew: another one never takes its place.
  ChatRow? _place(List<ChatRow> all) =>
      _to != null ? all.where((r) => r.id == _to).firstOrNull : all.where((r) => r.id == _store.open).firstOrNull ?? (all.length == 1 ? all.first : null);

  void _say(String choice, ChatRow to) {
    if (_isFresh == null) setState(() => _problem = _answers.say(widget.soul, widget.ask, choice, to));
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), ask = widget.ask, said = _answers.to(widget.soul, ask);
    final places = placesOf(_store, widget.soul), place = said?.row ?? _place(places);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: t.needs.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(T.small)),
      child: ListenableBuilder(
        // (how it goes, a question that comes up there and files in its field are told by the chat)
        listenable: place == null ? _store : _store.conversation(place.id),
        builder: (context, _) {
          final said = _answers.to(widget.soul, ask);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Txt(L('รอคุณตัดสินใจ', 'Waits for your word'), Role.small.weigh(FontWeight.w600), color: t.needs),
              const SizedBox(height: 2),
              Txt(ask.words, Role.body),
              const SizedBox(height: 10),
              ...said != null ? _said(said) : _open(places, _place(places)),
            ],
          );
        },
      ),
    );
  }

  Widget _toChat(ChatRow r) => Pill(L('เปิดแชท', 'Open the chat'), () => goToChat(context, _store, r.id));

  List<Widget> _open(List<ChatRow> places, ChatRow? to) {
    final t = T.of(context), ask = widget.ask;
    if (places.isEmpty) {
      return [
        Txt(L('oracle นี้ไม่ได้อยู่ที่เครื่องไหนแล้ว จึงตอบไม่ได้', 'This oracle is nowhere any more, so nobody can be told.'), Role.small, color: t.text2),
      ];
    }
    final name = places.first.name, why = to == null ? null : whyNotTo(_store, to), problem = why ?? _problem;
    return [
      if (places.length > 1 || to == null) ...[
        Txt(L('ส่งไปหา $name ที่ไหน', 'Where shall $name hear it?'), Role.small, color: t.text2),
        Wrap(
          spacing: 6,
          children: [
            for (final r in places)
              PillChip(
                r.place,
                () => setState(() {
                  _to = r.id;
                  _problem = null;
                }),
                isOn: r.id == to?.id,
                isPale: r.isSilent,
                icon: r.isSilent ? Icons.wifi_off : null,
              ),
          ],
        ),
        const SizedBox(height: 6),
      ],
      if (ask.choices.isEmpty)
        Txt(L('พิมพ์ตอบในแชทได้เลย', 'Write your answer in its chat.'), Role.small, color: t.text2)
      else ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, c) in ask.choices.indexed)
              Pill(c, to == null || why != null ? null : () => _say(c, to), kind: i == 0 ? PillKind.ink : PillKind.quiet),
          ],
        ),
        const SizedBox(height: 8),
        if (to == null)
          Txt(L('เลือกก่อนว่าจะส่งไปที่ไหน', 'Choose first where it goes.'), Role.small, color: t.text2)
        else if (problem == null)
          Txt(L('กดแล้วคำตอบจะไปในแชทของ $name ที่ ${to.place}', 'A press says it in the chat of $name, ${to.place}.'), Role.small, color: t.text2),
      ],
      if (problem != null) Semantics(liveRegion: true, child: Txt(problem, Role.small, color: t.needs)),
      if (to != null && (ask.choices.isEmpty || problem != null)) ...[const SizedBox(height: 8), _toChat(to)],
    ];
  }

  List<Widget> _said(MissionAnswer a) {
    final t = T.of(context), who = '${a.row.name} · ${a.row.place}', isLost = a.delivery == Delivery.notSent;
    final problem = _store.conversation(a.row.id).problem;
    final how = switch (a.delivery) {
      // (something may stand in its way there)
      Delivery.sending => problem ?? L('กำลังไปหา $who', 'On its way to $who'),
      Delivery.sent => L('ส่งถึง $who แล้ว', 'It is in the chat of $who'),
      Delivery.notSent => problem ?? L('ยังไม่ถึง $who', 'It did not get to $who'),
    };
    return [
      SignLine(
        switch (a.delivery) {
          Delivery.sending => Icons.schedule,
          Delivery.sent => Icons.check,
          Delivery.notSent => Icons.error_outline,
        },
        L('คุณตอบว่า ${a.choice}', 'You said: ${a.choice}'),
        color: isLost ? t.needs : t.text,
      ),
      const SizedBox(height: 2),
      Semantics(liveRegion: true, child: Txt(how, Role.small, color: isLost ? t.needs : t.text2)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [if (isLost) Pill(L('ส่งอีกครั้ง', 'Send again'), () => unawaited(_answers.sayAgain(a))), _toChat(a.row)]),
    ];
  }
}
