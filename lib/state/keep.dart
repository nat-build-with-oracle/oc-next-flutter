import 'dart:convert';
import 'dart:io';

import '../door/herd.dart';
import '../door/wire.dart';

/// Where a few texts outlive the app: the list as it was last, drafts, and words that did not go out. Never the key of the door.
///
/// Each Mac has one of its own ([of]): nothing of one ever reaches another, and whoever comes back to a Mac finds the drafts for it.
abstract class Keep {
  Future<String?> read(String name);

  /// An empty [text] takes the name away.
  /// false: it could not be written, and what stood there before still stands there.
  Future<bool> write(String name, String text);

  /// The one of this Mac. The address is enough to tell: a Mac that only has a new key still gets the drafts that were written for it.
  Keep of(Uri mac);

  /// All of it, and that of every Mac with it.
  Future<void> clear();
}

/// A Keep for as long as a store uses it: what a store that is gone still wants to write would stand in the place of the next one.
class LentKeep implements Keep {
  LentKeep(this._own);
  final Keep _own;
  bool isBack = false;

  @override
  Future<String?> read(String name) => _own.read(name);
  @override
  Future<bool> write(String name, String text) async => !isBack && await _own.write(name, text);
  @override
  Keep of(Uri mac) => LentKeep(_own.of(mac));
  @override
  Future<void> clear() async => isBack ? null : await _own.clear();
}

class MemoryKeep implements Keep {
  final Map<String, String> all = {};
  final Map<Uri, MemoryKeep> macs = {};

  @override
  MemoryKeep of(Uri mac) => macs[mac] ??= MemoryKeep();

  @override
  Future<String?> read(String name) async => all[name];

  @override
  Future<bool> write(String name, String text) async {
    text.isEmpty ? all.remove(name) : all[name] = text;
    return true;
  }

  @override
  Future<void> clear() async {
    all.clear();
    for (final m in macs.values) {
      await m.clear();
    }
  }
}

class _Turns {
  Future<void> last = Future.value();
}

/// A file for each name, in one folder.
class FileKeep implements Keep {
  FileKeep(Directory folder) : this._(folder, _Turns());
  FileKeep._(this.folder, this._turns);
  final Directory folder;

  /// one line for all of them: whoever clears the whole comes after what a single Mac still had to write
  final _Turns _turns;

  @override
  FileKeep of(Uri mac) => FileKeep._(Directory('${folder.path}/at ${Uri.encodeComponent('${mac.host} ${mac.port}')}'), _turns);

  // the name of an oracle may have a slash in it
  File _file(String name) => File('${folder.path}/${Uri.encodeComponent(name)}');

  @override
  Future<String?> read(String name) async {
    await _turns.last;
    try {
      return await _file(name).readAsString();
    } on FileSystemException {
      return null;
    }
  }

  /// One after the other, and each in one step: an app that is ended in the middle leaves the file as it was.
  @override
  Future<bool> write(String name, String text) {
    final done = _turns.last.then((_) => _write(name, text));
    _turns.last = done;
    return done;
  }

  Future<bool> _write(String name, String text) async {
    try {
      final f = _file(name);
      if (text.isEmpty) {
        if (await f.exists()) await f.delete();
        return true;
      }
      await folder.create(recursive: true);
      final next = File('${f.path}.new');
      await next.writeAsString(text, flush: true);
      await next.rename(f.path);
      return true;
    } on FileSystemException {
      // (a full disk: the app goes on, and only forgets)
      return false;
    }
  }

  @override
  Future<void> clear() => _turns.last = _turns.last.then((_) async {
    try {
      if (await folder.exists()) await folder.delete(recursive: true);
    } on FileSystemException {
      // (somebody holds a file of it: it goes the next time)
    }
  });
}

/// Where the words of the Macs lie: below "kept", which AppDelegate.swift keeps out of the backups of an iPhone. That mark is on the folder,
/// so nobody may ever delete it: [FileKeep.clear] takes away only what is in it.
Future<Directory> keptFolder(String own) async {
  final old = Directory('$own/mac'), now = Directory('$own/kept/mac');
  try {
    // (the first version had it outside)
    if (await old.exists() && !await now.exists()) {
      await now.parent.create(recursive: true);
      await old.rename(now.path);
    }
  } on FileSystemException {
    // (the Mac tells the list again)
  }
  return now;
}

// ── the list ──

/// The list as it is now, in the words of the Mac's first line, so that the same reader takes it in again. Nobody knows at the next start who
/// works then or what somebody asks, so that stays out.
String herdToText(Herd h) => jsonEncode({
  'isAll': true,
  'bodies': [for (final b in h.bodies.values) _body(b)],
  'names': h.names,
  'accounts': [for (final a in h.accounts) _account(a)],
  'faces': {
    for (final e in h.faces.entries) e.key: {'emoji': e.value.emoji, 'color': e.value.color},
  },
  'pictures': h.pictures,
  'rest': h.rest.toList(),
  'lasts': {for (final e in h.lasts.entries) e.key: _last(e.value)},
  'marks': h.marks,
  'pins': h.pins,
  'talked': h.talked,
  'titles': h.titles,
  'written': h.written,
});

/// false: nothing was kept, or nobody can read it.
bool herdFromText(Herd h, String? text) {
  if (text == null) return false;
  try {
    if (jsonDecode(text) case final Json j) {
      h.take(DoorNews.read(j));
      return true;
    }
  } catch (_) {
    // (the Mac tells it again in a moment)
  }
  return false;
}

Json _body(Body b) => {
  'id': b.id,
  'session': b.session,
  'account': {'target': b.target},
  'user': b.user,
  'host': b.host,
  'hsession': b.hsession,
  'pane': b.pane,
  'name': ?b.name,
  'title': b.title,
  'agent': b.agent,
  'status': b.status == 'working' || b.status == 'blocked' ? 'idle' : b.status,
  'cwd': b.cwd,
  'size': b.size,
  'changed': b.changed,
  'slept': ?b.slept,
  'seat': ?b.seat,
  'room': ?b.room,
  'isTwin': b.isTwin,
};

Json _account(AccountState a) => {
  'account': {'target': a.target},
  'user': a.user,
  'host': a.host,
  'answer': a.isOk
      ? {'ok': <String, Object>{}}
      : a.failure == null
      ? {'asking': <String, Object>{}}
      : {
          'failed': {'_0': a.failure},
        },
  'silent': ?a.silent,
  'kind': ?a.kind,
  'sessions': ?a.sessions,
};

Json _line(LastLine l) => {'id': l.id, 'author': l.author.name, 'text': l.text, 'name': ?l.name, 'failed': l.failed};

Json _last(SavedLast l) => {
  'modified': l.modified,
  'last': _line(l.last),
  'ids': ?l.ids,
  'hand': ?l.hand,
  'reply': ?l.reply,
  if (l.answer case final a?) 'answer': _line(a),
  'direct': ?l.direct,
  'at': ?l.at,
  'v': ?l.v,
};
