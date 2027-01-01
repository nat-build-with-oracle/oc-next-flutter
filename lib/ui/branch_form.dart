import 'dart:async';

import 'package:flutter/material.dart';

import '../door/trouble.dart';
import '../state/model.dart';
import '../state/starting.dart';
import '../state/store.dart';
import '../words.dart';
import 'face.dart';
import 'form.dart';
import 'parts.dart';
import 'theme.dart';

// ── a side job ──

class BranchForm extends StatefulWidget {
  const BranchForm(this.store, this.row, {super.key});
  final Store store;
  final ChatRow row;
  @override
  State<BranchForm> createState() => _BranchFormState();
}

class _BranchFormState extends StartForm<BranchForm> {
  final _name = TextEditingController();
  late String _at = widget.row.id;

  /// where it is made, as it was when that began: the chat it comes from may move on meanwhile
  ({String host, String cwd, String name})? _to;

  @override
  Store get store => widget.store;
  @override
  String get title => L('worktree ใหม่', 'New worktree');
  @override
  String get making => L('กำลังสร้างบน ${_to?.host ?? ''}', 'Making it on ${_to?.host ?? ''}');
  @override
  String get folder => '${_to?.cwd ?? ''} · wt/${it.made ?? _to?.name ?? ''}';
  @override
  String get keep => 'branch ${widget.row.id}';

  /// A chat of it on each computer: the worktree is made beside the folder of that one, in the same herdr session.
  List<ChatRow> get _places {
    final by = <String, ChatRow>{}, all = everybody(store).where((r) => r.soul.id == widget.row.soul.id && r.body.pane.isNotEmpty && !r.isSilent).toList();
    for (final r in [...all.where((r) => r.id == _at), ...all.where((r) => r.id == widget.row.id), ...all.where((r) => r.body.worktree == null), ...all]) {
      by[r.body.target] ??= r;
    }
    return by.values.toList();
  }

  /// Only what was picked. When that goes to sleep the person picks anew: nothing is made on another computer because of it
  ChatRow? get _from => _places.where((r) => r.id == _at).firstOrNull;

  /// by its name, or else by its first words. Empty: the Mac makes one up
  String get _branch => slugOf(_name.text.trim().isEmpty ? words.text.trim().split(RegExp(r'\s+')).take(3).join(' ') : _name.text);

  @override
  VoidCallback? get onGo => _from == null ? null : _go;
  void _go() {
    final from = _from;
    if (from == null || it.isFixed) return;
    _to = (host: from.body.host, cwd: from.body.cwd, name: _branch);
    unawaited(it.branch(from.id, _branch, words: words.text));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  List<Widget> choices(BuildContext context) {
    final t = T.of(context), places = _places, from = _from, named = _branch;
    return [
      Row(
        children: [
          Face(widget.row.soul, size: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Txt(widget.row.name, Role.name),
                Txt(
                  L(
                    'โฟลเดอร์กับ branch แยกของตัวเอง และแชทใหม่ในนั้น แชทเดิมไม่ถูกแตะ',
                    'A folder and a branch of its own, and a new chat there. The others are not touched.',
                  ),
                  Role.preview,
                  color: t.text2,
                ),
              ],
            ),
          ),
        ],
      ),
      if (from == null) FormProblem(L('มันหลับอยู่ หรือเครื่องไม่ตอบ ปลุกก่อน', 'It sleeps, or its computer does not answer. Wake it first.')),
      if (places.length > 1 || from == null && places.isNotEmpty) ...[
        FormLabel(L('เครื่องไหน', 'On which computer')),
        Wrap(
          spacing: 6,
          children: [
            for (final r in places)
              PillChip(
                [r.body.host, if (places.any((o) => o.id != r.id && o.body.host == r.body.host)) r.body.user].join(' '),
                () => setState(() => _at = r.id),
                isOn: r.id == from?.id,
              ),
          ],
        ),
      ],
      firstTask(),
      WordsBox(L('ชื่อ', 'Name'), named.isEmpty ? 'fix-gate' : named, _name, isPlain: true, onChanged: (_) => setState(() {}), onDone: onGo),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 16),
        child: Txt(
          named.isEmpty
              ? L('ไม่ใส่ก็ได้ จะตั้งให้เอง (ตัวอักษรอังกฤษกับตัวเลข)', 'Left empty, one is made up for it. (Letters a to z and numbers)')
              : 'wt/$named-…',
          Role.small,
          color: t.text2,
        ),
      ),
      Pill(L('สร้าง', 'Make it'), onGo, kind: PillKind.ink, isWide: true),
    ];
  }
}

