import '../state/missions.dart';
import '../words.dart';
import 'bubble.dart' show dayWords, hourWords;

// The times of a mission in words: Moment in MissionView.swift. [now] is for the tests.

DateTime _date(double ms) => DateTime.fromMillisecondsSinceEpoch(ms.toInt());
bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// "22:41" today, "Yesterday 22:41", "21 Dec 22:41"
String missionAt(double ms, {DateTime? now}) {
  final d = _date(ms), n = now ?? DateTime.now();
  return _isSameDay(d, n) ? hourWords(d) : dayWords(d, now: n);
}

String _long(double ms) {
  final n = (ms / 60000).round().clamp(1, 1 << 40);
  return n < 60 ? L('$n นาที', '$n min') : L('${n ~/ 60} ชม. ${n % 60} นาที', '${n ~/ 60} h ${n % 60} min');
}

/// "22:41 – 22:58 · 17 min". One that goes on says first how long it has been at it.
String? spanWords(Stamps? s, MissionState state, {DateTime? now}) {
  final n = now ?? DateTime.now();
  String at(double ms) => missionAt(ms, now: n);
  return switch ((s?.began, s?.ended)) {
    (final b?, final e?) => '${at(b)} – ${_isSameDay(_date(b), _date(e)) ? hourWords(_date(e)) : at(e)} · ${_long(e - b)}',
    (final b?, null) when state == MissionState.now => L(
      'ทำมา ${_long(n.millisecondsSinceEpoch - b)} · ตั้งแต่ ${at(b)}',
      'at it for ${_long(n.millisecondsSinceEpoch - b)} · since ${at(b)}',
    ),
    (final b?, null) => L('เริ่ม ${at(b)}', 'since ${at(b)}'),
    (null, final e?) => L('เสร็จ ${at(e)}', 'through at ${at(e)}'),
    _ => null,
  };
}

/// In a few words, for a row. null: nobody knows when.
String? clockWords(MissionItem x, {DateTime? now}) {
  String at(double ms) => missionAt(ms, now: now);
  final told = x.told, seen = x.seen, began = told?.began ?? seen?.began;
  final ended = x.state == MissionState.done ? seen?.ended ?? told?.ended : null;
  // (each clock is its own: an end of one before the beginning of the other is no span)
  if (began != null) {
    return spanWords(
      Stamps(began: began, ended: ended != null && ended < began ? null : ended),
      x.state,
      now: now,
    );
  }
  if (told?.asked case final a?) return L('สั่ง ${at(a)}', 'asked ${at(a)}') + (ended == null ? '' : L(' → เสร็จ ${at(ended)}', ' → through ${at(ended)}'));
  if (ended != null) return L('เสร็จ ${at(ended)}', 'through at ${at(ended)}');
  return seen?.added == null ? null : L('เพิ่ม ${at(seen!.added!)}', 'added ${at(seen.added!)}');
}

/// When it shall be through, as long as it is not.
({String words, bool isLate})? dueWords(MissionItem x, {DateTime? now}) {
  final due = x.told?.due, n = now ?? DateTime.now();
  if (x.state == MissionState.done || due == null) return null;
  final isLate = _date(due).isBefore(n), at = missionAt(due, now: n);
  return (words: isLate ? L('เลยกำหนด $at', 'was due $at') : L('กำหนด $at', 'due $at'), isLate: isLate);
}

/// So many minutes lie between what was told and what was seen, when that is more than ten.
int? minutesApart(Stamps? told, Stamps? seen) {
  var most = 0.0;
  for (final (a, b) in [(told?.began, seen?.began), (told?.ended, seen?.ended)]) {
    if (a != null && b != null && (a - b).abs() > most) most = (a - b).abs();
  }
  return most > 600000 ? (most / 60000).round() : null;
}

/// "Updated 3 min ago"
String updatedWords(double ms, {DateTime? now}) {
  final s = (now ?? DateTime.now()).difference(_date(ms)).inSeconds;
  if (s < 60) return L('อัปเดตเมื่อกี้', 'Updated just now');
  final ago = s < 3600
      ? L('${s ~/ 60} นาที', '${s ~/ 60} min')
      : s < 86400
      ? L('${s ~/ 3600} ชม.', '${s ~/ 3600} h')
      : L('${s ~/ 86400} วัน', '${s ~/ 86400} d');
  return L('อัปเดต $agoก่อน', 'Updated $ago ago');
}

String missionStateWords(MissionState s) => switch (s) {
  MissionState.done => L('เสร็จแล้ว', 'done'),
  MissionState.now => L('กำลังทำ', 'at it'),
  MissionState.next => L('ยังไม่ถึง', 'still to come'),
  MissionState.blocked => L('ติดอยู่', 'stuck'),
};
