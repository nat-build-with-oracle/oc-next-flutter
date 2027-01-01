import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Step, StepState;

import '../state/model.dart';
import '../state/steps.dart' show CutStep, cutAt, oneLine, plain;
import '../words.dart';
import 'bubble.dart' show Pictures;
import 'face.dart';
import 'markdown_view.dart';
import 'parts.dart';
import 'theme.dart';

// What was done for an answer: ios/Maus/WorkFold.swift in oc-next.

/// Something in the chat is about to open or close under the finger: the chat stays where it is, also when it stood at its end.
class Unfolds extends Notification {
  const Unfolds();
}

/// "29 s", "4 min", "1 h 5 min"
String tookWords(Duration d) {
  final s = max(1, (d.inMilliseconds / 1000).round());
  if (s < 60) return L('$s วินาที', '$s s');
  if (s < 3600) return L('${s ~/ 60} นาที', '${s ~/ 60} min');
  return L('${s ~/ 3600} ชม. ${s ~/ 60 % 60} นาที', '${s ~/ 3600} h ${s ~/ 60 % 60} min');
}

/// "mcp__shop__stock_low" reads "stock low (shop)"
String toolName(String tool) {
  final p = tool.split('__');
  return p.length < 3 || p[0] != 'mcp' ? tool : '${p.skip(2).join(' ').replaceAll('_', ' ')} (${p[1]})';
}

(String, IconData) _tool(String tool, {required bool isNow}) {
  String say(String thNow, String now, String thDone, String done) => isNow ? L(thNow, now) : L(thDone, done);
  return switch (tool) {
    'Bash' => (say('กำลังรัน', 'Running', 'รัน', 'Ran'), Icons.terminal),
    'Read' => (say('กำลังอ่าน', 'Reading', 'อ่าน', 'Read'), Icons.description_outlined),
    'Edit' || 'MultiEdit' || 'NotebookEdit' => (say('กำลังแก้', 'Editing', 'แก้', 'Edited'), Icons.edit_outlined),
    'Write' => (say('กำลังเขียน', 'Writing', 'เขียน', 'Wrote'), Icons.edit_note),
    'Grep' || 'Glob' || 'ToolSearch' => (say('กำลังค้น', 'Searching', 'ค้น', 'Searched'), Icons.search),
    'WebFetch' || 'WebSearch' => (say('กำลังดูเว็บ', 'Browsing', 'ดูเว็บ', 'Browsed'), Icons.public),
    'Task' || 'Agent' || 'Workflow' => (say('กำลังให้ผู้ช่วยทำ', 'A helper works on', 'ให้ผู้ช่วยทำ', 'Had a helper do'), Icons.group_outlined),
    'AskUserQuestion' => (say('กำลังถามคุณ', 'Asking you', 'ถามคุณ', 'Asked you'), Icons.help_outline),
    'Skill' => (say('กำลังใช้ทักษะ', 'Using skill', 'ใช้ทักษะ', 'Used skill'), Icons.auto_awesome_outlined),
    _ => (
      say('กำลังใช้ ${toolName(tool)}', 'Using ${toolName(tool)}', 'ใช้ ${toolName(tool)}', 'Used ${toolName(tool)}'),
      tool.startsWith('mcp__') ? Icons.extension_outlined : Icons.build_outlined,
    ),
  };
}

/// One line for one step, and its sign.
(String, IconData) stepWords(Step s) {
  switch (s.kind) {
    case StepKind.think:
      return (L('คิด', 'Thought'), Icons.psychology_outlined);
    case StepKind.say:
      return (oneLine(plain(s.text)), Icons.chat_bubble_outline);
    case StepKind.tool:
      final tool = s.tool ?? '';
      // what it asked to do, without a word that says it was done
      if (s.state == StepState.denied) {
        return (
          L('ไม่อนุญาต: ', 'Not allowed: ') + [if (tool != 'Bash' || s.title.isEmpty) toolName(tool), s.title].where((t) => t.isNotEmpty).join(' '),
          Icons.back_hand_outlined,
        );
      }
      final (words, sign) = _tool(tool, isNow: s.state == StepState.running);
      return ([words, s.title].where((t) => t.isNotEmpty).join(' '), sign);
  }
}

