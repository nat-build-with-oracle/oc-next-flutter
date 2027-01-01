import 'dart:convert';

// (it comes with Flutter itself)
// ignore: depend_on_referenced_packages
import 'package:characters/characters.dart';

import '../door/wire.dart';
import '../words.dart';
import 'model.dart';

// What an oracle does, step by step, and the one short line for each. TurnFold.swift and the second half of Transcript.swift.

/// A report this long is an answer of its own, also when tools ran after it: it is never folded away.
const _longSay = 600;

/// So much of what went in and came out is kept. The Mac cuts at the same letter, so what is that long is a piece of something longer.
const cutAt = 4000;

(String, bool) _piece(String s) => s.length < cutAt ? (s, false) : (cut(s, cutAt), s.characters.length >= cutAt);

/// A step of which only the beginning is here.
class CutStep extends Step {
  const CutStep({
    required super.id,
    required super.kind,
    super.state,
    super.tool,
    super.title,
    super.text,
    super.input,
    super.output,
    super.pictures,
    this.isTextCut = false,
    this.isInputCut = false,
    this.isOutputCut = false,
  });
  final bool isTextCut, isInputCut, isOutputCut;
}

/// One turn being read: blocks go in, the steps, the plan and the answer come out.
class TurnFold {
  TurnFold(this.id, this.at);
  final String id;
  final DateTime? at;
  final List<Step> _steps = [];
  final List<({String id, Todo todo})> _plan = [];

  /// words since the last tool: the answer, unless another tool follows
  String _tail = '';
  int _says = 0, _created = 0;

  void add(List<Block> blocks) {
    for (final b in blocks) {
      final text = b.text ?? '';
      switch (b.type) {
        case 'text' when text.isNotEmpty:
          _tail += (_tail.isEmpty ? '' : '\n\n') + text;
        case 'thinking' when text.isNotEmpty:
          final (words, isCut) = _piece(text);
          _steps.add(CutStep(id: '$id-t${_steps.length}', kind: StepKind.think, text: words, isTextCut: isCut));
        case 'tool_use' when b.name != null:
          _tool(b.id ?? '$id-${_steps.length}', b.name!, b.input);
      }
    }
  }

  void _tool(String tool, String name, Object? input) {
    if (_steps.any((s) => s.id == tool)) return;
    if (_tail.isNotEmpty) {
      _steps.add(Step(id: '$id-s${_says++}', kind: StepKind.say, text: _tail));
      _tail = '';
    }
    final given = input is Map ? input : const {};
    if (name == 'TodoWrite' && given['todos'] is List) {
      _plan.clear();
      for (final (i, t) in (given['todos'] as List).indexed) {
        if (t is Map) _plan.add((id: '$i', todo: Todo(_text(t['content']) ?? '', _todo(t['status']))));
      }
      return;
    }
    if (name == 'TaskCreate' && given['subject'] is String) {
      _plan.add((id: '${++_created}', todo: Todo(given['subject'] as String, TodoState.todo)));
      return;
    }
    if (name == 'TaskUpdate' && given['taskId'] != null) {
      final task = fieldLines(given['taskId']), i = _plan.indexWhere((t) => t.id == task);
      if (i >= 0 && given['status'] == 'deleted') {
        _plan.removeAt(i);
      } else if (i >= 0 && given['status'] is String) {
        _plan[i] = (id: task, todo: Todo(_plan[i].todo.text, _todo(given['status'])));
      }
      return;
    }
    final isBash = name == 'Bash';
    final (whole, isCut) = _piece(isBash ? _text(given['command']) ?? '' : fieldLines(input));
    _steps.add(
      CutStep(
        id: tool,
        kind: StepKind.tool,
        tool: name,
        title: stepTitle(name, input),
        state: StepState.running,
        input: whole.isEmpty ? null : bare(whole, isCommand: isBash),
        isInputCut: isCut,
      ),
    );
  }

