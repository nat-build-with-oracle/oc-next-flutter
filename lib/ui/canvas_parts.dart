import 'package:flutter/material.dart';

import '../state/canvas.dart';
import '../state/store.dart';
import '../words.dart';
import 'canvas_pictures.dart';
import 'markdown_view.dart' show copyWords;
import 'parts.dart';
import 'theme.dart';

// What the board, the plain list and the page for one thing have in common.

/// What can be done with a row, for whatever draws it.
class CanvasDoes {
  const CanvasDoes({required this.store, required this.of, required this.who, required this.isThere, required this.near});
  final Store store;

  /// whose canvas, as the Mac calls it: '' is the person's own
  final String of;

  /// its oracle's name; and whether a chat of it is awake, so that it hears at once
  final String who;
  final bool isThere;

  /// brings one thing near
  final void Function(SlateRow, SlateThing) near;
  Canvases get all => Canvases.at(store);

  void takeDown(BuildContext context, SlateRow r) {
    final all = this.all, name = r.title ?? r.ask ?? L('รูป', 'Picture');
    all.takeDown(r);
    ScaffoldMessenger.maybeOf(context)
      ?..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          persist: false,
          duration: const Duration(seconds: 8),
          content: Text(L('คุณเอา “$name” ลงแล้ว', 'You took “$name” down'), maxLines: 2, overflow: TextOverflow.ellipsis),
          action: SnackBarAction(label: L('เอากลับมา', 'Put it back'), onPressed: () => all.putBack(r)),
        ),
      );
  }

  Future<void> menu(BuildContext context, SlateRow r, Offset at) async {
    final t = T.of(context), over = Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox, up = r.mine.top != null;
    PopupMenuItem<VoidCallback> item(IconData icon, String words, VoidCallback deed, {Color? color}) => PopupMenuItem(
      value: deed,
      height: 48,
      child: Row(
        children: [
          Sign(icon, 20, color: color ?? t.text),
          const SizedBox(width: 12),
          Flexible(child: Txt(words, Role.body, color: color)),
        ],
      ),
    );
    final deed = await showMenu<VoidCallback>(
      context: context,
      position: RelativeRect.fromRect(over.globalToLocal(at) & Size.zero, Offset.zero & over.size),
      color: t.sheet,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(T.small)),
      items: [
        if (!r.waits)
          item(
            up ? Icons.push_pin_outlined : Icons.push_pin,
            up ? L('เลิกยกไว้บนสุด', 'Let it go down again') : L('ยกไว้บนสุด', 'Keep it at the top'),
            () => all.top(r, !up),
          ),
        for (final x in r.things)
          if (x.link case final l?) item(Icons.link, L('คัดลอกที่อยู่เว็บ', 'Copy the address'), () => copyWords(context, l)),
        item(Icons.arrow_circle_down, L('เอาลง', 'Take it down'), () => takeDown(context, r), color: t.danger),
      ],
    );
    if (context.mounted) deed?.call();
  }

  /// a line under what has not been heard yet; null: it was
  String? waits(SlateRow r) => r.mine.owed.contains(true)
      ? L('ไม่รู้ว่า $who ได้ยินหรือยัง', 'Nobody knows whether $who heard it')
      : r.mine.owed.isNotEmpty && !isThere
      ? L('ตอนนี้ $who ไม่อยู่ กลับมาแล้วจะได้ยิน', '$who is not there now. It hears it as soon as it is back')
      : null;
}

/// how long ago: "4 min ago"
String agoWords(double ms) {
  // (no later than a date can be)
  final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(ms.clamp(0, 8.64e15).toInt()));
  if (d.inMinutes < 1) return L('เมื่อกี้', 'just now');
  if (d.inMinutes < 60) return L('${d.inMinutes} นาทีก่อน', '${d.inMinutes} min ago');
  if (d.inHours < 24) return L('${d.inHours} ชม.ก่อน', '${d.inHours} h ago');
  return L('${d.inDays} วันก่อน', d.inDays == 1 ? '1 day ago' : '${d.inDays} days ago');
}