/// An arrow that says whether something is open.
class Chevron extends StatelessWidget {
  const Chevron({super.key, required this.isOpen});
  final bool isOpen;
  @override
  Widget build(BuildContext context) => Sign(isOpen ? Icons.expand_less : Icons.expand_more, 18);
}

String openWords(bool isOpen) => isOpen ? L('เปิดอยู่', 'open') : L('ปิดอยู่', 'closed');

/// "Worked 29 s · 6 steps": one quiet line over the answer. Open, it is a time line, and every stop of it opens too.
class StepsFold extends StatefulWidget {
  const StepsFold(this.bubble, {super.key, required this.picture, this.isLive = false, this.isStill = false});
  final Bubble bubble;
  final Future<Uint8List> Function(String src) picture;

  /// The answer is still being made. [isStill]: but its computer does not answer, so nothing turns
  final bool isLive, isStill;
  @override
  State<StepsFold> createState() => _StepsFoldState();
}

class _StepsFoldState extends State<StepsFold> {
  static const _few = 8;
  bool _isOpen = false, _isAll = false;

  void _change(VoidCallback what) {
    const Unfolds().dispatch(context);
    setState(what);
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), b = widget.bubble, steps = b.steps, n = steps.length;
    // what was not allowed is no fault, but it did not happen either: no green check over it
    final no = steps.where((s) => s.state == StepState.denied).length, bad = steps.where((s) => s.state == StepState.failed).length;
    final count = L('$n ขั้น', n == 1 ? '1 step' : '$n steps') + (no == 0 ? '' : L(' · ไม่อนุญาต $no', ' · $no not allowed'));
    final words = steps.isEmpty
        ? L('แผน ${b.plan.length} ข้อ', 'Plan of ${b.plan.length}')
        : widget.isLive
        ? L('ทำไปแล้ว $n ขั้น', n == 1 ? '1 step so far' : '$n steps so far')
        : b.took == null
        ? L('ทำงาน $count', count)
        : L('ทำงาน ${tookWords(b.took!)} · $count', 'Worked ${tookWords(b.took!)} · $count');
    final failed = L('$bad ผิดพลาด', '$bad failed'), role = Role.small.weigh(FontWeight.w500);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Press(
          onTap: () => _change(() => _isOpen = !_isOpen),
          label: [words, if (bad > 0) failed, openWords(_isOpen)].join(', '),
          radius: T.touch / 2,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: T.touch),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Container(
                constraints: const BoxConstraints(minHeight: 34),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(color: t.ink(0.05), borderRadius: BorderRadius.circular(17)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!widget.isLive) ...[
                      Sign(
                        bad > 0 ? Icons.priority_high : (no > 0 ? Icons.back_hand_outlined : Icons.check),
                        14,
                        color: bad > 0 ? t.needs : (no > 0 ? t.text2 : t.success),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(child: Txt(words, role, color: t.text2)),
                    if (bad > 0) ...[const SizedBox(width: 8), Flexible(child: Txt(failed, role, color: t.needs))],
                    const SizedBox(width: 6),
                    Chevron(isOpen: _isOpen),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (_isOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (b.plan.isNotEmpty && !widget.isLive) ...[PlanList(b.plan), const SizedBox(height: 12)],
                ..._stops(steps),
              ],
            ),
          ),
      ],
    );
  }

  /// While it works the newest steps count; afterwards one reads from the start.
  List<Widget> _stops(List<Step> steps) {
    final isShort = !_isAll && steps.length > _few + 1, isLive = widget.isLive;
    final shown = !isShort
        ? steps
        : isLive
        ? steps.sublist(steps.length - _few)
        : steps.sublist(0, _few);
    final more = Press(
      onTap: () => _change(() => _isAll = true),
      radius: T.inner,
      child: Container(
        constraints: const BoxConstraints(minHeight: T.touch),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 40),
        child: Txt(L('ดูทั้ง ${steps.length} ขั้น', 'Show all ${steps.length} steps'), Role.label, color: T.of(context).accentText),
      ),
    );
    return [
      if (isShort && isLive) more,
      for (final (i, s) in shown.indexed)
        _Stop(
          s,
          key: ValueKey(s.id),
          picture: widget.picture,
          isFirst: i == 0 && !(isShort && isLive),
          isLast: i == shown.length - 1 && !(isShort && !isLive),
          isStill: widget.isStill || !isLive,
        ),
      if (isShort && !isLive) more,
    ];
  }
}

