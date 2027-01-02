import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../door/door.dart';
import '../door/door_client.dart';
import '../door/trouble.dart';
import '../door/wire.dart';
import '../purr/purr_door.dart';
import '../state/keep.dart';
import '../state/pairing.dart';
import '../words.dart';
import 'arrows.dart';
import 'privacy_page.dart';
import 'scan_page.dart';

/// Why it did not work, in words a person can do something with.
String connectWords(DoorTrouble t, [ServerKind kind = ServerKind.one]) => switch (t.kind) {
  _ when kind == ServerKind.purr => _purrWords(t),
  TroubleKind.noConnection => L(
    'ไม่มีใครตอบ ดูว่า Oracle One เปิดอยู่บน Mac และ Tailscale เปิดอยู่ทั้งสองเครื่อง',
    'Nobody answers. Check that Oracle One is open on the Mac, and that Tailscale is on here and there',
  ),
  TroubleKind.unpaired => L(
    'Mac ไม่รู้จักเครื่องนี้ เปิด ตั้งค่า > iPad ใน Oracle One บน Mac แล้วใช้ QR หรือลิงก์จากตรงนั้น',
    'The Mac does not know this device. In Oracle One on the Mac open Settings > iPad and use the code or the link there',
  ),
  TroubleKind.shut => L('Oracle One ปิดอยู่บน Mac เปิดไว้แล้วลองใหม่', 'Oracle One is not open on the Mac. Open it there and try again'),
  TroubleKind.notOracleOne => L('มีคนตอบ แต่ไม่ใช่ Oracle One ดูที่อยู่อีกครั้ง', 'Something answers there, but it is not Oracle One. Check the address'),
  TroubleKind.late => L('บน Mac มีอะไรเปลี่ยนไประหว่างนั้น ลองอีกครั้ง', 'Something changed on the Mac meanwhile. Try again'),
  TroubleKind.badAddress => L('อ่านเป็นที่อยู่ไม่ได้ ใช้ลิงก์จาก Oracle One บน Mac', 'That is not an address. Use the link from Oracle One on your Mac'),
  TroubleKind.refused =>
    t.message.isEmpty ? L('Mac ไม่รับ ลองอีกครั้ง', 'The Mac said no. Try again') : L('Mac ไม่รับ: ${t.message}', 'The Mac said no: ${t.message}'),
};

String _purrWords(DoorTrouble t) => switch (t.kind) {
  TroubleKind.noConnection => L(
    'ไม่มีใครตอบ ดูว่าเครื่องที่รัน purrclaws เปิดอยู่ และ Tailscale เปิดอยู่ทั้งสองเครื่อง',
    'Nobody answers. Check that the computer with purrclaws is on, and that Tailscale is on here and there',
  ),
  TroubleKind.unpaired => L(
    'purrclaws ไม่รู้จักเครื่องนี้ สั่ง purrbot pair บนเครื่องนั้น แล้วใช้ลิงก์ที่ได้',
    'purrclaws does not know this device. Run purrbot pair on that computer and use the link it prints',
  ),
  TroubleKind.shut => L('เครื่องเปิดอยู่ แต่ purrclaws ยังไม่ทำงาน', 'The computer is on, but purrclaws does not run there'),
  TroubleKind.notOracleOne => L('มีคนตอบ แต่ไม่ใช่ purrclaws ดูที่อยู่อีกครั้ง', 'Something answers there, but it is not purrclaws. Check the address'),
  TroubleKind.late => L('มีอะไรเปลี่ยนไประหว่างนั้น ลองอีกครั้ง', 'Something changed there meanwhile. Try again'),
  TroubleKind.badAddress => L('อ่านเป็นที่อยู่ไม่ได้ ใช้ลิงก์จาก purrbot pair', 'That is not an address. Use the link that purrbot pair prints'),
  TroubleKind.refused =>
    t.message.isEmpty
        ? L('purrclaws ไม่รับ ลองอีกครั้ง', 'purrclaws said no. Try again')
        : L('purrclaws ไม่รับ: ${t.message}', 'purrclaws said no: ${t.message}'),
};

