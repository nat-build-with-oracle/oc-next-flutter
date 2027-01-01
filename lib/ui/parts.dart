import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../words.dart';
import 'face.dart';
import 'theme.dart';

/// A surface one can press: a row, a card's head, a face, and what every button here is made of. A mouse over it and a finger on it make
/// it a little darker; the keyboard reaches it with Tab, puts a ring around it, and presses it with Enter or Space.
class Press extends StatefulWidget {
  const Press({
    super.key,
    required this.onTap,
    required this.child,
    this.onMenu,
    this.label,
    this.isOn,
    this.radius = T.corner,
    this.ground,
    this.isButton = true,
    this.focus,
  });

  /// null: it is off
  final VoidCallback? onTap;

  /// a long press, or the other button of the mouse; where on the screen
  final void Function(Offset at)? onMenu;

  /// What is read out instead of the words in it.
  final String? label;

  /// of a few choices: whether it is this one. It is read out; how it looks is the child's or the [ground]'s matter
  final bool? isOn;
  final double radius;
  final Color? ground;
  final bool isButton;
  final FocusNode? focus;
  final Widget child;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> {
  bool _isOver = false, _isDown = false, _hasFocus = false;

  void _menuHere() {
    final box = context.findRenderObject()! as RenderBox;
    widget.onMenu!(box.localToGlobal(box.size.center(Offset.zero)));
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), tap = widget.onTap, menu = widget.onMenu, isLive = tap != null || menu != null, shape = BorderRadius.circular(widget.radius);
    return Semantics(
      container: true,
      button: widget.isButton,
      enabled: isLive,
      selected: widget.isOn,
      label: widget.label,
      onTap: tap,
      onLongPress: menu == null ? null : _menuHere,
      excludeSemantics: widget.label != null,
      child: FocusableActionDetector(
        enabled: isLive,
        focusNode: widget.focus,
        mouseCursor: isLive ? SystemMouseCursors.click : MouseCursor.defer,
        onShowHoverHighlight: (on) => setState(() => _isOver = on),
        onShowFocusHighlight: (on) => setState(() => _hasFocus = on),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => tap?.call()),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(onInvoke: (_) => tap?.call()),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: tap,
          onTapDown: tap == null ? null : (_) => setState(() => _isDown = true),
          onTapUp: tap == null ? null : (_) => setState(() => _isDown = false),
          onTapCancel: tap == null ? null : () => setState(() => _isDown = false),
          onLongPressStart: menu == null ? null : (d) => menu(d.globalPosition),
          onSecondaryTapUp: menu == null ? null : (d) => menu(d.globalPosition),
          child: DecoratedBox(
            decoration: BoxDecoration(color: widget.ground, borderRadius: shape),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: isLive && _isDown
                    ? t.ink(0.1)
                    : isLive && _isOver
                    ? t.ink(0.05)
                    : null,
                borderRadius: shape,
              ),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: isLive && _hasFocus ? Border.all(color: t.accentText, width: 2) : null,
                  borderRadius: shape,
                ),
                child: widget.child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// tint: the one filled button, in the oracle's colour. ink: the one filled button where there is no oracle. plain: only words.
enum PillKind { tint, ink, quiet, danger, plain }

/// What one presses is a capsule. One of them in a card is filled; the others are ink on paper. One that is off ([onTap] is null) loses
/// its colour, never its words: they say what it is for.
class Pill extends StatelessWidget {
  const Pill(this.words, this.onTap, {super.key, this.kind = PillKind.quiet, this.color, this.icon, this.isWide = false, this.isBusy = false});
  final String words;
  final VoidCallback? onTap;
  final PillKind kind;

  /// SoulLook.color, for PillKind.tint
  final int? color;
  final IconData? icon;

  /// as wide as it may get
  final bool isWide;

  /// It is at it: it stays filled, with the ring in it, and another tap does nothing.
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), isOn = onTap != null || isBusy, tint = color == null ? null : t.tint(color!);
    final (ground, full, off) = switch (kind) {
      PillKind.tint => (tint?.fill ?? t.text, tint?.onFill ?? t.onInk, t.ink(0.06)),
      PillKind.ink => (t.text, t.onInk, t.inkOff),
      PillKind.quiet => (t.ink(0.07), t.text, t.ink(0.06)),
      PillKind.danger => (t.ink(0.07), t.danger, t.ink(0.06)),
      PillKind.plain => (Colors.transparent, t.text, Colors.transparent),
    };
    final ink = isOn ? full : t.text2;
    return Press(
      onTap: isBusy ? null : onTap,
      radius: T.touch / 2,
      ground: isOn ? ground : off,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: T.touch, minWidth: isWide ? double.infinity : T.touch),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isBusy) ...[SizedBox.square(dimension: 18, child: SpinArc(color: ink)), const SizedBox(width: 8)],
              if (icon != null && !isBusy) ...[Sign(icon!, 18, color: ink), const SizedBox(width: 8)],
              Flexible(
                child: Txt(words, Role.button, color: ink, align: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A round button with a sign on it. [words] are read out, and shown when a mouse rests on it. [size] is the circle one sees: a finger
/// always gets 44.
class RoundButton extends StatelessWidget {
  const RoundButton(this.icon, this.words, this.onTap, {super.key, this.size = 32, this.ground, this.ink, this.isOn});
  final IconData icon;
  final String words;
  final VoidCallback? onTap;
  final double size;

  /// the circle, a thin grey when nothing is said; and the sign on it
  final Color? ground, ink;

  /// for one that switches something on and off
  final bool? isOn;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), room = size < T.touch ? T.touch : size;
    return Tooltip(
      message: words,
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 600),
      child: Press(
        onTap: onTap,
        label: words,
        isOn: isOn,
        radius: room / 2,
        child: SizedBox.square(
          dimension: room,
          child: Center(
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(color: ground ?? t.ink(0.07), shape: BoxShape.circle),
              child: Icon(icon, size: size * 0.56, color: onTap == null ? t.ink(0.35) : ink ?? t.text),
            ),
          ),
        ),
      ),
    );
  }
}