/// One stop on the time line.
class _Stop extends StatefulWidget {
  const _Stop(this.step, {super.key, required this.picture, required this.isFirst, required this.isLast, required this.isStill});
  final Step step;
  final Future<Uint8List> Function(String src) picture;
  final bool isFirst, isLast, isStill;
  @override
  State<_Stop> createState() => _StopState();
}

class _StopState extends State<_Stop> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), s = widget.step, bad = s.state == StepState.failed, from = widget.isFirst ? 22.0 : 0.0;
    final (words, sign) = stepWords(s);
    final input = s.input ?? '', output = s.output ?? '', opens = [input, output, s.text].any((w) => w.isNotEmpty) || s.pictures.isNotEmpty;
    return Stack(
      children: [
        // the line runs from stop to stop, behind the signs
        Positioned(
          left: 13.25,
          width: 1.5,
          top: from,
          bottom: widget.isLast ? null : 0,
          height: widget.isLast ? 22 - from : null,
          child: ColoredBox(color: t.ink(0.12)),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 28,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(bad ? t.danger.withValues(alpha: 0.12) : t.ink(0.06), t.page),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(bad ? Icons.close : (s.pictures.isEmpty ? sign : Icons.image_outlined), size: 15, color: bad ? t.danger : t.text2),
                        ),
                      ),
                      if (s.state == StepState.running)
                        Positioned.fill(
                          child: SpinArc(color: t.text2, isStill: widget.isStill),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Press(
                    onTap: !opens
                        ? null
                        : () {
                            const Unfolds().dispatch(context);
                            setState(() => _isOpen = !_isOpen);
                          },
                    label: [if (bad) L('ผิดพลาด', 'Failed'), words, if (opens) openWords(_isOpen)].join(', '),
                    isButton: opens,
                    radius: T.inner,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: T.touch),
                      child: Row(
                        children: [
                          Expanded(
                            child: Txt(words, Role.preview, color: bad ? t.danger : t.text, lines: _isOpen ? 3 : 1),
                          ),
                          if (opens) Chevron(isOpen: _isOpen),
                        ],
                      ),
                    ),
                  ),
                  if (_isOpen)
                    Padding(
                      padding: const EdgeInsets.only(top: 2, bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          if (s.pictures.isNotEmpty)
                            Pictures(
                              [for (final p in s.pictures) Attached(name: words, src: p, isPicture: true)],
                              load: widget.picture,
                              width: 400,
                            ),
                          if (s.kind != StepKind.tool && s.text.isNotEmpty) MarkdownView(s.text, role: Role.preview, color: t.text2),
                          if (s is CutStep && s.isTextCut) const _OnlyFirst(),
                          if (input.isNotEmpty) _Words(L('สั่งว่า', 'Asked'), input, isCut: s is CutStep && s.isInputCut),
                          if (output.isNotEmpty)
                            _Words(
                              switch (s.state) {
                                StepState.failed => L('ผิดพลาด', 'Error'),
                                StepState.denied => L('oracle ได้คำตอบว่า', 'What the oracle was told'),
                                _ => L('ได้ผลว่า', 'Result'),
                              },
                              output,
                              isCut: s is CutStep && s.isOutputCut,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Under words that are only the beginning: nobody shall take them for the whole.
class _OnlyFirst extends StatelessWidget {
  const _OnlyFirst();
  @override
  Widget build(BuildContext context) =>
      Txt(L('ที่นี่มีแค่ $cutAt ตัวอักษรแรก', 'Only the first $cutAt letters are here'), Role.small.weigh(FontWeight.w500), color: T.of(context).needs);
}

/// What went in or came out, as it was. Long ones start short, and never scroll inside the chat.
class _Words extends StatefulWidget {
  const _Words(this.title, this.words, {this.isCut = false});
  final String title, words;
  final bool isCut;
  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  bool _isAll = false;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), words = widget.words, isLong = words.length > 600 || '\n'.allMatches(words).length > 8;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(12, 0, 0, isLong ? 0 : 12),
      decoration: BoxDecoration(color: t.ink(0.05), borderRadius: BorderRadius.circular(T.inner)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Txt(widget.title, Role.small.weigh(FontWeight.w500), color: t.text2)),
              CopyButton(words),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SelectionArea(child: Txt(words, Role.code, lines: isLong && !_isAll ? 8 : null)),
          ),
          if (widget.isCut) const Padding(padding: EdgeInsets.only(top: 4, right: 12), child: _OnlyFirst()),
          if (isLong)
            Press(
              onTap: () {
                const Unfolds().dispatch(context);
                setState(() => _isAll = !_isAll);
              },
              radius: T.inner,
              child: Container(
                constraints: const BoxConstraints(minHeight: T.touch),
                alignment: Alignment.centerLeft,
                child: Txt(_isAll ? L('ย่อ', 'Show less') : L('ดูทั้งหมด', 'Show all'), Role.label, color: t.accentText),
              ),
            ),
        ],
      ),
    );
  }
}

