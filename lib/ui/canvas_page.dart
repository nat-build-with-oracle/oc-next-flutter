import 'dart:math';

import 'package:flutter/material.dart';

import '../door/trouble.dart';
import '../state/canvas.dart';
import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';
import 'canvas_board.dart';
import 'canvas_layout.dart';
import 'canvas_list.dart';
import 'canvas_near.dart';
import 'canvas_parts.dart';
import 'canvas_pictures.dart';
import 'canvas_row.dart';
import 'connect_page.dart' show connectWords;
import 'face.dart' show SpinArc;
import 'parts.dart';
import 'theme.dart';

/// This Mac knows canvases.
bool hasCanvases(Store store) => knowsCanvases(store);

/// What lies on a canvas: that of an oracle ([of]: SoulLook.id), or the person's own ('').
class CanvasPage extends StatefulWidget {
  const CanvasPage({super.key, required this.store, required this.of, this.title});
  final Store store;
  final String of;
  final String? title;
  @override
  State<CanvasPage> createState() => _CanvasPageState();
}

class _CanvasPageState extends State<CanvasPage> {
  late Canvases _all = Canvases.at(widget.store);
  bool _isPutting = false;

  /// why a picture of the person's own did not get there
  String? _unput;

  @override
  void initState() {
    super.initState();
    _all
      ..addListener(_changed)
      ..look(widget.of);
  }

