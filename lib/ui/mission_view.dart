import 'package:flutter/material.dart';

import '../state/missions.dart';
import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';
import 'face.dart';
import 'mission_body.dart';
import 'mission_parts.dart';
import 'parts.dart';
import 'theme.dart';

/// The Mac tells of missions, and there is one.
bool hasMissions(Store store) => missionsOf(store)?.isNotEmpty ?? false;

/// What an oracle is after ([soul]: SoulLook.id), small, for beside its chat. Nothing when it has no mission. A press opens all of it.
class MissionCard extends StatelessWidget {
  const MissionCard({super.key, required this.store, required this.soul});
  final Store store;
  final String soul;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final m = missionsOf(store)?[soul], t = T.of(context);
      if (m == null) return const SizedBox.shrink();
      return PaperCard(
        padding: EdgeInsets.zero,
        child: Press(
          onTap: () => _openOne(context, store, soul),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Sign(Icons.flag_outlined, 16),
                    const SizedBox(width: 6),
                    Expanded(child: Txt(L('ภารกิจ', 'Mission'), Role.small, color: t.text2)),
                    const Sign(Icons.chevron_right, 20),
                  ],
                ),
                const SizedBox(height: 4),
                Txt(m.title, Role.name, lines: 3),
                const SizedBox(height: 6),
                HowFar(m),
                ..._whereItIs(context, store, soul, m),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// the milestone that is on, and what it asks
List<Widget> _whereItIs(BuildContext context, Store store, String soul, Mission m) {
  final t = T.of(context), current = m.current;
  return [
    if (current != null)
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: MissionMark(current.state, size: 16)),
            const SizedBox(width: 8),
            Expanded(child: Txt(current.title, Role.preview, color: current.isOn ? t.text : t.text2)),
          ],
        ),
      ),
    if (m.isStuck && current?.state != MissionState.blocked)
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: SignLine(Icons.priority_high, L('มีเรื่องที่ติดอยู่', 'Something in it is stuck'), color: t.needs),
      ),
    if (MissionAnswers.of(store).waits(soul, m))
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: SignLine(Icons.help_outline, L('รอคุณตัดสินใจ: ${m.ask!.words}', 'Waits for your word: ${m.ask!.words}'), color: t.needs),
      ),
  ];
}

void _openOne(BuildContext context, Store store, String soul) {
  final page = Lifted(
    child: _OneMission(store: store, soul: soul),
  );
  // (as the window itself does it: from there on two things have room beside each other)
  if (MediaQuery.sizeOf(context).width < T.reading) {
    Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => page));
    return;
  }
  showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(T.field)),
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
      child: page,
    ),
  );
}

/// A title, and the way back where this lies over something.
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.child, this.isClosed = false});
  final String title;
  final bool isClosed;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context), goesBack = route != null && !route.isFirst;
    final back = RoundButton(
      isClosed ? Icons.close : Icons.arrow_back,
      isClosed ? L('ปิด', 'Close') : L('กลับ', 'Back'),
      () => Navigator.of(context).maybePop(),
    );
    return Scaffold(
      backgroundColor: T.of(context).side,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
              child: Row(
                children: [
                  if (goesBack && !isClosed) back,
                  const SizedBox(width: 8),
                  Expanded(child: Semantics(header: true, child: Txt(title, Role.heading, lines: 2))),
                  if (goesBack && isClosed) back,
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// As wide as one can read, and the wheel works beside it as well.
EdgeInsets _room(BuildContext context, double width) {
  final side = ((width - T.reading) / 2).clamp(16.0, double.infinity);
  return EdgeInsets.fromLTRB(side, 4, side, 24 + MediaQuery.paddingOf(context).bottom);
}

class _OneMission extends StatelessWidget {
  const _OneMission({required this.store, required this.soul});
  final Store store;
  final String soul;
  @override
  Widget build(BuildContext context) => _Page(
    title: L('ภารกิจ', 'Mission'),
    isClosed: true,
    child: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final m = missionsOf(store)?[soul];
        if (m == null) return _none(L('ภารกิจนี้ไม่อยู่แล้ว', 'This mission is not there any more'), '');
        final name = lookOf(store, soul).name;
        return LayoutBuilder(
          builder: (context, size) => SingleChildScrollView(
            padding: _room(context, size.maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(name, Role.small, color: T.of(context).text2),
                Semantics(header: true, child: Txt(m.title, Role.name)),
                const SizedBox(height: 6),
                HowFar(m),
                const SizedBox(height: 8),
                MissionBody(store: store, soul: soul, name: name, mission: m),
              ],
            ),
          ),
        );
      },
    ),
  );
}

