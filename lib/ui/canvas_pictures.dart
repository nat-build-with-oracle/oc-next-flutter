import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../door/trouble.dart';
import '../state/canvas.dart';
import '../state/store.dart';
import '../words.dart';
import 'theme.dart';

/// The pictures of the canvases of one Mac: each comes once, when it is in sight, and what nobody has looked at for long is forgotten.
class CanvasPictures {
  CanvasPictures._(this.store);
  static final _all = Expando<CanvasPictures>();
  static CanvasPictures at(Store store) => _all[store] ??= CanvasPictures._(store);
  final Store store;

  final _small = Shelf(24 << 20), _large = Shelf(20 << 20);
  final _coming = <String, Future<Uint8List>>{};
  final _queue = <Completer<void>>[];
  int _busy = 0;

  /// what is here already
  Uint8List? held(String sum, {bool large = false}) => (large ? _large : _small).get(sum);

  /// One of the Mac's two copies: the small one is 960 long, the large one 2048. Four at a time.
  Future<Uint8List> get(String sum, {bool large = false}) {
    if (held(sum, large: large) case final d?) return Future.value(d);
    final key = '$sum $large';
    return _coming[key] ??= _fetch(sum, large).whenComplete(() {
      // (no arrow: it would give the future back, and wait for itself)
      _coming.remove(key);
    });
  }

  Future<Uint8List> _fetch(String sum, bool large) async {
    if (_busy < 4) {
      _busy++;
    } else {
      final turn = Completer<void>();
      _queue.add(turn);
      await turn.future;
    }
    try {
      final d = await store.bytes('/one/canvas/picture', query: {'sum': sum, if (large) 'large': '1'});
      (large ? _large : _small).put(sum, d);
      return d;
    } finally {
      // (whoever waits takes this place)
      _queue.isEmpty ? _busy-- : _queue.removeAt(0).complete();
    }
  }
}

/// Keeps no more than so many bytes: what was used last stays.
class Shelf {
  Shelf(this.most);
  final int most;
  final _all = <String, Uint8List>{};
  int size = 0;

  Uint8List? get(String key) {
    final d = _all.remove(key);
    if (d != null) _all[key] = d;
    return d;
  }

  void put(String key, Uint8List d) {
    size += d.length - (_all.remove(key)?.length ?? 0);
    _all[key] = d;
    while (size > most && _all.length > 1) {
      size -= _all.remove(_all.keys.first)!.length;
    }
  }
}

/// How many points long a picture is read that is drawn [side] points long: in a few sizes, so that one that is drawn a little larger is not read anew.
int canvasSharp(double side) => const [64, 128, 256, 480, 960, 1440, 2048].firstWhere((s) => s >= side - 1, orElse: () => 2048);

/// So many times as large as it was laid out: pictures under it are read that much sharper.
class CanvasZoom extends InheritedWidget {
  const CanvasZoom({super.key, required this.zoom, required super.child});
  final double zoom;
  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CanvasZoom>()?.zoom ?? 1;
  @override
  bool updateShouldNotify(CanvasZoom old) => old.zoom != zoom;
}

/// A picture of a canvas, so and so large. Nothing of it is cut but the foot of a very long page. Until it is here there is a quiet box.
class CanvasPicture extends StatefulWidget {
  const CanvasPicture(this.store, this.version, {super.key, required this.width, required this.height, this.radius, this.isLong = false});
  final Store store;
  final SlateVersion version;
  final double width, height;
  final double? radius;

  /// a long page, to be read: it is as sharp as its width wants it, however long it is
  final bool isLong;
  @override
  State<CanvasPicture> createState() => _CanvasPictureState();
}

class _CanvasPictureState extends State<CanvasPicture> {
  late Canvases _all = Canvases.at(widget.store);
  Uint8List? _bytes;

  /// whose picture [_bytes] is
  String? _shown;
  bool _isLarge = false, _wantsLarge = false, _isMissing = false;
  int _round = 0;

  CanvasPictures get _pictures => CanvasPictures.at(widget.store);

  @override
  void initState() {
    super.initState();
    _all.addListener(_news);
  }

