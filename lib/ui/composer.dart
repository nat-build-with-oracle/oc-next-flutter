import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/model.dart';
import '../state/store.dart';
import '../words.dart';
import 'arrows.dart';
import 'bubble.dart' show kindOf, sizeWords;
import 'face.dart';
import 'keys.dart';
import 'parts.dart';
import 'picking.dart';
import 'theme.dart';

// The text field under a chat: ios/One/Composer.swift and ios/Maus/ComposerParts.swift in oc-next.

/// Everything that belongs to the next message lies in one shape: trouble, the files, the words.
class Composer extends StatefulWidget {
  const Composer({super.key, required this.talk, required this.row, required this.room, this.trouble, this.onPick, this.onSent});
  final Conversation talk;

  /// null: the chat is not there any more
  final ChatRow? row;

  /// how tall the chat and this are together: what the keyboard has left
  final double room;

  /// why there is no line to the Mac
  final String? trouble;

  /// lets the person pick a picture or a file. Without it there is no + button
  final Future<void> Function(Conversation)? onPick;
  final VoidCallback? onSent;
  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  late final TextEditingController _words = TextEditingController(text: widget.talk.draft)..addListener(_typed);
  late final FocusNode _focus = FocusNode(onKeyEvent: _key);
  final GlobalKey _plus = GlobalKey();
  bool _isPicking = false, _hasWords = false;

  /// why nothing could be picked
  String? _unpicked;
  Conversation get _talk => widget.talk;

  static bool get _hasDesk => const {TargetPlatform.macOS, TargetPlatform.windows, TargetPlatform.linux}.contains(defaultTargetPlatform);

  @override
  void initState() {
    super.initState();
    _hasWords = _words.text.trim().isNotEmpty;
    _talk.addListener(_changed);
    if (defaultTargetPlatform == TargetPlatform.iOS) unawaited(_takesKeys());
  }

  /// With real keys at an iPad one writes at once, as on a desktop. Without them the keyboard on the screen would cover the chat.
  Future<void> _takesKeys() async {
    if (await hasKeys() && mounted) _focus.requestFocus();
  }

  @override
  void didUpdateWidget(Composer old) {
    super.didUpdateWidget(old);
    if (identical(old.talk, widget.talk)) return;
    old.talk.removeListener(_changed);
    _talk.addListener(_changed);
    _unpicked = null;
    _take();
  }

