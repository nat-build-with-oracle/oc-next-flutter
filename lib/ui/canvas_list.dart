import 'dart:math';

import 'package:flutter/material.dart';

import '../state/canvas.dart';
import '../words.dart';
import 'canvas_parts.dart';
import 'canvas_row.dart';
import 'canvas_say.dart';
import 'parts.dart';
import 'theme.dart';

/// The same things one under the other, the newest first: for those who do not like to pinch, and for a screen reader.
class CanvasList extends StatefulWidget {
  const CanvasList({super.key, required this.rows, required this.does});
  final List<SlateRow> rows;
  final CanvasDoes does;
  @override
  State<CanvasList> createState() => _CanvasListState();
}

class _CanvasListState extends State<CanvasList> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = [...widget.rows]..sort((a, b) => b.newest.compareTo(a.newest));
    return LayoutBuilder(
      builder: (context, box) {
        final side = max(12.0, (box.maxWidth - T.reading) / 2), wide = box.maxWidth - 2 * side;
        return ListView.builder(
          controller: _scroll,
          padding: EdgeInsets.fromLTRB(side, 8, side, 24 + MediaQuery.paddingOf(context).bottom),
          itemCount: rows.length,
          findChildIndexCallback: (key) {
            final i = rows.indexWhere((r) => ValueKey(r.key) == key);
            return i < 0 ? null : i;
          },
          itemBuilder: (context, i) => Padding(
            key: ValueKey(rows[i].key),
            padding: const EdgeInsets.only(bottom: 12),
            child: Seen(
              row: rows[i],
              all: widget.does.all,
              look: _scroll,
              child: Semantics(container: true, explicitChildNodes: true, child: RowCard(rows[i], widget.does, width: wide)),
            ),
          ),
        );
      },
    );
  }
}

/// A row with its things one under the other, each with its words and its button.
class RowCard extends StatelessWidget {
  const RowCard(this.row, this.does, {super.key, required this.width});
  final SlateRow row;
  final CanvasDoes does;
  final double width;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), r = row, room = width - 2 * T.edge, high = max(200.0, MediaQuery.sizeOf(context).height * 0.5);
    return SizedBox(
      width: width,
      child: PaperCard(
        ring: r.waits ? t.needsDot : null,
        padding: const EdgeInsets.fromLTRB(T.edge, 4, T.edge, T.edge),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RowName(r, does, width: room),
            if (r.waits) AskWords(r) else if (r.say != null) Txt(r.say!, Role.small, color: t.text2),
            for (final x in r.things) ...[
              const SizedBox(height: 12),
              _thing(r, x, room, high),
              const SizedBox(height: 6),
              UnderThing(r, x, does),
              if (r.waits) TakeButton(r, x, () => does.all.take(r, x)),
              if (r.ask != null && r.mine.took == x.id) YouTook(r, x),
            ],
            if (r.waits) ...[const SizedBox(height: 12), NoneOfThem(r, does)],
            if (r.mine.none case final no? when r.ask != null)
              Txt(L('คุณไม่เอาสักอัน', 'You took none of them') + (no.isEmpty ? '' : ': $no'), Role.small.weigh(FontWeight.w600), color: t.accentText),
            Unheard(r, does),
          ],
        ),
      ),
    );
  }

  Widget _thing(SlateRow r, SlateThing x, double room, double high) {
    if (!x.isPicture) return WordTile(r, x, does);
    final h = min(high, room / x.aspect), tile = PictureTile(r, x, does, width: h * x.aspect, height: h);
    return r.ask != null && r.mine.took == x.id
        ? Padding(
            padding: const EdgeInsets.all(5),
            child: TakenRing(radius: 16, child: tile),
          )
        : tile;
  }
}