/// "B · Leaves", or what else names it
String thingName(SlateRow r, SlateThing t) =>
    [?r.letter(t), ?(t.title ?? r.title)].join(' · ').ifEmpty(t.isPicture ? L('รูป', 'Picture') : t.words ?? L('รายการ', 'A list'));

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Its name in one line, always equally high, so that the pictures of a line stand at one height.
class RowName extends StatelessWidget {
  const RowName(this.row, this.does, {super.key, required this.width});
  final SlateRow row;
  final CanvasDoes does;
  final double width;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), words = MediaQuery.textScalerOf(context).scale(1), isMine = row.isMine && row.of.isNotEmpty;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: T.touch),
      child: Row(
        children: [
          Flexible(child: Semantics(header: true, child: Txt(row.title ?? row.ask ?? '', Role.label.weigh(FontWeight.w600), lines: 1))),
          if (isMine) ...[
            const SizedBox(width: 7),
            width >= 200 * words
                ? Txt(L('จากคุณ', 'from you'), Role.small, color: t.accentText, lines: 1)
                : Sign(Icons.person, 15, color: t.accentText, label: L('จากคุณ', 'from you')),
          ],
          if (width >= 250 * words) ...[const SizedBox(width: 7), Txt(agoWords(row.at), Role.small, color: t.text2, lines: 1)],
          if (row.isNew) ...[const SizedBox(width: 7), Dot(t.accent, size: 8, label: L('ใหม่', 'New'))],
          if (width >= 120)
            Builder(
              builder: (here) => RoundButton(
                Icons.more_horiz,
                L('อย่างอื่น', 'More'),
                () {
                  final box = here.findRenderObject()! as RenderBox;
                  does.menu(context, row, box.localToGlobal(box.size.center(Offset.zero)));
                },
                ground: Colors.transparent,
                ink: t.text2,
              ),
            ),
        ],
      ),
    );
  }
}

/// A picture that one can press: how many lay there before it, and where the person pointed.
class PictureTile extends StatelessWidget {
  const PictureTile(this.row, this.thing, this.does, {super.key, required this.width, required this.height, this.isPale = false});
  final SlateRow row;
  final SlateThing thing;
  final CanvasDoes does;
  final double width, height;

  /// another one was taken
  final bool isPale;
  @override
  Widget build(BuildContext context) {
    final n = thing.versions.length, at = row.said(thing)?.at, isHigh = height >= 90;
    return Press(
      onTap: () => does.near(row, thing),
      onMenu: (at) => does.menu(context, row, at),
      radius: canvasRadius(height),
      label: ['${L('ดูใกล้ๆ', 'Look at')} ${thingName(row, thing)}', if (n > 1) L('แบบที่ $n', 'Version $n')].join(', '),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Opacity(
              opacity: isPale ? 0.4 : 1,
              child: CanvasPicture(does.store, thing.versions.last, width: width, height: height),
            ),
            if (n > 1 && isHigh) Positioned(left: 7, top: 7, child: _Number('$n', Colors.black.withValues(alpha: 0.6))),
            if (at != null && isHigh) Positioned(left: width * at[0] - 12, top: height * at[1] - 12, child: const CanvasMark()),
          ],
        ),
      ),
    );
  }
}

class _Number extends StatelessWidget {
  const _Number(this.words, this.ground, {this.hasRim = false});
  final String words;
  final Color ground;
  final bool hasRim;
  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: ground,
      shape: BoxShape.circle,
      border: hasRim ? Border.all(color: Colors.white, width: 2) : null,
    ),
    child: Text(
      words,
      textScaler: TextScaler.noScaling,
      style: const TextStyle(fontSize: 12.5, height: 1.2, fontWeight: FontWeight.w700, color: Colors.white),
    ),
  );
}

