// (it comes with Flutter itself)
// ignore: depend_on_referenced_packages
import 'package:characters/characters.dart';

import '../door/wire.dart';
import '../words.dart';
import 'model.dart';
import 'steps.dart';

// A transcript as people read it: Transcript.swift and Writers.swift in oc-next. Pure functions, no state.

/// One turn of an oracle is one bubble: its answer, and everything it did on the way folded into steps.
///
/// [isWorking]: the last turn may go on, so a tool without a result still runs. Else it is over, whatever came of it.
List<Bubble> foldTranscript(List<Message> messages, {bool isWorking = false}) {
  final out = <Bubble>[];
  TurnFold? turn;
  void close({bool isOpen = false}) {
    if (turn?.bubble(isOpen: isOpen) case final b?) out.add(b);
    turn = null;
  }

  for (final (i, m) in messages.indexed) {
    final at = m.at == null ? null : DateTime.fromMillisecondsSinceEpoch(m.at!.round());
    // one without an id gets the same one again on the next reading
    final id = m.uuid ?? '${m.role}-${m.at?.round() ?? i}';
    switch (m.role) {
      case 'assistant' when m.model == '<synthetic>':
        close();
        final said = m.blocks.map((b) => b.text).nonNulls.join('\n');
        if (said.startsWith('No response requested')) continue;
        out.add(Bubble(id: id, author: Author.oracle, at: at, failure: failureOf(said)));
      case 'assistant':
        (turn ??= TurnFold(id, at)).add(m.blocks);
      case 'user':
        turn?.results(m.blocks.where((b) => b.type == 'tool_result'));
        final said = _person(m, id, at);
        if (said == null) continue;
        close();
        out.add(said);
      // the Mac's own: a part of the transcript that was not read
      case 'note':
        close();
        out.add(Bubble(id: id, author: Author.note, text: _note(m.blocks.firstOrNull?.text ?? '')));
    }
  }
  close(isOpen: isWorking);
  return out;
}

String _note(String s) => switch (s) {
  'stopped' => L('คุณหยุดคำตอบนี้', 'You stopped this answer'),
  'cut' => L('เก่ากว่านี้ยังไม่ได้โหลด', 'What came before is not loaded'),
  'gap' => L('ข้ามช่วงกลางที่ยาวมากไป', 'A long part in between is left out'),
  'summary' => L('ย่อบทสนทนาก่อนหน้านี้แล้ว คุยต่อได้เลย', 'The older part was summarised. Carry on.'),
  _ => s,
};

// ── a person's words ──

// Claude Code's own notes are tags from one end to the other. A person may begin with one: "<Button disabled> is not grey, why?"
const _tag = '([a-z]+([-_][a-z]+)+|channel)';
final _onlyTags = RegExp('^<$_tag[ >][\\s\\S]*</$_tag>\$');
final _pasted = RegExp(r'</?pasted_content[^<>\n]*>');
const _ownTags = ['system-reminder', 'local-command-stdout', 'local-command-caveat', 'task-notification', 'command-message'];

/// Without what stands between `<tag …>` and `</tag>`. By hand: a pattern looks for the end again from every beginning.
String _without(String s, String tag) {
  final out = StringBuffer(), end = '</$tag>';
  var from = 0;
  while (true) {
    final a = s.indexOf('<$tag', from), b = a < 0 ? -1 : s.indexOf(end, a);
    if (b < 0) break;
    out.write(s.substring(from, a));
    from = b + end.length;
  }
  return from == 0 ? s : (out..write(s.substring(from))).toString();
}

/// What a person typed, or null for the transcript's own notes and tool results.
Bubble? _person(Message m, String id, DateTime? at) {
  final files = [
    for (final b in m.blocks)
      if (b.type == 'image') Attached(name: L('รูป', 'Picture'), src: (b.src?.startsWith('shot:') ?? false) ? b.src : null, isPicture: true),
    // of a PDF a transcript tells only that there was one
    for (final b in m.blocks)
      if (b.type == 'document') const Attached(name: 'PDF'),
  ];
  var text = m.blocks.where((b) => b.type == 'text').map((b) => b.text).nonNulls.join('\n\n');
  if (_between(text, '<command-name>', '</command-name>') case final c?) {
    text = [c, _between(text, '<command-args>', '</command-args>') ?? ''].where((t) => t.isNotEmpty).join(' ');
  }
  if (text.contains('<')) {
    for (final t in _ownTags) {
      text = _without(text, t);
    }
    text = text.replaceAll(_pasted, '');
  }
  text = text.trim();
  if (text.startsWith('[Request interrupted by user')) return Bubble(id: id, author: Author.note, text: _note('stopped'), at: at);
  if (text.startsWith('This session is being continued from a previous conversation')) {
    return Bubble(id: id, author: Author.note, text: _note('summary'), at: at);
  }
  if (_onlyTags.hasMatch(text)) return null;
  text = _takeFiles(text, files);
  text = _numbered(text, files.any((f) => f.isPicture));
  if (text.isEmpty && files.isEmpty) return null;
  final hand = handOf(text);
  return Told(id: id, text: hand.words, at: at, files: files, hand: hand, length: text.characters.length);
}

