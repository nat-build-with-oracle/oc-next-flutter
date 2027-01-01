import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../words.dart';
import 'canvas_pictures.dart';
import 'parts.dart';
import 'theme.dart';

/// Where one looks: a point of the board lies on the screen at [pan] + point * [zoom]. Nobody gets lost: the board never leaves the window.
class BoardView extends ChangeNotifier {
  double zoom = 1;
  Offset pan = Offset.zero;
  Size seen = Size.zero, all = Size.zero;
  static const near = 5.0;

  /// as small as it has to be for all of it, and never larger than it was laid out
  double get whole => all.isEmpty ? 1 : min(1, min(seen.width / all.width, seen.height / all.height));
  double get far => min(0.2, whole);
  bool get isAway => (zoom - 1).abs() > 0.005;

  /// what of the board is in the window, in its own measure
  Rect get sight => (-pan / zoom) & (seen / zoom);

  Offset keep(double z, Offset p) {
    final w = all.width * z, h = all.height * z;
    return Offset(w <= seen.width + 0.5 ? (seen.width - w) / 2 : p.dx.clamp(seen.width - w, 0), h <= seen.height ? 0 : p.dy.clamp(seen.height - h, 0));
  }

  void set(double z, Offset p) {
    zoom = z.clamp(far, near);
    pan = keep(zoom, p);
    notifyListeners();
  }

  /// larger or smaller around [at], which stays where it is
  void zoomAt(double z, Offset at) {
    final to = z.clamp(far, near);
    set(to, at - (at - pan) / zoom * to);
  }
}

/// One line of the board: [guess] is how high it will be, until it was built and has said so itself.
typedef BoardLine = ({String id, double guess});

/// A large sheet under the fingers: it goes along with them in every direction, and near and far with two of them, the wheel or keys. Only what is in sight is built.
class CanvasBoard extends StatefulWidget {
  const CanvasBoard({super.key, required this.lines, required this.width, required this.pad, required this.gap, required this.build, required this.dots});
  final List<BoardLine> lines;

  /// of every line; and how much lies round them, and between two
  final double width, pad, gap;
  final Widget Function(int line, BoardView view) build;
  final Color dots;
  @override
  State<CanvasBoard> createState() => CanvasBoardState();
}

class CanvasBoardState extends State<CanvasBoard> with SingleTickerProviderStateMixin {
  final view = BoardView();
  final _focus = FocusNode(debugLabel: 'canvas'), _flow = GlobalKey();
  late final AnimationController _motion;
  void Function(double)? _drive;
  final _highs = <String, double>{}, _new = <String, double>{};
  List<double> _tops = const [];
  (int, int) _shown = (0, 0);
  double _sharp = 1, _from = 1;
  Offset _tap = Offset.zero;

  /// all of it is to be seen, also when it turns out to be higher than it was thought
  bool _isWhole = false;

  @override
  void initState() {
    super.initState();
    _motion = AnimationController.unbounded(vsync: this)..addListener(() => _drive?.call(_motion.value));
    view.addListener(_moved);
    FocusManager.instance.addListener(_follow);
  }

