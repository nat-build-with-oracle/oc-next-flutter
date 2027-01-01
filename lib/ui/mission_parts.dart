import 'package:flutter/material.dart';

import '../state/missions.dart';
import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';
import 'markdown_view.dart' show CodeBlock, copyWords;
import 'mission_times.dart';
import 'parts.dart';
import 'theme.dart';

// The small pieces of a mission: how one stands, how far it is, and what it can be held against.

/// How an oracle looks. One that is nowhere any more keeps the name of its repository.
SoulLook lookOf(Store store, String soul) {
  final there = store.listing(jobs: true).all.where((s) => s.look.id == soul).firstOrNull?.look;
  if (there != null) return there;
  final name = soul.split('/').last.replaceFirst(RegExp(r'-oracle$'), ''), shown = name.isEmpty ? soul : name;
  return SoulLook(id: soul, name: shown, color: 0xFF7A7A7C, letters: shown.characters.take(2).toString());
}

/// Opens a chat. What lies over the window goes first, with the details the card was opened from: else the chat would be hidden behind them.
/// Inside the window only the page goes, for the list or the chat is what it stands on.
void goToChat(BuildContext context, Store store, String id) {
  final route = ModalRoute.of(context), pages = Navigator.of(context);
  if (route != null && !route.isFirst) pages == Navigator.of(context, rootNavigator: true) ? pages.popUntil((r) => r.isFirst) : pages.pop();
  store.open = id;
}

/// Done, at it, still to come, stuck. It stands still: a ring that turns says that somebody is at work this moment, and no file knows that.
class MissionMark extends StatelessWidget {
  const MissionMark(this.state, {super.key, this.size = 24});
  final MissionState state;
  final double size;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    Widget ring(Color c, double width) => DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: c, width: width),
      ),
    );
    Widget sign(IconData i, Color ground, Color ink) => DecoratedBox(
      decoration: BoxDecoration(color: ground, shape: BoxShape.circle),
      child: Icon(i, size: size * 0.66, color: ink),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: switch (state) {
          MissionState.done => sign(Icons.check, t.done.withValues(alpha: 0.2), t.done),
          MissionState.now => Stack(
            fit: StackFit.expand,
            children: [
              ring(t.working, 3),
              Padding(
                padding: EdgeInsets.all(size * 0.3),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: t.working, shape: BoxShape.circle),
                ),
              ),
            ],
          ),
          MissionState.next => ring(t.ink(0.45), 2),
          MissionState.blocked => sign(Icons.priority_high, t.needs, t.onInk),
        },
      ),
    );
  }
}

/// "2 of 4 milestones", with a line that is as full.
class HowFar extends StatelessWidget {
  const HowFar(this.mission, {super.key});
  final Mission mission;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), m = mission, all = m.milestones.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Txt(L('ผ่านแล้ว ${m.done} จาก $all หมุด', all == 1 ? '${m.done} of 1 milestone' : '${m.done} of $all milestones'), Role.small, color: t.text2),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: Container(
            // (else the line is only as long as what is through)
            width: double.infinity,
            color: t.ink(0.12),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: m.done / all,
              child: SizedBox(height: 6, child: ColoredBox(color: t.done)),
            ),
          ),
        ),
      ],
    );
  }
}

/// A sign and a few words in one line, such as a time.
class SignLine extends StatelessWidget {
  const SignLine(this.icon, this.words, {super.key, this.color});
  final IconData icon;
  final String words;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final ink = color ?? T.of(context).text2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Sign(icon, 14, color: ink),
        ),
        const SizedBox(width: 6),
        Flexible(child: Txt(words, Role.small, color: ink)),
      ],
    );
  }
}

/// Both clocks, and when it shall be through.
class MissionTimes extends StatelessWidget {
  const MissionTimes(this.item, this.name, {super.key});
  final MissionItem item;
  final String name;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), x = item, seen = spanWords(x.seen, x.state), told = spanWords(x.told, x.state), off = minutesApart(x.told, x.seen);
    final due = dueWords(x);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (seen != null) SignLine(Icons.visibility_outlined, L('แอปเห็นเอง $seen', 'The app’s own clock: $seen'), color: t.text),
        if (told != null) SignLine(Icons.edit_outlined, L('$name บอกว่า $told', '$name says: $told')),
        if (off != null) Txt(L('สองเวลานี้ห่างกัน $off นาที', 'These two are $off minutes apart'), Role.small, color: t.needs),
        if (due != null) SignLine(Icons.flag_outlined, due.words, color: due.isLate ? t.needs : null),
      ],
    );
  }
}

/// Can it go on while the person is away, and is there something to hold it against.
class MissionMarks extends StatelessWidget {
  const MissionMarks(this.item, {super.key});
  final MissionItem item;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), afk = item.state == MissionState.done ? null : item.afk;
    return Wrap(
      spacing: 6,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (item.proof.isNotEmpty) Sign(Icons.verified, 15, color: t.done, label: L('มีหลักฐาน', 'with proof')),
        if (afk != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(color: afk ? t.ink(0.09) : t.needs.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(10)),
            child: Text(
              afk ? 'AFK' : L('ต้องมีคุณ', 'needs you'),
              semanticsLabel: afk ? L('ทำเองได้ตอนคุณไม่อยู่', 'goes on while you are away') : null,
              style: Role.small.style(afk ? t.text2 : t.needs),
            ),
          ),
      ],
    );
  }
}

/// Something a step can be held against. Of a page the address stands below the words its oracle gave it, so that they cannot name another one;
/// a press copies it.
class ProofView extends StatelessWidget {
  const ProofView(this.proof, {super.key});
  final Proof proof;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), p = proof, link = p.link, at = p.at == null ? null : missionAt(p.at!);
    final way = link == null ? '' : [link.path, if (link.hasQuery) '?${link.query}'].join();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (link != null)
          Press(
            radius: T.inner,
            ground: t.ink(0.06),
            label: L('คัดลอกลิงก์ ${p.title} ที่ ${link.host}', 'Copy the link ${p.title} at ${link.host}'),
            onTap: () => copyWords(context, '$link', said: L('คัดลอกลิงก์แล้ว: $link', 'Link copied: $link')),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: T.touch),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Sign(Icons.link, 18, color: t.accentText),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Txt(p.title, Role.preview),
                          Txt([?at, link.host].join(' · '), Role.small, color: t.text2),
                          if (way.length > 1) Txt(way, Role.small, color: t.text2, lines: 1),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Sign(Icons.copy_rounded, 16),
                  ],
                ),
              ),
            ),
          )
        else
          SignLine(p.code == null ? Icons.verified_outlined : Icons.code, [p.title, ?at].join(' · ')),
        if (p.code case final code?) Padding(padding: const EdgeInsets.only(top: 6), child: CodeBlock(code)),
      ],
    );
  }
}