  @override
  void didUpdateWidget(CanvasPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store == widget.store && oldWidget.of == widget.of) return;
    _all
      ..removeListener(_changed)
      ..leave(oldWidget.of);
    _all = Canvases.at(widget.store)
      ..addListener(_changed)
      ..look(widget.of);
    _unput = null;
  }

  @override
  void dispose() {
    _all
      ..removeListener(_changed)
      ..leave(widget.of);
    super.dispose();
  }

  void _changed() => setState(() {});

  SoulRow? get _soul =>
      widget.of.isEmpty ? null : widget.store.listing(jobs: true).all.where((s) => canvasFolder(s.look.id) == canvasFolder(widget.of)).firstOrNull;

  CanvasDoes _does(SoulRow? soul) {
    final folder = canvasFolder(widget.of);
    return CanvasDoes(
      store: widget.store,
      of: folder,
      who: folder.isEmpty ? '' : soul?.look.name ?? folder,
      isThere: soul?.chats.any((c) => c.state != ChatState.asleep && !c.isSilent) ?? false,
      near: (r, t) => _near(r, t),
    );
  }

  void _near(SlateRow r, SlateThing x) {
    final does = _does(_soul), name = _name(does);
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 140),
        pageBuilder: (_, _, _) => CanvasNear(does: does, name: name, row: r.key, thing: x.id),
        transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
      ),
    );
  }

  String _name(CanvasDoes does) => widget.title ?? (does.of.isEmpty ? L('กระดานของคุณ', 'Your canvas') : L('กระดานของ ${does.who}', '${does.who}’s canvas'));

  Future<void> _put() async {
    setState(() {
      _isPutting = true;
      _unput = null;
    });
    // (another canvas may stand here by the time the picture is picked: it goes where the person pressed)
    final store = widget.store, of = widget.of;
    String? why;
    try {
      if (await pickForCanvas() case (final name, final bytes)) why = await putOnCanvas(store, of, name, bytes);
    } catch (_) {
      why = L('เปิดรูปนี้ไม่ได้', 'This picture cannot be opened');
    }
    if (!mounted) return;
    setState(() {
      _isPutting = false;
      if (store == widget.store && of == widget.of) _unput = why;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), does = _does(_soul), rows = _all.rows(widget.of), isList = _all.isList ?? MediaQuery.accessibleNavigationOf(context);
    return Scaffold(
      backgroundColor: t.side,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _head(does, rows, isList),
            if (_waits() case final words?) _Said(words, button: L('ลองตอนนี้', 'Try now'), onTap: _all.sendNow),
            if (_all.isTurnedDown)
              _Said(
                L(
                  'Mac ไม่เข้าใจสิ่งที่คุณทำล่าสุด เลยไม่ได้บอกต่อ ต้องอัปเดต Oracle One บน Mac',
                  'The Mac did not understand the last thing you did, and nobody was told. Oracle One on the Mac has to be updated.',
                ),
                button: L('เข้าใจแล้ว', 'All right'),
                onTap: _all.clearTurnedDown,
              ),
            if (_unput case final why?) _Said(why, button: L('เข้าใจแล้ว', 'All right'), onTap: () => setState(() => _unput = null)),
            if (_all.unread(widget.of) case final e? when rows != null && hasCanvases(widget.store))
              _Said('${L('นี่คือของเดิม', 'This is how it was')}: ${connectWords(e)}', button: L('ลองใหม่', 'Try again'), onTap: () => _all.again(widget.of)),
            Expanded(child: _body(does, rows, isList)),
          ],
        ),
      ),
    );
  }

  String? _waits() => !_all.isStuck
      ? null
      : L(
          'ยังไม่ถึง Mac ${_all.waiting} อย่าง จะส่งเองเมื่อต่อติด อย่าเพิ่งปิดแอป',
          '${_all.waiting == 1 ? '1 thing you did is' : '${_all.waiting} things you did are'} not on the Mac yet. It goes by itself when the line is back; keep the app open until then.',
        );

  Widget _head(CanvasDoes does, List<SlateRow>? rows, bool isList) {
    final (words, waits) = _about(rows);
    final t = T.of(context);
    final put = does.of.isEmpty
        ? L('วางรูปบนกระดานของคุณ', 'Put a picture on your canvas')
        : L('วางรูปให้ ${does.who} ดู ได้ยินในแชทด้วย', 'Put a picture there for ${does.who}, who hears of it in its chat');
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Row(
        children: [
          if (Navigator.of(context).canPop()) RoundButton(Icons.arrow_back, L('กลับ', 'Back'), () => Navigator.of(context).maybePop(), size: 36),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Txt(_name(does), Role.name, lines: 1)),
                if (words.isNotEmpty)
                  Semantics(
                    liveRegion: waits,
                    child: Txt(words, Role.small, color: waits ? t.needs : t.text2, lines: 2),
                  ),
              ],
            ),
          ),
          if (hasCanvases(widget.store)) ...[
            _isPutting
                ? Semantics(
                    label: L('รูปกำลังไป', 'The picture is on its way'),
                    child: SizedBox.square(
                      dimension: T.touch,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: SpinArc(color: t.text2),
                      ),
                    ),
                  )
                : RoundButton(Icons.add_photo_alternate_outlined, put, _put, size: 36),
            RoundButton(
              isList ? Icons.dashboard_outlined : Icons.view_agenda_outlined,
              isList ? L('ดูเป็นกระดาน', 'Show the canvas') : L('ดูเป็นรายการ', 'Show a plain list'),
              () => setState(() => _all.isList = !isList),
              size: 36,
            ),
          ],
        ],
      ),
    );
  }

  /// what stands under its name, and whether that waits for the person
  (String, bool) _about(List<SlateRow>? rows) {
    if (rows == null) return ('', false);
    final asks = rows.where((r) => r.waits).firstOrNull;
    if (asks != null) return (L('${asks.things.length} แบบ รอคุณเลือก', '${asks.things.length} drafts wait for you'), true);
    if (widget.of.isEmpty) return (L('ไม่มีอะไรออกจากตรงนี้เอง', 'Nothing here goes out by itself'), false);
    if (rows.isEmpty) return ('', false);
    final n = rows.where((r) => r.isNew).length, ago = agoWords(rows.map((r) => r.at).reduce(max));
    return (n > 0 ? L('มีของใหม่ $n อย่าง ล่าสุด $ago', '${n == 1 ? '1 new thing' : '$n new things'}, last $ago') : L('ล่าสุด $ago', 'Last added $ago'), false);
  }

  Widget _middle(Widget child) => Center(child: SingleChildScrollView(child: child));

  Widget _body(CanvasDoes does, List<SlateRow>? rows, bool isList) {
    final e = _all.unread(widget.of);
    if (rows == null && (widget.store.isListed && !hasCanvases(widget.store) || e?.status == 404)) {
      return _middle(
        Nothing(
          Icons.system_update_alt,
          L('Mac เครื่องนี้ยังไม่มีกระดาน', 'No canvases on this Mac yet'),
          L('ต้องอัปเดต Oracle One บน Mac ก่อน', 'Oracle One on the Mac has to be updated.'),
        ),
      );
    }
    if (rows == null) {
      final why = e ?? (widget.store.link.state == LinkState.offline ? widget.store.link.trouble ?? DoorTrouble.noConnection : null);
      return why == null
          ? Semantics(label: L('กำลังอ่านกระดาน', 'Reading the canvas'), child: const SizedBox.expand())
          : _middle(
              Nothing(
                Icons.wifi_off,
                L('ยังอ่านกระดานไม่ได้', 'The canvas cannot be read'),
                connectWords(why),
                button: Pill(L('ลองใหม่', 'Try again'), () => _all.again(widget.of), kind: PillKind.ink),
              ),
            );
    }
    if (rows.isEmpty) {
      return _middle(
        Nothing(
          Icons.dashboard_outlined,
          L('ยังไม่มีอะไรบนนี้', 'Nothing here yet'),
          does.of.isEmpty
              ? L('เลือกรูปมาวางได้ที่ปุ่มข้างบน', 'Put a picture here with the button above')
              : L('${does.who} วางของที่อยากให้คุณเห็นไว้ตรงนี้', '${does.who} puts here what it wants you to see'),
        ),
      );
    }
    return isList ? CanvasList(rows: rows, does: does) : _board(does, rows);
  }

  Widget _board(CanvasDoes does, List<SlateRow> rows) => LayoutBuilder(
    builder: (context, box) {
      final t = T.of(context),
          pad = box.maxWidth < 600 ? 12.0 : 24.0,
          room = max(60.0, box.maxWidth - 2 * pad),
          words = MediaQuery.textScalerOf(context).scale(1);
      final plan = layCanvas([for (final r in rows) LayRow.of(r, words: words)], room);
      return CanvasBoard(
        width: room,
        pad: pad,
        gap: plan.apart,
        dots: Color.lerp(Color((_soul?.look.color ?? 0xFF8A8A8E) | 0xFF000000), t.text, 0.26)!.withValues(alpha: t.isDark ? 0.5 : 0.4),
        // (known by their rows, not by their places: so each keeps what it is when another one comes)
        lines: [for (final l in plan.lines) (id: '${rows[l.pieces.first.row].key} ${l.pieces.first.from}', guess: CanvasLine.guess(l, rows))],
        build: (i, view) => CanvasLine(rows: rows, line: plan.lines[i], plan: plan, room: room, does: does, look: view),
      );
    },
  );
}

/// Something that has to be said over the canvas, and the one thing that helps.
class _Said extends StatelessWidget {
  const _Said(this.words, {required this.button, required this.onTap});
  final String words, button;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
    child: PaperCard(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      ring: T.of(context).needs.withValues(alpha: 0.35),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        spacing: 10,
        runSpacing: 6,
        children: [
          Semantics(liveRegion: true, child: Txt(words, Role.small)),
          Pill(button, onTap),
        ],
      ),
    ),
  );
}
