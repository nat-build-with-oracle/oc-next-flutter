import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Step;

import '../door/door.dart';
import '../door/trouble.dart';
import '../door/wire.dart' show Author;
import '../state/model.dart';
import '../state/steps.dart' show workLine;
import '../state/store.dart';
import '../words.dart';
import 'ask_view.dart';
import 'bubble.dart';
import 'canvas_page.dart';
import 'chat_row.dart' show chatMenu;
import 'composer.dart';
import 'face.dart';
import 'parts.dart';
import 'steps_view.dart' show Unfolds;
import 'theme.dart';

/// One chat: ios/One/ChatView.swift in oc-next. Whoever shows it also sets [Store.open].
class ChatPage extends StatelessWidget {
  const ChatPage({super.key, required this.store, required this.id, this.onBack, this.onPick, this.onDetails, this.hasDetails = false, this.onPage});
  final Store store;
  final String id;

  /// null: the list stands beside it
  final VoidCallback? onBack;
  final Future<void> Function(Conversation)? onPick;

  /// Opens and closes what there is to know of it. [hasDetails]: it stands beside the chat now
  final VoidCallback? onDetails;
  final bool hasDetails;

  /// where a page of its own goes, such as its canvas
  final void Function(Widget page)? onPage;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: T.of(context).page,
    body: SafeArea(
      child: ListenableBuilder(
        listenable: store,
        builder: (context, _) => Column(
          children: [
            _Head(this),
            Expanded(child: _Talk(store, id, store.row(id), onPick, key: ValueKey(id))),
          ],
        ),
      ),
    ),
  );
}

/// Who it is, where, and what it does.
class _Head extends StatelessWidget {
  const _Head(this.chat);
  final ChatPage chat;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, room) => _build(context, room.maxWidth));

  Widget _build(BuildContext context, double width) {
    // on a phone the details have no button of their own: a tap on the name opens them, and so does the menu
    final isSlim = chat.onBack != null && width <= 600;
    final store = chat.store, id = chat.id, t = T.of(context), r = store.row(id), back = chat.onBack, details = chat.onDetails;
    // (beside the list one sees them there)
    final others = back == null ? const <ChatRow>[] : store.listing().needs.where((o) => o.id != id).toList();
    final ink = switch (r?.state) {
      ChatState.needsYou => t.needs,
      ChatState.failed => t.danger,
      _ => t.text2,
    };
    Widget who(ChatRow r) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          // (the name needs the room more)
          if (width >= 360 || others.isEmpty) ...[Face(r.soul, size: 36, state: r.state, isSilent: r.isSilent, ground: t.page), const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Txt(r.name, Role.name, lines: 1)),
                LayoutBuilder(
                  builder: (_, room) => Row(
                    children: [
                      // all that the state leaves: the worktree tells two chats of one oracle apart
                      Flexible(child: Txt(r.place, Role.small, color: t.text2, lines: 1)),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: room.maxWidth * 2 / 3),
                        child: Txt(' · ${_does(r)}', Role.small, color: ink, lines: 1),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: EdgeInsets.fromLTRB(back == null ? 12 : 6, 6, r == null ? 20 : 8, 6),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.ink(0.1), width: 0.5)),
      ),
      child: Row(
        children: [
          if (back != null) ...[
            RoundButton(Icons.arrow_back_ios_new, L('แชททั้งหมด', 'All chats'), back, ground: Colors.transparent),
            if (others.isNotEmpty) _OthersWait(others.length, () => store.open = others.first.id),
          ],
          if (r != null) ...[
            Expanded(
              child: details == null
                  ? who(r)
                  : Press(
                      onTap: details,
                      radius: T.small,
                      label: [r.name, r.place, _does(r), L('เปิดรายละเอียด', 'opens the details')].join(', '),
                      child: who(r),
                    ),
            ),
            if (details != null && !isSlim)
              RoundButton(
                Icons.info_outline,
                chat.hasDetails ? L('ปิดรายละเอียด', 'Close the details') : L('รายละเอียด', 'Details'),
                details,
                isOn: chat.hasDetails,
                ground: chat.hasDetails ? t.text : null,
                ink: chat.hasDetails ? t.onInk : null,
              ),
            _menu(r, isSlim),
          ],
        ],
      ),
    );
  }

  Widget _menu(ChatRow r, bool isSlim) => Builder(
    builder: (context) => RoundButton(Icons.more_horiz, L('เพิ่มเติม', 'More'), () {
      final box = context.findRenderObject()! as RenderBox, store = chat.store, name = L('กระดานของ ${r.name}', '${r.name}’s canvas');
      chatMenu(
        context,
        store,
        r,
        box.localToGlobal(Offset(0, box.size.height)),
        first: [
          if (chat.onDetails case final open? when isSlim)
            (icon: Icons.info_outline, words: L('รายละเอียด', 'Details'), act: (_, _) async => open(), isDanger: false),
          if (chat.onPage case final to? when hasCanvases(store))
            (icon: Icons.draw_outlined, words: name, act: (_, _) async => to(CanvasPage(store: store, of: r.soul.id, title: name)), isDanger: false),
        ],
      );
    }),
  );

  static String _does(ChatRow r) => r.isSilent
      ? L('เครื่องไม่ตอบ', 'its computer does not answer')
      : r.state == ChatState.working && r.work != null
      ? workLine(r.work!)
      : stateWords(r.state);
}

