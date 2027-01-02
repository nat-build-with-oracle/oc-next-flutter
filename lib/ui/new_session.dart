import 'dart:async';

import 'package:flutter/material.dart';

import '../door/door.dart';
import '../door/trouble.dart';
import '../state/listing.dart' show colorOf, lettersOf;
import '../state/model.dart';
import '../state/starting.dart';
import '../state/store.dart';
import '../words.dart';
import 'branch_form.dart';
import 'cat_form.dart';
import 'face.dart';
import 'form.dart';
import 'parts.dart';
import 'theme.dart';

// A new session, a side job, and the end of one. NewSession.swift and ios/One/BranchForm.swift in oc-next.

/// A new session in a folder that the Mac names; [host]: on this computer first. It opens when it is there.
/// With purrclaws: an empty chat with one of its cats.
Future<void> startSession(BuildContext context, Store store, {String? host}) =>
    showForm(context, store.kind == ServerKind.purr ? CatForm(store) : _NewForm(store, host));

/// A side job: a worktree off the repository of this chat, with an oracle in it.
Future<void> branchOff(BuildContext context, Store store, ChatRow row) => showForm(context, BranchForm(store, row));

/// Ends a side job that was opened here. What was not saved there is said first.
Future<void> closeJob(BuildContext context, Store store, ChatRow row) async {
  // (an oracle's own chat is not closed from an app)
  if (row.body.worktree != null) await showForm(context, CloseForm(store, row));
}

// ── a new session ──

class _NewForm extends StatefulWidget {
  const _NewForm(this.store, this.host);
  final Store store;
  final String? host;
  @override
  State<_NewForm> createState() => _NewFormState();
}

class _NewFormState extends StartForm<_NewForm> {
  final _search = TextEditingController(), _task = FocusNode();
  final Map<String, List<Folder>> _folders = {};
  final Map<String, String> _troubles = {};
  final Set<String> _asked = {};

  /// Where it goes. Chosen once, when the form opens: the computer that was asked for, or the one with the fewest sessions, and there the largest
  /// herdr session of one's own. From then on only the person changes it, whatever the news tell.
  late String? _host = widget.host;
  String? _crew;
  Folder? _folder;
  bool _isAll = false;

  @override
  Store get store => widget.store;
  @override
  String get folder => _folder?.path ?? '';
  @override
  String get title => L('เปิด session ใหม่', 'New session');
  @override
  String get making => L('กำลังเปิดบน $_host', 'Opening it on $_host');

  @override
  String get keep => 'new';

  /// null: it is not there any more, and another one has to be picked
  Crew? get _to => crewsOf(store).where((c) => c.id == _crew).firstOrNull;

  void _aim(List<Crew> all, String host) {
    _host = host;
    _crew = all.where((c) => c.host == host).firstOrNull?.id;
  }

  Map<String, int> _hosts(List<Crew> all) {
    final n = <String, int>{};
    for (final c in all) {
      n[c.host] = (n[c.host] ?? 0) + c.rows.length;
    }
    return n;
  }

  /// the one with the fewest sessions, unless one was asked for
  String _first(List<Crew> all) {
    final n = _hosts(all);
    return n.containsKey(_host) ? _host! : (n.keys.toList()..sort((a, b) => n[a] != n[b] ? n[a]!.compareTo(n[b]!) : a.compareTo(b))).first;
  }

  Future<void> _ask(String target) async {
    if (!_asked.add(target)) return;
    try {
      _folders[target] = await foldersOf(store, target);
    } on DoorTrouble catch (e) {
      _troubles[target] = startWords(e);
    }
    if (mounted) setState(() {});
  }

  @override
  VoidCallback? get onGo => _isReady ? _go : null;

  /// (a folder of the computer before this one is none of this one, until it has told of its own)
  bool get _isReady => _folder != null && (_folders[_to?.target]?.contains(_folder) ?? false);
  void _go() {
    if (_isReady) unawaited(it.open(_to!, _folder!, words: words.text));
  }

  void _choose(Folder? f) {
    setState(() => _folder = f);
    if (f != null) _task.requestFocus();
  }

  @override
  void dispose() {
    _search.dispose();
    _task.dispose();
    super.dispose();
  }

