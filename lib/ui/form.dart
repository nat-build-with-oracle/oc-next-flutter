import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/starting.dart';
import '../state/store.dart';
import '../words.dart';
import 'home.dart' show Home;
import 'parts.dart';
import 'theme.dart';

// ── what every form here is made of ──

/// A page over the chat: in the middle where there is room, from below on a phone.
Future<void> showForm(BuildContext context, Widget form) {
  final page = Lifted(child: form);
  if (MediaQuery.sizeOf(context).width < Home.wide) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: page,
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(T.field)),
      constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
      child: page,
    ),
  );
}

/// Takes the form away whose [context] this is, whatever lies over it by now. false: the person has closed it already, and another "back" would
/// take the page under it.
bool closeForm(BuildContext context) {
  final route = ModalRoute.of(context), over = Navigator.of(context);
  if (route == null || !route.isActive) return false;
  route.isCurrent ? over.pop() : over.removeRoute(route);
  return true;
}

/// For what nobody would see otherwise: the form or the card it belongs to may be gone.
void sayAtFoot(ScaffoldMessengerState? bar, String words) {
  if (bar == null || !bar.mounted) return;
  bar
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(words), behavior: SnackBarBehavior.floating));
}

/// The title, a way out, and everything under it in one piece that scrolls: with large words and a keyboard there is no room for a foot.
class FormPage extends StatelessWidget {
  const FormPage(this.title, this.children, {super.key, this.onGo});
  final String title;
  final List<Widget> children;

  /// ⌘ or Ctrl with Enter, from any field
  final VoidCallback? onGo;
  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      if (onGo case final go?) ...{
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): go,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): go,
      },
    },
    child: ColoredBox(
      color: T.of(context).side,
      child: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.fromLTRB(16, 8, 16, 20 + MediaQuery.paddingOf(context).bottom),
        // (all of it is there at once: Tab and a screen reader get to what is further down)
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Semantics(header: true, child: Txt(title, Role.heading))),
                RoundButton(Icons.close, L('ปิด', 'Close'), () => Navigator.pop(context)),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    ),
  );
}

/// A field for words. [label] is read out, and stands over it.
class WordsBox extends StatelessWidget {
  const WordsBox(this.label, this.hint, this.words, {super.key, this.focus, this.lines = 1, this.isPlain = false, this.onChanged, this.onDone});
  final String label, hint;
  final TextEditingController words;
  final FocusNode? focus;

  /// the most lines
  final int lines;

  /// a name or a search: no spelling, no capitals
  final bool isPlain;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onDone;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), style = Role.body.style(t.text);
    OutlineInputBorder edge(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(T.small),
      borderSide: BorderSide(color: c, width: 1.5),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FormLabel(label),
        Semantics(
          label: label,
          child: TextField(
            controller: words,
            focusNode: focus,
            minLines: 1,
            maxLines: lines,
            autocorrect: !isPlain,
            enableSuggestions: !isPlain,
            textCapitalization: isPlain ? TextCapitalization.none : TextCapitalization.sentences,
            textInputAction: lines > 1 ? TextInputAction.newline : TextInputAction.done,
            onChanged: onChanged,
            onSubmitted: onDone == null ? null : (_) => onDone!(),
            style: style,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: t.ink(0.07),
              hintText: hint,
              hintMaxLines: 2,
              hintStyle: style.copyWith(color: t.text2),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              enabledBorder: edge(Colors.transparent),
              focusedBorder: edge(t.accentText),
            ),
          ),
        ),
      ],
    );
  }
}

class FormLabel extends StatelessWidget {
  const FormLabel(this.words, {super.key});
  final String words;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Txt(words, Role.label, color: T.of(context).text2),
  );
}

/// Something went wrong: said where it stands, and read out at once.
class FormProblem extends StatelessWidget {
  const FormProblem(this.words, {super.key});
  final String words;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
    child: Semantics(liveRegion: true, child: Txt(words, Role.preview, color: T.of(context).danger)),
  );
}

Widget busyPill(String words) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 20),
  child: Semantics(liveRegion: true, child: Pill(words, null, kind: PillKind.ink, isWide: true, isBusy: true)),
);

// ── how far it is ──

/// What both ways to begin have in common: the form while one chooses, then what goes on, and what only the person can say.
abstract class StartForm<W extends StatefulWidget> extends State<W> {
  Store get store;
  late final Starting it = Starting(store);
  final words = TextEditingController();