  /// What came back from the tools.
  void results(Iterable<Block> blocks) {
    for (final b in blocks) {
      final i = _steps.lastIndexWhere((s) => s.id == b.toolUseId);
      if (i < 0) continue;
      final s = _steps[i], text = b.text ?? '';
      final (words, isCut) = _piece(text);
      _steps[i] = _with(
        s,
        // the answer to an oracle's own question comes back as a no with a reason
        !b.isError || s.tool == 'AskUserQuestion'
            ? StepState.ok
            : isRefusal(text)
            ? StepState.denied
            : StepState.failed,
        output: words.isEmpty ? null : words,
        isOutputCut: isCut,
        pictures: [
          for (final p in b.images ?? const <WireImage>[])
            if (p.src?.startsWith('shot:') ?? false) p.src!,
        ],
      );
    }
  }

  /// The answer: long reports written on the way, then the words after the last tool; with neither, the last words.
  String get answer {
    final says = _steps.where((s) => s.kind == StepKind.say).map((s) => s.text);
    final all = [...says.where((t) => t.length >= _longSay && t.characters.length >= _longSay), if (_tail.trim().isNotEmpty) _tail.trim()];
    return all.isEmpty ? says.lastOrNull ?? '' : all.join('\n\n');
  }

  /// [isOpen]: it may go on. A tool without a result is at work then, or waits for a yes; else it is over, whatever came of it.
  Bubble? bubble({bool isOpen = false}) {
    final words = answer;
    if (words.isEmpty && _steps.isEmpty && _plan.isEmpty) return null;
    return Bubble(
      id: id,
      author: Author.oracle,
      text: words,
      at: at,
      plan: [for (final t in _plan) t.todo],
      steps: [
        for (final s in _steps)
          // what is the answer already is not told twice
          if (s.kind != StepKind.say || !words.contains(s.text)) s.state == StepState.running && !isOpen ? _with(s, StepState.ok) : s,
      ],
    );
  }

  static Step _with(Step s, StepState state, {String? output, bool? isOutputCut, List<String>? pictures}) => CutStep(
    id: s.id,
    kind: s.kind,
    state: state,
    tool: s.tool,
    title: s.title,
    text: s.text,
    input: s.input,
    output: output ?? s.output,
    pictures: pictures ?? s.pictures,
    isTextCut: s is CutStep && s.isTextCut,
    isInputCut: s is CutStep && s.isInputCut,
    isOutputCut: isOutputCut ?? (s is CutStep && s.isOutputCut),
  );

  static TodoState _todo(Object? s) => switch (s) {
    'completed' => TodoState.done,
    'in_progress' => TodoState.doing,
    _ => TodoState.todo,
  };
}

/// What stands in the place of a result when a tool was not allowed to run: a no of the person, a request that waited too long or whose
/// turn was stopped, a no in the terminal, a rule of Claude Code.
bool isRefusal(String s) => const [
  'The human said no',
  'No answer in 15 minutes',
  'The turn was stopped',
  "The user doesn't want to ",
  'Permission to use ',
  'Permission for this ',
  'Claude requested permissions to ',
].any(s.startsWith);

/// One short line for a tool call: the command, the file, the search words.
String stepTitle(String tool, Object? input) {
  final i = input is Map ? input : const {};
  final file = _text(i['file_path']) ?? _text(i['notebook_path']) ?? _text(i['path']);
  final said = switch (tool) {
    'Bash' => _text(i['command']),
    'Read' || 'Edit' || 'Write' || 'MultiEdit' || 'NotebookEdit' => file == null ? null : fileName(file),
    'Grep' || 'Glob' => _text(i['pattern']),
    'WebFetch' => Uri.tryParse(_text(i['url']) ?? '')?.host,
    'WebSearch' || 'ToolSearch' => _text(i['query']),
    'Task' || 'Agent' => _text(i['description']),
    'Skill' => _text(i['skill']),
    'AskUserQuestion' => switch (i['questions']) {
      [final Map q, ...] => _text(q['question']),
      _ => null,
    },
    _ => file ?? _text(i['query']) ?? _text(i['description']) ?? _text(i['name']),
  };
  return oneLine(bare(said ?? '', isCommand: tool != 'AskUserQuestion'), 120);
}

