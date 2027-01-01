import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Step;

import '../door/wire.dart' show Author;
import '../state/model.dart';
import '../state/steps.dart' show oneLine, plain;
import '../state/transcript.dart' show Told, Writer;
import '../words.dart';
import 'markdown_view.dart';
import 'parts.dart';
import 'steps_view.dart';
import 'theme.dart';

// One message of a chat: MessageRow.swift, MessageParts.swift and One/Messages.swift in oc-next.

/// A message and what its neighbours make of it. [isFirst] and [isLast]: in a run of the same writer.
typedef TalkLine = ({Bubble bubble, bool isFirst, bool isLast, DateTime? stamp, bool isNew});

List<TalkLine> linesOf(List<Bubble> all, {String? newFrom}) {
  final out = <TalkLine>[];
  void end() {
    if (out.isNotEmpty) out.last = (bubble: out.last.bubble, isFirst: out.last.isFirst, isLast: true, stamp: out.last.stamp, isNew: out.last.isNew);
  }

  Bubble? before;
  for (final b in all) {
    final stamp = _stamp(b, before), isNew = b.id == newFrom;
    // a line in between, the steps over an answer, or another writer starts a new run
    final isJoined =
        before != null && before.author == b.author && before.name == b.name && b.author != Author.note && b.steps.isEmpty && before.failure == null;
    final isFirst = !isJoined || stamp != null || isNew;
    if (isFirst) end();
    out.add((bubble: b, isFirst: isFirst, isLast: false, stamp: stamp, isNew: isNew));
    before = b;
  }
  end();
  return out;
}

/// A message gets a time over it only when it is a new day, or 15 minutes later than the one before.
DateTime? _stamp(Bubble b, Bubble? before) {
  final at = b.at, last = before?.at;
  return at == null || last == null || !_isSameDay(at, last) || at.difference(last) > const Duration(minutes: 15) ? at : null;
}

bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String hourWords(DateTime d) => '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}';