/// How many other chats wait for the person, while this one hides the list. A tap opens the one that has waited longest.
class _OthersWait extends StatelessWidget {
  const _OthersWait(this.n, this.onTap);
  final int n;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Press(
      onTap: onTap,
      radius: T.touch / 2,
      label: L('แชทอื่นรอคุณตอบ $n', n == 1 ? '1 other waits for you' : '$n others wait for you'),
      child: Container(
        constraints: const BoxConstraints(minWidth: T.touch, minHeight: T.touch),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 3,
          children: [
            Sign(Icons.back_hand, 16, color: t.needs),
            Txt('$n', Role.button, color: t.needs),
          ],
        ),
      ),
    );
  }
}

class _Talk extends StatefulWidget {
  const _Talk(this.store, this.id, this.row, this.onPick, {super.key});
  final Store store;
  final String id;
  final ChatRow? row;
  final Future<void> Function(Conversation)? onPick;
  @override
  State<_Talk> createState() => _TalkState();
}

class _TalkState extends State<_Talk> {
  late final Conversation _c = widget.store.conversation(widget.id);
  final TalkScroll _at = TalkScroll();
  List<Bubble> _shown = const [];
  Object? _sign;
  bool _isLoadingOlder = false, _isAway = false, _isLate = false;
  late final Timer _wait = Timer(const Duration(milliseconds: 400), () => setState(() => _isLate = true));

  /// the newest message when the person left the end; null while they are there
  String? _leftAt;

  /// What was made for a message last. The same widget again costs nothing: with every new word only the message it belongs to is built.
  Map<String, (Object, Widget)> _made = {};

  @override
  void initState() {
    super.initState();
    _shown = _c.bubbles;
    _sign = _signNow();
    _c.addListener(_changed);
    _at.onMoved = _moved;
    _wait;
  }

  @override
  void dispose() {
    _wait.cancel();
    _c.removeListener(_changed);
    _at.dispose();
    super.dispose();
  }

  Object _signNow() => (_c.isLoading, _c.problem, _c.hasOlder, _c.newFrom, _c.work, _c.ask, _c.draft.trim().isEmpty);

  void _changed() {
    final now = _c.bubbles, sign = _signNow();
    // (a letter in the text field is news of the conversation, too)
    if (sign == _sign && listEquals(now, _shown)) return;
    final at = {for (final (i, b) in now.indexed) b.id: i};
    for (final (i, b) in _shown.indexed) {
      // the first one that is still there stands further down: what came is above it
      if (at[b.id] case final n?) {
        if (n > i) _at.growsAbove();
        break;
      }
    }
    setState(() {
      _shown = now;
      _sign = sign;
    });
  }

  void _moved() {
    if (!_at.hasClients || !_at.position.hasContentDimensions) return;
    final p = _at.position, isAway = p.maxScrollExtent - p.pixels >= 200;
    if (_at.holds) _leftAt = null;
    if (!_at.holds) _leftAt ??= _shown.lastOrNull?.id;
    if (isAway != _isAway) setState(() => _isAway = isAway);
    // near the top, or there is so little that nobody can scroll to more
    if (p.pixels < 240 && !_at.isGoingDown || p.maxScrollExtent <= 0) unawaited(_loadOlder());
  }

