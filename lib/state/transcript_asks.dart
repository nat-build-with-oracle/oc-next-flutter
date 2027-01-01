import 'dart:convert';
import 'dart:math';

import '../door/wire.dart';
import '../words.dart';
import 'model.dart';
import 'steps.dart';

// What waits for a person, as a card: the asks of Transcript.swift, Loading.swift and Engine.swift in oc-next.

/// A tool that waits for a yes. [chat]: where it stands, when that is not its session.
///
/// When an oracle asks something itself (AskUserQuestion), the card is that question: its kind is a menu, and [AskCard.approval] is set, for
/// the answer goes to the approval as a no whose reason says it ([reasonFor]). It may ask several things, one card after the other: [said] has
/// what [replyTo] made of the answers so far, and when all are answered the card is no menu any more.
AskCard cardOfApproval(Approval a, {String? chat, List<String> said = const []}) {
  final at = DateTime.fromMillisecondsSinceEpoch(a.at.round()), where = chat ?? a.session ?? '';
  final input = a.input, n = said.length;
  if (a.tool == 'AskUserQuestion' && input is Map) {
    final all = input['questions'];
    final q = all is List && n < all.length ? all[n] : null;
    if (q case {'question': final String text} when text.isNotEmpty) {
      final options = <MenuOption>[
        for (final (i, o) in (q['options'] is List ? q['options'] as List : const []).indexed)
          if (o is Map ? o['label'] : o case final String label)
            MenuOption(
              n: i + 1,
              label: bare(label),
              sub: switch (o) {
                {'description': final String d} => bare(d),
                _ => null,
              },
            ),
      ];
      final own = q['multiSelect'] == true ? L('หลายข้อ หรือตอบเอง', 'Several, or my own words') : L('ตอบเอง', 'My own words');
      options.add(MenuOption(n: (options.lastOrNull?.n ?? 0) + 1, label: own, isText: true));
      return AskCard(
        id: n == 0 ? a.id : '${a.id}·$n',
        kind: AskKind.menu,
        chat: where,
        tool: a.tool,
        question: '${(all as List).length > 1 ? '${n + 1}/${all.length} · ' : ''}${bare(text)}',
        options: options,
        approval: a,
        at: at,
      );
    }
  }
  return AskCard(id: a.id, kind: AskKind.approval, chat: where, tool: a.tool, detail: _wanted(a.tool, input), approval: a, at: at);
}

/// All that a tool was given, by its own fields: the command or the file first, old words behind "- " and new ones behind "+ ", and last what
/// has no place of its own. Every line of a file's words has such a sign, so none of them passes for a field or for the file's name.
String _wanted(String tool, Object? input) {
  final out = <String>[];
  void add(String text, {bool isCommand = false, String sign = ''}) {
    if (text.isEmpty) return;
    final t = bare(text, isCommand: isCommand, isAllowed: true);
    out.add(sign.isEmpty ? t : t.split('\n').map((l) => '$sign$l').join('\n'));
  }

  if (input is! Map) {
    add(fieldLines(input));
    return out.join('\n');
  }
  final left = Map<String, Object?>.from(input);
  // what is there and empty stays behind, and is said at the end: an empty file is a change too
  String take(String field) {
    final t = fieldLines(left[field]);
    if (t.isNotEmpty) left.remove(field);
    return t;
  }

  void change(Map<String, Object?> from) {
    final before = fieldLines(from['old_string']), after = fieldLines(from['new_string']);
    if (before.isEmpty && after.isEmpty) return;
    from
      ..remove('old_string')
      ..remove('new_string');
    add(before, sign: '- ');
    add(after, sign: '+ ');
  }

  // a path or an address is one line, whatever it has in it
  void place(String field) => add(inLine(take(field)), isCommand: true);

  // switches that are off, and off is how they always are, say nothing. Any other field is shown, also one that is off or empty
  void rest(Map<String, Object?> all, [List<String> usual = const []]) => add(
    fieldLines({
      for (final e in all.entries)
        if (!(e.value == false && usual.contains(e.key))) e.key: e.value,
    }),
  );

  switch (tool) {
    case 'Bash':
      add(take('command'), isCommand: true);
      // what it says about the command, and how long that may take, decide nothing
      take('description');
      take('timeout');
      rest(left, const ['run_in_background', 'dangerouslyDisableSandbox']);
    case 'Write':
      place('file_path');
      add(take('content'), sign: '+ ');
      rest(left);
    case 'Edit':
      place('file_path');
      change(left);
      rest(left, const ['replace_all']);
    case 'NotebookEdit':
      place('notebook_path');
      add(take('new_source'), sign: '+ ');
      rest(left);
    case 'MultiEdit':
      place('file_path');
      if (left['edits'] case final List<Object?> edits when edits.every((e) => e is Map)) {
        left.remove('edits');
        for (final e in edits) {
          final one = Map<String, Object?>.from(e as Map);
          change(one);
          rest(one, const ['replace_all']);
        }
      }
      rest(left);
    case 'WebFetch':
      place('url');
      rest(left);
    default:
      rest(left);
  }
  return out.join('\n');
}

