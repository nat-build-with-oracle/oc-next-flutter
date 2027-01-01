import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/canvas.dart';
import '../words.dart';
import 'canvas_parts.dart';
import 'canvas_pictures.dart';
import 'canvas_row.dart';
import 'canvas_say.dart';
import 'markdown_view.dart' show copyWords;
import 'parts.dart';
import 'theme.dart';

/// One thing of a canvas as large as the window lets it be (SlateNear.swift, TouchNear.swift). A press on the picture says which place is meant, and what one writes then goes
/// into the oracle's chat, with the picture and the ring.
class CanvasNear extends StatefulWidget {
  const CanvasNear({super.key, required this.does, required this.name, required this.row, required this.thing});
  final CanvasDoes does;

  /// of the canvas
  final String name;

  /// SlateRow.key, and SlateThing.id
  final String row, thing;
  @override
  State<CanvasNear> createState() => _CanvasNearState();
}

class _CanvasNearState extends State<CanvasNear> {
  late String _row = widget.row, _thing = widget.thing;

  /// The picture one means, by its sum: what one says stays with it when its oracle puts another one there meanwhile. null: the newest, whichever that is
  String? _about;
  List<double>? _spot;
  late final _words = TextEditingController(text: _kept?.words)..addListener(_hold);
  final _field = FocusNode(), _focus = FocusNode();
  final _zoom = TransformationController();

  /// of what is longer than the window
  final _long = ScrollController();
  Offset _pull = Offset.zero;
  int _fingers = 0;

  Canvases get _all => widget.does.all;
  String get _key => '$_row $_thing';
  ({String words, List<double>? at, String? sum})? get _kept => _all.drafts[_key];

  @override
  void initState() {
    super.initState();
    _spot = _kept?.at;
    _about = _kept?.sum;
  }

  @override
  void dispose() {
    _keep();
    _words.dispose();
    _field.dispose();
    _focus.dispose();
    _zoom.dispose();
    _long.dispose();
    super.dispose();
  }

  void _keep() => _words.text.trim().isEmpty ? _all.drafts.remove(_key) : _all.drafts[_key] = (words: _words.text, at: _spot, sum: _about);

  /// What was begun is about the picture that lies there now.
  void _hold() {
    if (_about != null || _spot == null && _words.text.trim().isEmpty) return;
    _about = _things.where((x) => x.$1.key == _row && x.$2.id == _thing).firstOrNull?.$2.sum;
  }

  List<(SlateRow, SlateThing)> get _things => [
    for (final r in _all.rows(widget.does.of) ?? const <SlateRow>[])
      for (final t in r.things) (r, t),
  ];

  void _go(int by) {
    final all = _things, i = all.indexWhere((x) => x.$1.key == _row && x.$2.id == _thing) + by;
    if (i - by < 0 || i < 0 || i >= all.length) return;
    _keep();
    setState(() {
      _row = all[i].$1.key;
      _thing = all[i].$2.id;
      _about = _kept?.sum;
      _spot = _kept?.at;
      _words.text = _kept?.words ?? '';
      _zoom.value = Matrix4.identity();
    });
  }

  void _leave() => Navigator.of(context).pop();

  /// what stands in the field goes out; also along with a choice
  void _tell(SlateRow r, SlateThing t) {
    final words = _words.text.trim();
    if (words.isEmpty) return;
    _all.say(r, t, words, at: _spot, about: t.isPicture ? t.versions[_at(t)].sum : null);
    _words.clear();
    _spot = null;
  }

  int _at(SlateThing t) {
    final i = _about == null ? -1 : t.versions.indexWhere((v) => v.sum == _about);
    return i < 0 ? t.versions.length - 1 : i;
  }

