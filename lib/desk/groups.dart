import '../state/model.dart';
import '../words.dart';

/// How the page is put together. The same three as in Oracle Desk on the Mac.
enum DeskBy { computers, teams, works }

/// What a session does, as Oracle Desk counts it, in the order in which its ticks stand.
enum Doing { waits, works, finished, login, free, asleep }

Doing doingOf(ChatRow r) => switch (r.state) {
  ChatState.needsYou => Doing.waits,
  // (one that sleeps does nothing, however its last answer ended)
  ChatState.failed when r.body.pane.isEmpty => Doing.asleep,
  // nobody has to answer these one by one: their account has to log in again
  ChatState.failed => r.failure == FailKind.login ? Doing.login : Doing.waits,
  // (a computer that does not answer: nobody knows whether it still works)
  ChatState.working => r.isSilent ? Doing.free : Doing.works,
  ChatState.awake => r.isUnread ? Doing.finished : Doing.free,
  ChatState.asleep => Doing.asleep,
};

/// One row of the page, and who is in it.
class DeskGroup {
  const DeskGroup({required this.id, required this.title, required this.about, required this.rows, this.kind, this.isLost = false});
  final String id, title, about;
  final List<ChatRow> rows;

  /// the computer's own sign, where it is one
  final String? kind;
  final bool isLost;
}

/// Everybody, each once. Who waits stands first, then who works, and the last words decide among equals.
List<ChatRow> deskRows(Listing all) {
  final seen = <String>{},
      rows = [
        for (final c in [...all.needs, for (final s in all.all) ...s.chats, ...all.recent])
          if (seen.add(c.id)) c,
      ];
  return rows..sort(_order);
}

int _order(ChatRow a, ChatRow b) {
  final d = doingOf(a).index - doingOf(b).index;
  if (d != 0) return d;
  final when = (b.at ?? 0).compareTo(a.at ?? 0);
  return when != 0 ? when : a.id.compareTo(b.id);
}

/// Who cannot go on before somebody logs in again, in one row. null: nobody
DeskGroup? deskLogins(List<ChatRow> rows) {
  final all = rows.where((r) => doingOf(r) == Doing.login).toList();
  return all.isEmpty ? null : DeskGroup(id: 'logins', title: L('ต้องล็อกอินใหม่', 'Needs a new login'), about: _names(all.map((r) => r.body.host)), rows: all);
}

/// The one to read next: it has finished and nobody has read it. Not the one that stands [open]
ChatRow? deskUnread(List<ChatRow> rows, String? open) => rows.where((r) => r.id != open && doingOf(r) == Doing.finished).firstOrNull;

List<DeskGroup> deskGroups(List<ChatRow> rows, List<HostInfo> hosts, DeskBy by) {
  final found = <String, List<ChatRow>>{};
  for (final r in rows) {
    final b = r.body;
    // herdr's "default" is no team: every computer has one
    final key = switch (by) {
      DeskBy.computers => b.host,
      DeskBy.teams => b.hsession == 'default' ? '' : b.hsession,
      DeskBy.works => b.soul.contains('/') ? b.soul.split('/').first : '',
    };
    (found[key] ??= []).add(r);
  }
  if (by == DeskBy.computers) {
    for (final h in hosts) {
      found.putIfAbsent(h.host, () => []);
    }
  }
  final groups = [
    for (final MapEntry(key: k, value: v) in found.entries)
      if (hosts.where((h) => h.host == k).firstOrNull case final h when by == DeskBy.computers)
        DeskGroup(
          id: '${by.name}:$k',
          title: k,
          about: h?.isLost ?? false ? h?.failure ?? L('ไม่ตอบ', 'no answer') : _names(v.map((r) => r.body.hsession == 'default' ? '' : r.body.hsession)),
          rows: v,
          kind: h?.kind,
          isLost: h?.isLost ?? false,
        )
      else
        DeskGroup(
          id: '${by.name}:$k',
          title: k.isNotEmpty
              ? k
              : by == DeskBy.teams
              ? L('ไม่มีทีม', 'No team')
              : L('ไม่มี repository', 'No repository'),
          about: _names(v.map((r) => r.body.host)),
          rows: v,
        ),
  ];
  // the fullest first; what has no name and who does not answer last
  int last(DeskGroup g) => g.isLost || g.id.endsWith(':') ? 1 : 0;
  return groups..sort((a, b) {
    final l = last(a) - last(b);
    if (l != 0) return l;
    final n = b.rows.length - a.rows.length;
    return n != 0 ? n : a.title.compareTo(b.title);
  });
}

String _names(Iterable<String> all) => (all.where((n) => n.isNotEmpty).toSet().toList()..sort()).join(', ');