/// The oracle's own list of what there is to do, while it works: how far it is, and what comes next.
class PlanCard extends StatelessWidget {
  const PlanCard(this.plan, {super.key, this.isStill = false});
  final List<Todo> plan;
  final bool isStill;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), done = plan.where((p) => p.state == TodoState.done).length;
    return Container(
      constraints: const BoxConstraints(maxWidth: 480),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(T.corner)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: L('แผน เสร็จ $done จาก ${plan.length}', 'Plan, $done of ${plan.length} done'),
            excludeSemantics: true,
            child: Row(
              children: [
                Flexible(child: Txt(L('แผน', 'Plan'), Role.label.weigh(FontWeight.w600), lines: 1)),
                const SizedBox(width: 10),
                SizedBox(
                  width: 72,
                  child: LinearProgressIndicator(
                    value: done / max(1, plan.length),
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(3),
                    color: t.success,
                    backgroundColor: t.ink(0.1),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(child: Txt('$done / ${plan.length}', Role.small, color: t.text2, lines: 1)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          PlanList(plan, isLive: true, isStill: isStill),
        ],
      ),
    );
  }
}

class PlanList extends StatelessWidget {
  const PlanList(this.plan, {super.key, this.isLive = false, this.isStill = false});
  final List<Todo> plan;

  /// Somebody works on it now. Where an answer was stopped, the point it was at stands still.
  final bool isLive, isStill;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final p in plan)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 20,
                height: 22,
                child: Center(
                  child: switch (p.state) {
                    TodoState.done => Icon(Icons.check_circle, size: 17, color: t.success, semanticLabel: L('เสร็จ', 'Done')),
                    TodoState.doing when isLive => Semantics(
                      label: L('กำลังทำ', 'Doing'),
                      child: SizedBox.square(
                        dimension: 16,
                        child: SpinArc(color: t.text, isStill: isStill),
                      ),
                    ),
                    TodoState.doing => Icon(Icons.timelapse, size: 17, color: t.text2, semanticLabel: L('เริ่มไว้แล้ว', 'Begun')),
                    TodoState.todo => Icon(Icons.circle_outlined, size: 17, color: t.ink(0.35), semanticLabel: L('รอทำ', 'To do')),
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: Txt(p.text, Role.preview, color: p.state == TodoState.doing ? t.text : t.text2)),
            ],
          ),
      ],
    );
  }
}
