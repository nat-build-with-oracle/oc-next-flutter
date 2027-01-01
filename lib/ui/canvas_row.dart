import 'dart:math';

import 'package:flutter/material.dart';

import '../state/canvas.dart';
import '../words.dart';
import 'canvas_layout.dart';
import 'canvas_list.dart';
import 'canvas_parts.dart';
import 'canvas_say.dart';
import 'parts.dart';
import 'theme.dart';

/// One line of the board: its rows side by side, each as the plan has it.
class CanvasLine extends StatelessWidget {
  const CanvasLine({super.key, required this.rows, required this.line, required this.plan, required this.room, required this.does, required this.look});
  final List<SlateRow> rows;
  final LayLine line;
  final LayPlan plan;

  /// how wide the board is
  final double room;
  final CanvasDoes does;

  /// tells when the board was moved
  final Listenable look;

  /// how high it will be, as well as one can say before it is built
  static double guess(LayLine l, List<SlateRow> rows) => l.height + 8 + (l.pieces.any((p) => rows[p.row].waits) ? 210 : 44 + 44);

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (i, p) in line.pieces.indexed)
        Padding(
          padding: EdgeInsets.only(left: i == 0 ? 0 : plan.apart),
          child: Seen(
            key: ValueKey('${rows[p.row].key} ${p.from}'),
            row: rows[p.row],
            all: does.all,
            look: look,
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              child: _Piece(rows[p.row], p, high: line.height, plan: plan, room: line.pieces.length == 1 ? room : p.width, does: does),
            ),
          ),
        ),
    ],
  );
}

/// One row, or as much of it as this line has: as it lies there, as a question, or after one of the drafts was taken.
class _Piece extends StatelessWidget {
  const _Piece(this.row, this.piece, {required this.high, required this.plan, required this.room, required this.does});
  final SlateRow row;
  final LayPiece piece;
  final double high, room;
  final LayPlan plan;
  final CanvasDoes does;

  @override
  Widget build(BuildContext context) => _isTight(context)
      ? RowCard(row, does, width: room)
      : row.waits
      ? _asking(context)
      : row.took != null
      ? _taken(context, row.took!)
      : _isUpright
      ? _upright(context)
      : _plain(context);

  /// Drafts that would stand side by side too narrow for a finger and for a word: then they stand one under the other, as in the plain list.
  bool _isTight(BuildContext context) => row.waits && piece.sizes.any((w) => w < MediaQuery.textScalerOf(context).scale(56));

  Widget _shot(SlateThing t, double w, double h, {bool isPale = false}) => PictureTile(row, t, does, width: w, height: h, isPale: isPale);

  List<(SlateThing, double)> get _things => [for (final (i, w) in piece.sizes.indexed) (row.things[piece.from + i], w)];