String? _between(String s, String a, String b) {
  final x = s.indexOf(a);
  final y = x < 0 ? -1 : s.indexOf(b, x + a.length);
  return y < 0 ? null : s.substring(x + a.length, y).trim();
}

final _imageMark = RegExp(r'\[Image #\d+\]'), _imageMarksAhead = RegExp(r'^(\[Image #\d+\]\s*)+');

/// "[Image #7] what is this": Claude Code's own marks for pictures, numbered through the whole session. In front of the words they go, for
/// the pictures stand there; between the words they count the pictures of this message.
String _numbered(String s, bool hasPictures) {
  if (!hasPictures) return s;
  var n = 0;
  return s.replaceFirst(_imageMarksAhead, '').replaceAllMapped(_imageMark, (_) => '(${++n})');
}

const _attached = '(attached: ', _attachedFiles = 'Attached files: ';
final _staged = RegExp(r'^\d{14}-[a-z0-9]{5}-'), _picture = RegExp(r'\.(png|jpe?g|gif|webp|heic)$', caseSensitive: false);

/// Takes the files off the end of what was said: "(attached: path, path)", or "Attached files: path (name), …".
String _takeFiles(String text, List<Attached> files) {
  void add(String path) {
    final name = fileName(path).replaceFirst(_staged, '');
    files.add(Attached(name: name, isPicture: _picture.hasMatch(name)));
  }

  // (by hand: a pattern that begins with empty lines tries each of them, and fifty thousand took it ten seconds)
  void cutAt(int at) {
    while (at > 0 && text[at - 1] == '\n') {
      at--;
    }
    text = text.substring(0, at);
  }

  final a = text.endsWith(')') ? text.lastIndexOf(_attached) : -1;
  final paths = a < 0 ? '' : text.substring(a + _attached.length, text.length - 1);
  if (paths.isNotEmpty && !paths.contains(')')) {
    paths.split(',').map((p) => p.trim()).where((p) => p.isNotEmpty).forEach(add);
    cutAt(a);
  }
  final b = text.lastIndexOf(_attachedFiles), named = b < 0 ? '' : text.substring(b + _attachedFiles.length);
  if (named.isNotEmpty && !named.contains('\n')) {
    for (final one in named.split('), ')) {
      final end = one.lastIndexOf(' ('), path = (end < 0 ? one : one.substring(0, end)).trim();
      if (path.startsWith('/')) add(path);
    }
    cutAt(b);
  }
  // what the agent is told when there are files and no words
  return text == '(see the attached files)' ? '' : text;
}

// ── whose words ──

enum Writer { person, oracle, pane, skill, guest }

/// Who really wrote it, the computer it named, how a command ended, and the words without the mark that says so.
typedef Hand = ({Writer by, String name, String at, int code, String words});

final _handedOn = RegExp(r'\[⌘[^\]\n]{1,120}\]\s*');
final _guest = RegExp(r'\[guest: ([^\]\n]{1,40})\] \(invited by link, not your owner\)\n');
final _oracle = RegExp(r'\[([a-z][A-Za-z0-9]{0,24})([/._-][A-Za-z0-9._/-]{1,24})?\s*:\s*([^\]\n]{1,90})\]\s*');
final _pane = RegExp(r'PANE \w+:\w+ \(?([^\n]{0,160}?)\)? ?rc=(-?\d+)( in [\d.]+ ?m?s)?\s*');
final _skill = RegExp(r'Base directory for this skill: (\S+)\s*');
final _seat = RegExp(r'[,(]?\s*\bw\w+:p\w+.*$'), _letter = RegExp(r'\p{L}', unicode: true), _ending = RegExp(r'[ -][Oo]racle$');