  /// which folder Claude Code asks about
  String get folder;
  String get title;
  String get making;
  List<Widget> choices(BuildContext context);
  VoidCallback? get onGo;

  /// under which name a first task is kept that did not go anywhere
  String get keep;
  static final Expando<Map<String, String>> _kept = Expando();
  late final Map<String, String> _tasks = _kept[store] ??= {};
  ScaffoldMessengerState? _bar;

  @override
  void initState() {
    super.initState();
    words.text = _tasks[keep] ?? '';
    it.addListener(_news);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bar = ScaffoldMessenger.maybeOf(context);
  }

  void _news() {
    if (it.step == StartStep.there && it.problem == null) return _enter();
    setState(() {});
  }

  void _enter() {
    final id = it.chat;
    // (closed a moment ago: the person stays where they are)
    if (closeForm(context)) store.open = id;
  }

  @override
  void dispose() {
    // a tap beside the form must not cost a task that took a minute to write. While it is made the task is on its way with it
    final key = keep, task = words.text, tasks = _tasks, bar = _bar, step = it.step;
    step == StartStep.there || task.trim().isEmpty ? tasks.remove(key) : tasks[key] = task;
    if (step == StartStep.making) tasks.remove(key);
    it
      ..onEnd = (why) {
        if (it.step != StartStep.there && task.trim().isNotEmpty) tasks.putIfAbsent(key, () => task);
        if (why != null) sayAtFoot(bar, why);
      }
      ..leave()
      ..dispose();
    words.dispose();
    super.dispose();
  }

  Widget firstTask([FocusNode? focus]) => WordsBox(
    L('งานแรก (ไม่ใส่ก็ได้)', 'Its first task (you may leave it empty)'),
    L('บอกว่าให้เริ่มจากอะไร', 'Tell it what to begin with'),
    words,
    key: const ValueKey('task'),
    focus: focus,
    lines: 6,
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) => switch (it.step) {
    // (who is there changes while one chooses)
    StartStep.choosing => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        // (first the choices: they may settle what the keys would do)
        final all = choices(context);
        return FormPage(title, onGo: onGo, [...all, if (it.problem case final why?) FormProblem(why)]);
      },
    ),
    StartStep.making => FormPage(title, [busyPill(making)]),
    StartStep.trust => asks(
      L('Claude ยังไม่เคยเปิดโฟลเดอร์นี้ เชื่อไฟล์ในนี้ไหม', 'Claude was never in this folder. Do you trust the files in it?'),
      L('ไฟล์ในโฟลเดอร์นี้สั่งให้โปรแกรมทำงานได้เองโดยไม่ถาม', 'Files in it can make programs run without asking.'),
      folder,
      [Pill(L('ไม่เชื่อ ปิดทิ้ง', 'No, close it'), it.drop), Pill(L('เชื่อ เปิดต่อ', 'Yes, go on'), it.trust, kind: PillKind.ink)],
    ),
    StartStep.asks => asks(
      L('เปิดแล้ว แต่ยังไม่พร้อมคุย', 'It is open, but not ready to talk'),
      it.problem ?? L('ไปดูที่เทอร์มินัลของมัน แล้วกดดูอีกครั้ง', 'See to it in its terminal, then look again.'),
      it.screen,
      [Pill(L('ปิดทิ้ง', 'Close it'), it.drop), Pill(L('ดูอีกครั้ง', 'Look again'), it.again, kind: PillKind.ink)],
    ),
    StartStep.there => asks(L('เปิดแล้ว', 'It is open'), it.problem ?? '', '', [Pill(L('ไปที่แชท', 'Go to the chat'), _enter, kind: PillKind.ink)]),
  };

  Widget asks(String ask, String more, String mono, List<Widget> buttons) {
    final t = T.of(context);
    return FormPage(title, [
      PaperCard(
        ring: t.needs.withValues(alpha: 0.35),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(liveRegion: true, child: Txt(ask, Role.name)),
            const SizedBox(height: 4),
            Txt(more, Role.preview, color: t.text2),
            if (mono.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: t.codeBlock, borderRadius: BorderRadius.circular(T.inner)),
                child: SelectableText(mono, style: Role.code.style(t.text, of: mono)),
              ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: buttons),
          ],
        ),
      ),
    ]);
  }
}