  @override
  void dispose() {
    _talk.removeListener(_changed);
    _words.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed() {
    _talk.draft = _words.text;
    final has = _words.text.trim().isNotEmpty;
    if (has != _hasWords) setState(() => _hasWords = has);
  }

  void _changed() {
    _take();
    setState(() {});
  }

  /// Words that came from elsewhere: it was sent, or kept from the last time. Never while the same words stand there already, for that would
  /// break what an input method is putting together.
  void _take() {
    final d = _talk.draft;
    if (d == _words.text) return;
    _words.value = TextEditingValue(
      text: d,
      selection: TextSelection.collapsed(offset: d.length),
    );
  }

  /// nothing gets on without a line, or for a chat that is gone: then nothing turns
  bool get _isStill => widget.trouble != null || widget.row == null;

  bool get _canSend => widget.row != null && (_hasWords || _talk.files.isNotEmpty);

  void _send() {
    if (!_canSend) return;
    _unpicked = null;
    unawaited(_talk.send());
    widget.onSent?.call();
  }

  /// Enter sends where there is a real keyboard, Shift+Enter makes a new line. (On Android also the keyboard on the screen sends such keys,
  /// and there Enter is a new line.)
  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (leaveField(_words.value, e) == KeyEventResult.handled) return KeyEventResult.handled;
    final isEnter = e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.numpadEnter;
    if (!isEnter || e is KeyUpEvent || !_hasDesk && defaultTargetPlatform != TargetPlatform.iOS) return KeyEventResult.ignored;
    // an input method is putting a word together: this Enter is for it
    final v = _words.value;
    if (v.isComposingRangeValid && !v.composing.isCollapsed) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isShiftPressed || keys.isAltPressed) {
      final at = v.selection.isValid ? v.selection : TextSelection.collapsed(offset: v.text.length);
      _words.value = TextEditingValue(
        text: v.text.replaceRange(at.start, at.end, '\n'),
        selection: TextSelection.collapsed(offset: at.start + 1),
      );
    } else if (e is KeyDownEvent) {
      _send();
    }
    return KeyEventResult.handled;
  }

  Future<void> _pick() async {
    setState(() {
      _isPicking = true;
      _unpicked = null;
    });
    final talk = _talk, plus = _plus.currentContext?.findRenderObject();
    if (plus is RenderBox) pickedAt = plus.localToGlobal(Offset.zero) & plus.size;
    try {
      await widget.onPick!(talk);
    } catch (e) {
      if (mounted && identical(talk, _talk)) {
        _unpicked = e is PickTrouble
            ? e.words
            : L('เพิ่มรูปไม่ได้ ดูว่าแอปนี้ได้รับอนุญาตให้ดูรูป', 'No picture was added. Check that this app may see your pictures.');
      }
    } finally {
      if (mounted) {
        setState(() => _isPicking = false);
        _focus.requestFocus();
      }
    }
  }

  /// A picture out of the keyboard of a phone. (What lies on a desktop's clipboard Flutter shows only when it is text.)
  void _inserted(KeyboardInsertedContent c) {
    if (c.data case final d? when d.isNotEmpty) _talk.addFile('picture.${c.mimeType.split('/').last.split('+').first}', d, isPicture: true);
  }

  /// The place always stands in the field: the same oracle somewhere else would not hear it.
  String get _hint {
    final r = widget.row;
    if (r == null) return L('แชทนี้ไม่อยู่แล้ว', 'This chat is not there any more');
    if (_talk.ask != null) return L('${r.name} รอคำตอบของคุณอยู่', '${r.name} waits for your answer');
    return r.state == ChatState.asleep
        ? L('ปลุก ${r.name} ที่ ${r.place}', 'Wake ${r.name} at ${r.place}')
        : L('ถึง ${r.name} ที่ ${r.place}', 'To ${r.name} at ${r.place}');
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), problem = _talk.problem, asks = _talk.ask != null, hair = Divider(indent: 16, endIndent: 16, color: t.ink(0.1));
    final (:line, :pad) = _line(context);
    // one reason at a time: without a line every other trouble is only its echo. Words that hide the hint do not hide that it waits
    // (but why a file was not picked has nothing to do with the line, and the person has just asked for it)
    final (String, IconData, Color, VoidCallback?)? note = _unpicked != null
        ? (_unpicked!, Icons.warning_amber, t.danger, () => setState(() => _unpicked = null))
        : widget.trouble != null
        ? (widget.trouble!, Icons.wifi_off, t.needs, null)
        : problem != null
        ? (problem, Icons.warning_amber, t.danger, _talk.clearProblem)
        : asks && _hasWords
        ? (_hint, Icons.back_hand_outlined, t.needs, null)
        : null;
    // the buttons stand in the middle of the last line, however large the words are
    final low = EdgeInsets.only(bottom: pad + (line - T.touch) / 2);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.isDark ? t.card : t.page,
        border: Border.all(color: t.ink(0.14)),
        borderRadius: BorderRadius.circular(T.field),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (note case (final words, final sign, final ink, final close)) ...[
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 2, close == null ? 16 : 6, 2),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: T.touch),
                  child: Row(
                    spacing: 10,
                    children: [
                      Sign(sign, 18, color: ink),
                      Expanded(
                        // large words scroll in it: the field and the chat keep their room
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: max(_tall(context, Role.preview), widget.room * 0.25)),
                          child: SingleChildScrollView(key: ValueKey(words), primary: false, child: Txt(words, Role.preview)),
                        ),
                      ),
                      if (close != null) RoundButton(Icons.close, L('ปิด', 'Close'), close, size: 28),
                    ],
                  ),
                ),
              ),
            ),
            hair,
          ],
          if (_talk.files.isNotEmpty)
            SideScroll(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Row(
                spacing: 8,
                children: [for (final f in _talk.files) _File(f, () => _talk.removeFile(f.id), isStill: _isStill, key: ValueKey(f.id))],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (widget.onPick != null)
                  Padding(
                    padding: low,
                    child: RoundButton(
                      key: _plus,
                      Icons.add,
                      L('แนบรูปหรือไฟล์', 'Add a picture or a file'),
                      _isPicking || widget.row == null ? null : _pick,
                      size: 36,
                      ground: Colors.transparent,
                    ),
                  ),
                Expanded(child: _field(t, line, pad)),
                for (final b in _buttons(t)) Padding(padding: low, child: b),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// how tall one line is at the text size of the system
  static double _tall(BuildContext context, Role r) => MediaQuery.textScalerOf(context).scale(r.size) * r.thai / r.size;

  /// one line of the field, and what is over and under it: together never less than a button
  static ({double line, double pad}) _line(BuildContext context) {
    final line = _tall(context, Role.chat);
    return (line: line, pad: max(8, (T.touch - line) / 2));
  }

  Widget _field(T t, double line, double pad) => ConstrainedBox(
    // eight lines, or less where the keyboard leaves no room
    constraints: BoxConstraints(maxHeight: max(line + 2 * pad, widget.room * 0.35)),
    child: TextField(
      controller: _words,
      focusNode: _focus,
      autofocus: _hasDesk,
      enabled: widget.row != null,
      minLines: 1,
      maxLines: 8,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      // the button beside it is outside, too
      onTapOutside: (_) {},
      contentInsertionConfiguration: widget.onPick == null ? null : ContentInsertionConfiguration(onContentInserted: _inserted),
      style: Role.chat.style(t.text),
      decoration: InputDecoration(
        hintText: _hint,
        hintStyle: Role.chat.style(t.text2),
        hintMaxLines: 1,
        isDense: true,
        // (a desktop would take 8 from its height, and the words would stand lower than the buttons)
        visualDensity: VisualDensity.standard,
        border: InputBorder.none,
        contentPadding: EdgeInsets.fromLTRB(widget.onPick == null ? 14 : 4, pad, 4, pad),
      ),
    ),
  );

  List<Widget> _buttons(T t) {
    final tint = t.tint(widget.row?.soul.color ?? 0xFF5B6472), stops = _talk.work != null && _talk.ask == null, can = _canSend;
    return [
      if (stops)
        RoundButton(
          Icons.stop,
          L('หยุดคำตอบ', 'Stop the answer'),
          () => unawaited(_talk.interrupt()),
          size: 36,
          ground: can ? t.ink(0.09) : tint.fill,
          ink: can ? t.text : tint.onFill,
        ),
      if (can && _talk.sendsWhenUp)
        Semantics(
          label: L('จะส่งเมื่อไฟล์พร้อม', 'Goes out when the file is ready'),
          child: SizedBox.square(
            dimension: T.touch,
            child: Center(
              child: Container(
                width: 36,
                height: 36,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(color: tint.fill, shape: BoxShape.circle),
                child: SpinArc(color: tint.onFill, isStill: _isStill),
              ),
            ),
          ),
        )
      else if (can || !stops)
        RoundButton(Icons.arrow_upward, L('ส่ง', 'Send'), can ? _send : null, size: 36, ground: can ? tint.fill : t.ink(0.07), ink: tint.onFill),
    ];
  }
}

/// A file that goes along: a picture as a picture, another one by its name, its size, and how much of it is at the Mac.
class _File extends StatelessWidget {
  const _File(this.file, this.onRemove, {super.key, required this.isStill});
  final Draft file;

  /// there is no line: nothing moves
  final bool isStill;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), picture = file.isPicture ? file.bytes : null, part = file.progress, isOnItsWay = !file.isReady && !file.hasFailed;
    final scale = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.5);
    final how = [
      sizeWords(file.size),
      if (file.hasFailed) L('ยังไม่ถึง Mac', 'Not at the Mac') else if (isOnItsWay && part != null) '${(part * 100).floor()} %',
    ].join(' · ');
    return Stack(
      children: [
        Semantics(
          label: [file.name, how, if (isOnItsWay) L('กำลังไปที่ Mac', 'on its way to the Mac')].join(', '),
          excludeSemantics: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(T.inner),
            child: Container(
              width: picture != null ? 72 : scale.scale(168),
              height: picture != null ? 72 : null,
              constraints: const BoxConstraints(minHeight: 72),
              color: t.ink(0.06),
              child: picture != null
                  ? Image(
                      image: ResizeImage(MemoryImage(picture), width: 288, height: 288, policy: ResizeImagePolicy.fit),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(Icons.image_outlined, color: t.text2),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 30, 8),
                      child: Row(
                        spacing: 6,
                        children: [
                          SizedBox.square(
                            dimension: 20,
                            child: file.hasFailed
                                ? Icon(Icons.warning_amber, size: 18, color: t.danger)
                                : !isOnItsWay
                                ? Icon(kindOf(file.name).sign, size: 18, color: t.text2)
                                : part == null
                                ? SpinArc(color: t.text2, isStill: isStill)
                                : CircularProgressIndicator(value: part, strokeWidth: 2.5, color: t.accentText, backgroundColor: t.ink(0.12)),
                          ),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Txt(file.name, Role.small, lines: 1),
                                Txt(how, Role.small, color: file.hasFailed ? t.danger : t.text2, lines: 2),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: Press(
            onTap: onRemove,
            label: L('เอาออก ${file.name}', 'Remove ${file.name}'),
            radius: T.inner,
            child: SizedBox.square(
              dimension: T.touch,
              child: Align(
                alignment: Alignment.topRight,
                child: Container(
                  margin: const EdgeInsets.all(3),
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(color: t.text, shape: BoxShape.circle),
                  child: Icon(Icons.close, size: 14, color: t.onInk),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