/// "Today 14:05", "Yesterday 14:05", "21 Dec 14:05"
String dayWords(DateTime d, {DateTime? now}) {
  const th = ['ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];
  const en = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final n = now ?? DateTime.now();
  final day = _isSameDay(d, n)
      ? L('วันนี้', 'Today')
      : _isSameDay(d, DateTime(n.year, n.month, n.day - 1))
      ? L('เมื่อวาน', 'Yesterday')
      : '${d.day} ${L(th[d.month - 1], en[d.month - 1])}';
  return '$day ${hourWords(d)}';
}

class BubbleView extends StatelessWidget {
  const BubbleView(
    this.line, {
    super.key,
    required this.color,
    required this.picture,
    required this.width,
    this.isLive = false,
    this.isStill = false,
    this.isOver = true,
    this.onSendAgain,
    this.onRemove,
  });
  final TalkLine line;

  /// SoulLook.color of the chat
  final int color;
  final Future<Uint8List> Function(String src) picture;

  /// of the column
  final double width;

  /// [isLive]: the answer is still being made. [isStill]: its computer does not answer. [isOver]: a failure in it is history, for the talk went on
  final bool isLive, isStill, isOver;
  final VoidCallback? onSendAgain, onRemove;

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), b = line.bubble, isOther = b.author == Author.me && b.name != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line.stamp case final at?)
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 4),
            child: Semantics(
              header: true,
              child: Txt(dayWords(at), Role.small, color: t.text2, align: TextAlign.center),
            ),
          ),
        if (line.isNew) const Padding(padding: EdgeInsets.only(top: 16), child: NewLine()),
        SizedBox(height: isOther ? (line.isFirst ? 12 : 6) : (line.isFirst ? 16 : 4)),
        if (isOther)
          OtherLine(b)
        else
          switch (b.author) {
            Author.note => Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(color: t.ink(0.05), borderRadius: BorderRadius.circular(T.small)),
                child: Txt(b.text, Role.small, color: t.text2, align: TextAlign.center),
              ),
            ),
            Author.me => _mine(t),
            Author.oracle => _theirs(t),
          },
      ],
    );
  }

  Widget _mine(T t) {
    final b = line.bubble;
    Radius at(bool isRound) => Radius.circular(isRound ? T.corner : T.tight);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 6,
      children: [
        if (b.files.isNotEmpty) Pictures(b.files, load: picture, width: width, isMine: true),
        if (b.text.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: min(560, width * 0.84)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (b.delivery == Delivery.sending)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, bottom: 12),
                    child: Icon(Icons.schedule, size: 14, color: t.text2, semanticLabel: L('กำลังส่ง', 'Sending')),
                  ),
                Flexible(
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    // inside a run the corners on the writer's side are tight, so that it reads as one
                    decoration: BoxDecoration(
                      color: t.tint(color).bubble,
                      borderRadius: BorderRadius.only(topLeft: at(true), bottomLeft: at(true), topRight: at(line.isFirst), bottomRight: at(line.isLast)),
                    ),
                    child: MarkdownView(b.text),
                  ),
                ),
              ],
            ),
          ),
        if (b.delivery == Delivery.notSent) ...[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Sign(Icons.error, 15, color: t.danger),
              const SizedBox(width: 6),
              Flexible(child: Txt(L('ยังไม่ได้ส่ง', 'Not sent'), Role.small.weigh(FontWeight.w500), color: t.danger)),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              Pill(L('ลบ', 'Remove'), onRemove),
              Pill(L('ส่งอีกครั้ง', 'Send again'), onSendAgain, kind: PillKind.ink),
            ],
          ),
        ],
      ],
    );
  }

  Widget _theirs(T t) {
    final b = line.bubble;
    Radius at(bool isRound) => Radius.circular(isRound ? T.corner : T.tight);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (b.steps.isNotEmpty || b.plan.isNotEmpty && !isLive) StepsFold(b, picture: picture, isLive: isLive, isStill: isStill),
        if (isLive && b.plan.isNotEmpty) PlanCard(b.plan, isStill: isStill),
        if (b.files.isNotEmpty) Pictures(b.files, load: picture, width: width),
        if (b.text.isNotEmpty)
          Container(
            constraints: BoxConstraints(minWidth: 40, maxWidth: min(640, width)),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: t.card,
              borderRadius: BorderRadius.only(
                topLeft: at(line.isFirst && b.steps.isEmpty),
                bottomLeft: at(line.isLast),
                topRight: at(true),
                bottomRight: at(true),
              ),
            ),
            child: MarkdownView(b.text),
          ),
        // a failure with talk after it is history: one line, and nothing to press
        if (b.failure case final f? when isOver)
          Row(
            children: [
              Sign(failWords(f).sign, 14, color: t.danger),
              const SizedBox(width: 6),
              Flexible(child: Txt(failWords(f).title, Role.small, color: t.text2)),
            ],
          ),
      ],
    );
  }
}

/// Why there was no answer, in words for a person.
({String title, String why, IconData sign}) failWords(Failure f) {
  final said = oneLine(f.text, 160);
  return switch (f.kind) {
    FailKind.limit => (
      title: L('โควตาหมดแล้ว', 'Usage limit reached'),
      why: said.isEmpty ? L('ลองใหม่ภายหลัง', 'Try again later.') : said,
      sign: Icons.hourglass_empty,
    ),
    FailKind.login => (
      title: L('ต้องล็อกอินใหม่', 'Needs a new login'),
      why: L('เปิดเทอร์มินัลแล้วพิมพ์ claude /login จากนั้นส่งอีกครั้ง', 'Open a terminal, run claude /login, then send again.'),
      sign: Icons.key,
    ),
    FailKind.model => (
      title: L('ใช้โมเดลนี้ไม่ได้', 'This model is not available'),
      why: L('เลือกโมเดลอื่นในเทอร์มินัล แล้วส่งอีกครั้ง', 'Pick another model in its terminal and send again.'),
      sign: Icons.memory,
    ),
    FailKind.stopped => (
      title: L('คุณหยุดไว้', 'You stopped this'),
      why: L('ส่งข้อความใหม่เพื่อทำต่อ', 'Send a message to go on.'),
      sign: Icons.stop_circle_outlined,
    ),
    FailKind.offline => (
      title: L('ต่อไม่ติด', 'No connection'),
      why: L('ลองส่งอีกครั้งเมื่อต่อติดแล้ว', 'Send it again once there is a connection.'),
      sign: Icons.wifi_off,
    ),
    FailKind.other => (title: L('ตอบไม่สำเร็จ', 'No answer'), why: said.isEmpty ? L('ไม่มีรายละเอียด', 'No details') : said, sign: Icons.warning_amber),
  };
}

