import 'dart:async';

import 'package:flutter/material.dart';

import '../door/wire.dart' show MenuOption;
import '../state/model.dart';
import '../words.dart';
import 'bubble.dart' show WhenSeen, hourWords;
import 'face.dart';
import 'parts.dart';
import 'steps_view.dart' show Unfolds, toolName;
import 'theme.dart';

// What waits for the person: AskCard.swift and AskMenu.swift in oc-next.

/// A tool that wants a yes, or a question with its choices. Nothing of it is allowed half read.
class AskView extends StatelessWidget {
  const AskView(this.card, {super.key, required this.look, required this.place, required this.onAnswer, this.isOff = false});
  final AskCard card;
  final SoulLook look;
  final String place;
  final Future<void> Function(AskAnswer) onAnswer;

  /// without a line one can still read it, only not answer
  final bool isOff;

  /// A card shows this many lines; whoever wants to say yes to more opens all of it first.
  static const _few = 8;
  static bool isLong(AskCard c) => c.kind == AskKind.approval ? _lines(c.detail) > _few + 1 : _lines(c.question) > _few + 1;
  // (34 letters: what a phone has room for)
  static int _lines(String s) => s.split('\n').fold(0, (n, l) => n + (l.length / 34).ceil().clamp(1, 1 << 30));

  // another card is another one to read, and to wait for
  @override
  Widget build(BuildContext context) => _Ask(this, key: ValueKey(card.id));
}

class _Ask extends StatefulWidget {
  const _Ask(this.ask, {super.key});
  final AskView ask;
  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  /// Another card may slide under the finger that has just answered the last one. For half a second nothing here hears a tap.
  bool _hears = false;
  Timer? _deaf;

  /// all of it is open; the answer is on its way
  bool _isAll = false, _isBusy = false;

  /// the no gets a reason; or the choice that takes words of one's own
  bool _saysWhy = false;
  int? _writes;
  final TextEditingController _words = TextEditingController();
  late final Set<int> _ticked = {
    for (final o in card.options)
      if (o.on == true) o.n,
  };

  AskCard get card => widget.ask.card;
  bool get _isOff => widget.ask.isOff || _isBusy;
  bool get _mayAgree => _isAll || !AskView.isLong(card);

  @override
  void initState() {
    super.initState();
    _wait();
    _words.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _deaf?.cancel();
    _words.dispose();
    super.dispose();
  }

  void _wait() {
    _hears = false;
    _deaf?.cancel();
    _deaf = Timer(const Duration(milliseconds: 500), () => _hears = true);
  }

  void _press(VoidCallback what) {
    if (_hears) setState(what);
  }

  /// A press that puts other buttons under the finger: the second tap of a double one is not for them.
  void _swap(VoidCallback what) {
    if (!_hears) return;
    _wait();
    setState(what);
  }