/// One of a few choices in a row, such as the computers over the list. [hasDot]: somebody waits there.
class PillChip extends StatelessWidget {
  const PillChip(this.words, this.onTap, {super.key, this.isOn = false, this.icon, this.hasDot = false, this.isPale = false, this.label});
  final String words;
  final VoidCallback? onTap;
  final bool isOn, hasDot, isPale;
  final IconData? icon;

  /// what is read out, where that should be more than [words]
  final String? label;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), ink = isOn ? t.onInk : (isPale ? t.text2 : t.text);
    return Press(
      onTap: onTap,
      isOn: isOn,
      radius: T.touch / 2,
      label: [label ?? words, if (hasDot) L('มีคนรอคุณตอบ', 'somebody waits for you')].join(', '),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: T.touch, minWidth: T.touch),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 34),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(color: isOn ? t.text : t.ink(0.07), borderRadius: BorderRadius.circular(22)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[Sign(icon!, 14, color: ink), const SizedBox(width: 6)],
                Flexible(child: Txt(words, Role.label.weigh(isOn ? FontWeight.w600 : FontWeight.w500), color: ink, lines: 1)),
                if (hasDot) ...[const SizedBox(width: 6), Dot(t.needsDot, size: 7)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A row that runs off the edge. A mouse can drag it, and its wheel moves it sideways: nothing else would get there on a desktop.
class SideScroll extends StatefulWidget {
  const SideScroll({super.key, required this.padding, required this.child});
  final EdgeInsets padding;
  final Widget child;
  @override
  State<SideScroll> createState() => _SideScrollState();
}

class _SideScrollState extends State<SideScroll> {
  final _at = ScrollController();

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  void _wheel(PointerSignalEvent e) {
    if (e is! PointerScrollEvent || e.scrollDelta.dx != 0 || !_at.hasClients) return;
    final p = _at.position, by = e.scrollDelta.dy;
    // (at its end the wheel is for what lies around it)
    if ((p.pixels + by).clamp(p.minScrollExtent, p.maxScrollExtent) == p.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) => p.pointerScroll(by));
  }

  @override
  Widget build(BuildContext context) {
    final usual = ScrollConfiguration.of(context);
    return Listener(
      onPointerSignal: _wheel,
      child: ScrollConfiguration(
        behavior: usual.copyWith(dragDevices: {...usual.dragDevices, PointerDeviceKind.mouse}),
        child: SingleChildScrollView(controller: _at, scrollDirection: Axis.horizontal, padding: widget.padding, child: widget.child),
      ),
    );
  }
}

/// A small round mark. T.accent in 10: not read yet
class Dot extends StatelessWidget {
  const Dot(this.color, {super.key, this.size = 10, this.label});
  final Color color;
  final double size;
  final String? label;
  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  );
}

