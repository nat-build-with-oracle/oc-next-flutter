import 'package:flutter/material.dart';

import '../state/missions.dart';
import '../state/store.dart';
import '../words.dart';
import 'mission_ask.dart';
import 'mission_parts.dart';
import 'mission_times.dart';
import 'parts.dart';
import 'theme.dart';

/// One mission opened: what it asks, its milestones with their steps, and the missions before it. Whoever builds it again when the store has
/// news is the one around it.
class MissionBody extends StatefulWidget {
  const MissionBody({super.key, required this.store, required this.soul, required this.name, required this.mission});
  final Store store;
  final String soul, name;
  final Mission mission;
  @override
  State<MissionBody> createState() => _MissionBodyState();
}

class _MissionBodyState extends State<MissionBody> {
  /// What somebody turned by hand, by the titles on the way to it: the news may put another one in before it. A milestone it is at is open from
  /// the start, everything else is closed.
  final _turned = <String>{};

  /// an earlier one is looked at, by its place among them; null: the one that goes on
  int? _page;

  void _turn(String key) => setState(() => _turned.remove(key) || _turned.add(key));

  void _goTo(int page, int many) => setState(() {
    _turned.clear();
    _page = page == many ? null : page;
  });

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), old = oldMissionsOf(widget.store, widget.soul), page = _page != null && _page! < old.length ? _page : null;
    final m = page == null ? widget.mission : old[page];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (old.isNotEmpty) _pages(page, old.length),
        // (the title of the one that goes on stands over all this)
        if (page != null) ...[Semantics(header: true, child: Txt(m.title, Role.name)), const SizedBox(height: 4), HowFar(m), const SizedBox(height: 6)],
        if (m.say case final say?) Txt(say, Role.preview, color: t.text2),
        if (m.at > 0) Txt(updatedWords(m.at), Role.small, color: t.text2),
        if (page == null && m.ask != null)
          Padding(
            // (out here: what was chosen in it stays when a line above it comes or goes)
            key: ValueKey('ask ${m.ask!.words}'),
            padding: const EdgeInsets.only(top: 12),
            child: MissionAskView(store: widget.store, soul: widget.soul, ask: m.ask!),
          ),
        const SizedBox(height: 10),
        ..._milestones(m),
      ],
    );
  }

  Widget _pages(int? page, int many) {
    final at = page ?? many;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          RoundButton(Icons.chevron_left, L('ชุดก่อนหน้า', 'The one before'), at == 0 ? null : () => _goTo(at - 1, many)),
          Flexible(
            child: Txt(
              [L('ชุดที่ ${at + 1} จาก ${many + 1}', 'Mission ${at + 1} of ${many + 1}'), if (page != null) L('เก็บไว้แล้ว', 'kept')].join(' · '),
              Role.small.weigh(FontWeight.w600),
              color: T.of(context).text2,
            ),
          ),
          RoundButton(Icons.chevron_right, L('ชุดถัดไป', 'The next one'), at == many ? null : () => _goTo(at + 1, many)),
        ],
      ),
    );
  }

  /// Those that are through and stand together are one line that opens. Where nothing else is left there is nothing to fold them away for.
  List<Widget> _milestones(Mission m) {
    final all = m.milestones, out = <Widget>[];
    for (var i = 0; i < all.length; i++) {
      if (m.isDone || all[i].state != MissionState.done) {
        out.add(_milestone(all[i]));
        continue;
      }
      var end = i;
      while (end < all.length && all[end].state == MissionState.done) {
        end++;
      }
      final n = end - i, key = 'done ${all[i].title}';
      out.add(_fold(key, L('เสร็จแล้ว $n หมุด', n == 1 ? '1 milestone done' : '$n milestones done')));
      if (_turned.contains(key)) out.addAll(all.sublist(i, end).map(_milestone));
      i = end - 1;
    }
    return out;
  }

  Widget _fold(String key, String words) {
    final t = T.of(context), isOpen = _turned.contains(key);
    return _Folds(
      isOpen: isOpen,
      child: Press(
        onTap: () => _turn(key),
        radius: T.inner,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: T.touch),
          child: Row(
            children: [
              const MissionMark(MissionState.done, size: 20),
              const SizedBox(width: 10),
              Expanded(child: Txt(words, Role.small.weigh(FontWeight.w500), color: t.text2)),
              Sign(isOpen ? Icons.expand_less : Icons.expand_more, 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _milestone(MissionItem x) {
    final key = x.title, isOpen = x.isOn != _turned.contains(key);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _head(key, x, isOpen, mark: 24, role: x.isOn ? Role.name : Role.body),
          if (isOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 0, 10),
              child: _inside(key, x, say: x.say),
            ),
        ],
      ),
    );
  }

  Widget _step(String on, MissionItem x, {required bool isSmall}) {
    final key = '$on\n${x.title}', isOpen = _turned.contains(key);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _head(key, x, isOpen, mark: isSmall ? 16 : 20, role: isSmall ? Role.small : Role.preview, say: x.say, isStep: true),
        if (isOpen) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 0, 8), child: _inside(key, x)),
      ],
    );
  }

  /// The line of a milestone or a step. It says when: one without a time says that, too.
  Widget _head(String key, MissionItem x, bool isOpen, {required double mark, required Role role, String? say, bool isStep = false}) {
    final t = T.of(context), clock = clockWords(x), due = dueWords(x), isNext = x.state == MissionState.next;
    final few = isStep ? x.steps : const <MissionItem>[], through = few.where((s) => s.state == MissionState.done).length;
    return _Folds(
      isOpen: isOpen,
      child: Press(
        onTap: () => _turn(key),
        radius: T.inner,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: T.touch),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: MissionMark(x.state, size: mark),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        label: missionStateWords(x.state),
                        child: Txt(x.title, role, color: isNext ? t.text2 : t.text),
                      ),
                      if (say != null) Txt(say, Role.small, color: t.text2),
                      Txt(clock ?? L('ไม่มีเวลา', 'no time'), Role.small, color: clock != null || isNext ? t.text2 : t.needs),
                      if (due != null) Txt(due.words, Role.small, color: due.isLate ? t.needs : t.text2),
                      if (few.isNotEmpty && !isOpen)
                        Txt(L('งานย่อย $through/${few.length}', '$through of ${few.length} smaller steps'), Role.small, color: t.text2),
                      MissionMarks(x),
                    ],
                  ),
                ),
                Sign(isOpen ? Icons.expand_less : Icons.expand_more, 20),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// What was done, what one can hold it against, when, and the steps in it. Who says that something is done and shows nothing is told apart.
  Widget _inside(String key, MissionItem x, {String? say}) {
    final t = T.of(context), isBare = x.proof.isEmpty && (x.state == MissionState.done || x.detail == null && x.steps.isEmpty);
    final done = x.steps.where((s) => s.state == MissionState.done).toList(), folds = done.isNotEmpty && done.length < x.steps.length, n = done.length;
    final parts = [
      if (say != null) Txt(say, Role.preview, color: t.text2),
      if (x.flow.isNotEmpty) _Flow(x.flow),
      if (x.detail case final detail?) SelectionArea(child: Txt(detail, Role.preview)),
      for (final p in x.proof) ProofView(p),
      if (isBare)
        Txt(
          x.detail != null
              ? L('ยังไม่มีหลักฐาน', 'No proof yet')
              : x.state == MissionState.next
              ? L('ยังไม่มีรายละเอียด', 'No details yet')
              : L('ยังไม่มีรายละเอียดหรือหลักฐาน', 'No details and no proof yet'),
          Role.small,
          color: t.text2,
        ),
      MissionTimes(x, widget.name),
    ];
    final isSmall = key.contains('\n'), foldKey = 'done $key';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in parts) Padding(padding: const EdgeInsets.only(bottom: 8), child: p),
        if (folds) _fold(foldKey, L('เสร็จแล้ว $n ขั้น', n == 1 ? '1 step done' : '$n steps done')),
        for (final s in x.steps)
          if (!folds || s.state != MissionState.done || _turned.contains(foldKey)) _step(key, s, isSmall: isSmall),
      ],
    );
  }
}

/// A screen reader hears whether it is open.
class _Folds extends StatelessWidget {
  const _Folds({required this.isOpen, required this.child});
  final bool isOpen;
  final Widget child;
  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(expanded: isOpen, child: child),
  );
}

/// From one to the next, and on in the next line where there is no room.
class _Flow extends StatelessWidget {
  const _Flow(this.all);
  final List<MissionItem> all;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Semantics(
      container: true,
      label: [for (final x in all) '${x.title}, ${missionStateWords(x.state)}'].join('; '),
      excludeSemantics: true,
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (i, x) in all.indexed) ...[
            if (i > 0) const Sign(Icons.arrow_forward, 13),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: switch (x.state) {
                  MissionState.now => t.working.withValues(alpha: 0.16),
                  MissionState.done => t.done.withValues(alpha: 0.16),
                  MissionState.blocked => t.needs.withValues(alpha: 0.14),
                  MissionState.next => t.ink(0.07),
                },
                border: x.state == MissionState.now ? Border.all(color: t.working, width: 1.5) : null,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Txt(x.title, Role.small.weigh(FontWeight.w600), color: x.state == MissionState.next ? t.text2 : t.text),
            ),
          ],
        ],
      ),
    );
  }
}