/// The first screen: scan the code that Oracle One shows on the Mac, paste its link, or type the address and the key.
class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.onPaired, this.tries, this.again, this.kind = ServerKind.one, this.onBack, this.onForget, this.onLookAround});

  /// The Mac has answered, and takes the key. Whoever gets it keeps it.
  final Future<void> Function(Pairing) onPaired;

  /// asks the Mac; [DoorClient.hello] when there is none
  final Future<Hello> Function(Pairing)? tries;

  /// the Mac that does not know this device any more: its address stands there already, with the reason
  final Uri? again;

  /// whom the person most likely wants to connect
  final ServerKind kind;

  /// back to that Mac, without a new key
  final VoidCallback? onBack;

  /// The key of the Mac that was left could not be taken out of this device: it is said here, and this tries it again.
  final VoidCallback? onForget;

  /// made-up oracles instead, for whoever has no Mac at hand
  final VoidCallback? onLookAround;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  late final _address = TextEditingController(text: widget.again?.toString());
  final _key = TextEditingController();
  late String? _problem = widget.again == null ? null : connectWords(const DoorTrouble(TroubleKind.unpaired), widget.kind);
  late ServerKind _kind = widget.kind;
  bool get _isPurr => _kind == ServerKind.purr;
  String _before = '';
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _before = _address.text;
  }

  @override
  void dispose() {
    _address.dispose();
    _key.dispose();
    super.dispose();
  }

  static Future<Hello> _hello(Pairing p) async {
    final Door door = p.kind == ServerKind.purr ? PurrDoor(p.address, p.key, keep: MemoryKeep()) : DoorClient(p.address, p.key);
    try {
      return await door.hello();
    } finally {
      door.close();
    }
  }

  void _says(String? problem) => setState(() => _problem = problem);

  /// A link that was pasted is taken apart at once, so that its key does not stand there for everybody to read. One that is typed letter
  /// by letter has to be finished first.
  void _typed(String now) {
    final isPasted = now.length > _before.length + 1;
    if (isPasted ? Pairing.code(now, allowEmulator: kDebugMode, kind: _kind) : null case final p?) _fill(p);
    _before = _address.text;
    if (_problem != null) _says(null);
  }

  void _fill(Pairing p) {
    _address.text = _before = '${p.address}';
    _key.text = p.key;
    if (p.kind != _kind) setState(() => _kind = p.kind);
  }

  Future<void> _paste() async {
    final said = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted || _isBusy) return;
    if (Pairing.code(said, allowEmulator: kDebugMode, kind: _kind) case final p?) {
      _fill(p);
      return _connect();
    }
    try {
      _address.text = _before = '${Pairing.read(said, allowEmulator: kDebugMode, kind: _kind).address}';
      _says(null);
    } on DoorTrouble catch (e) {
      // (what lies on the clipboard may be anything: it is not shown)
      _says(connectWords(e, _kind));
    }
  }

  Future<void> _scan() async {
    FocusScope.of(context).unfocus();
    final p = await ScanPage.open(context, kind: _kind);
    if (!mounted || p == null) return;
    _fill(p);
    await _connect();
  }

  Future<void> _connect() async {
    if (_isBusy) return;
    final Pairing p;
    try {
      final r = Pairing.read(_address.text, allowEmulator: kDebugMode, kind: _kind), kind = Pairing.kindAt(r.address) ?? _kind;
      // (a whole link may also have been put where the key belongs)
      final key = r.key ?? Pairing.code(_key.text, allowEmulator: kDebugMode)?.key ?? _key.text.trim();
      // (the owner of the tailnet needs none with purrclaws: it says so itself when it wants one)
      if (key.isEmpty && kind == ServerKind.one) {
        return _says(
          L(
            'ยังไม่มีรหัส วางลิงก์ทั้งเส้นจาก ตั้งค่า > iPad ใน Oracle One บน Mac',
            'The key is missing. Paste the whole link from Settings > iPad in Oracle One on the Mac',
          ),
        );
      }
      _fill(p = Pairing(address: r.address, key: key, kind: kind));
    } on DoorTrouble catch (e) {
      return _says(connectWords(e, _kind));
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _isBusy = true;
      _problem = null;
    });
    String? problem;
    try {
      await (widget.tries ?? _hello)(p);
      if (!mounted) return;
      try {
        await widget.onPaired(p);
      } on DoorTrouble {
        rethrow;
      } catch (_) {
        problem = L('ต่อได้แล้ว แต่เก็บรหัสไว้ในเครื่องนี้ไม่ได้ ลองอีกครั้ง', 'It answers, but this device could not keep the key. Try again');
      }
    } on DoorTrouble catch (e) {
      problem = connectWords(e, p.kind);
    } catch (_) {
      problem = connectWords(DoorTrouble.noConnection, p.kind);
    }
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    final second = t.textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant);
    final back = _isBusy ? null : widget.onBack;
    final page = Scaffold(
      appBar: widget.onBack == null
          ? null
          : AppBar(
              leading: IconButton(icon: const Icon(Icons.arrow_back), tooltip: L('กลับ', 'Back'), onPressed: back),
            ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      appName,
                      textAlign: TextAlign.center,
                      style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(L('oracle ทุกตัว ทุกเครื่อง ในที่เดียว', 'Every oracle, on every computer, in one place'), textAlign: TextAlign.center, style: second),
                  const SizedBox(height: 28),
                  if (widget.onForget case final forget?) ...[
                    _Problem(L('ลบรหัสของ Mac ไม่ได้ รหัสยังอยู่ในเครื่องนี้', 'The key of the Mac could not be removed. It is still on this device')),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: _isBusy ? null : forget,
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      child: Text(L('ลองลบอีกครั้ง', 'Try to remove it again')),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      for (final k in ServerKind.values)
                        ChoiceChip(
                          label: Text(k == ServerKind.one ? L('Mac ที่มี Oracle One', 'Mac with Oracle One') : k.app),
                          selected: k == _kind,
                          onSelected: _isBusy
                              ? null
                              : (_) => setState(() {
                                  _kind = k;
                                  _problem = null;
                                }),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (ScanPage.isSupported) ...[
                    FilledButton.icon(
                      onPressed: _isBusy ? null : _scan,
                      icon: const Icon(Icons.qr_code_scanner),
                      label: Text(L('สแกน QR จากคอม', 'Scan the code')),
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                    ),
                    const SizedBox(height: 20),
                  ],
                  _field(
                    _address,
                    _isPurr
                        ? L('ลิงก์ หรือที่อยู่ของ purrclaws', 'Link, or address of purrclaws')
                        : L('ลิงก์ หรือที่อยู่ของ Mac', 'Link, or address of the Mac'),
                    onChanged: _typed,
                    type: TextInputType.url,
                    action: TextInputAction.next,
                    end: isTelevision
                        ? null
                        : IconButton(icon: const Icon(Icons.content_paste), tooltip: L('วางลิงก์', 'Paste the link'), onPressed: _isBusy ? null : _paste),
                  ),
                  const SizedBox(height: 12),
                  _field(
                    _key,
                    _isPurr ? L('รหัส (ไม่ต้องใส่ ถ้าคุณเป็นเจ้าของ tailnet)', 'Key (not needed by the owner of the tailnet)') : L('รหัส', 'Key'),
                    isSecret: true,
                    onChanged: (_) {
                      if (_problem != null) _says(null);
                    },
                    action: TextInputAction.go,
                    onSubmitted: (_) => _connect(),
                  ),
                  if (_problem case final p?) ...[const SizedBox(height: 12), _Problem(p)],
                  const SizedBox(height: 16),
                  // (words that say so and no ring: it is over within seconds)
                  FilledButton(
                    onPressed: _isBusy ? null : _connect,
                    // one blue button is enough: where a code can be scanned, this one is quiet
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: ScanPage.isSupported ? c.onSurface.withValues(alpha: 0.09) : null,
                      foregroundColor: ScanPage.isSupported ? c.onSurface : null,
                    ),
                    child: Text(_isBusy ? L('กำลังต่อ…', 'Connecting…') : L('เชื่อมต่อ', 'Connect')),
                  ),
                  if (widget.onLookAround case final look?) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _isBusy ? null : look,
                      style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      child: Text(L('ลองดูก่อน ไม่ต้องมี Mac', 'Look around without a Mac')),
                    ),
                  ],
                  const SizedBox(height: 28),
                  if (_isPurr)
                    _Steps([
                      L('เปิด purrclaws บนเครื่องของคุณ', 'Start purrclaws on your computer'),
                      L('เปิด Tailscale ทั้งสองเครื่อง', 'Turn Tailscale on, here and there'),
                      L('สั่ง purrbot pair ที่นั่น แล้วใช้ลิงก์ที่ได้ที่นี่', 'Run purrbot pair there, and use its link here'),
                      L('ลิงก์นั้นเป็นกุญแจของผู้ดูแล ใช้กับเครื่องของคุณเองเท่านั้น', 'That link is the key of its admin: use it on devices of your own only'),
                    ])
                  else
                    _Steps([
                      L('เปิด Oracle One บน Mac ของคุณ', 'Open Oracle One on your Mac'),
                      L('เปิด Tailscale ทั้งสองเครื่อง บัญชีเดียวกัน', 'Turn Tailscale on, here and there, with one account'),
                      ScanPage.isSupported
                          ? L('ใน Oracle One บน Mac เปิด ตั้งค่า > iPad แล้วสแกน QR', 'In Oracle One on the Mac open Settings > iPad and scan the code')
                          : isTelevision
                          ? L(
                              'ใน Oracle One บน Mac เปิด ตั้งค่า > iPad แล้วพิมพ์ที่อยู่กับรหัสที่นี่',
                              'In Oracle One on the Mac open Settings > iPad, and type the address and the key here',
                            )
                          : L(
                              'ใน Oracle One บน Mac เปิด ตั้งค่า > iPad แล้วก๊อปลิงก์มาวางที่นี่',
                              'In Oracle One on the Mac open Settings > iPad, and paste the link here',
                            ),
                    ]),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => PrivacyPage.open(context),
                    style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: c.onSurfaceVariant),
                    child: Text(PrivacyPage.title),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (widget.onBack == null) return page;
    // the back of the system goes the same way, and does not close the app
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back?.call();
      },
      child: page,
    );
  }

  Widget _field(
    TextEditingController words,
    String label, {
    required ValueChanged<String> onChanged,
    required TextInputAction action,
    bool isSecret = false,
    TextInputType? type,
    Widget? end,
    ValueChanged<String>? onSubmitted,
  }) => LeavesField(
    words,
    child: TextField(
      controller: words,
      enabled: !_isBusy,
      obscureText: isSecret,
      // no keyboard learns an address or a key
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: false,
      keyboardType: type,
      textInputAction: action,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: end,
        filled: true,
        // (not an outline: that one lets the label stand across its edge)
        border: UnderlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
    ),
  );
}

class _Problem extends StatelessWidget {
  const _Problem(this.words);
  final String words;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: c.error.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(16)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.warning_amber_rounded, color: c.error, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(words, style: TextStyle(color: c.onSurface)),
            ),
          ],
        ),
      ),
    );
  }
}

/// What to do on the Mac first, one after the other.
class _Steps extends StatelessWidget {
  const _Steps(this.steps);
  final List<String> steps;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: c.surfaceContainerHigh, borderRadius: BorderRadius.circular(22)),
      child: Column(
        children: [
          for (final (i, s) in steps.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 24,
                    child: Text(
                      '${i + 1}',
                      style: t.textTheme.bodyMedium?.copyWith(color: c.primary, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Expanded(child: Text(s, style: t.textTheme.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