/// A sign beside words: it grows with them, up to half its size again.
class Sign extends StatelessWidget {
  const Sign(this.icon, this.size, {super.key, this.color, this.label});
  final IconData icon;
  final double size;
  final Color? color;
  final String? label;
  @override
  Widget build(BuildContext context) =>
      Icon(icon, size: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5).scale(size), color: color ?? T.of(context).text2, semanticLabel: label);
}

/// The name over a part of a list, and at most one thing to press beside it.
class SectionHead extends StatelessWidget {
  const SectionHead(this.title, {super.key, this.color, this.side});
  final String title;

  /// T.needs over those that wait, else T.text2
  final Color? color;
  final Widget? side;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(22, 4, 22, 0),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: T.touch),
      child: Row(
        children: [
          Expanded(
            child: Semantics(header: true, child: Txt(title, Role.label.weigh(FontWeight.w600), color: color ?? T.of(context).text2, lines: 1)),
          ),
          if (side != null) ...[const SizedBox(width: 8), side!],
        ],
      ),
    ),
  );
}

/// Nothing here: a sign, one line, why, and at most one thing to do.
class Nothing extends StatelessWidget {
  const Nothing(this.icon, this.title, this.why, {super.key, this.button});
  final IconData icon;
  final String title, why;
  final Widget? button;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: t.ink(0.06), shape: BoxShape.circle),
                child: Icon(icon, size: 30, color: t.text2),
              ),
              Semantics(header: true, child: Txt(title, Role.heading, align: TextAlign.center)),
              const SizedBox(height: 6),
              Txt(why, Role.body, color: t.text2, align: TextAlign.center),
              if (button != null) ...[const SizedBox(height: 20), button!],
            ],
          ),
        ),
      ),
    );
  }
}

/// A card on the paper. [ring]: its edge, such as a thin T.needs around a question
class PaperCard extends StatelessWidget {
  const PaperCard({super.key, required this.child, this.padding = const EdgeInsets.all(T.edge), this.radius = T.corner, this.ring});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? ring;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), shape = BorderRadius.circular(radius);
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: shape,
        border: Border.all(color: ring ?? t.ink(0.09), width: 0.5),
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: ColoredBox(
          color: t.sheet,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Rows that are on their way. They come late, so that a quick answer never blinks, and nothing in them moves.
class SkeletonRows extends StatefulWidget {
  const SkeletonRows({super.key, this.count = 6});
  final int count;
  @override
  State<SkeletonRows> createState() => _SkeletonRowsState();
}

class _SkeletonRowsState extends State<SkeletonRows> {
  bool _isLate = false;
  late final Timer _wait = Timer(const Duration(milliseconds: 300), () => setState(() => _isLate = true));

  @override
  void initState() {
    super.initState();
    _wait;
  }

  @override
  void dispose() {
    _wait.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    Widget bar(double width, double height, double ink) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: t.ink(ink), borderRadius: BorderRadius.circular(height / 2)),
    );
    const names = [120.0, 90.0, 140.0, 100.0, 130.0, 80.0], lines = [200.0, 170.0, 210.0, 150.0, 190.0, 200.0];
    return Semantics(
      container: true,
      label: L('กำลังดูทุกเครื่อง', 'Looking at every computer'),
      child: Opacity(
        opacity: _isLate ? 1 : 0,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widget.count; i++)
              Container(
                height: 68,
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Row(
                  children: [
                    bar(44, 44, 0.07),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [bar(names[i % 6], 13, 0.08), const SizedBox(height: 10), bar(lines[i % 6], 11, 0.05)],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