// ── the end of one ──

class CloseForm extends StatefulWidget {
  const CloseForm(this.store, this.row, {super.key});
  final Store store;
  final ChatRow row;
  @override
  State<CloseForm> createState() => _CloseFormState();
}

class _CloseFormState extends State<CloseForm> {
  Object? _told;
  String? _problem;
  bool _isLooking = true, _isClosing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    try {
      final told = await widget.store.ask('/one/unsaved', query: {'id': widget.row.id}, wait: 25);
      told is Map ? _told = told : _problem = _unseen;
    } on DoorTrouble catch (e) {
      _problem = isLost(e) ? _unseen : startWords(e);
    }
    if (mounted) setState(() => _isLooking = false);
  }

  static String get _unseen => L('ดูไม่ได้ว่ามีอะไรค้างอยู่ไหม', 'Whether anything is left over could not be looked at.');
  void _lookAgain() {
    setState(() {
      _isLooking = true;
      _problem = null;
    });
    unawaited(_look());
  }

  /// Its terminal only: the folder, the branch and what was said stay.
  Future<void> _close() async {
    if (_isClosing) return;
    final store = widget.store, row = widget.row, bar = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _isClosing = true;
      _problem = null;
    });
    try {
      await store.ask('/one/close', body: {'id': row.id});
    } on DoorTrouble catch (e) {
      bool isGone() => store.isListed && store.row(row.id) == null;
      // (the answer was lost, and the list may know better)
      if (isLost(e)) await untilNews(store, isGone, const Duration(seconds: 3));
      if (!isGone()) {
        final why = isLost(e)
            ? L(
                'สายหลุดกลางทาง อาจปิดไปแล้ว ดูในรายชื่อก่อนลองอีกครั้ง',
                'The line broke on the way. It may be closed by now: look at the list before you try again.',
              )
            : startWords(e);
        if (!mounted) return sayAtFoot(bar, why);
        return setState(() {
          _isClosing = false;
          _problem = why;
        });
      }
    }
    // (one goes on in the chat it came from)
    if (store.open == row.id) {
      final others = everybody(store).where((r) => r.soul.id == row.soul.id && r.id != row.id && r.body.worktree == null);
      store.open = (others.where((r) => r.body.place == row.body.place).firstOrNull ?? others.firstOrNull)?.id;
    }
    if (mounted) closeForm(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: widget.store, builder: (context, _) => _page(context));

  /// (it may begin to work while one reads)
  Widget _page(BuildContext context) {
    final t = T.of(context), row = widget.store.row(widget.row.id) ?? widget.row;
    return FormPage(L('ปิดงานนี้', 'Close this worktree'), [
      Txt('${row.name} · ${row.place}', Role.preview, color: t.text2),
      const SizedBox(height: 12),
      PaperCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            if (_isLooking) Txt(L('กำลังดูว่ามีอะไรค้างอยู่ไหม', 'Looking whether anything is left over'), Role.body, color: t.text2),
            if (!_isLooking)
              for (final f in factsOf(row, _told))
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Sign(f.isOpen ? Icons.error_outline : Icons.check_circle_outline, 20, color: f.isOpen ? t.needs : t.success),
                    Expanded(child: Txt(f.words, Role.body)),
                  ],
                ),
            Txt(
              L('ปิดแค่แชท โฟลเดอร์กับ branch ยังอยู่บน ${row.body.host}', 'Only the chat goes. Its folder and its branch stay on ${row.body.host}.'),
              Role.preview,
              color: t.text2,
            ),
          ],
        ),
      ),
      if (_problem case final why?) FormProblem(why),
      const SizedBox(height: 16),
      if (_told == null && !_isLooking && !_isClosing) ...[Pill(L('ดูอีกครั้ง', 'Look again'), _lookAgain, isWide: true), const SizedBox(height: 8)],
      Pill(L('ปิดตอนนี้', 'Close it now'), _isLooking ? null : _close, kind: PillKind.danger, isWide: true, isBusy: _isClosing),
    ]);
  }
}
