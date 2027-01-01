import 'dart:math';

import '../state/canvas.dart';

// Where everything lies on a canvas (OracleCore/Slate/SlateLayout.swift): a pure function, the same as on the other devices, and no oracle has a word in it. All pictures of a
// line are equally high, the first line largest: near is new, far is old. Rows stand beside each other while they fit, and one that is too wide gets lower until it does.

/// a picture, width by height; or a box of words, so wide
typedef LayThing = ({bool isPicture, double size});

/// A row as the plan sees it.

class LayRow {
  const LayRow(this.things, {this.asks = false, this.took});

  /// [words]: how much larger than usual the person reads. Boxes get wider with it, up to half as much again
  LayRow.of(SlateRow r, {double words = 1})
    : this(
        [for (final t in r.things) t.isPicture ? (isPicture: true, size: t.aspect) : (isPicture: false, size: _own(t) * min(1.5, max(1, words)))],
        asks: r.waits,
        took: r.took,
      );
  final List<LayThing> things;
  final bool asks;
  final int? took;

  /// a few words are as wide as they are long
  static double _own(SlateThing t) {
    if (t.list case final l?) return l.any((x) => x.words.length > 24) ? 260 : 206;
    final n = t.words?.length ?? 0;
    return n <= 90
        ? 168
        : n <= 200
        ? 240
        : 320;
  }
}

/// A row in its line, or as much of it as has room there: [sizes] are the widths of its things from the one at [from] on.
typedef LayPiece = ({int row, int from, double x, double width, List<double> sizes});
typedef LayLine = ({double height, double width, List<LayPiece> pieces});

/// [pad]: the edge round a question
typedef LayPlan = ({List<LayLine> lines, double gap, double apart, double pad});

LayPlan layCanvas(List<LayRow> all, double room) {
  final first = room < 480 ? 300.0 : min(340.0, max(150.0, room * 0.42));
  final steps = room < 480 ? [first, 110.0, 96.0] : [first, first * 0.55, first * 0.4];
  final gap = room < 420 ? 8.0 : 12.0, apart = room < 420 ? 16.0 : 28.0, edge = room < 420 ? 10.0 : 14.0;

  /// what does not grow with the pictures, and how much their height counts
  (double, double) parts(LayRow r) {
    var fixed = gap * (r.things.length - 1) + (r.took != null ? 8 : (r.asks ? 2 * edge : 0)), high = 0.0;
    for (final (i, t) in r.things.indexed) {
      t.isPicture ? high += t.size * (r.took != null && r.took != i ? 0.5 : 1) : fixed += min(t.size, room);
    }
    return (fixed, high);
  }

  double need(LayRow r, double h) {
    final (fixed, high) = parts(r);
    return fixed + high * h;
  }

  final left = <({int at, int from, LayRow row})>[];
  for (final (i, r) in all.indexed) {
    if (r.things.isEmpty) continue;
    final hasWords = r.things.any((t) => !t.isPicture), low = hasWords ? 60.0 : 100.0;
    if (r.asks || r.took != null || r.things.length == 1 || need(r, low) <= room) {
      left.add((at: i, from: 0, row: r));
    } else if (!hasWords) {
      // (pictures that would get too low stand in two halves, so both are equally large)
      final n = (r.things.length + 1) ~/ 2;
      left.add((at: i, from: 0, row: LayRow(r.things.sublist(0, n))));
      left.add((at: i, from: n, row: LayRow(r.things.sublist(n))));
    } else {
      // (words cannot get lower: a row with more of them than have room goes on in the next line)
      var part = <LayThing>[], from = 0;
      for (final (k, t) in r.things.indexed) {
        if (part.isNotEmpty && need(LayRow([...part, t]), low) > room) {
          left.add((at: i, from: from, row: LayRow(part)));
          part = [];
          from = k;
        }
        part = [...part, t];
      }
      left.add((at: i, from: from, row: LayRow(part)));
    }
  }

  final lines = <LayLine>[];
  while (left.isNotEmpty) {
    final one = left.removeAt(0), want = steps[min(lines.length, 2)];
    final (fixed, high) = parts(one.row);
    final h = need(one.row, want) > room && high > 0 ? max(1.0, (room - fixed) / high) : want;
    final line = [one];
    var w = need(one.row, h);
    bool fits(LayRow r) => !r.asks && w + apart + need(r, h) <= room + 0.5;
    while (left.isNotEmpty && fits(left.first.row)) {
      w += apart + need(left.first.row, h);
      line.add(left.removeAt(0));
    }
    // a hole at the end takes the next small one, out of the following four
    for (var j = 0; j < min(left.length, 4);) {
      if (fits(left[j].row)) {
        w += apart + need(left[j].row, h);
        line.add(left.removeAt(j));
      } else {
        j++;
      }
    }
    // a line that is nearly full is made full
    final still = line.fold(apart * (line.length - 1), (sum, l) => sum + parts(l.row).$1), k = w > still ? (room - still) / (w - still) : 1.0;
    final grows = k > 1 && k <= 1.15, tall = grows ? h * k : h, pieces = <LayPiece>[];
    var x = 0.0;
    for (final l in line) {
      final wide = need(l.row, tall), took = l.row.took;
      pieces.add((
        row: l.at,
        from: l.from,
        x: x,
        width: wide,
        sizes: [for (final (i, t) in l.row.things.indexed) t.isPicture ? t.size * tall * (took != null && took != i ? 0.5 : 1) : min(t.size, room)],
      ));
      x += wide + apart;
    }
    lines.add((height: tall, width: grows ? room : w, pieces: pieces));
  }
  return (lines: lines, gap: gap, apart: apart, pad: edge);
}