/// where the person pointed
class CanvasMark extends StatelessWidget {
  const CanvasMark({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: _Number('1', T.of(context).accent, hasRim: true));
}

/// A few words or a small list. [isLarge]: looked at closely, and then its words can be marked and copied
class WordBox extends StatelessWidget {
  const WordBox(this.thing, {super.key, this.isLarge = false});
  final SlateThing thing;
  final bool isLarge;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), role = isLarge ? Role.chat : Role.label, words = thing.words ?? '';
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isLarge ? 22 : 14),
      decoration: BoxDecoration(
        color: t.sheet,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.ink(0.1)),
      ),
      child: thing.list == null
          ? (isLarge ? SelectableText(words, style: role.style(t.text, of: words)) : Txt(words, role))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, l) in thing.list!.indexed)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 7),
                    child: MergeSemantics(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Sign(
                              l.isDone ? Icons.check_circle : Icons.radio_button_unchecked,
                              16,
                              color: l.isDone ? t.done : t.text2,
                              label: l.isDone ? L('เสร็จแล้ว', 'Done') : L('ยังไม่เสร็จ', 'Not done'),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Flexible(child: Txt(l.words, role, color: l.isDone ? t.text2 : null)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// The same where it lies: a press brings it near.
class WordTile extends StatelessWidget {
  const WordTile(this.row, this.thing, this.does, {super.key});
  final SlateRow row;
  final SlateThing thing;
  final CanvasDoes does;
  @override
  Widget build(BuildContext context) => Press(
    onTap: () => does.near(row, thing),
    onMenu: (at) => does.menu(context, row, at),
    radius: 14,
    label:
        thing.words ??
        [for (final l in thing.list ?? const <SlateLine>[]) '${l.isDone ? L('เสร็จแล้ว', 'Done') : L('ยังไม่เสร็จ', 'Not done')}: ${l.words}'].join(', '),
    child: WordBox(thing),
  );
}

/// What stands under a thing: what its oracle says, what the person said, its address or its name.
class UnderThing extends StatelessWidget {
  const UnderThing(this.row, this.thing, this.does, {super.key, this.hasName = true});
  final SlateRow row;
  final SlateThing thing;
  final CanvasDoes does;
  final bool hasName;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), said = row.said(thing);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (thing.title case final n? when hasName) Txt(n, Role.small, color: t.text2, lines: 2),
        if (thing.say case final s?) Txt(does.who.isEmpty ? s : '${does.who}: $s', Role.small, lines: 6),
        if (said != null) Txt(L('คุณ: ${said.words}', 'You: ${said.words}'), Role.small, color: t.accentText, lines: 3),
        if (thing.link case final l?)
          Press(
            onTap: () => copyWords(context, l),
            label: L('คัดลอกที่อยู่เว็บ $l', 'Copy the address $l'),
            radius: 8,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: T.touch),
              child: Row(
                children: [
                  Sign(Icons.link, 14),
                  const SizedBox(width: 4),
                  // (of a name that is too long its end tells where it leads)
                  Flexible(child: Txt(Uri.tryParse(l)?.host ?? l, Role.small, color: t.text2, lines: 2)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// What its oracle has not heard yet; and where nobody knows, the person says how it goes on.
class Unheard extends StatelessWidget {
  const Unheard(this.row, this.does, {super.key});
  final SlateRow row;
  final CanvasDoes does;
  @override
  Widget build(BuildContext context) {
    final words = does.waits(row);
    if (words == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Txt(words, Role.small, color: T.of(context).text2),
        if (row.mine.owed.contains(true))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Pill(L('บอกอีกที', 'Tell it again'), () => does.all.tellAgain(row, true)),
                Pill(L('ได้ยินแล้ว', 'It heard'), () => does.all.tellAgain(row, false)),
              ],
            ),
          ),
      ],
    );
  }
}