/// What somebody does at this moment, in one short line: "Reads collar.log".
String workLine(Work w) => switch (w.kind) {
  DoingKind.think => L('กำลังคิด', 'Thinks'),
  DoingKind.write => L('กำลังตอบ', 'Writes the answer'),
  DoingKind.tool => [_now(w.tool ?? ''), w.detail ?? ''].where((t) => t.isNotEmpty).join(' '),
  null => L('กำลังทำงาน', 'Works'),
};

String _now(String tool) => switch (tool) {
  'Bash' => L('กำลังรัน', 'Runs'),
  'Read' => L('กำลังอ่าน', 'Reads'),
  'Edit' || 'MultiEdit' || 'NotebookEdit' => L('กำลังแก้', 'Edits'),
  'Write' => L('กำลังเขียน', 'Writes'),
  'Grep' || 'Glob' || 'ToolSearch' => L('กำลังค้น', 'Searches'),
  'WebFetch' || 'WebSearch' => L('กำลังดูเว็บ', 'Browses'),
  'Task' || 'Agent' || 'Workflow' => L('กำลังให้ผู้ช่วยทำ', 'A helper works on'),
  'AskUserQuestion' => L('กำลังถามคุณ', 'Asks you'),
  'Skill' => L('กำลังใช้ทักษะ', 'Uses skill'),
  '' => L('กำลังทำงาน', 'Works'),
  _ => _uses(tool.startsWith('mcp__') ? tool.split('_').where((p) => p.isNotEmpty).skip(1).firstOrNull ?? 'MCP' : tool),
};

String _uses(String what) => L('กำลังใช้ $what', 'Uses $what');

// ── words ──

String? _text(Object? v) => v is String ? v : null;

/// The last part of a path.
String fileName(String path) => path.split('/').lastWhere((p) => p.isNotEmpty, orElse: () => path);

/// Its first [n] letters, as a person counts them.
String cut(String s, int n) => s.length > n ? s.characters.take(n).toString() : s;

final _spaces = RegExp(r'\s+');

String oneLine(String s, [int max = 160]) {
  final t = s.replaceAll(_spaces, ' ').trim();
  return t.length > max && t.characters.length > max ? '${t.characters.take(max - 1)}…' : t;
}

final _code = RegExp(r'```[\s\S]*?(```|$)'), _table = RegExp(r'^[ \t]*\|.*\|[ \t]*$', multiLine: true);
final _link = RegExp(r'!?\[([^\]]{0,500})\]\([^)]{0,2000}\)');
final _opening = RegExp(r'^\s{0,3}(#{1,6}|>|[-*+]|\d+\.)\s+', multiLine: true), _marks = RegExp(r'[*_`|]{1,3}');

/// Markdown without its marks, for one line of a list. Code and tables say nothing in one line: the words around them do.
/// (One line never needs more than its first letters, and a pattern can take very long over many.)
String plain(String s) => cut(
  s.trimLeft(),
  20000,
).replaceAll(_code, ' ').replaceAll(_table, '').replaceAllMapped(_link, (m) => m[1]!).replaceAll(_opening, '').replaceAll(_marks, '').trim();

/// All that a tool was given, for reading: words as they are, and each field on a line of its own.
String fieldLines(Object? v) => switch (v) {
  null => '',
  final String s => s,
  final double n when n.isFinite && n == n.roundToDouble() && n.abs() < 1e21 => BigInt.from(n).toString(),
  final List<Object?> a => a.map((v) => v is String && v.contains(_parts) ? jsonEncode(v) : _beside(v)).join(', '),
  final Map<String, Object?> o => [for (final k in o.keys.toList()..sort()) '${inLine(k)}: ${_beside(o[k])}'].join('\n'),
  _ => '$v',
};

final _parts = RegExp(r'[,\n\r]');