/// From here on nothing was read yet.
class NewLine extends StatelessWidget {
  const NewLine({super.key});
  @override
  Widget build(BuildContext context) {
    final ink = T.of(context).accentText, side = Expanded(child: Container(height: 1, color: ink.withValues(alpha: 0.35)));
    return Row(
      spacing: 10,
      children: [
        side,
        Flexible(
          flex: 4,
          child: Semantics(
            header: true,
            child: Txt(L('ข้อความใหม่', 'New messages'), Role.small.weigh(FontWeight.w600), color: ink, align: TextAlign.center),
          ),
        ),
        side,
      ],
    );
  }
}

/// What another agent wrote through the line of the person: one quiet line that opens. A friend's words are read, and stand open.
class OtherLine extends StatefulWidget {
  const OtherLine(this.bubble, {super.key});
  final Bubble bubble;
  @override
  State<OtherLine> createState() => _OtherLineState();
}

class _OtherLineState extends State<OtherLine> {
  late bool _isOpen = _by == Writer.guest;
  Writer get _by => switch (widget.bubble) {
    Told(:final hand) => hand.by,
    _ => Writer.oracle,
  };

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), b = widget.bubble, name = b.name ?? '', words = oneLine(plain(b.text), 200), by = _by;
    final place = switch (b) {
      Told(:final hand) when by == Writer.oracle => hand.at,
      _ when by == Writer.guest => L('เพื่อน', 'a friend'),
      _ => '',
    };
    final isBad = b is Told && b.hand.code != 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: t.ink(0.12)),
        borderRadius: BorderRadius.circular(T.small),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Press(
            onTap: () {
              const Unfolds().dispatch(context);
              setState(() => _isOpen = !_isOpen);
            },
            radius: T.small,
            label: [L('$name เขียนมา', '$name wrote'), place, if (!_isOpen) words, openWords(_isOpen)].where((w) => w.isNotEmpty).join(', '),
            child: Container(
              constraints: const BoxConstraints(minHeight: T.touch),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                spacing: 8,
                children: [
                  Sign(switch (by) {
                    Writer.pane => isBad ? Icons.priority_high : Icons.check,
                    Writer.skill => Icons.auto_awesome_outlined,
                    Writer.guest || Writer.person => Icons.person_outline,
                    Writer.oracle => Icons.subdirectory_arrow_right,
                  }, 15),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: name, style: Role.label.weigh(FontWeight.w600).style(t.text)),
                          if (place.isNotEmpty) TextSpan(text: '  $place'),
                          if (!_isOpen) TextSpan(text: '  $words'),
                        ],
                      ),
                      style: Role.preview.style(t.text2),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (b.at case final at?) Txt(hourWords(at), Role.small, color: t.text2),
                  Chevron(isOpen: _isOpen),
                ],
              ),
            ),
          ),
          if (_isOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(38, 0, 16, 14),
              child: MarkdownView(b.text, role: Role.preview),
            ),
        ],
      ),
    );
  }
}

// ── pictures and files ──