  Widget _side(List<Widget> all, {CrossAxisAlignment at = CrossAxisAlignment.start}) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: at,
    children: [
      for (final (i, w) in all.indexed) ...[if (i > 0) SizedBox(width: plan.gap), w],
    ],
  );

  Widget _plain(BuildContext context) {
    final wide = max(piece.width, min(room, 560.0)), isFirst = piece.from == 0, t = T.of(context);
    return SizedBox(
      width: wide,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // (the rest of a row that goes on here has no name of its own)
          isFirst ? RowName(row, does, width: wide) : const SizedBox(height: 8),
          _side([
            for (final (x, w) in _things)
              SizedBox(
                width: w,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [x.isPicture ? _shot(x, w, high) : WordTile(row, x, does), const SizedBox(height: 6), UnderThing(row, x, does)],
                ),
              ),
          ]),
          if (isFirst && row.say != null) Txt(row.say!, Role.small, color: t.text2, lines: 3),
          if (row.mine.none case final no? when row.ask != null)
            Txt(L('คุณไม่เอาสักอัน', 'You took none of them') + (no.isEmpty ? '' : ': $no'), Role.small.weigh(FontWeight.w600), color: t.accentText, lines: 3),
          Unheard(row, does),
        ],
      ),
    );
  }

  /// alone in a narrow place, and upright: its words stand beside it, where there is room
  bool get _isUpright =>
      room < 480 && row.things.length == 1 && row.things[0].isPicture && row.things[0].aspect < 0.95 && high > 200 && room - piece.width >= 118;

  Widget _upright(BuildContext context) {
    final t = T.of(context), x = row.things[0], wide = room - piece.width - 14;
    return SizedBox(
      width: room,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _shot(x, piece.width, high),
          const SizedBox(width: 14),
          SizedBox(
            width: wide,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RowName(row, does, width: max(wide, 120)),
                Txt(agoWords(row.at), Role.small, color: t.text2),
                const SizedBox(height: 8),
                if (row.say != null) Txt(row.say!, Role.small, color: t.text2, lines: 4),
                UnderThing(row, x, does),
                Unheard(row, does),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _asking(BuildContext context) {
    final t = T.of(context);
    return SizedBox(
      width: piece.width,
      child: PaperCard(
        // (its line is drawn over its edge)
        ring: t.needsDot,
        padding: EdgeInsets.all(plan.pad - 0.01),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AskWords(row),
            const SizedBox(height: 10),
            _side([
              for (final (x, w) in _things)
                SizedBox(
                  width: w,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      x.isPicture ? _shot(x, w, high) : WordTile(row, x, does),
                      const SizedBox(height: 8),
                      UnderThing(row, x, does),
                      const SizedBox(height: 4),
                      TakeButton(row, x, () => does.all.take(row, x), width: w),
                    ],
                  ),
                ),
            ]),
            const SizedBox(height: 10),
            NoneOfThem(row, does),
          ],
        ),
      ),
    );
  }

  /// It stays, and the others step back; a press on one of those, and one can change one's mind.
  Widget _taken(BuildContext context, int k) {
    final x = row.things[k];
    return SizedBox(
      width: max(piece.width, min(room, 560.0)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RowName(row, does, width: max(piece.width, min(room, 560.0))),
          _side(at: CrossAxisAlignment.end, [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TakenRing(
                radius: 16,
                child: x.isPicture ? _shot(x, piece.sizes[k], high) : SizedBox(width: piece.sizes[k], child: WordTile(row, x, does)),
              ),
            ),
            for (final (i, (o, w)) in _things.indexed)
              if (i != k)
                o.isPicture
                    ? _shot(o, w, high / 2, isPale: true)
                    : SizedBox(
                        width: w,
                        child: Opacity(opacity: 0.5, child: WordTile(row, o, does)),
                      ),
          ]),
          const SizedBox(height: 8),
          YouTook(row, x),
          UnderThing(row, x, does),
          Unheard(row, does),
        ],
      ),
    );
  }
}

/// What it asks, and about what.
class AskWords extends StatelessWidget {
  const AskWords(this.row, {super.key});
  final SlateRow row;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    // (all of it, however large the letters are: one answers it right here)
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Txt(row.ask ?? '', Role.name, color: t.needs)),
        Txt([?row.title, ?row.say, agoWords(row.at)].join(' · '), Role.small, color: t.text2),
      ],
    );
  }
}

/// "Take B"; and where that has no room, the letter alone.
class TakeButton extends StatelessWidget {
  const TakeButton(this.row, this.thing, this.onTap, {super.key, this.isMain = false, this.width = double.infinity});
  final SlateRow row;
  final SlateThing thing;
  final VoidCallback onTap;
  final bool isMain;
  final double width;
  @override
  Widget build(BuildContext context) {
    final l = row.letter(thing) ?? '', words = row.mine.took == null ? L('เอา $l', 'Take $l') : L('เปลี่ยนเป็น $l', 'Take $l instead');
    if (width < 36 + MediaQuery.textScalerOf(context).scale(60)) {
      return Press(
        onTap: onTap,
        label: words,
        radius: T.touch / 2,
        ground: T.of(context).ink(0.07),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: T.touch, minWidth: double.infinity),
          child: Center(heightFactor: 1, child: Txt(l, Role.button)),
        ),
      );
    }
    return Pill(words, onTap, kind: isMain ? PillKind.ink : PillKind.quiet, isWide: true);
  }
}

class YouTook extends StatelessWidget {
  const YouTook(this.row, this.thing, {super.key});
  final SlateRow row;
  final SlateThing thing;
  @override
  Widget build(BuildContext context) =>
      Txt(L('คุณเลือก ${row.letter(thing) ?? ''}', 'You took ${row.letter(thing) ?? ''}'), Role.small.weigh(FontWeight.w600), color: T.of(context).accentText);
}

/// round the one that was taken, with a mark in its corner
class TakenRing extends StatelessWidget {
  const TakenRing({super.key, required this.child, required this.radius});
  final Widget child;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          left: -5,
          top: -5,
          right: -5,
          bottom: -5,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                border: Border.all(color: t.accent, width: 2.5),
              ),
            ),
          ),
        ),
        Positioned(
          right: 8,
          top: 8,
          child: IgnorePointer(
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: t.accent,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.check, size: 15, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }
}