/// Agents write to each other through the line of the person, and a transcript has no word for it: only how such a message begins tells.
Hand handOf(String text) {
  Hand by(Writer w, String name, Match m, {String at = '', int code = 0}) => (by: w, name: name, at: at, code: code, words: text.substring(m.end));
  if (_guest.matchAsPrefix(text) case final m?) {
    final lines = text.substring(m.end).split('\n');
    // each line of a friend begins with our own sign, so none of theirs passes for ours
    if (lines.every((l) => l.startsWith('>'))) {
      return (by: Writer.guest, name: m[1]!, at: '', code: 0, words: lines.map((l) => l.substring(l.startsWith('> ') ? 2 : 1)).join('\n'));
    }
  }
  // "[⌘J from studio home w1:p1 → session] …": typed by the person in another terminal, and handed on
  if (_handedOn.matchAsPrefix(text) case final m?) return by(Writer.person, '', m);
  // "[garden: Homekeeper Oracle, w4:p1] …". A computer's name is written small; "[Image: …]" is something else
  if (_oracle.matchAsPrefix(text) case final m?) {
    if (_sender(m[3]!) case final name?) return by(Writer.oracle, name, m, at: m[1]!);
  }
  if (_pane.matchAsPrefix(text) case final m?) return by(Writer.pane, m[1]!, m, code: int.tryParse(m[2]!) ?? 0);
  if (_skill.matchAsPrefix(text) case final m?) return by(Writer.skill, '/${fileName(m[1]!)}', m);
  return (by: Writer.person, name: '', at: '', code: 0, words: text);
}

/// "Homekeeper Oracle, w4:p1" is Homekeeper; "river-3d" is River 3d
String? _sender(String s) {
  final name = s.replaceFirst(_seat, '').split(',').first.trim();
  if (!_letter.hasMatch(name)) return null;
  final short = name.replaceFirst(_ending, '');
  return name.contains(' ') ? short : short.split('-').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase() + p.substring(1)).join(' ');
}

/// What came in on the person's line. [length]: of all of it, with the mark of its writer, for that is what the Mac counts.
class Told extends Bubble {
  Told({required super.id, required super.text, super.at, super.files, required this.hand, required this.length})
    : super(author: Author.me, name: _nameOf(hand));
  final Hand hand;
  final int length;

  static String? _nameOf(Hand h) => switch (h.by) {
    Writer.person => null,
    Writer.pane => [h.name.isEmpty ? L('เทอร์มินัล', 'Terminal') : h.name, if (h.code != 0) 'rc=${h.code}'].join(' · '),
    _ => h.name,
  };
}

// ── how far a chat was read ──

/// The mark of this bubble, as LastLine.id has it: `<uuid>·<length>`, so that an answer that grew is new again. A failure has only its id.
String markOf(Bubble b) => b.failure != null ? b.id : '${b.id}·${b is Told ? b.length : b.text.characters.length}';

/// The newest line someone can read, for a list.
LastLine? lastLineOf(List<Bubble> all) {
  final b = all.where((b) => b.author != Author.note).lastOrNull;
  if (b == null) return null;
  final id = markOf(b), words = oneLine(plain(b.text));
  if (b.failure case final f?) return LastLine(id: id, author: Author.oracle, text: oneLine(f.text), failed: true);
  if (b is Told && b.hand.by != Writer.person) {
    final h = b.hand;
    return switch (h.by) {
      Writer.skill => LastLine(id: id, author: Author.me, text: h.name),
      Writer.pane => LastLine(id: id, author: Author.oracle, name: h.name, text: h.code == 0 ? 'OK' : 'rc=${h.code}'),
      _ => LastLine(id: id, author: Author.oracle, name: h.name, text: words),
    };
  }
  // without words: its first file, else what it did last
  return LastLine(id: id, author: b.author, text: b.text.isNotEmpty ? words : oneLine(b.files.firstOrNull?.name ?? b.steps.lastOrNull?.title ?? ''));
}

/// Why there was no answer, from what Claude Code wrote.
Failure failureOf(String said) {
  final low = said.toLowerCase();
  bool has(List<String> any) => any.any(low.contains);
  return Failure(switch (low) {
    _ when has(['limit']) => FailKind.limit,
    _ when has(['log in', 'login', 'logged in', 'oauth', 'api key', '401']) => FailKind.login,
    _ when has(['model']) && has(['not exist', 'not available', 'access']) => FailKind.model,
    _ when has(['interrupted', 'aborted']) => FailKind.stopped,
    _ => FailKind.other,
  }, said);
}