/// Its line ends written out, for what has to stay one line.
String inLine(String s) => s.replaceAll('\n', '⟨U+000A⟩');

/// Beside a name or in a list: what is empty says so, and what has fields of its own stands further in. Words of several lines have a sign
/// before each, so none of them passes for a field.
String _beside(Object? v) => switch (v) {
  null => 'null',
  '' => '""',
  final List<Object?> a when a.isEmpty => '[]',
  final Map<String, Object?> o when o.isEmpty => '{}',
  final String s when s.contains('\n') => '\n${s.split('\n').map((l) => '| $l').join('\n')}',
  // (split at \n alone: any other line end is written out by [bare])
  Map<String, Object?>() => '\n${fieldLines(v).split('\n').map((l) => '  $l').join('\n')}',
  _ => fieldLines(v),
};

final _seen = RegExp(r'^[\x20-\x7E\t\n]*$');
final _format = RegExp(r'^\p{Cf}$', unicode: true), _emoji = RegExp(r'^\p{Emoji}$', unicode: true), _han = RegExp(r'^\p{Script=Han}$', unicode: true);
// Thai, Lao, Myanmar, Khmer: written without spaces, so a line may need a place to break
final _unspaced = RegExp(r'^[\u0E00-\u0EFF\u1000-\u109F\u1780-\u17FF]$');

/// Signs that draw nothing, or that turn the line around, let a command look like another one. Where a person decides by reading they are
/// written out: ⟨U+202E⟩. A command has no use for the odd spaces either: a shell takes them for a letter. (In other words they are common:
/// Thai text has them where a line may break.) [isAllowed]: a person says yes to it, be it a command or the words of a file.
String bare(String s, {bool isCommand = false, bool isAllowed = false}) {
  if (_seen.hasMatch(s)) return s;
  final all = s.runes.toList(), out = StringBuffer(), isStrict = isCommand || isAllowed;
  bool isA(RegExp what, int r) => what.hasMatch(String.fromCharCode(r));
  for (var i = 0; i < all.length; i++) {
    final r = all[i], before = i > 0 ? all[i - 1] : 0, after = i + 1 < all.length ? all[i + 1] : 0;
    final isHidden = switch (r) {
      0x9 || 0xA => false,
      0xD => i + 1 == all.length || after != 0xA,
      <= 0x1F || >= 0x7F && <= 0x9F || 0xAD || 0x61C || 0x180E || 0x200E || 0x200F => true,
      >= 0x2028 && <= 0x202E || >= 0x2060 && <= 0x206F || 0xFEFF || >= 0xFFF9 && <= 0xFFFB => true,
      // letters that draw nothing, and signs for another shape of the letter before them
      0x34F || 0x115F || 0x1160 || 0x17B4 || 0x17B5 || >= 0x180B && <= 0x180F || 0x2800 || 0x3164 || 0xFFA0 || >= 0xFE00 && <= 0xFE0D => true,
      // an emoji has a shape in colour and one in black; of a figure only the one in a box
      0xFE0E || 0xFE0F => before < 0x80 ? after != 0x20E3 : !isA(_emoji, before),
      // Japanese names are written with them
      >= 0xE0100 && <= 0xE01EF => isCommand || !isA(_han, before),
      >= 0xE0000 && <= 0xE0FFF => true,
      // half a letter: there is nothing to draw
      >= 0xD800 && <= 0xDFFF => true,
      // it holds an emoji together
      0x200D => isStrict && !(before == 0xFE0F || before > 0xFF && isA(_emoji, before)),
      0x200B => isCommand || isAllowed && !isA(_unspaced, before) && !isA(_unspaced, after),
      0xA0 || 0x200C => isStrict,
      0x1680 || >= 0x2000 && <= 0x200A || 0x202F || 0x205F || 0x3000 => isCommand,
      _ => isStrict && r > 0xFF && isA(_format, r),
    };
    isHidden ? out.write('⟨U+${r.toRadixString(16).toUpperCase().padLeft(4, '0')}⟩') : out.writeCharCode(r);
  }
  return out.toString();
}