  KeyEventResult _keyed(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      _leave();
      return KeyEventResult.handled;
    }
    final by = switch (e.logicalKey) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      _ => 0,
    };
    // (in words that are being written they move the cursor)
    if (_words.text.isNotEmpty && _field.hasFocus) return KeyEventResult.ignored;
    if (by == 0) return _scrolled(e.logicalKey);
    _go(by);
    return KeyEventResult.handled;
  }

  /// A long page or a long note is read with the keys, too.
  KeyEventResult _scrolled(LogicalKeyboardKey key) {
    if (!_long.hasClients) return KeyEventResult.ignored;
    final p = _long.position, page = p.viewportDimension * 0.85;
    final to = switch (key) {
      LogicalKeyboardKey.arrowDown => p.pixels + 80,
      LogicalKeyboardKey.arrowUp => p.pixels - 80,
      LogicalKeyboardKey.pageDown => p.pixels + page,
      LogicalKeyboardKey.pageUp => p.pixels - page,
      LogicalKeyboardKey.home => 0.0,
      LogicalKeyboardKey.end => p.maxScrollExtent,
      _ => null,
    };
    if (to == null) return KeyEventResult.ignored;
    p.jumpTo(to.clamp(0, p.maxScrollExtent));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Scaffold(
      backgroundColor: t.side,
      body: SafeArea(
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _keyed,
          child: ListenableBuilder(
            listenable: _all,
            builder: (context, _) {
              final all = _things, i = all.indexWhere((x) => x.$1.key == _row && x.$2.id == _thing);
              if (i < 0) {
                return Column(
                  children: [
                    Align(alignment: Alignment.topLeft, child: _close()),
                    Expanded(
                      child: SingleChildScrollView(
                        child: Nothing(Icons.layers_clear, L('ไม่อยู่ตรงนี้แล้ว', 'It lies there no more'), L('ถูกเอาลงไปแล้ว', 'It was taken down.')),
                      ),
                    ),
                  ],
                );
              }
              final (r, x) = all[i];
              // (that picture is gone, and the place on it with it)
              if (_about != null && x.sum != _about && !x.versions.any((v) => v.sum == _about)) _about = _spot = null;
              return LayoutBuilder(
                builder: (context, box) => Column(
                  children: [
                    // (while one writes on a phone the keyboard needs the room)
                    if (box.maxHeight > 320) _head(r, x),
                    Expanded(
                      child: Row(
                        children: [
                          if (box.maxWidth >= 560) _side(Icons.chevron_left, L('อันก่อนหน้า', 'The one before'), i > 0 ? () => _go(-1) : null),
                          Expanded(child: _large(r, x)),
                          if (box.maxWidth >= 560) _side(Icons.chevron_right, L('อันถัดไป', 'The next one'), i < all.length - 1 ? () => _go(1) : null),
                        ],
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: T.reading, maxHeight: box.maxHeight * 0.55),
                      child: SingleChildScrollView(
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        child: _foot(r, x, i, all.length, isNarrow: box.maxWidth < 560),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _close() => RoundButton(Icons.close, L('ปิด (esc)', 'Close (esc)'), _leave, size: 36);
  Widget _side(IconData icon, String words, VoidCallback? go) =>
      Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: RoundButton(icon, words, go, size: 40));

  Widget _head(SlateRow r, SlateThing x) {
    final t = T.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Row(
        children: [
          _close(),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Txt(r.waits ? r.ask! : thingName(r, x), Role.name, color: r.waits ? t.needs : null, lines: 1)),
                Txt('${r.waits ? thingName(r, x) : widget.name} · ${agoWords(r.at)}', Role.small, color: t.text2, lines: 1),
              ],
            ),
          ),
          Builder(
            builder: (here) => RoundButton(Icons.more_horiz, L('อย่างอื่น', 'More'), () {
              final box = here.findRenderObject()! as RenderBox;
              widget.does.menu(context, r, box.localToGlobal(box.size.center(Offset.zero)));
            }, size: 36),
          ),
        ],
      ),
    );
  }

  // ── itself ──

  Widget _large(SlateRow r, SlateThing x) => LayoutBuilder(
    builder: (context, box) {
      if (!x.isPicture) {
        return Center(
          child: SingleChildScrollView(
            controller: _long,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: WordBox(x, isLarge: true)),
          ),
        );
      }
      final v = x.versions[_at(x)], isLong = v.aspect < 1 / 2.2, room = box.biggest, side = room.width < 560 ? 24.0 : 0.0;
      // (and a small sign is not blown up)
      final most = max(2.0, 240 / max(1, max(v.w, v.h)));
      final h = isLong ? min(room.width - side, 640.0) / v.aspect : min(min(room.height, (room.width - side) / v.aspect), v.h * most), w = h * v.aspect;
      final picture = _pointed(r, x, CanvasPicture(widget.does.store, v, width: w, height: h, radius: 14, isLong: isLong), Size(w, h));
      // the picture of a long page is as wide as one can read, and is scrolled
      if (isLong) {
        return SingleChildScrollView(
          key: ValueKey(v.sum),
          controller: _long,
          child: Center(child: picture),
        );
      }
      return InteractiveViewer(
        transformationController: _zoom,
        maxScale: 6,
        onInteractionStart: (d) {
          _pull = Offset.zero;
          _fingers = d.pointerCount;
        },
        onInteractionUpdate: (d) {
          _pull += d.focalPointDelta;
          _fingers = max(_fingers, d.pointerCount);
        },
        onInteractionEnd: (_) => _pulled(),
        child: Center(child: picture),
      );
    },
  );

  /// One finger to a side goes on by one, and down it leads back; but not while the picture is held closer.
  void _pulled() {
    if (_fingers > 1 || _zoom.value.getMaxScaleOnAxis() > 1.01) return;
    if (_pull.dx.abs() > 60 && _pull.dx.abs() > 1.5 * _pull.dy.abs()) return _go(_pull.dx < 0 ? 1 : -1);
    if (_pull.dy > 110 && _pull.dy > 1.5 * _pull.dx.abs()) _leave();
  }

  Widget _pointed(SlateRow r, SlateThing x, Widget picture, Size size) {
    final d = max(44.0, 0.2 * size.shortestSide), spot = _spot, mark = spot == null ? null : Offset(size.width * spot[0], size.height * spot[1]);
    return Semantics(
      image: true,
      label: [
        thingName(r, x),
        if (x.versions.length > 1) L('แบบที่ ${_at(x) + 1} จาก ${x.versions.length}', 'Version ${_at(x) + 1} of ${x.versions.length}'),
      ].join(', '),
      child: GestureDetector(
        excludeFromSemantics: true,
        onTapUp: widget.does.of.isEmpty
            ? null
            : (e) {
                double part(double a, double of) => ((a / of).clamp(0, 1) * 1000).round() / 1000;
                setState(() => _spot = [part(e.localPosition.dx, size.width), part(e.localPosition.dy, size.height)]);
                _hold();
                _field.requestFocus();
              },
        child: SizedBox.fromSize(
          size: size,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              picture,
              if (mark != null) ...[
                Positioned(
                  left: mark.dx - d / 2,
                  top: mark.dy - d / 2,
                  child: IgnorePointer(
                    child: Container(
                      key: const ValueKey('ring'),
                      width: d,
                      height: d,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 7),
                      ),
                      foregroundDecoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: T.of(context).accent, width: 4),
                      ),
                    ),
                  ),
                ),
                Positioned(left: mark.dx - d * 0.354 - 12, top: mark.dy - d * 0.354 - 12, child: const CanvasMark()),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── what is said of it, and what can be done ──

  Widget _foot(SlateRow r, SlateThing x, int i, int n, {required bool isNarrow}) {
    final t = T.of(context), who = widget.does.who, said = r.said(x), at = _at(x), isNewest = at == x.versions.length - 1;
    final canTake = r.ask != null && r.mine.took != x.id && isNewest, canSay = widget.does.of.isNotEmpty;
    return Column(
      children: [
        if (x.versions.length > 1)
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (var k = 0; k < x.versions.length; k++)
                PillChip(
                  '${k + 1}',
                  () => setState(() {
                    // (that place was on another picture)
                    if (k != at) _spot = null;
                    _about = x.versions[k].sum;
                  }),
                  isOn: k == at,
                  label: L('แบบที่ ${k + 1} จาก ${x.versions.length}', 'Version ${k + 1} of ${x.versions.length}'),
                ),
            ],
          ),
        if (x.say ?? r.say case final s?) Txt(s, Role.small, align: TextAlign.center),
        // (all of it: at its beginning alone an address tells nothing about where it leads)
        if (x.link case final l?)
          Press(
            onTap: () => copyWords(context, l),
            label: L('คัดลอกที่อยู่เว็บ $l', 'Copy the address $l'),
            radius: 12,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: T.touch),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Sign(Icons.copy, 14),
                    const SizedBox(width: 6),
                    Flexible(child: Txt(l, Role.small)),
                  ],
                ),
              ),
            ),
          ),
        if (said != null) Txt(L('คุณ: ${said.words}', 'You: ${said.words}'), Role.small, color: t.accentText, align: TextAlign.center),
        if (isNarrow && n > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _side(Icons.chevron_left, L('อันก่อนหน้า', 'The one before'), i > 0 ? () => _go(-1) : null),
              Flexible(child: Txt('${i + 1} / $n', Role.small, color: t.text2)),
              _side(Icons.chevron_right, L('อันถัดไป', 'The next one'), i < n - 1 ? () => _go(1) : null),
            ],
          ),
        if (canSay) ...[
          const SizedBox(height: 8),
          ValueListenableBuilder(
            valueListenable: _words,
            builder: (context, words, _) {
              void send() {
                // (asked anew: the last letter may have come after this was drawn)
                if (_words.text.trim().isEmpty) return;
                _tell(r, x);
                _leave();
              }

              return SayField(
                _words,
                focus: _field,
                hint: !x.isPicture
                    ? L('อยากบอกอะไรเรื่องนี้', 'Say something about it')
                    : _spot == null
                    ? L('จิ้มตรงที่หมายถึง แล้วพิมพ์บอก', 'Press the place you mean, then say it')
                    : L('อยากบอกอะไรตรงนี้', 'What about this spot?'),
                onSend: send,
                end: RoundButton(Icons.arrow_upward, L('ส่ง', 'Send'), words.text.trim().isEmpty ? null : send),
              );
            },
          ),
          const SizedBox(height: 4),
          Txt(
            _spot == null
                ? L('$who ได้ยินในแชท', '$who hears it in its chat')
                : L('$who ได้ยินในแชท และเห็นรูปที่คุณวง', '$who hears it in its chat, and sees the picture with your ring'),
            Role.small,
            color: t.text2,
            align: TextAlign.center,
          ),
        ],
        if (canTake) ...[
          const SizedBox(height: 8),
          // (all of what one answers: in the head it may be cut)
          if (r.waits)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Txt(r.ask!, Role.label, align: TextAlign.center),
            ),
          TakeButton(r, x, () {
            _tell(r, x);
            _all.take(r, x);
            _leave();
          }, isMain: true),
        ],
      ],
    );
  }
}