/// Pictures as pictures, and a tap shows them large; everything else by its name.
class Pictures extends StatelessWidget {
  const Pictures(this.files, {super.key, required this.load, required this.width, this.isMine = false});
  final List<Attached> files;
  final Future<Uint8List> Function(String src) load;
  final double width;
  final bool isMine;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context), seen = files.where((f) => f.isPicture && (f.src != null || f.bytes != null)).toList();
    final n = min(3, seen.length), side = n == 0 ? 0.0 : min(132.0, (width * 0.84 - (n - 1) * 6) / n);
    return Column(
      crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      spacing: 6,
      children: [
        if (seen.length == 1)
          Picture(seen.first, load: load, width: min(300, width * 0.72), height: 210)
        else if (seen.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: isMine ? WrapAlignment.end : WrapAlignment.start,
            children: [for (final f in seen) Picture(f, load: load, width: side, height: side)],
          ),
        // of these there is only the name and the kind: they lie on the computer
        for (final f in files)
          if (!seen.contains(f)) _named(t, f),
      ],
    );
  }

  Widget _named(T t, Attached f) {
    final kind = kindOf(f.name), part = f.progress;
    final small = [if (kind.words != f.name) kind.words, if (part != null) '${(part * 100).floor()} %'].join(' · ');
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: T.touch, maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(T.small)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Sign(f.isPicture ? Icons.image_outlined : kind.sign, 18),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Txt(f.name, Role.label, lines: 1),
                  if (small.isNotEmpty) Txt(small, Role.small, color: t.text2, lines: 1),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What a file is, by the end of its name: "Video · MOV".
({String words, IconData sign}) kindOf(String name) {
  final dot = name.lastIndexOf('.'), end = dot < 0 || name.length - dot > 9 ? '' : name.substring(dot + 1).toLowerCase(), big = end.toUpperCase();
  String of(String kind) => '$kind · $big';
  return switch (end) {
    'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'heic' || 'svg' || 'tiff' => (words: of(L('รูป', 'Picture')), sign: Icons.image_outlined),
    'mov' || 'mp4' || 'm4v' || 'webm' || 'mkv' || 'avi' => (words: of(L('วิดีโอ', 'Video')), sign: Icons.movie_outlined),
    'mp3' || 'm4a' || 'wav' || 'aac' || 'flac' || 'ogg' || 'aiff' => (words: of(L('เสียง', 'Sound')), sign: Icons.audiotrack_outlined),
    'zip' || 'gz' || 'tgz' || 'tar' || '7z' || 'rar' || 'dmg' => (words: of(L('ไฟล์บีบอัด', 'Archive')), sign: Icons.folder_zip_outlined),
    'csv' || 'tsv' || 'xls' || 'xlsx' || 'numbers' => (words: of(L('ตาราง', 'Table')), sign: Icons.table_chart_outlined),
    'pdf' => (words: 'PDF', sign: Icons.picture_as_pdf_outlined),
    'md' || 'txt' || 'doc' || 'docx' || 'rtf' || 'pages' => (words: of(L('เอกสาร', 'Document')), sign: Icons.description_outlined),
    '' => (words: name == 'PDF' ? name : L('ไฟล์', 'File'), sign: name == 'PDF' ? Icons.picture_as_pdf_outlined : Icons.insert_drive_file_outlined),
    _ => (words: of(L('ไฟล์', 'File')), sign: Icons.insert_drive_file_outlined),
  };
}

/// "640 KB", "4.2 MB", "1.4 GB", as the systems count them
String sizeWords(int bytes) => bytes >= 1000000000
    ? '${(bytes / 1000000000).toStringAsFixed(1)} GB'
    : bytes >= 1000000
    ? '${(bytes / 1000000).toStringAsFixed(1)} MB'
    : bytes >= 1000
    ? '${(bytes / 1000).round()} KB'
    : '$bytes B';

/// One picture in a frame that is as large before it is there as afterwards, so that nothing jumps. It is fetched when somebody can see it.
class Picture extends StatefulWidget {
  const Picture(this.file, {super.key, required this.load, required this.width, required this.height});
  final Attached file;
  final Future<Uint8List> Function(String src) load;
  final double width, height;
  @override
  State<Picture> createState() => _PictureState();
}

class _PictureState extends State<Picture> with WidgetsBindingObserver, WhenSeen {
  late Uint8List? _bytes = widget.file.bytes;
  bool _isAsked = false, _hasFailed = false;

  @override
  void didUpdateWidget(Picture old) {
    super.didUpdateWidget(old);
    if (old.file.src == widget.file.src && old.file.bytes == widget.file.bytes) return;
    _bytes = widget.file.bytes;
    _isAsked = _hasFailed = false;
    if (isSeen) _load();
  }

  @override
  void onSeen(bool isSeen) {
    if (isSeen && !_hasFailed) _load();
  }

  Future<void> _load() async {
    final src = widget.file.src;
    if (_bytes != null || _isAsked || src == null) return;
    _isAsked = true;
    Uint8List? came;
    try {
      came = await widget.load(src);
    } catch (_) {
      // (whatever it was: the frame says that it is not there, and a tap tries again)
    }
    if (!mounted || src != widget.file.src) return;
    setState(() {
      _bytes = came;
      _hasFailed = came == null;
      _isAsked = came != null;
    });
  }

  void _again() {
    setState(() => _hasFailed = false);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = T.of(context), b = _bytes, name = widget.file.name;
    final k = MediaQuery.devicePixelRatioOf(context);
    final lost = Center(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Txt(L('โหลดรูปไม่ได้ แตะเพื่อลองใหม่', 'No picture. Tap to try again'), Role.small, color: t.text2, align: TextAlign.center),
      ),
    );
    return Press(
      onTap: b != null
          ? () => showPicture(context, b, name)
          : _hasFailed
          ? _again
          : null,
      label: _hasFailed ? L('$name โหลดไม่ได้ แตะเพื่อลองใหม่', '$name could not be loaded, tap to try again') : name,
      radius: T.small,
      ground: t.ink(0.05),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(T.small),
        child: SizedBox(
          width: widget.width,
          height: widget.height,
          child: b == null
              ? (_hasFailed ? lost : Icon(Icons.image_outlined, color: t.ink(0.3)))
              : Image(
                  // no larger in memory than it is shown
                  image: ResizeImage(MemoryImage(b), width: (widget.width * k).ceil(), height: (widget.height * k).ceil(), policy: ResizeImagePolicy.fit),
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => Center(
                    child: Txt(L('เปิดรูปนี้ไม่ได้', 'This picture cannot be shown'), Role.small, color: t.text2, align: TextAlign.center),
                  ),
                ),
        ),
      ),
    );
  }
}

