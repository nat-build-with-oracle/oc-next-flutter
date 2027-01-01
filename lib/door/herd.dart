import 'wire.dart';

/// Everybody at one moment, as the Mac has told it so far.
class Herd {
  final Map<String, Body> bodies = {};
  Map<String, String> names = {};
  List<AccountState> accounts = [];
  Map<String, Face> faces = {};
  Map<String, String> pictures = {};
  Set<String> rest = {};
  List<Approval> asks = [];
  final Map<String, SavedLast> lasts = {};
  Map<String, Work> works = {};
  final Map<String, String> marks = {};
  List<String> pins = [];
  final Map<String, double> talked = {};
  final Map<String, String> titles = {};
  final Map<String, double> written = {};

  /// see [DoorNews.more]. What an older Mac never tells is not in it
  Map<String, Object> more = {};

  /// The Mac has told everything at least once.
  bool isListed = false;

  /// Takes in one line. Some of it brings only what is new, and some always comes whole: `works`, where a name that is missing says
  /// that the work has ended, and `faces`, `names`, `accounts`, `asks`, `rest` and `pins`.
  void take(DoorNews n) {
    if (n.isEmpty) return;
    if (n.isAll) {
      // (what the list says of a chat is not told again when this app has it: `lasts` stays)
      bodies.clear();
      works = {};
      marks.clear();
      isListed = true;
      asks = [];
      rest = {};
      more = {};
    }
    for (final b in n.bodies ?? const <Body>[]) {
      bodies[b.id] = b;
    }
    for (final id in n.gone ?? const <String>[]) {
      bodies.remove(id);
    }
    names = n.names ?? names;
    accounts = n.accounts ?? accounts;
    faces = n.faces ?? faces;
    pictures = n.pictures ?? pictures;
    rest = n.rest?.toSet() ?? rest;
    asks = n.asks ?? asks;
    works = n.works ?? works;
    pins = n.pins ?? pins;
    if (n.more.isNotEmpty) more = {...more, ...n.more};
    lasts.addAll(n.lasts ?? const {});
    marks.addAll(n.marks ?? const {});
    talked.addAll(n.talked ?? const {});
    titles.addAll(n.titles ?? const {});
    written.addAll(n.written ?? const {});
    if (n.isAll || n.gone != null) lasts.removeWhere((id, _) => !bodies.containsKey(id));
  }

  /// What this app has already, so that only the rest is sent.
  Map<String, double> get known => {
    for (final e in lasts.entries)
      if (e.value.v == 3) e.key: e.value.modified,
  };

  /// The line has been gone for a while: nobody knows any more who works there. Everything stays as it was, and counts as silent.
  void hush(double sinceMs) {
    accounts = [for (final a in accounts) a.isOk && a.silent == null ? a.silentSince(sinceMs) : a];
  }
}