  @override
  void didUpdateWidget(CanvasBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.width != widget.width) _highs.clear();
    final there = {for (final l in widget.lines) l.id};
    _highs.removeWhere((id, _) => !there.contains(id));
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_follow);
    _motion.dispose();
    view.dispose();
    _focus.dispose();
    super.dispose();
  }

  double _high(BoardLine l) => _highs[l.id] ?? l.guess;

  void _place(Size seen) {
    var y = widget.pad;
    _tops = [
      for (final l in widget.lines)
        () {
          final top = y;
          y += _high(l) + widget.gap;
          return top;
        }(),
    ];
    view.all = Size(widget.width + 2 * widget.pad, y - widget.gap + 88);
    // (the keyboard has come up: what one writes in may lie behind it)
    if (view.seen != seen && _isWriting) WidgetsBinding.instance.addPostFrameCallback((_) => _follow());
    view.seen = seen;
    if (_isWhole) view.zoom = view.whole;
    view.zoom = view.zoom.clamp(view.far, BoardView.near);
    view.pan = view.keep(view.zoom, view.pan);
    _shown = _inSight();
  }

  /// A line has told how high it is. What lies above the window must not push away what one reads.
  void _tells(String id, double high) {
    if (_highs[id] == high) return;
    if (_new.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _takeHighs());
    _new[id] = high;
  }

  void _takeHighs() {
    if (!mounted) return;
    var by = 0.0;
    for (final (i, l) in widget.lines.indexed) {
      final now = _new[l.id];
      if (now == null) continue;
      if (_tops[i] + _high(l) < view.sight.top) by += now - _high(l);
      _highs[l.id] = now;
    }
    _new.clear();
    setState(() => view.pan -= Offset(0, by * view.zoom));
  }

  (int, int) _inSight() {
    final s = view.sight.inflate(240 / view.zoom);
    var from = 0, to = widget.lines.length;
    while (from < to && _tops[from] + _high(widget.lines[from]) < s.top) {
      from++;
    }
    while (to > from && _tops[to - 1] > s.bottom) {
      to--;
    }
    return (from, to);
  }

  void _moved() {
    // (in steps of two: a picture is not read anew with every movement of two fingers)
    final sharp = pow(2, (log(view.zoom) / ln2 - 0.1).ceil()).toDouble(), shown = _inSight();
    if (shown != _shown || sharp != _sharp) {
      setState(() {
        _shown = shown;
        _sharp = sharp;
      });
    }
  }

  // ── moving ──

  void _stop() {
    _isWhole = false;
    _drive = null;
    _motion.stop();
  }

  void _fly(double z, Offset to) {
    _stop();
    final z0 = view.zoom, p0 = view.pan, goal = z.clamp(view.far, BoardView.near), p1 = view.keep(goal, to);
    if (MediaQuery.disableAnimationsOf(context)) return view.set(goal, p1);
    _drive = (x) => view.set(z0 + (goal - z0) * x, Offset.lerp(p0, p1, x)!);
    _motion.value = 0;
    _motion.animateTo(1, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
  }

  /// as wide as the window, and as deep as one was
  void goHome() {
    final middle = view.sight.center.dy;
    _fly(1, Offset(0, view.seen.height / 2 - middle));
  }

  void seeAll() {
    _fly(view.whole, Offset.zero);
    _isWhole = true;
  }

  void _step(double by) {
    final z = view.zoom * by, at = view.seen.center(Offset.zero), to = (view.zoom < 1) != (z < 1) && view.zoom != 1 ? 1.0 : z.clamp(view.far, BoardView.near);
    _fly(to, at - (at - view.pan) / view.zoom * to);
  }

  void _update(ScaleUpdateDetails d) {
    final was = d.localFocalPoint - d.focalPointDelta, z = (_from * d.scale).clamp(view.far, BoardView.near);
    view.set(z, d.localFocalPoint - (was - view.pan) / view.zoom * z);
  }

  void _end(ScaleEndDetails d) {
    if (view.zoom != 1 && (view.zoom - 1).abs() < 0.14) return goHome();
    final v = d.velocity.pixelsPerSecond, speed = v.distance;
    if (speed < 80) return;
    final from = view.pan, to = v / speed;
    _drive = (x) => view.set(view.zoom, from + to * x);
    _motion.animateWith(FrictionSimulation(0.135, 0, min(speed, 8000), tolerance: const Tolerance(velocity: 20, distance: 0.5)));
  }

  void _signal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent && e is! PointerScaleEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (e) {
      _stop();
      final keys = HardwareKeyboard.instance;
      if (e is PointerScaleEvent) return view.zoomAt(view.zoom * e.scale, e.localPosition);
      final by = (e as PointerScrollEvent).scrollDelta;
      if (keys.isControlPressed || keys.isMetaPressed) return view.zoomAt(view.zoom * exp(-by.dy / 400), e.localPosition);
      view.set(view.zoom, view.pan - (keys.isShiftPressed && by.dx == 0 ? Offset(by.dy, 0) : by));
    });
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    // (somebody writes)
    if (e is KeyUpEvent || _isWriting) return KeyEventResult.ignored;
    final page = view.seen.height * 0.85;
    void by(double x, double y) {
      _stop();
      view.set(view.zoom, view.pan - Offset(x, y));
    }

    switch (e.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        by(0, 80);
      case LogicalKeyboardKey.arrowUp:
        by(0, -80);
      case LogicalKeyboardKey.arrowRight:
        by(80, 0);
      case LogicalKeyboardKey.arrowLeft:
        by(-80, 0);
      case LogicalKeyboardKey.pageDown:
        by(0, page);
      case LogicalKeyboardKey.pageUp:
        by(0, -page);
      case LogicalKeyboardKey.home:
        by(0, -1e9);
      case LogicalKeyboardKey.end:
        by(0, 1e9);
      case LogicalKeyboardKey.equal || LogicalKeyboardKey.add || LogicalKeyboardKey.numpadAdd:
        _step(1.5);
      case LogicalKeyboardKey.minus || LogicalKeyboardKey.numpadSubtract:
        _step(1 / 1.5);
      case LogicalKeyboardKey.digit0 || LogicalKeyboardKey.numpad0:
        goHome();
      case LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1:
        seeAll();
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  bool get _isWriting => _focus.hasFocus && FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>() != null;

  /// What the Tab key has reached comes into the window, and so does the field one writes in.
  void _follow() {
    final on = FocusManager.instance.primaryFocus;
    if (!mounted || on == null || on == _focus || !_focus.hasFocus) return;
    final writes = _isWriting;
    if (!writes && FocusManager.instance.highlightMode != FocusHighlightMode.traditional) return;
    final it = on.context?.findRenderObject(), here = _flow.currentContext?.findRenderObject();
    if (it is! RenderBox || here is! RenderBox || !it.hasSize || !it.attached) return;
    // (under a field there are its buttons, too)
    final near = MatrixUtils.transformRect(it.getTransformTo(here), Offset.zero & it.size).inflate(12), s = view.seen;
    final r = Rect.fromLTRB(near.left, near.top, near.right, near.bottom + (writes ? T.touch * view.zoom : 0));
    final y = r.top < 0 ? -r.top : (r.bottom > s.height ? max(s.height - r.bottom, -r.top) : 0.0), x = r.left < 0 ? -r.left : min(0.0, s.width - r.right);
    if (x != 0 || y != 0) view.set(view.zoom, view.pan + Offset(x, y));
  }

  // ── how it is drawn ──

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _place(box.biggest);
      final (from, to) = _shown;
      return Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _key,
        child: Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerSignal: _signal,
                // (a finger on it holds it)
                onPointerDown: (_) => _stop(),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onScaleStart: (_) {
                    _stop();
                    _from = view.zoom;
                  },
                  onScaleUpdate: _update,
                  onScaleEnd: _end,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: _focus.requestFocus,
                        onDoubleTapDown: (d) => _tap = d.localPosition,
                        onDoubleTap: () => view.isAway ? goHome() : _fly(2, _tap - (_tap - view.pan) * 2),
                        child: RepaintBoundary(child: CustomPaint(painter: _Dots(view, widget.dots))),
                      ),
                      CanvasZoom(
                        zoom: _sharp,
                        child: Flow(
                          key: _flow,
                          delegate: _Lay(view, [for (var i = from; i < to; i++) _tops[i]], widget.width, widget.pad),
                          children: [for (var i = from; i < to; i++) _line(i)],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            PositionedDirectional(end: 12, bottom: 12 + MediaQuery.paddingOf(context).bottom, child: _buttons(box.maxWidth)),
          ],
        ),
      );
    },
  );

  Widget _line(int i) {
    final id = widget.lines[i].id;
    return _Tells(key: ValueKey(id), tells: (high) => _tells(id, high), child: widget.build(i, view));
  }

  Widget _buttons(double width) {
    final t = T.of(context), hasMouse = const {TargetPlatform.macOS, TargetPlatform.windows, TargetPlatform.linux}.contains(defaultTargetPlatform);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.sheet,
        borderRadius: BorderRadius.circular(T.touch / 2),
        border: Border.all(color: t.ink(0.16)),
      ),
      child: ListenableBuilder(
        listenable: view,
        builder: (context, _) {
          final percent = (view.zoom * 100).round();
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasMouse && width >= 480) RoundButton(Icons.remove, L('เล็กลง (−)', 'Smaller (−)'), () => _step(1 / 1.5), ground: Colors.transparent),
              if (view.isAway)
                Press(
                  onTap: goHome,
                  radius: T.touch / 2,
                  label: L('ขนาด $percent เปอร์เซ็นต์ กลับไปพอดีความกว้าง', '$percent percent. Back to the width'),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: T.touch, minWidth: T.touch),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Center(widthFactor: 1, child: Txt('$percent %', Role.label.weigh(FontWeight.w600))),
                    ),
                  ),
                ),
              if (hasMouse && width >= 480) RoundButton(Icons.add, L('ใหญ่ขึ้น (+)', 'Larger (+)'), () => _step(1.5), ground: Colors.transparent),
              RoundButton(Icons.zoom_out_map, L('ดูทั้งหมด (1)', 'See all of it (1)'), seeAll, ground: Colors.transparent),
            ],
          );
        },
      ),
    );
  }
}