  @override
  List<Widget> choices(BuildContext context) {
    final crews = crewsOf(store);
    if (_crew == null && crews.isNotEmpty) _aim(crews, _first(crews));
    final at = _host, to = _to;
    if (crews.isEmpty) {
      return [
        Nothing(
          Icons.desktop_access_disabled_outlined,
          L('ยังไม่มีที่ให้เปิด', 'There is no place for it'),
          L('ต้องมีสักตัวที่ตื่นอยู่ใน herdr บนเครื่องที่ตอบอยู่', 'Somebody has to be awake in herdr on a computer that answers'),
        ),
      ];
    }
    final hosts = _hosts(crews), here = crews.where((c) => c.host == at).toList();
    return [
      if (hosts.length > 1 || to == null) ...[
        FormLabel(L('เครื่องไหน', 'On which computer')),
        Wrap(
          spacing: 6,
          children: [
            for (final h in hosts.keys.toList()..sort())
              PillChip(
                '$h  ${hosts[h]}',
                () => setState(() => _aim(crews, h)),
                isOn: h == at,
                label: '$h, ${L('${hosts[h]} session', hosts[h] == 1 ? '1 session' : '${hosts[h]} sessions')}',
              ),
          ],
        ),
      ],
      if (here.length > 1 || to == null && here.isNotEmpty) ...[
        FormLabel(L('ทีมไหน', 'In which team')),
        Wrap(
          spacing: 6,
          children: [
            for (final c in here)
              PillChip(
                [c.session, if (here.any((o) => o.user != c.user)) c.user, '${c.rows.length}'].join('  '),
                () => setState(() => _crew = c.id),
                isOn: c.id == to?.id,
              ),
          ],
        ),
      ],
      if (to == null) ...[FormProblem(startWords(const DoorTrouble(TroubleKind.refused, message: 'no such place'))), firstTask(_task)] else ..._what(to),
    ];
  }

  /// Which oracle, and what it shall do first.
  List<Widget> _what(Crew to) {
    unawaited(_ask(to.target));
    // (another account has other folders; the same oracle stays chosen when it is there, too)
    final all = _folders[to.target], chosen = _folder;
    if (chosen != null && all != null && !all.contains(chosen)) _folder = all.where((f) => f.soul == chosen.soul).firstOrNull;
    return [
      if (_folder case final f? when _troubles[to.target] == null) ...[
        FormLabel(L('oracle ตัวไหน', 'Which oracle')),
        PaperCard(
          padding: EdgeInsets.zero,
          child: _line(f, to, null, side: RoundButton(Icons.swap_horiz, L('เปลี่ยน', 'Change'), () => _choose(null))),
        ),
        if (all == null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
            child: Txt(L('กำลังดูว่ามีใครบ้าง', 'Looking who is there'), Role.preview, color: T.of(context).text2),
          ),
      ] else ...[
        WordsBox(
          L('oracle ตัวไหน', 'Which oracle'),
          L('ค้นชื่อ oracle หรือโฟลเดอร์', 'Find an oracle or a folder'),
          _search,
          isPlain: true,
          onChanged: (_) => setState(() {}),
          onDone: () {
            if (findFolders(all ?? const [], _search.text).firstOrNull case final first?) _choose(first);
          },
        ),
        const SizedBox(height: 8),
        _found(to, all),
      ],
      firstTask(_task),
      const SizedBox(height: 16),
      Pill(L('เปิดบน ${to.host}', 'Open on ${to.host}'), onGo, kind: PillKind.ink, isWide: true),
    ];
  }

  Widget _found(Crew to, List<Folder>? all) {
    final t = T.of(context), found = findFolders(all ?? const [], _search.text), shown = _isAll ? found : found.take(6).toList();
    Widget say(String words) => Padding(
      padding: const EdgeInsets.all(T.edge),
      child: Txt(words, Role.preview, color: t.text2),
    );
    return PaperCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_troubles[to.target] case final why?) ...[
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: FormProblem(why)),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Pill(
                L('ลองอีกครั้ง', 'Try again'),
                () => setState(() {
                  _troubles.remove(to.target);
                  _asked.remove(to.target);
                }),
              ),
            ),
          ] else if (all == null)
            say(L('กำลังดูว่ามีใครบ้าง', 'Looking who is there'))
          else if (found.isEmpty)
            say(
              _search.text.trim().isEmpty
                  ? L('ไม่มีโฟลเดอร์ของ oracle บนเครื่องนี้', 'No oracle has a folder on this computer')
                  : L('ไม่มีชื่อนี้บนเครื่องนี้', 'Nobody of this name on this computer'),
            ),
          for (final f in shown) _line(f, to, () => _choose(f)),
          if (found.length > shown.length)
            Pill(L('อีก ${found.length - shown.length}', '${found.length - shown.length} more'), () => setState(() => _isAll = true), kind: PillKind.plain),
        ],
      ),
    );
  }

  Widget _line(Folder f, Crew to, VoidCallback? onTap, {Widget? side}) {
    final t = T.of(context), same = everybody(store).where((r) => r.soul.id == f.soul), n = same.where((r) => r.body.host == to.host).length;
    final open = n == 0 ? null : L('เปิดอยู่แล้ว $n', '$n open there');
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: T.touch),
        child: Row(
          children: [
            Face(same.firstOrNull?.soul ?? SoulLook(id: f.soul, name: f.name, color: colorOf(f.name), letters: lettersOf(f.name)), size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt(f.name, Role.body, lines: 1),
                  Txt([f.soul, ?open].join(' · '), Role.small, color: t.text2, lines: 2),
                ],
              ),
            ),
            ?side,
          ],
        ),
      ),
    );
    return onTap == null ? row : Press(onTap: onTap, radius: 0, label: [f.name, f.soul, ?open].join(', '), child: row);
  }
}
