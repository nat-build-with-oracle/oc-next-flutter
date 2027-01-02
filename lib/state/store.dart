import 'package:flutter/foundation.dart';

import '../door/door.dart';
import '../door/wire.dart';
import 'model.dart';

/// Everything the screens may ask. `DoorStore` (door_store.dart) is the real one.
abstract interface class Store implements Listenable {
  /// who answers: what only a Mac with herdr can do is not offered with the other
  ServerKind get kind;
  Link get link;
  Hello? get mac;

  /// the Mac has told who there is
  bool get isListed;
  List<HostInfo> get hosts;

  /// [host]: only this computer. [words]: a search. [jobs]: side jobs (worktrees) too.
  Listing listing({String? host, String words = '', bool jobs = false});
  ChatRow? row(String id);

  /// the chat that stands open; it is always in the list
  String? get open;
  set open(String? id);

  /// The same object for the same chat, as long as the store lives.
  Conversation conversation(String id);

  /// a picture out of a transcript, by its src. Kept in memory, within reason
  Future<Uint8List> picture(String src);

  /// What the news told last of a page of its own: 'missions', 'oldMissions', 'canvases' (DoorNews.pages). null: this Mac is older than that.
  Object? told(String page);

  /// Asks the door for anything else, as DoorClient.ask and DoorClient.bytes do. Throws a DoorTrouble.
  Future<Object?> ask(String path, {Map<String, String> query = const {}, Object? body, int wait = 30});
  Future<Uint8List> bytes(String path, {Map<String, String> query = const {}, Uint8List? body, int wait = 60});

  Future<void> pin(String id, bool on);
  Future<void> wake(String id);

  /// Throws a DoorTrouble with the Mac's words ("it stirs: works") when something would stop with it, unless [anyway].
  Future<void> sleep(String id, {bool anyway = false});

  /// Nobody looks any more: the line is closed, and nothing runs until [comeBack].
  void rest();
  void comeBack();

  /// The person wants it looked at again now.
  Future<void> refresh();
  void dispose();
}

abstract interface class Conversation implements Listenable {
  String get id;

  /// nothing of it is here yet
  bool get isLoading;

  /// why it could not be read, or what was wrong with the last thing the person did
  String? get problem;
  void clearProblem();

  /// The newest ones, oldest first, with what is on its way at the end.
  List<Bubble> get bubbles;
  bool get hasOlder;
  Future<void> loadOlder();

  /// the first bubble the person has not read, when it was opened
  String? get newFrom;

  /// it works, and on this
  Work? get work;
  AskCard? get ask;
  Future<void> answer(AskCard card, AskAnswer a);

  String get draft;
  set draft(String words);
  List<Draft> get files;
  void addFile(String name, Uint8List bytes, {required bool isPicture});

  /// A large one: it stays at its [path], and goes to the Mac at once. [isCopy]: made for this app alone, and deleted when it is not needed
  void addPath(String name, String path, int size, {required bool isPicture, bool isCopy = false});
  void removeFile(String id);

  /// The draft and its files go. It shows at once as a bubble that is on its way; only while a large file is not at the Mac yet it stays in
  /// the field, and goes by itself when that is there.
  Future<void> send();

  /// Send was pressed, and a file is still on its way. Whoever changes the message takes the wish back.
  bool get sendsWhenUp;

  /// These words alone, and what the person is writing stays as it is. Its bubble; null: nothing goes out, and [problem] says why.
  String? say(String words);

  /// Only the person sends a message again that may have arrived.
  Future<void> sendAgain(String bubble);
  void drop(String bubble);

  /// Esc, in its terminal.
  Future<void> interrupt();
}
