import 'package:oc_next/door/wire.dart';
import 'package:oc_next/state/model.dart';

import 'fake_store.dart';

/// This one as it was, in another pane of herdr. '' : it sleeps.
ChatRow seated(ChatRow r, String pane, {String? room, String? id, bool isTwin = false}) {
  final b = r.body;
  return ChatRow(
    body: Body(
      id: id ?? b.id,
      session: b.session,
      target: b.target,
      user: b.user,
      host: b.host,
      hsession: b.hsession,
      pane: pane,
      title: b.title,
      agent: b.agent,
      status: b.status,
      cwd: b.cwd,
      room: room,
      isTwin: isTwin,
    ),
    soul: r.soul,
    name: r.name,
    place: r.place,
    state: pane.isEmpty
        ? ChatState.asleep
        : r.state == ChatState.asleep
        ? ChatState.awake
        : r.state,
    line: r.line,
    work: r.work,
    talked: r.talked,
    at: r.at,
    isSilent: r.isSilent,
  );
}

void sit(FakeStore s, String id, String pane, {String? room}) =>
    s.change(() => s.rows = [for (final r in s.rows) r.id == id ? seated(r, pane, room: room) : r]);

/// Each who is awake in a space of its own.
void alone(FakeStore s) => s.change(() => s.rows = [for (final (i, r) in s.rows.indexed) r.body.pane.isEmpty ? r : seated(r, 'w${100 + i}:p1')]);
