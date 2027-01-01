import 'dart:typed_data';

import '../door/trouble.dart';
import '../door/wire.dart';

// The shapes the screens draw. Nothing here knows how they came about.

enum LinkState { connecting, online, offline }

class Link {
  const Link(this.state, [this.trouble]);
  final LinkState state;

  /// why there is no line
  final DoorTrouble? trouble;
}

/// What a chat does, in the order in which it matters.
enum ChatState { needsYou, failed, working, awake, asleep }

/// One chat: one oracle in one place.
class ChatRow {
  const ChatRow({
    required this.body,
    required this.soul,
    required this.name,
    required this.place,
    required this.state,
    this.line = '',
    this.lineAuthor = Author.oracle,
    this.work,
    this.isUnread = false,
    this.isPinned = false,
    this.talked = 0,
    this.at,
    this.isSilent = false,
    this.failure,
  });
  final Body body;
  final SoulLook soul;

  /// the oracle's name; where it is ("attic", "garden ada", with its side job when it is one)
  final String name, place;
  final ChatState state;

  /// the second line: what it asks, what it does, or what was said last
  final String line;
  final Author lineAuthor;
  final Work? work;
  final bool isUnread, isPinned;

  /// when the person wrote there last, ms; 0 for never
  final double talked;

  /// when something was said there last, ms
  final double? at;

  /// its computer does not answer for 45 seconds or more: shown as it was, dimmed, and nothing turns
  final bool isSilent;

  /// why its last answer failed, when it did
  final FailKind? failure;
  String get id => body.id;
}

/// How an oracle looks. The colour is worked out by the store: the Mac's own one, or the one that belongs to its name.
class SoulLook {
  const SoulLook({required this.id, required this.name, required this.color, required this.letters, this.emoji, this.picture});
  final String id, name;

  /// 0xFFRRGGBB
  final int color;
  final String letters;
  final String? emoji;
  final Uint8List? picture;
}

/// One oracle with everywhere it is.
class SoulRow {
  const SoulRow({required this.look, required this.chats});
  final SoulLook look;
  final List<ChatRow> chats;
  bool get isWorking => chats.any((c) => c.state == ChatState.working && !c.isSilent);
}

/// One computer, over the list.
class HostInfo {
  const HostInfo({required this.host, this.kind, this.isLost = false, this.failure, this.needsYou = false, this.working = 0, this.chats = 0});
  final String host;
  final String? kind, failure;
  final bool isLost, needsYou;
  final int working, chats;
}

/// The whole list at one moment. [found] stands alone while somebody searches.
class Listing {
  const Listing({this.needs = const [], this.recent = const [], this.all = const [], this.found});
  final List<ChatRow> needs, recent;
  final List<SoulRow> all;
  final List<ChatRow>? found;
}

// ── a chat ──

enum StepKind { think, say, tool }

enum StepState { running, ok, failed, denied }

/// One thing an oracle did on the way to its answer.
class Step {
  const Step({
    required this.id,
    required this.kind,
    this.state = StepState.ok,
    this.tool,
    this.title = '',
    this.text = '',
    this.input,
    this.output,
    this.pictures = const [],
  });
  final String id;
  final StepKind kind;
  final StepState state;

  /// Bash, Read, Edit, mcp__x__y
  final String? tool;

  /// one short line: the command, the file, the search words
  final String title;

  /// what it thought or said
  final String text;
  final String? input, output;

  /// `src` of pictures, for Store.picture
  final List<String> pictures;
}

enum TodoState { todo, doing, done }

class Todo {
  const Todo(this.text, this.state);
  final String text;
  final TodoState state;
}

enum FailKind { limit, login, model, stopped, offline, other }

class Failure {
  const Failure(this.kind, this.text);
  final FailKind kind;
  final String text;
}

