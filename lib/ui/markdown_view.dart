import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;

import '../state/steps.dart' show bare;
import '../words.dart';
import 'parts.dart';
import 'theme.dart';

// Markdown as our own widgets: OracleKit/Markdown.swift and MarkdownView.swift in oc-next. Nothing here opens anything or fetches anything:
// a link is copied, and a picture from the internet is only its name.

/// Words of a message. They can be selected, and the menu of the selection copies the whole of them as well.
class MarkdownView extends StatefulWidget {
  const MarkdownView(this.text, {super.key, this.role = Role.chat, this.color});
  final String text;
  final Role role;

  /// T.text when nothing is said
  final Color? color;
  @override
  State<MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends State<MarkdownView> {
  late List<md.Node> _nodes = _parse(widget.text);

  /// one for each address, for as long as the words stand there
  final Map<String, TapGestureRecognizer> _taps = {};

  @override
  void didUpdateWidget(MarkdownView old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _nodes = _parse(widget.text);
  }

  @override
  void dispose() {
    for (final t in _taps.values) {
      t.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.color ?? T.of(context).text;
    return SelectionArea(
      contextMenuBuilder: (context, area) => AdaptiveTextSelectionToolbar.buttonItems(
        anchors: area.contextMenuAnchors,
        buttonItems: [
          ...area.contextMenuButtonItems,
          ContextMenuButtonItem(
            label: L('คัดลอกทั้งข้อความ', 'Copy all of it'),
            onPressed: () {
              area.hideToolbar();
              copyWords(context, widget.text);
            },
          ),
        ],
      ),
      child: _blocks(_nodes, widget.role, ink, 0),
    );
  }

  // ── blocks ──

  static const _inline = {'strong', 'em', 'code', 'del', 'a', 'img', 'br', 'input'};

  Widget _blocks(List<md.Node> nodes, Role role, Color ink, int deep) {
    final out = <Widget>[], words = <md.Node>[];
    void add(Widget w, {bool isHeading = false}) {
      if (out.isNotEmpty) out.add(SizedBox(height: isHeading ? 14 : 8));
      out.add(w);
    }

    void close() {
      if (words.any((n) => n is md.Element || n.textContent.trim().isNotEmpty)) add(_words(List.of(words), role, ink));
      words.clear();
    }

    for (final n in nodes) {
      if (n is! md.Element || _inline.contains(n.tag)) {
        // (the box of a list item stands beside it)
        if (n is! md.Element || n.tag != 'input') words.add(n);
        continue;
      }
      close();
      final tag = n.tag, inside = n.children ?? const <md.Node>[];
      if (tag == 'pre') {
        add(CodeBlock(n.textContent.replaceFirst(RegExp(r'\n$'), ''), name: _language(n)));
      } else if (tag == 'hr') {
        add(Divider(color: T.of(context).ink(0.14), height: 9, thickness: 1));
      } else if (tag == 'table') {
        add(_table(n, role, ink));
      } else if (tag.length == 2 && tag.startsWith('h')) {
        final size = role.size + const [3.0, 1.0, 0.0][min(2, int.parse(tag[1]) - 1)], k = size / role.size;
        final head = Role(size, FontWeight.w600, line: role.line * k, thai: role.thai * k);
        add(Semantics(header: true, child: _words(inside, head, ink)), isHeading: true);
      } else if (deep > 6) {
        // deeper than that nobody writes on purpose, and there is no room left
        add(Txt(n.textContent, role, color: ink));
      } else if (tag == 'ul' || tag == 'ol') {
        add(_list(n, role, ink, deep));
      } else if (tag == 'blockquote') {
        final t = T.of(context);
        add(
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: t.ink(0.2), width: 3)),
            ),
            child: _blocks(inside, role, t.text2, deep + 1),
          ),
        );
      } else {
        add(_blocks(inside, role, ink, deep + 1));
      }
    }
    close();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: out);
  }

  static String _language(md.Element pre) {
    final code = pre.children?.firstOrNull;
    return code is md.Element ? (code.attributes['class'] ?? '').replaceFirst('language-', '') : '';
  }

  Widget _list(md.Element list, Role role, Color ink, int deep) {
    final t = T.of(context), first = int.tryParse(list.attributes['start'] ?? '') ?? 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, item) in (list.children ?? const <md.Node>[]).whereType<md.Element>().indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 20),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: switch (_box(item)) {
                      final isDone? => Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Sign(
                          isDone ? Icons.check_box : Icons.check_box_outline_blank,
                          18,
                          color: isDone ? t.success : t.text2,
                          label: isDone ? L('เสร็จ', 'Done') : L('รอทำ', 'To do'),
                        ),
                      ),
                      // as tall a line as the words beside it have
                      null => Text(list.tag == 'ol' ? '${first + i}.' : '•', style: role.style(ink, of: item.textContent)),
                    },
                  ),
                ),
                Flexible(child: _blocks(item.children ?? const [], role, ink, deep + 1)),
              ],
            ),
          ),
      ],
    );
  }

  /// of an item that is something to do: whether it is done
  static bool? _box(md.Element item) {
    var first = item.children?.firstOrNull;
    if (first is md.Element && first.tag == 'p') first = first.children?.firstOrNull;
    return first is md.Element && first.tag == 'input' ? first.attributes['checked'] == 'true' : null;
  }

  Widget _table(md.Element table, Role role, Color ink) {
    final t = T.of(context), cell = Role(role.size - 1, role.weight, line: role.line - 1, thai: role.thai - 1);
    final rows = [
      for (final part in (table.children ?? const <md.Node>[]).whereType<md.Element>())
        for (final row in (part.children ?? const <md.Node>[]).whereType<md.Element>())
          (isHead: part.tag == 'thead', cells: [...?row.children?.whereType<md.Element>()]),
    ];
    final columns = rows.fold(0, (n, r) => max(n, r.cells.length));
    if (columns == 0) return const SizedBox();
    Widget words(md.Element c, bool isHead) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: _words(
        c.children ?? const [],
        isHead ? cell.weigh(FontWeight.w600) : cell,
        ink,
        align: switch (c.attributes['align']) {
          'right' => TextAlign.right,
          'center' => TextAlign.center,
          _ => null,
        },
      ),
    );
    return LayoutBuilder(
      builder: (_, room) => Container(
        clipBehavior: Clip.antiAlias,
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: t.ink(0.14), width: 0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
        child: Sideways(
          child: Table(
            // as wide as its words, but one column alone never fills the whole way
            defaultColumnWidth: MinColumnWidth(const IntrinsicColumnWidth(), FixedColumnWidth((room.maxWidth * 0.7).clamp(160, 420))),
            border: TableBorder.symmetric(inside: BorderSide(color: t.ink(0.14), width: 0.5)),
            children: [
              for (final r in rows)
                TableRow(
                  decoration: r.isHead ? BoxDecoration(color: t.ink(0.05)) : null,
                  children: [for (var i = 0; i < columns; i++) i < r.cells.length ? words(r.cells[i], r.isHead) : const SizedBox()],
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ── words inside a block ──

  Widget _words(List<md.Node> nodes, Role role, Color ink, {TextAlign? align}) => Text.rich(
    TextSpan(children: _spans(nodes, role.style(ink, of: nodes.map((n) => n.textContent).join()), 0)),
    style: role.style(ink, of: nodes.map((n) => n.textContent).join()),
    textAlign: align,
  );

  static final _break = RegExp(r'<br\s*/?>', caseSensitive: false);

  /// [link]: the words are those of a link
  List<InlineSpan> _spans(List<md.Node> nodes, TextStyle style, int deep, {String? link}) {
    final t = T.of(context), tap = link == null ? null : _tap(link);
    TextSpan plain(String s) => TextSpan(text: link == null ? s.replaceAll(_break, '\n') : bare(s), style: style, recognizer: tap);
    return [
      for (final n in nodes)
        if (n is! md.Element || deep > 12)
          plain(n.textContent)
        else
          ...switch (n.tag) {
            'strong' => _spans(n.children ?? const [], style.copyWith(fontWeight: FontWeight.w700), deep + 1, link: link),
            // Thai letters do not lean: weight says there what a slant says in Latin
            'em' => _spans(
              n.children ?? const [],
              !Role.isThai(n.textContent)
                  ? style.copyWith(fontStyle: FontStyle.italic)
                  : style.fontWeight == FontWeight.w700
                  ? style
                  : style.copyWith(fontWeight: FontWeight.w600),
              deep + 1,
              link: link,
            ),
            'del' => _spans(n.children ?? const [], style.copyWith(decoration: TextDecoration.lineThrough), deep + 1, link: link),
            'code' => [
              TextSpan(
                text: link == null ? n.textContent : bare(n.textContent),
                recognizer: tap,
                style: style.copyWith(
                  fontFamily: Role.code.style(t.text).fontFamily,
                  fontFamilyFallback: Role.code.style(t.text).fontFamilyFallback,
                  fontSize: style.fontSize! * 0.92,
                  height: style.height! / 0.92,
                  letterSpacing: 0,
                  backgroundColor: t.ink(0.07),
                ),
              ),
            ],
            'br' => [const TextSpan(text: '\n')],
            'a' when link == null => _link(n.children ?? const [], n.attributes['href'] ?? '', style, deep),
            'img' when link == null => _link([md.Text(_named(n))], n.attributes['src'] ?? '', style, deep),
            'img' => [plain(_named(n))],
            'input' => const [],
            _ => _spans(n.children ?? const [], style, deep + 1, link: link),
          },
    ];
  }

  static String _named(md.Element picture) => switch (picture.attributes['alt'] ?? '') {
    '' => L('รูป', 'Picture'),
    final alt => alt,
  };

  List<InlineSpan> _link(List<md.Node> words, String address, TextStyle style, int deep) {
    final to = Uri.tryParse(address);
    // what opens in a browser or writes a mail is a link. A file, a program or the address of another app is not: its words stay
    final isLink = to != null && (to.scheme == 'mailto' || (to.scheme == 'http' || to.scheme == 'https') && to.host.isNotEmpty);
    if (!isLink) return _spans(words, style, deep + 1);
    final ink = T.of(context).accentText, blue = style.copyWith(color: ink, decoration: TextDecoration.underline, decorationColor: ink);
    final real = elsewhere(words.map(_read).join(), to);
    return [..._spans(words, blue, deep + 1, link: address), if (real != null) TextSpan(text: ' ($real)', style: blue, recognizer: _tap(address))];
  }

  /// The words as they are drawn: a picture shows its own.
  static String _read(md.Node n) => switch (n) {
    md.Element(tag: 'img') => _named(n),
    md.Element(:final children?) => children.map(_read).join(),
    _ => n.textContent,
  };

  TapGestureRecognizer _tap(String address) => _taps[address] ??= TapGestureRecognizer()
    ..onTap = () {
      final words = address.startsWith('mailto:') ? address.substring(7) : address;
      copyWords(context, words, said: L('คัดลอกลิงก์แล้ว: $words', 'Link copied: $words'));
    };
}

/// So many pieces a message is drawn in. Each costs about a millisecond, and nobody can do anything while they are made.
/// Counted in twentieths: a bold word costs that much of a paragraph.
const _mostPieces = 1500 * 20;

int _pieces(List<md.Node> nodes) => nodes.fold(0, (n, e) {
  if (e is! md.Element) return n;
  // (the cells of a table are counted where it is read)
  if (e.tag == 'table') return n + 20;
  return n +
      _pieces(e.children ?? const []) +
      switch (e.tag) {
        'pre' => 80,
        'code' || 'strong' || 'em' || 'del' || 'br' => 1,
        _ => 20,
      };
});

List<md.Node> _parse(String s) {
  // (nobody reads that much, and a message that is made to be slow is a long one)
  if (s.length > 200000) return [md.Text(s)];
  try {
    final nodes = md.Document(
      encodeHtml: false,
      withDefaultBlockSyntaxes: false,
      // Without HTML: it stands there as it was written. And a line under words is a line: nobody here means a heading with it
      blockSyntaxes: [
        const md.EmptyBlockSyntax(),
        const md.FencedCodeBlockSyntax(),
        _Tables(),
        const md.HeaderSyntax(),
        const md.CodeBlockSyntax(),
        const md.BlockquoteSyntax(),
        const md.HorizontalRuleSyntax(),
        const md.UnorderedListWithCheckboxSyntax(),
        const md.OrderedListWithCheckboxSyntax(),
        const md.LinkReferenceDefinitionSyntax(),
        const md.ParagraphSyntax(),
      ],
      inlineSyntaxes: [md.StrikethroughSyntax(), md.AutolinkExtensionSyntax()],
    ).parse(s);
    return _pieces(nodes) > _mostPieces ? [md.Text(s)] : nodes;
  } catch (_) {
    // words that the parser cannot take are still words
    return [md.Text(s)];
  }
}

/// Tables, as long as they are not too much to draw. A short line is filled up to the width of the head, so a few words can make a
/// million cells. What is too much stands there as it was written, in a box. One for each message: many small tables count together.
class _Tables extends md.TableSyntax {
  static const _mostColumns = 60;
  int _left = 3000;

  @override
  md.Node? parse(md.BlockParser parser) {
    final line = parser.next!.content.trim();
    final columns = '|'.allMatches(line).length + 1 - (line.startsWith('|') ? 1 : 0) - (line.length > 1 && line.endsWith('|') ? 1 : 0);
    var rows = 1;
    while (columns * rows <= _left && !(parser.peek(rows + 1)?.isBlankLine ?? true)) {
      rows++;
    }
    if (columns <= _mostColumns && columns * rows <= _left) {
      final table = super.parse(parser);
      if (table != null) _left -= columns * rows;
      return table;
    }
    final lines = <String>[];
    while (!parser.isDone && (lines.length < 2 || !md.BlockSyntax.isAtBlockEnd(parser))) {
      lines.add(parser.current.content);
      parser.advance();
    }
    return md.Element('pre', [md.Element.text('code', lines.join('\n'))]);
  }
}

// ── where a link goes ──

final _address = RegExp(r'(?:[a-z][a-z0-9+.\-]*://|\bwww\.)([^\s/:?#]+)');
final _host = RegExp(r'[\p{L}\p{M}\p{N}_@-]+(?:\.[\p{L}\p{M}\p{N}_@-]+)*\.(\p{L}[\p{L}\p{M}]+|xn--[a-z0-9-]+)(?![\p{L}\p{M}\p{N}_-])', unicode: true);
final _between = RegExp(r'[\s,;|]+');

/// draws nothing, so a name with it in looks like one without
final _unseen = RegExp(r'[\p{Cf}\u034F\u115F\u1160\u17B4\u17B5\u180B-\u180F\u2800\u3164\uFFA0\uFE00-\uFE0F\u{E0000}-\u{E0FFF}]', unicode: true);

/// endings that are file names far more often than places: "kit.md" and "main.rs" are no addresses
final _files =
    'md rs sh py js ts cc pl so ps vb kt go gz xz db mm hs ex ml mo po cs rb am la tf nu ph sc st id '
            'c h cpp hpp java kts vue adoc docx xlsx pptx exe bat csproj lock cfg ini '
            'txt json yaml yml toml html css log pdf png jpg dart swift tsx jsx csv xml sql svg'
        .split(' ')
        .toSet();

/// "bca.co.id" is a place, whatever "id" may be at the end of a file
final _country = RegExp(r'\.(?:co|com|or|org|go|gov|ac|edu|net|in)\.[a-z]{2}$');

/// what looks like a full stop and is none
final _dots = RegExp('[\u2024\uFF0E\u3002\uFF61]');

/// The place a link goes to, when its own words name another one: "mybank.example" that opens somewhere else. null: they do not.
String? elsewhere(String words, Uri to) {
  var t = words.replaceAll(_unseen, '').replaceAll(_dots, '.').trim().toLowerCase();
  // the address itself, as it is: nobody is led astray
  if (t == '$to'.toLowerCase() && to.userInfo.isEmpty) return null;
  // (an address that shall deceive somebody stands at the front, where it is read)
  if (t.length > 300) t = t.substring(0, 300);
  if (to.scheme == 'mailto') {
    var real = to.path;
    try {
      real = Uri.decodeFull(real);
    } catch (_) {
      // no letters come out of it: then it stands there as it was written
    }
    return t.contains('@') && t != real.toLowerCase() ? bare(real) : null;
  }
  String plain(String h) {
    final n = (Uri.tryParse('http://$h')?.host ?? h).toLowerCase();
    return n.startsWith('www.') ? n.substring(4) : n;
  }

  // the first place that each word names: what follows it is the way there
  String? said(String word) =>
      _address.firstMatch(word)?[1] ?? _host.allMatches(word).where((m) => !_files.contains(m[1]) || _country.hasMatch(m[0]!)).firstOrNull?[0];
  // "https://mybank.example@somewhere.else": what stands before the @ is a name to log in with, not the place
  return t.split(_between).map(said).nonNulls.any((h) => h.contains('@') || plain(h) != plain(to.host)) ? to.host : null;
}

// ── copying ──

/// Into the clipboard, and says so at the foot of the page.
void copyWords(BuildContext context, String words, {String? said}) {
  unawaited(Clipboard.setData(ClipboardData(text: words)));
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(said ?? L('คัดลอกแล้ว', 'Copied'), maxLines: 2, overflow: TextOverflow.ellipsis),
      ),
    );
}

/// Shows for a moment that it did it.
class CopyButton extends StatefulWidget {
  const CopyButton(this.words, {super.key});
  final String words;
  @override
  State<CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<CopyButton> {
  Timer? _done;

  @override
  void dispose() {
    _done?.cancel();
    super.dispose();
  }

  void _copy() {
    unawaited(Clipboard.setData(ClipboardData(text: widget.words)));
    _done?.cancel();
    setState(() => _done = Timer(const Duration(milliseconds: 1400), () => setState(() => _done = null)));
  }

  @override
  Widget build(BuildContext context) => RoundButton(
    _done == null ? Icons.copy_rounded : Icons.check,
    _done == null ? L('คัดลอก', 'Copy') : L('คัดลอกแล้ว', 'Copied'),
    _copy,
    size: 28,
    ground: Colors.transparent,
    ink: T.of(context).text2,
  );
}

/// Code as it is, with its language and a button that copies it. Long lines are moved sideways, never broken.
class CodeBlock extends StatelessWidget {
  const CodeBlock(this.code, {super.key, this.name = ''});
  final String code, name;
  @override
  Widget build(BuildContext context) {
    final t = T.of(context);
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: t.codeBlock, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectionContainer.disabled(
            child: Row(
              children: [
                const SizedBox(width: 12),
                Expanded(child: Txt(name, Role.small, color: t.text2, lines: 1)),
                CopyButton(code),
              ],
            ),
          ),
          Sideways(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Text(code, softWrap: false, style: Role.code.style(t.text, of: code)),
            ),
          ),
        ],
      ),
    );
  }
}

/// What may be wider than the page. With a bar to hold where there is a mouse.
class Sideways extends StatefulWidget {
  const Sideways({super.key, required this.child});
  final Widget child;
  @override
  State<Sideways> createState() => _SidewaysState();
}

class _SidewaysState extends State<Sideways> {
  final ScrollController _at = ScrollController();

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _at,
    child: SingleChildScrollView(controller: _at, scrollDirection: Axis.horizontal, child: widget.child),
  );
}