/// A picture over everything, to look at closely: two fingers, the wheel or a double tap.
Future<void> showPicture(BuildContext context, Uint8List bytes, String name) =>
    showDialog<void>(context: context, barrierColor: Colors.black, useSafeArea: false, builder: (_) => _Large(bytes, name));

class _Large extends StatefulWidget {
  const _Large(this.bytes, this.name);
  final Uint8List bytes;
  final String name;
  @override
  State<_Large> createState() => _LargeState();
}

class _LargeState extends State<_Large> {
  final TransformationController _at = TransformationController();
  Offset _tap = Offset.zero;

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  /// what lies under the finger stays there
  void _zoom() => _at.value = _at.value.isIdentity()
      ? (Matrix4.translationValues(-_tap.dx * 1.5, -_tap.dy * 1.5, 0)..multiply(Matrix4.diagonal3Values(2.5, 2.5, 1)))
      : Matrix4.identity();

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: GestureDetector(
          onDoubleTapDown: (d) => _tap = d.localPosition,
          onDoubleTap: _zoom,
          child: InteractiveViewer(
            transformationController: _at,
            maxScale: 8,
            child: SizedBox.expand(
              child: Image(
                image: ResizeImage(MemoryImage(widget.bytes), width: 4096, height: 4096, policy: ResizeImagePolicy.fit),
                fit: BoxFit.contain,
                semanticLabel: widget.name,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
        ),
      ),
      SafeArea(
        child: Align(
          alignment: Alignment.topRight,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: RoundButton(Icons.close, L('ปิด', 'Close'), () => Navigator.of(context).pop(), ground: Colors.black54, ink: Colors.white),
          ),
        ),
      ),
    ],
  );
}

/// Tells whether the person can see it: on the screen, in a part of the app that is shown, and the app not hidden.
mixin WhenSeen<W extends StatefulWidget> on State<W>, WidgetsBindingObserver {
  ScrollPosition? _scroll;
  double _tall = 0;
  bool _isShown = true;
  bool isSeen = false;

  void onSeen(bool isSeen);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll?.removeListener(_look);
    _scroll = Scrollable.maybeOf(context, axis: Axis.vertical)?.position?..addListener(_look);
    _tall = MediaQuery.sizeOf(context).height;
    _isShown = TickerMode.valuesOf(context).enabled;
    // (where it stands is known when the page has been laid out)
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void dispose() {
    _scroll?.removeListener(_look);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _look();

  void _look() {
    if (!mounted) return;
    final app = WidgetsBinding.instance.lifecycleState, box = context.findRenderObject();
    var on = _isShown && (app == null || app == AppLifecycleState.resumed || app == AppLifecycleState.inactive) && box is RenderBox && box.hasSize;
    if (on) {
      final y = box.localToGlobal(Offset.zero).dy;
      on = y < _tall && y + box.size.height > 0;
    }
    if (on == isSeen) return;
    isSeen = on;
    onSeen(on);
  }
}
