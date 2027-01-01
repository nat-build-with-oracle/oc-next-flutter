import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../state/canvas.dart';
import '../words.dart';
import 'canvas_parts.dart';
import 'parts.dart';
import 'theme.dart';

// What the person says on a canvas, and that they have seen it.

/// "None of them…", and then why, in a few words or without any.
class NoneOfThem extends StatefulWidget {
  const NoneOfThem(this.row, this.does, {super.key});
  final SlateRow row;
  final CanvasDoes does;
  @override
  State<NoneOfThem> createState() => _NoneOfThemState();
}

class _NoneOfThemState extends State<NoneOfThem> {
  // (what was begun outlives this: it may go out of sight meanwhile)
  late final String _key = '${widget.row.key} none';
  late final TextEditingController _words = TextEditingController(text: _drafts[_key]?.words)..addListener(_keep);
  late bool _isOpen = _drafts.containsKey(_key);
  final _field = FocusNode();
  Map<String, ({String words, List<double>? at, String? sum})> get _drafts => widget.does.all.drafts;

  @override
  void dispose() {
    _words.dispose();
    _field.dispose();
    super.dispose();
  }

  void _keep() {
    if (_isOpen) _drafts[_key] = (words: _words.text, at: null, sum: null);
  }

  void _open(bool on) {
    setState(() {
      _isOpen = on;
      on ? _drafts[_key] = (words: '', at: null, sum: null) : _drafts.remove(_key);
    });
    // (the board has the focus, so the field does not get it by itself; and one that only comes into sight again does not take it)
    if (on) _field.requestFocus();
  }

  void _tell() {
    final why = _words.text.trim();
    _drafts.remove(_key);
    _isOpen = false;
    widget.does.all.none(widget.row, why);
  }

  @override
  Widget build(BuildContext context) => !_isOpen
      ? Pill(L('ไม่เอาสักอัน…', 'None of them…'), () => _open(true))
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SayField(_words, hint: L('ไม่เอาสักอัน เพราะ…', 'None of them, because…'), onSend: _tell, focus: _field, most: 400),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Pill(L('บอก', 'Tell it'), _tell, kind: PillKind.ink),
                Pill(L('ยังไม่ตอบ', 'Not yet'), () {
                  _words.clear();
                  _open(false);
                }),
              ],
            ),
          ],
        );
}

/// A field for a few words; Enter sends them.
class SayField extends StatelessWidget {
  const SayField(this.words, {super.key, required this.hint, required this.onSend, this.focus, this.most = 2000, this.end});
  final TextEditingController words;
  final String hint;
  final VoidCallback onSend;
  final FocusNode? focus;
  final int most;
  final Widget? end;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), style = Role.body.style(t.text);
    OutlineInputBorder edge(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(T.touch / 2),
      borderSide: BorderSide(color: c, width: 1.5),
    );
    return TextField(
      controller: words,
      focusNode: focus,
      minLines: 1,
      maxLines: 3,
      maxLength: most,
      buildCounter: (_, {required currentLength, required isFocused, required maxLength}) => null,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.send,
      // (it keeps the keyboard until whoever has the field lets it go)
      onEditingComplete: () {},
      onSubmitted: (_) => onSend(),
      style: style,
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: t.ink(0.07),
        hintText: hint,
        hintStyle: style.copyWith(color: t.text2),
        hintMaxLines: 1,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        suffixIcon: end,
        suffixIconConstraints: const BoxConstraints(minWidth: T.touch, minHeight: T.touch),
        enabledBorder: edge(t.ink(0.14)),
        focusedBorder: edge(t.accentText),
      ),
    );
  }
}

/// Says once that a new row was on the screen for a second. [look] tells when it may have moved; and where nothing is new, nothing is asked.
class Seen extends StatefulWidget {
  const Seen({super.key, required this.row, required this.all, required this.look, required this.child});
  final SlateRow row;
  final Canvases all;
  final Listenable look;
  final Widget child;
  @override
  State<Seen> createState() => _SeenState();
}

class _SeenState extends State<Seen> with WidgetsBindingObserver {
  Timer? _clock;
  bool _isShown = true, _listens = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _isShown = TickerMode.valuesOf(context).enabled;
    _begin();
  }

  @override
  void didUpdateWidget(Seen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_listens && oldWidget.look != widget.look) _listen(false, of: oldWidget.look);
    if (oldWidget.row.changed != widget.row.changed) _end();
    _begin();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _look();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _listen(false);
    _clock?.cancel();
    super.dispose();
  }

  void _listen(bool on, {Listenable? of}) {
    if (on == _listens) return;
    _listens = on;
    on ? (of ?? widget.look).addListener(_look) : (of ?? widget.look).removeListener(_look);
  }

  void _begin() {
    _listen(widget.row.isNew);
    if (widget.row.isNew) WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  void _end() {
    _clock?.cancel();
    _clock = null;
  }

  void _look() {
    if (!mounted || !widget.row.isNew) return _end();
    final state = WidgetsBinding.instance.lifecycleState;
    if (!_isShown || state != null && state != AppLifecycleState.resumed || !_isIn()) return _end();
    _clock ??= Timer(const Duration(seconds: 1), () {
      _clock = null;
      if (mounted) widget.all.seen(widget.row);
    });
  }

  /// two fifths of it, or of the window
  bool _isIn() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return false;
    final window = Offset.zero & MediaQuery.sizeOf(context),
        r = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size),
        seen = r.intersect(window);
    return !seen.isEmpty && seen.width * seen.height >= 0.4 * min(r.width * r.height, window.width * window.height);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