  @override
  void didUpdateWidget(CanvasPicture old) {
    super.didUpdateWidget(old);
    if (old.store != widget.store) {
      _all.removeListener(_news);
      _all = Canvases.at(widget.store)..addListener(_news);
    }
    if (old.version.sum != widget.version.sum || old.store != widget.store) {
      // (the old one stays until the other is here)
      _isLarge = _isMissing = false;
      _look(isOther: true);
    } else {
      _look();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look(isOther: _bytes == null);
  }

  @override
  void dispose() {
    _all.removeListener(_news);
    super.dispose();
  }

  /// What did not come is asked for again when a new line has begun, and not before.
  void _news() {
    if (_isMissing && _round != _all.round) _look(isOther: true);
  }

  int get _sharp {
    final v = widget.version, k = MediaQuery.devicePixelRatioOf(context) * CanvasZoom.of(context);
    return widget.isLong ? min(8192, (widget.width * k / max(0.01, v.aspect)).ceil()) : canvasSharp(max(widget.width, widget.width / v.aspect) * k);
  }

  void _look({bool isOther = false}) {
    final wants = _sharp > 960;
    if (!isOther && wants == _wantsLarge) return;
    _wantsLarge = wants;
    if (wants && _isLarge) return;
    unawaited(_read(widget.version.sum, wants));
  }

  Future<void> _read(String sum, bool large) async {
    final here = (large ? _pictures.held(sum, large: true) : null) ?? _pictures.held(sum);
    if (here != null) _take(sum, here, large && identical(here, _pictures.held(sum, large: true)));
    if (here != null && (!large || _isLarge)) return;
    _round = _all.round;
    try {
      // (first the small one: it is there in a moment)
      if (here == null) {
        final d = await _pictures.get(sum);
        if (!mounted || sum != widget.version.sum) return;
        setState(() => _take(sum, d, false));
      }
      if (!large) return;
      final d = await _pictures.get(sum, large: true);
      if (mounted && sum == widget.version.sum) setState(() => _take(sum, d, true));
    } on DoorTrouble {
      // (of one that is here small nothing is missing that anybody would see)
      if (mounted && sum == widget.version.sum) setState(() => _isMissing = _shown != sum);
    }
  }

  void _take(String sum, Uint8List d, bool isLarge) {
    _shown = sum;
    _bytes = d;
    _isLarge = isLarge;
    _isMissing = false;
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), h = widget.height, shape = BorderRadius.circular(widget.radius ?? canvasRadius(h)), bytes = _bytes, side = _sharp;
    final missing = Center(
      child: Icon(Icons.broken_image_outlined, size: min(28, h * 0.4), color: t.text2, semanticLabel: L('รูปยังไม่มา', 'The picture did not come')),
    );
    return SizedBox(
      width: widget.width,
      height: h,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: shape,
          border: Border.all(color: t.ink(0.12)),
        ),
        child: ClipRRect(
          borderRadius: shape,
          child: ColoredBox(
            color: t.ink(0.07),
            child: _isMissing || bytes == null
                ? (_isMissing ? missing : null)
                : Image(
                    image: ResizeImage(MemoryImage(bytes), width: side, height: side, policy: ResizeImagePolicy.fit),
                    fit: BoxFit.cover,
                    alignment: Alignment.topCenter,
                    gaplessPlayback: true,
                    excludeFromSemantics: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => missing,
                  ),
          ),
        ),
      ),
    );
  }
}

double canvasRadius(double height) => min(12, max(6, height * 0.045));

// ── a picture of the person's own ──

/// How the person picks one. (A test has nobody who could)
Future<(String, Uint8List)?> Function() pickForCanvas = () async {
  final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 4096, maxHeight: 4096, imageQuality: 90);
  return f == null ? null : (f.name, await f.readAsBytes());
};

/// It goes onto a canvas; on that of an oracle, this one gets it in its chat. It goes once. Gives back why it did not get there, in words.
Future<String?> putOnCanvas(Store store, String of, String name, Uint8List bytes) async {
  final bad = L('วางไม่ได้: รูปนี้อ่านไม่ออก หรือใหญ่เกิน 20 MB', 'This picture cannot be read, or is larger than 20 MB');
  if (bytes.length > 20 * 1000 * 1000) return bad;
  var isUp = false;
  try {
    final said = jsonDecode(utf8.decode(await store.bytes('/one/file', query: {'name': name}, body: bytes, wait: 180)));
    final path = said is Map ? said['path'] : null;
    if (path is! String) return bad;
    isUp = true;
    await store.ask('/one/canvas/put', body: {'of': canvasFolder(of), 'file': path, 'thai': lang == Lang.th}, wait: 40);
    return null;
  } on DoorTrouble catch (e) {
    if (isUp && e.mayHaveArrived) {
      return L(
        'สายหลุดระหว่างส่ง ไม่รู้ว่ารูปถึงหรือยัง ดูก่อนวางอีกที',
        'The line broke: nobody knows whether the picture got there. Look before you put it again.',
      );
    }
    return e.status == 413 || e.status == 422 ? bad : L('รูปไปไม่ถึง Mac', 'The picture did not reach the Mac');
  } on FormatException {
    return bad;
  }
}