Widget _none(String title, String why) => Center(child: SingleChildScrollView(child: Nothing(Icons.flag_outlined, title, why)));

/// All missions, those that wait for the person first.
class MissionsPage extends StatefulWidget {
  const MissionsPage({super.key, required this.store});
  final Store store;
  @override
  State<MissionsPage> createState() => _MissionsPageState();
}

class _MissionsPageState extends State<MissionsPage> {
  final _turned = <String>{};

  /// Who has the only mission, when there is one alone at first: it is open from the start. '': nobody
  String? _alone;

  @override
  Widget build(BuildContext context) => _Page(
    title: L('ภารกิจ', 'Missions'),
    child: ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final store = widget.store, all = missionsOf(store);
        if (all == null || all.isEmpty) return _why(all == null);
        final order = missionOrder(all);
        _alone ??= order.length == 1 ? order.single : '';
        return LayoutBuilder(
          builder: (context, size) => ListView.builder(
            padding: _room(context, size.maxWidth),
            itemCount: order.length,
            itemBuilder: (context, i) =>
                Padding(key: ValueKey(order[i]), padding: const EdgeInsets.only(bottom: 10), child: _one(context, order[i], all[order[i]]!)),
            findChildIndexCallback: (key) {
              final i = order.indexOf((key as ValueKey<String>).value);
              return i < 0 ? null : i;
            },
          ),
        );
      },
    ),
  );

  Widget _why(bool isUntold) {
    if (!isUntold) {
      return _none(
        L('ยังไม่มีภารกิจ', 'No missions yet'),
        L(
          'oracle เขียนภารกิจของตัวเองไว้เมื่อไหร่ หมุดหมายและเรื่องที่รอคุณจะขึ้นที่นี่',
          'When an oracle writes down what it is after, its milestones and what waits for your word stand here.',
        ),
      );
    }
    final store = widget.store;
    if (store.link.state == LinkState.online && store.isListed) {
      return _none(
        L('Mac ยังไม่รู้จักภารกิจ', 'This Mac does not know missions yet'),
        L('อัปเดต Oracle One บน Mac ก่อน', 'Update Oracle One on the Mac first.'),
      );
    }
    return _none(L('ยังไม่เห็นภารกิจ', 'No missions to see yet'), L('ต่อ Mac ได้เมื่อไหร่จะขึ้นเอง', 'They come as soon as your Mac answers.'));
  }

  Widget _one(BuildContext context, String soul, Mission m) {
    final t = T.of(context), look = lookOf(widget.store, soul), isOpen = (soul == _alone) != _turned.contains(soul);
    final waits = MissionAnswers.of(widget.store).waits(soul, m);
    return PaperCard(
      padding: EdgeInsets.zero,
      ring: waits ? t.needs.withValues(alpha: 0.5) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MergeSemantics(
            child: Semantics(
              expanded: isOpen,
              child: Press(
                onTap: () => setState(() => _turned.remove(soul) || _turned.add(soul)),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(child: Face(look, size: 36, ground: t.sheet)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Txt(look.name, Role.small, color: t.text2),
                            Txt(m.title, Role.name),
                            const SizedBox(height: 4),
                            HowFar(m),
                            // (opened, all this stands below)
                            if (!isOpen) ..._whereItIs(context, widget.store, soul, m),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Sign(isOpen ? Icons.expand_less : Icons.expand_more, 22),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (isOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: MissionBody(store: widget.store, soul: soul, name: look.name, mission: m),
            ),
        ],
      ),
    );
  }
}