/// Moving it builds nothing and measures nothing: the lines are only painted elsewhere.
class _Lay extends FlowDelegate {
  _Lay(this.view, this.tops, this.width, this.pad) : super(repaint: view);
  final BoardView view;
  final List<double> tops;
  final double width, pad;
  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints constraints) => BoxConstraints.tightFor(width: width);
  @override
  void paintChildren(FlowPaintingContext context) {
    final z = view.zoom;
    for (var i = 0; i < context.childCount; i++) {
      context.paintChild(i, transform: Matrix4.translationValues(view.pan.dx + pad * z, view.pan.dy + tops[i] * z, 0)..scaleByDouble(z, z, 1, 1));
    }
  }

  @override
  bool shouldRelayout(_Lay old) => old.width != width;
  @override
  bool shouldRepaint(_Lay old) => true;
}

/// the ground: dots, that say how far and how fast it goes
class _Dots extends CustomPainter {
  _Dots(this.view, this.color) : super(repaint: view);
  final BoardView view;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    var step = 20 * view.zoom;
    while (step < 12) {
      step *= 2;
    }
    canvas.drawPoints(
      PointMode.points,
      [
        for (var x = view.pan.dx % step; x < size.width; x += step)
          for (var y = view.pan.dy % step; y < size.height; y += step) Offset(x, y),
      ],
      Paint()
        ..color = color
        ..strokeWidth = 2.3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_Dots old) => old.color != color || old.view != view;
}

class _Tells extends SingleChildRenderObjectWidget {
  const _Tells({super.key, required this.tells, super.child});
  final void Function(double high) tells;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderTells(tells);
  @override
  void updateRenderObject(BuildContext context, _RenderTells it) => it.tells = tells;
}

class _RenderTells extends RenderProxyBox {
  _RenderTells(this.tells);
  void Function(double high) tells;
  @override
  void performLayout() {
    super.performLayout();
    tells(size.height);
  }
}