  Future<void> _say(AskAnswer a) async {
    if (!_hears || _isOff) return;
    setState(() => _isBusy = true);
    try {
      await widget.ask.onAnswer(a);
    } finally {
      // (it still stands here: then the answer did not arrive, and one may try again)
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), look = widget.ask.look, isMenu = card.kind == AskKind.menu, folder = (card.approval?.cwd ?? '').split('/').last;
    final facts = [
      widget.ask.place,
      if (folder.isNotEmpty) folder,
      if (card.at case final at? when !isMenu) L('รอตั้งแต่ ${hourWords(at)}', 'since ${hourWords(at)}'),
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: PaperCard(
        ring: t.needs.withValues(alpha: 0.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Row(
              spacing: 12,
              children: [
                Face(look),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(header: true, child: Txt(_title(look.name), Role.name)),
                      Txt(facts.join(' · '), Role.small, color: t.text2),
                    ],
                  ),
                ),
              ],
            ),
            if (isMenu) _shown(card.question, Role.body, t) else _shown(card.detail, Role.code, t),
            if (card.until case final until?) _Countdown(until),
            if (!_mayAgree)
              Pill(
                isMenu ? L('อ่านทั้งหมด', 'Read all of it') : L('อ่านทั้งหมดก่อน', 'Read it all first'),
                () {
                  const Unfolds().dispatch(context);
                  _swap(() => _isAll = true);
                },
                kind: PillKind.tint,
                color: look.color,
                isWide: true,
              ),
            if (!isMenu) ..._verdict(look) else if (_mayAgree) ..._choices(t, look),
            if (widget.ask.isOff) Txt(L('ตอบได้เมื่อต่อติดแล้ว', 'You can answer once it is connected'), Role.small, color: t.needs),
          ],
        ),
      ),
    );
  }

  String _title(String who) {
    final tool = card.tool ?? '';
    if (card.kind == AskKind.menu) {
      return card.isSeveral ? L('$who ให้คุณเลือก ได้หลายข้อ', '$who asks you to pick one or more') : L('$who ให้คุณเลือก', '$who asks you to pick');
    }
    return switch (tool) {
      'Bash' => L('$who ขอรันคำสั่งนี้', '$who wants to run this'),
      'Edit' || 'MultiEdit' || 'NotebookEdit' || 'Write' => L('$who ขอแก้ไฟล์นี้', '$who wants to change this file'),
      _ => L('$who ขอใช้ ${toolName(tool)}', '$who wants to use ${toolName(tool)}'),
    };
  }

  /// What it asks for, or its beginning; then it says how much is missing.
  Widget _shown(String words, Role role, T t) {
    final isCode = role.isMono, isPart = !_mayAgree;
    final text = words.isEmpty ? L('ไม่ได้บอกรายละเอียด', 'It says no more than this') : words;
    final all = SelectionArea(child: Txt(text, role, lines: isPart ? AskView._few : null));
    final inside = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        all,
        if (isPart) Txt(L('ยังมีต่อ', 'There is more of it'), Role.small.weigh(FontWeight.w500), color: t.needs),
      ],
    );
    return !isCode
        ? inside
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: t.ink(0.05), borderRadius: BorderRadius.circular(T.inner)),
            child: inside,
          );
  }

  // ── a tool ──

  List<Widget> _verdict(SoulLook look) {
    final no = L('ไม่อนุญาต', 'Deny');
    if (_saysWhy) {
      void deny() {
        final why = _words.text.trim();
        _say(Deny(why.isEmpty ? null : why));
      }

      return [
        _field(
          L('เหตุผล (ไม่ใส่ก็ได้)', 'Reason (optional)'),
          deny,
          back: () {
            _saysWhy = false;
            _words.clear();
          },
        ),
        Pill(no, _isOff ? null : deny, kind: PillKind.danger, isWide: true),
      ];
    }
    return [
      _beside(
        Pill(no, _isOff ? null : () => _say(const Deny()), kind: PillKind.danger, isWide: true),
        _mayAgree ? Pill(L('อนุญาต', 'Allow'), _isOff ? null : () => _say(const Allow()), kind: PillKind.tint, color: look.color, isWide: true) : null,
      ),
      if (!widget.ask.isOff)
        _beside(
          Pill(L('ไม่อนุญาต พร้อมเหตุผล', 'Deny with a reason'), _isOff ? null : () => _swap(() => _saysWhy = true), kind: PillKind.plain, isWide: true),
          _mayAgree ? Pill(_always, _isOff ? null : () => _say(const Allow(always: true)), kind: PillKind.plain, isWide: true) : null,
        ),
    ];
  }

  String get _always => switch (card.tool ?? '') {
    'Bash' => L('อนุญาตทุกคำสั่งในแชทนี้', 'Always allow commands in this chat'),
    'Edit' || 'MultiEdit' || 'NotebookEdit' => L('ให้แก้ไฟล์ได้ทุกครั้งในแชทนี้', 'Always allow edits in this chat'),
    'Write' => L('ให้เขียนไฟล์ได้ทุกครั้งในแชทนี้', 'Always allow new files in this chat'),
    final tool => L('ให้ใช้ ${toolName(tool)} ได้ทุกครั้งในแชทนี้', 'Always allow ${toolName(tool)} in this chat'),
  };

  /// Side by side, or with very large words one under the other.
  Widget _beside(Widget a, Widget? b) => b == null
      ? a
      : MediaQuery.textScalerOf(context).scale(10) > 14
      ? Column(spacing: 8, crossAxisAlignment: CrossAxisAlignment.stretch, children: [a, b])
      : Row(
          spacing: 8,
          children: [
            Expanded(child: a),
            Expanded(child: b),
          ],
        );

  // ── a question ──

  List<Widget> _choices(T t, SoulLook look) {
    final n = _ticked.length, own = _words.text.trim();
    final takes = card.options.where((o) => o.isText && _ticked.contains(o.n)).isNotEmpty;
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          for (final o in card.options)
            if (card.isSeveral) ...[
              _choice(o, t, look, isOn: _ticked.contains(o.n), () => _press(() => _ticked.contains(o.n) ? _ticked.remove(o.n) : _ticked.add(o.n))),
              if (o.isText && _ticked.contains(o.n)) _field(L('พิมพ์คำตอบ', 'Type your answer'), null),
            ] else if (_writes == o.n) ...[
              _field(o.label, () => own.isEmpty ? null : _say(Choose(o.n, own)), back: () => _writes = null),
              Pill(
                L('ส่งคำตอบ', 'Send this answer'),
                _isOff || own.isEmpty ? null : () => _say(Choose(o.n, own)),
                kind: PillKind.tint,
                color: look.color,
                isWide: true,
              ),
            ] else
              _choice(
                o,
                t,
                look,
                () => o.isText
                    ? _press(() {
                        _words.clear();
                        _writes = o.n;
                      })
                    : _say(Choose(o.n)),
              ),
        ],
      ),
      if (card.isSeveral)
        Pill(
          n == 0 ? L('ส่งคำตอบ', 'Send the answer') : L('ส่ง $n ข้อ', n == 1 ? 'Send 1 answer' : 'Send $n answers'),
          _isOff || n == 0 || takes && own.isEmpty ? null : () => _say(ChooseSeveral(_ticked.toList()..sort(), takes ? own : null)),
          kind: PillKind.tint,
          color: look.color,
          isWide: true,
        ),
      if (!widget.ask.isOff) Pill(L('ไม่เลือก', 'Cancel'), _isOff ? null : () => _say(const CancelAsk()), kind: PillKind.plain, isWide: true),
    ];
  }

  /// [isOn]: a box, and whether it is ticked
  Widget _choice(MenuOption o, T t, SoulLook look, VoidCallback onTap, {bool? isOn}) => Press(
    onTap: _isOff ? null : onTap,
    isOn: isOn,
    label: [if (isOn == null) '${o.n}', o.label, o.sub ?? ''].where((w) => w.isNotEmpty).join(', '),
    radius: 24,
    ground: isOn ?? false ? t.tint(look.color).fill.withValues(alpha: 0.14) : t.ink(0.05),
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      child: Row(
        spacing: 12,
        children: [
          if (isOn != null)
            SizedBox(width: 28, child: Sign(isOn ? Icons.check_circle : Icons.circle_outlined, 24, color: isOn ? t.accent : t.text2))
          else
            Container(
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              alignment: Alignment.center,
              width: 28,
              decoration: BoxDecoration(color: t.ink(0.08), shape: BoxShape.circle),
              child: Txt('${o.n}', Role.label.weigh(FontWeight.w600)),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(o.label, Role.body.weigh(FontWeight.w500), color: _isOff ? t.text2 : t.text),
                if (o.sub case final s? when s.isNotEmpty) Txt(s, Role.small, color: t.text2),
              ],
            ),
          ),
          if (o.isText) const Sign(Icons.keyboard_outlined, 17),
        ],
      ),
    ),
  );

  Widget _field(String hint, VoidCallback? onSend, {VoidCallback? back}) {
    final t = T.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (back != null) RoundButton(Icons.chevron_left, L('กลับ', 'Back'), () => _swap(back)),
        Expanded(
          child: TextField(
            controller: _words,
            autofocus: true,
            minLines: 1,
            maxLines: 5,
            // (Enter sends it, also out of several lines)
            keyboardType: TextInputType.text,
            textInputAction: onSend == null ? TextInputAction.done : TextInputAction.send,
            onEditingComplete: onSend ?? () {},
            style: Role.body.style(t.text),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: Role.body.style(t.text2),
              isDense: true,
              filled: true,
              fillColor: t.ink(0.06),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
            ),
          ),
        ),
      ],
    );
  }
}

/// How long it still waits. The clock runs only while somebody can see it.
class _Countdown extends StatefulWidget {
  const _Countdown(this.until);
  final DateTime until;
  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> with WidgetsBindingObserver, WhenSeen {
  Timer? _clock;
  Duration get _left => widget.until.difference(DateTime.now());

  @override
  void onSeen(bool isSeen) {
    _clock?.cancel();
    _clock = null;
    if (!isSeen) return;
    setState(() {});
    if (_left.isNegative) return;
    _clock = Timer.periodic(const Duration(seconds: 1), (c) {
      if (_left.isNegative) c.cancel();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), s = _left.inSeconds, time = '${s ~/ 60}:${'${s % 60}'.padLeft(2, '0')}';
    return Row(
      spacing: 6,
      children: [
        Sign(Icons.schedule, 15, color: t.needs),
        Flexible(
          child: Txt(
            _left.isNegative
                ? L('หมดเวลาตอบแล้ว', 'The time to answer is over')
                : L('ถ้าไม่ตอบ จะถือว่าไม่ ในอีก $time', 'Without an answer it is a no in $time'),
            Role.small.weigh(FontWeight.w500),
            color: t.needs,
          ),
        ),
      ],
    );
  }
}