/// A question that stands in a terminal. The same question has the same id, also after a new start and when its lines break at another
/// space. One space more or less inside a line is another question: "rm -rf build/" and "rm -rf build /".
AskCard cardOfMenu(String chat, Menu m) {
  // (a yes there lets a command run: nothing in it may stay unseen)
  String seen(String s) => bare(s, isAllowed: true);
  final told = _clock(m.question), question = told.lines.map(seen).join('\n'), now = DateTime.now();
  final options = [for (final o in m.options) MenuOption(n: o.n, label: seen(o.label), sub: o.sub == null ? null : seen(o.sub!), isText: o.isText, on: o.on)];
  final left = m.left ?? told.left;
  return AskCard(
    id: 'menu:$chat:${_sum('$question ${options.map((o) => '${o.n}${o.label}').join()}'.replaceAll(RegExp(r'\s+'), ' ').trim())}',
    kind: AskKind.menu,
    chat: chat,
    question: question,
    options: options,
    until: left == null ? null : now.add(Duration(seconds: left)),
    at: now,
    menu: m,
  );
}

/// A few letters that stand for a text, the same on every start (FNV-1a).
String _sum(String s) => utf8.encode(s).fold(2166136261, (h, b) => ((h ^ b) * 16777619) & 0xFFFFFFFF).toRadixString(36);

final _countdown = RegExp(r'^⚠ ?Claude Code will automatically \w+ this \w+ in (\d+):(\d\d), to avoid holding up an unattended session\.?$');
final _minutes = RegExp(r'\b\d+:\d\d\b');

/// Some questions count down to a no of their own, in a line that is another one every second. It is no part of what is asked: with it, no
/// answer would ever be for the question that stands there now. Words we do not know stay, without their time.
({List<String> lines, int? left}) _clock(List<String> lines) {
  final at = lines.lastIndexWhere((l) => l.startsWith('⚠'));
  if (at < 0) return (lines: lines, left: null);
  // on a narrow terminal it takes several lines
  for (var end = at + 1; end <= min(lines.length, at + 6); end++) {
    final m = _countdown.firstMatch(lines.sublist(at, end).join(' '));
    if (m != null) return (lines: [...lines.take(at), ...lines.skip(end)], left: int.parse(m[1]!) * 60 + int.parse(m[2]!));
  }
  return (lines: [...lines.take(at), for (final l in lines.skip(at)) l.replaceAll(_minutes, '…')], left: null);
}

// ── what the oracle reads ──

/// One question and what the person said to it. null: no answer to it.
String? replyTo(AskCard card, AskAnswer a) {
  String label(int n) => card.options.where((o) => o.n == n).firstOrNull?.label ?? '';
  final said = switch (a) {
    Choose(:final option, :final text) => text ?? label(option),
    ChooseSeveral(:final options, :final text) => [
      for (final n in options)
        if (text == null || !card.options.any((o) => o.n == n && o.isText)) label(n),
      ?text,
    ].join(', '),
    _ => null,
  };
  return said == null ? null : '${card.question}\nAnswer: $said';
}

/// The reason that goes with a no. To an oracle's own question every answer is a no whose reason says it, for a yes would bring it nothing;
/// [said]: the replies before this one. With any other tool: why the person said no. null: nothing to say, or a menu of a terminal.
String? reasonFor(AskCard card, AskAnswer a, {List<String> said = const []}) {
  final asked = card.approval;
  if (asked == null) return null;
  // alone, the words would pass for something the command said
  if (card.kind == AskKind.approval) return a is Deny && a.reason != null ? 'The human said no: ${a.reason}' : null;
  final reply = replyTo(card, a), all = [...said, ?reply];
  if (all.isEmpty) return 'The person did not want to answer this question.';
  final isMore = reply == null || cardOfApproval(asked, said: all).kind == AskKind.menu;
  return 'The person answered in the app. This is not a refusal: go on with the answer.\n\n'
      '${[...all, if (isMore) 'The person left the other questions open.'].join('\n\n')}';
}
