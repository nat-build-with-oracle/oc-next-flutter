import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/model.dart';
import '../words.dart';
import 'theme.dart';

/// Who it is, and the one thing about it that counts: it waits (a dot), it works (a ring), it sleeps (paler). Free is no news: no mark.
class Face extends StatelessWidget {
  const Face(this.look, {super.key, this.size = 44, this.state, this.isSilent = false, this.ground});
  final SoulLook look;
  final double size;

  /// null: only who it is, without a mark
  final ChatState? state;

  /// Its computer does not answer: everything as it was, paler, and the ring stands still.
  final bool isSilent;

  /// what lies behind it: it shows between the face and its dot. T.side when nothing is said
  final Color? ground;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), isLarge = size > 40, out = isLarge ? -5.0 : -4.0;
    return Semantics(
      label: [look.name, if (state case final s?) stateWords(s), if (isSilent) L('เครื่องไม่ตอบ', 'its computer does not answer')].join(', '),
      image: true,
      child: ExcludeSemantics(
        child: Opacity(
          opacity: isSilent ? 0.5 : 1,
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Opacity(
                    opacity: state == ChatState.asleep && !isSilent ? 0.5 : 1,
                    child: ClipOval(child: _picture(context)),
                  ),
                ),
                if (state == ChatState.working)
                  Positioned(
                    left: out,
                    top: out,
                    right: out,
                    bottom: out,
                    child: SpinArc(color: t.tint(look.color).name, width: isLarge ? 2.5 : 2, isStill: isSilent),
                  ),
                if (state == ChatState.needsYou)
                  Positioned(
                    right: -3,
                    bottom: -3,
                    child: Container(
                      key: const ValueKey('waits'),
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: t.needsDot,
                        shape: BoxShape.circle,
                        border: Border.all(color: ground ?? t.side, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _picture(BuildContext context) {
    final bytes = look.picture;
    if (bytes == null) return _letters();
    // no larger in memory than it is shown; twice that, as one that is not square is cut to its middle
    final side = (size * MediaQuery.devicePixelRatioOf(context) * 2).ceil();
    return Image(
      image: ResizeImage(MemoryImage(bytes), width: side, height: side, policy: ResizeImagePolicy.fit),
      fit: BoxFit.cover,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => _letters(),
    );
  }

  Widget _letters() {
    final emoji = look.emoji ?? '', isEmoji = emoji.isNotEmpty, words = isEmoji ? emoji : look.letters;
    final ground = Color(look.color | 0xFF000000);
    final ink = contrast(ground, Colors.white) >= contrast(ground, Colors.black) ? Colors.white : Colors.black;
    return ColoredBox(
      color: ground,
      child: Center(
        child: Text(
          words,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          // they belong to the picture, which does not grow with the words
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize:
                size *
                (isEmoji
                    ? 0.52
                    : words.characters.length > 1
                    ? 0.38
                    : 0.44),
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
            height: 1.2,
            color: ink,
          ),
        ),
      ),
    );
  }
}

/// "waiting for you", "working": how a chat is, in words
String stateWords(ChatState s) => switch (s) {
  ChatState.needsYou => L('รอคุณตอบ', 'waiting for you'),
  ChatState.failed => L('ทำไม่สำเร็จ', 'it failed'),
  ChatState.working => L('กำลังทำ', 'working'),
  ChatState.awake => L('พร้อม', 'ready'),
  ChatState.asleep => L('หลับ', 'asleep'),
};

/// A part of a ring, turning: the one thing in the app that moves without an end. It is painted once, and after that only turned. It
/// stands still with less motion, in a part of the app nobody sees (TickerMode), while another app is in front, and when nobody has
/// touched anything for a while.
class SpinArc extends StatefulWidget {
  const SpinArc({super.key, required this.color, this.width = 2, this.isStill = false});
  final Color color;
  final double width;
  final bool isStill;
  @override
  State<SpinArc> createState() => _SpinArcState();
}

class _SpinArcState extends State<SpinArc> {
  bool _turns = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void didUpdateWidget(SpinArc old) {
    super.didUpdateWidget(old);
    _look();
  }

  void _look() {
    final turns = !widget.isStill && !MediaQuery.disableAnimationsOf(context) && TickerMode.valuesOf(context).enabled;
    if (turns == _turns) return;
    _turns = turns;
    turns ? _Turn.one.addListener(_draw) : _Turn.one.removeListener(_draw);
  }

  void _draw() => setState(() {});

  @override
  void dispose() {
    if (_turns) _Turn.one.removeListener(_draw);
    super.dispose();
  }

  @override
  // the outer boundary keeps the row from being painted with it, the inner one keeps the finished ring
  Widget build(BuildContext context) => RepaintBoundary(
    child: Transform.rotate(
      angle: _Turn.one.part * 2 * pi,
      child: RepaintBoundary(
        child: CustomPaint(painter: _Arc(widget.color, widget.width), size: Size.infinite),
      ),
    ),
  );
}

class _Arc extends CustomPainter {
  const _Arc(this.color, this.width);
  final Color color;
  final double width;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    canvas.drawArc((Offset.zero & size).deflate(width / 2), -pi / 2, 2 * pi * 0.7, false, pen);
  }

  @override
  bool shouldRepaint(_Arc old) => old.color != color || old.width != width;
}

/// One clock for all rings, which runs only while one of them turns. It asks for 30 pictures a second: a Ticker would take all 120 that
/// an iPad Pro can show, and for each of them the whole screen is put together again. Where no graphics chip helps, that is more than half
/// of a processor: so it rests after half a minute without a hand on the screen, the mouse or the keys, and goes on with the next touch.
class _Turn extends ChangeNotifier with WidgetsBindingObserver {
  _Turn._();
  static final one = _Turn._();
  static const _steps = 48; // 1.6 seconds for one round
  static const _most = 30 * _steps * 10 ~/ 16; // half a minute
  Timer? _clock;
  int _at = 0, _left = _most;
  double get part => _at / _steps;

  @override
  void addListener(VoidCallback listener) {
    if (!hasListeners) {
      WidgetsBinding.instance.addObserver(this);
      GestureBinding.instance.pointerRouter.addGlobalRoute(_touched);
      HardwareKeyboard.instance.addHandler(_pressed);
      _run(WidgetsBinding.instance.lifecycleState);
    }
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (hasListeners) return;
    WidgetsBinding.instance.removeObserver(this);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_touched);
    HardwareKeyboard.instance.removeHandler(_pressed);
    _stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _run(state);

  void _touched(PointerEvent _) => _run(WidgetsBinding.instance.lifecycleState);

  bool _pressed(KeyEvent _) {
    _run(WidgetsBinding.instance.lifecycleState);
    return false; // (the key still goes to whom it is for)
  }

  void _run(AppLifecycleState? state) {
    // (null: the system has not said anything yet)
    if (state != null && state != AppLifecycleState.resumed) return _stop();
    _left = _most;
    _clock ??= Timer.periodic(const Duration(microseconds: 1600000 ~/ _steps), (_) {
      if (_left-- <= 0) return _stop();
      _at = (_at + 1) % _steps;
      notifyListeners();
    });
  }

  void _stop() {
    _clock?.cancel();
    _clock = null;
  }
}