/// A picture or a file with a message. [src]: for Store.picture, when it can be looked at.
class Attached {
  const Attached({required this.name, this.src, this.bytes, this.isPicture = false, this.progress});
  final String name;
  final String? src;
  final Uint8List? bytes;
  final bool isPicture;

  /// 0 to 1, while a large one is on its way to the Mac
  final double? progress;
}

enum Delivery { sent, sending, notSent }

/// One message as it is shown.
class Bubble {
  const Bubble({
    required this.id,
    required this.author,
    this.name,
    this.text = '',
    this.at,
    this.files = const [],
    this.steps = const [],
    this.plan = const [],
    this.failure,
    this.delivery = Delivery.sent,
    this.took,
  });
  final String id;
  final Author author;

  /// who, when another agent wrote it and not the person: then it is one quiet line that opens, never a bubble on the person's side
  final String? name;

  /// Markdown
  final String text;
  final DateTime? at;
  final List<Attached> files;
  final List<Step> steps;
  final List<Todo> plan;
  final Failure? failure;
  final Delivery delivery;
  final Duration? took;
}

enum AskKind { approval, menu }

/// A question that waits for the person. Nobody answers it for somebody else.
class AskCard {
  const AskCard({
    required this.id,
    required this.kind,
    required this.chat,
    this.tool,
    this.detail = '',
    this.question = '',
    this.options = const [],
    this.until,
    this.approval,
    this.menu,
    this.at,
  });
  final String id;
  final AskKind kind;

  /// the chat it stands in
  final String chat;

  /// an approval: which tool, and all of what it wants to do, with hidden signs written out
  final String? tool;
  final String detail;
  final String question;
  final List<MenuOption> options;
  final DateTime? until, at;
  final Approval? approval;
  final Menu? menu;
  bool get isSeveral => options.any((o) => o.on != null);
}

sealed class AskAnswer {
  const AskAnswer();
}

class Allow extends AskAnswer {
  const Allow({this.always = false});
  final bool always;
}

class Deny extends AskAnswer {
  const Deny([this.reason]);
  final String? reason;
}

class Choose extends AskAnswer {
  const Choose(this.option, [this.text]);
  final int option;
  final String? text;
}

class ChooseSeveral extends AskAnswer {
  const ChooseSeveral(this.options, [this.text]);
  final List<int> options;
  final String? text;
}

class CancelAsk extends AskAnswer {
  const CancelAsk();
}

/// A file that lies in the text field. A small one is here as a whole and goes with the words. A larger one stays where it lies on this
/// device and goes ahead, as soon as it was picked: nobody holds it in memory.
class Draft {
  const Draft({required this.id, required this.name, required Uint8List this.bytes, required this.isPicture})
    : path = null,
      _size = null,
      isCopy = false,
      sent = null,
      progress = null,
      hasFailed = false;
  const Draft.at(
    String this.path, {
    required this.id,
    required this.name,
    required int size,
    required this.isPicture,
    this.isCopy = false,
    this.sent,
    this.progress,
    this.hasFailed = false,
  }) : bytes = null,
       _size = size;
  final String id, name;
  final Uint8List? bytes;
  final String? path;
  final int? _size;
  final bool isPicture;

  /// what lies there was made for this app by the picker of a phone. Only such a one is ever deleted
  final bool isCopy;

  /// as the Mac called it, when it is there
  final String? sent;

  /// 0 to 1. null: it waits, or nobody can tell
  final double? progress;

  /// it did not get there, and the next Send tries it again
  final bool hasFailed;

  int get size => _size ?? bytes!.length;

  /// Words may take it along: it is at the Mac, or small enough to go with them.
  bool get isReady => bytes != null || sent != null;

  /// One that stays at its [path], as it gets on.
  Draft goes({String? sent, double? progress, bool hasFailed = false}) =>
      Draft.at(path!, id: id, name: name, size: size, isPicture: isPicture, isCopy: isCopy, sent: sent, progress: progress, hasFailed: hasFailed);
}