  Future<void> _loadOlder() async {
    if (_isLoadingOlder || !_c.hasOlder || _c.isLoading || _c.problem != null) return;
    setState(() => _isLoadingOlder = true);
    try {
      await _c.loadOlder();
    } finally {
      if (mounted) setState(() => _isLoadingOlder = false);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, room) {
      final side = room.maxWidth < 600 ? 12.0 : 24.0,
          width = max(0.0, min(720.0, room.maxWidth - 2 * side)),
          link = widget.store.link,
          server = widget.store.kind == ServerKind.purr ? 'purrclaws' : L('Mac', 'your Mac');
      return Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _body(width, side)),
                if (_isAway)
                  Positioned(
                    bottom: 12,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: SizedBox(
                        width: width,
                        child: Align(alignment: Alignment.centerRight, child: _newest()),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(side - 4, 4, side - 4, 8),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 728, maxHeight: max(0, room.maxHeight - 12)),
              // files and large words over a keyboard may need more than there is: the field stays in sight, the rest is above it
              child: SingleChildScrollView(
                reverse: true,
                primary: false,
                child: Composer(
                  talk: _c,
                  row: widget.row,
                  room: room.maxHeight,
                  trouble: link.state != LinkState.offline
                      ? null
                      : link.trouble?.kind == TroubleKind.unpaired
                      ? L('ปลายทางไม่รู้จักเครื่องนี้แล้ว จับคู่ใหม่ได้ที่หน้ารายชื่อ', 'It does not know this device any more. Pair it again from the list.')
                      : L('ต่อ $server ไม่ติด กำลังต่อใหม่ให้เอง', 'No connection to $server. It tries again by itself.'),
                  onPick: widget.onPick,
                  onSent: _at.toEnd,
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget _newest() {
    final t = T.of(context), isNews = _leftAt != null && _shown.lastOrNull?.id != _leftAt, ink = isNews ? t.accentText : t.text;
    return Press(
      onTap: () => _at.toEnd(isCalm: MediaQuery.disableAnimationsOf(context)),
      radius: T.touch / 2,
      ground: t.sheet,
      label: isNews ? L('มีข้อความใหม่ ไปข้อความล่าสุด', 'New message, go to the newest') : L('ไปข้อความล่าสุด', 'To the newest message'),
      child: Container(
        constraints: const BoxConstraints(minWidth: T.touch, minHeight: T.touch),
        padding: EdgeInsets.symmetric(horizontal: isNews ? 16 : 12),
        decoration: BoxDecoration(
          border: Border.all(color: t.ink(0.14)),
          borderRadius: BorderRadius.circular(T.touch / 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Sign(Icons.arrow_downward, 18, color: ink),
            if (isNews) Txt(L('ข้อความใหม่', 'New message'), Role.label.weigh(FontWeight.w600), color: ink),
          ],
        ),
      ),
    );
  }

  /// In the middle, and still to be read where there is little room.
  Widget _alone(Widget w) => Center(child: SingleChildScrollView(child: w));

  Widget _body(double width, double side) {
    final t = T.of(context), r = widget.row, s = widget.store, isEmpty = _shown.isEmpty && _c.ask == null && _c.work == null;
    if (r == null && s.isListed) {
      return _alone(
        Nothing(
          Icons.help_outline,
          L('แชทนี้ไม่อยู่แล้ว', 'This chat is not there any more'),
          L('pane ของมันปิดไปแล้ว หรือเริ่มเซสชันใหม่', 'Its pane was closed, or another session goes on in it'),
        ),
      );
    }
    // (once it was read, a problem is about what the person did: the text field says it)
    if (isEmpty && _c.isLoading && _c.problem != null) {
      final isOff = s.link.state == LinkState.offline;
      return _alone(
        Nothing(
          isOff ? Icons.wifi_off : Icons.sms_failed_outlined,
          isOff ? L('ยังโหลดแชทนี้ไม่ได้', 'This chat is not here yet') : L('เปิดแชทนี้ไม่ได้', 'This chat could not be opened'),
          isOff ? L('ต่อ Mac ได้เมื่อไหร่ ข้อความจะขึ้นเอง', 'The messages come as soon as your Mac answers.') : _c.problem!,
          button: isOff ? null : Pill(L('ลองอีกครั้ง', 'Try again'), () => unawaited(s.refresh().catchError((Object _) {})), kind: PillKind.ink),
        ),
      );
    }
    if (isEmpty && (_c.isLoading || r == null)) {
      // (late, so that a quick chat never blinks)
      return _isLate ? Center(child: Txt(L('กำลังเปิดแชท', 'Opening the chat'), Role.preview, color: t.text2)) : const SizedBox();
    }
    if (isEmpty) {
      return _alone(
        Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            children: [
              Face(r!.soul, size: 88),
              const SizedBox(height: 14),
              Txt(r.name, Role.heading, align: TextAlign.center),
              Txt(L('อยู่ที่ ${r.place}', 'At ${r.place}'), Role.body, color: t.text2, align: TextAlign.center),
              const SizedBox(height: 6),
              Txt(L('ยังไม่ได้คุยกันในแชทนี้', 'Nothing was said in this chat yet'), Role.small, color: t.text2, align: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return NotificationListener<Unfolds>(
      onNotification: (_) {
        _at.stay();
        return true;
      },
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (n) {
          if (n.depth == 0) _moved();
          return false;
        },
        child: LayoutBuilder(
          builder: (_, room) => SingleChildScrollView(
            controller: _at,
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.symmetric(horizontal: side),
            child: Center(
              child: Container(
                width: width,
                // a short chat stands at the end as well
                constraints: BoxConstraints(minHeight: room.maxHeight),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.stretch, children: _lane(t, width)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _lane(T t, double width) {
    final work = _c.work, ask = _c.ask, r = widget.row, color = r?.soul.color ?? 0xFF5B6472, isStill = r?.isSilent ?? false, last = _shown.lastOrNull;
    final made = <String, (Object, Widget)>{}, out = <Widget>[];
    for (final l in linesOf(_shown, newFrom: _c.newFrom)) {
      final b = l.bubble, isLast = identical(b, last), isLive = isLast && b.author == Author.oracle && (work != null || ask != null);
      final sign = (l, width, color, isLive, isStill, isLast, lang, _shown.length == 1);
      // (a transcript may have the same id twice)
      final key = made.containsKey(b.id) ? '${b.id} ${out.length}' : b.id, had = _made[key];
      final w = had != null && had.$1 == sign
          ? had.$2
          : RepaintBoundary(
              key: ValueKey(key),
              child: BubbleView(
                l,
                color: color,
                picture: widget.store.picture,
                width: width,
                isLive: isLive,
                isStill: isStill || ask != null,
                isOver: !isLast || work != null || ask != null,
                onSendAgain: () => unawaited(_c.sendAgain(b.id)),
                onRemove: () => _c.drop(b.id),
              ),
            );
      made[key] = (sign, w);
      out.add(w);
    }
    _made = made;
    return [
      // (as tall with older ones on their way as without)
      SizedBox(
        height: 44,
        child: Center(
          child: Txt(
            _isLoadingOlder
                ? L('กำลังเปิดข้อความเก่า', 'Loading older messages')
                : _c.hasOlder
                ? ''
                : L('จุดเริ่มต้นของแชท', 'The start of this chat'),
            Role.small,
            color: t.text2,
            lines: 1,
          ),
        ),
      ),
      ...out,
      if (last?.failure case final f? when ask == null && work == null)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FailureCard(f, color: color, onAgain: _again),
          ),
        ),
      // while it waits for the person it does nothing: its card says what it needs
      if (work != null && ask == null)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Row(
            spacing: 10,
            children: [
              SizedBox.square(
                dimension: 18,
                child: SpinArc(color: t.tint(color).name, isStill: isStill),
              ),
              Flexible(child: Txt(workLine(work), Role.preview, color: t.text2, lines: 2)),
            ],
          ),
        ),
      if (ask != null && r != null)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: AskView(ask, look: r.soul, place: r.place, isOff: widget.store.link.state != LinkState.online, onAnswer: (a) => _c.answer(ask, a)),
          ),
        ),
      const SizedBox(height: 16),
    ];
  }

  /// The words the failure stood in the way of, back into the field. Only the person sends them again. null: there are none, or others stand there
  VoidCallback? get _again {
    if (_c.draft.trim().isNotEmpty) return null;
    final mine = _shown.where((b) => b.author == Author.me && b.name == null && b.text.isNotEmpty).lastOrNull;
    return mine == null ? null : () => _c.draft.trim().isEmpty ? _c.draft = mine.text : null;
  }
}

/// A question that got no answer: what happened, and what helps.
class FailureCard extends StatefulWidget {
  const FailureCard(this.failure, {super.key, required this.color, this.onAgain});
  final Failure failure;
  final int color;
  final VoidCallback? onAgain;
  @override
  State<FailureCard> createState() => _FailureCardState();
}

class _FailureCardState extends State<FailureCard> {
  bool _isOpen = false;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), f = widget.failure, w = failWords(f);
    final ink = const {FailKind.limit, FailKind.stopped, FailKind.offline}.contains(f.kind) ? t.needs : t.danger;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: PaperCard(
        ring: ink.withValues(alpha: 0.45),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: ink.withValues(alpha: 0.13), shape: BoxShape.circle),
                  child: Icon(w.sign, size: 20, color: ink),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Txt(w.title, Role.name),
                      Txt(w.why, Role.preview, color: t.text2),
                    ],
                  ),
                ),
              ],
            ),
            if (_isOpen) SelectionArea(child: Txt(f.text, Role.code)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                // (nothing to add when it stands there already)
                if (f.text.isNotEmpty && f.text != w.why)
                  Pill(_isOpen ? L('ซ่อนรายละเอียด', 'Hide details') : L('รายละเอียด', 'Details'), () {
                    const Unfolds().dispatch(context);
                    setState(() => _isOpen = !_isOpen);
                  }),
                if (widget.onAgain != null)
                  Pill(L('เขียนข้อความเดิมอีกครั้ง', 'Write my message again'), widget.onAgain, kind: PillKind.tint, color: widget.color),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Where one reads: OracleKit/ChatScroll.swift in oc-next. At the end it stays at the end, whatever comes. Further up the same words stay
/// under the eyes, whether something comes below them or above. All of it is settled while the page is laid out, so nothing is seen to jump.
class TalkScroll extends ScrollController {
  TalkScroll() : super(keepScrollOffset: false);

  /// the person is at the end
  bool holds = true;
  bool isGoingDown = false;
  bool _growsAbove = false;
  VoidCallback? onMoved;

  /// What is new in the next picture stands over what is there.
  void growsAbove() => _growsAbove = true;

  /// Something opens under the finger: it opens downwards, also at the end.
  void stay() => holds = false;

  void toEnd({bool isCalm = true}) {
    if (!hasClients) return;
    final p = position, way = p.maxScrollExtent - p.pixels;
    void there() {
      if (!hasClients) return;
      holds = true;
      jumpTo(position.maxScrollExtent);
      onMoved?.call();
    }

    // a very long way is not shown: it would only blur past
    if (isCalm || way > 2400 || way <= 0) return there();
    unawaited(
      animateTo(p.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut).then((_) {
        // (a finger may have stopped it on the way)
        if (hasClients && p.maxScrollExtent - p.pixels < 48) there();
      }),
    );
  }

  void _went(double by, double left) {
    isGoingDown = by > 0;
    // the smallest pull upwards lets go of the end; coming near it takes hold again
    holds = by < 0 ? left < 4 : left < 48;
    onMoved?.call();
  }

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _TalkPosition(this, physics: physics, context: context, oldPosition: oldPosition);
}

class _TalkPosition extends ScrollPositionWithSingleContext {
  _TalkPosition(this.talk, {required super.physics, required super.context, super.oldPosition}) : super(keepScrollOffset: false);
  final TalkScroll talk;

  @override
  double setPixels(double newPixels) {
    final was = pixels, over = super.setPixels(newPixels);
    if (pixels != was) talk._went(pixels - was, maxScrollExtent - pixels);
    return over;
  }

  // (a wheel and the bar at the side go this way)
  @override
  void forcePixels(double value) {
    final was = pixels;
    super.forcePixels(value);
    if (pixels != was) talk._went(pixels - was, maxScrollExtent - pixels);
  }

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final had = hasContentDimensions ? this.maxScrollExtent : null;
    if (talk.holds) {
      correctPixels(maxScrollExtent);
    } else if (talk._growsAbove && had != null) {
      correctPixels(pixels + maxScrollExtent - had);
    } else if (had != null && maxScrollExtent < had && pixels >= maxScrollExtent - 1) {
      // what had been opened is closed again, and the end is back
      talk.holds = true;
    }
    talk._growsAbove = false;
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }
}
