import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../door/door.dart';
import '../state/pairing.dart';
import '../words.dart';
import 'arrows.dart';

/// The camera, looking for the one code that is ours. It goes back with a [Pairing], or with nothing.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key, this.kind = ServerKind.one});
  final ServerKind kind;

  /// the plugin has no camera for Windows and Linux, and a television has none
  static bool get isSupported => !isTelevision && const {TargetPlatform.iOS, TargetPlatform.android, TargetPlatform.macOS}.contains(defaultTargetPlatform);

  static Future<Pairing?> open(BuildContext context, {ServerKind kind = ServerKind.one}) =>
      Navigator.of(context).push<Pairing>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => ScanPage(kind: kind)));

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  // (QR alone: to look for twenty kinds of code costs battery)
  final _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  late final AppLifecycleListener _life;
  bool _isFound = false, _isOther = false;

  @override
  void initState() {
    super.initState();
    // Not at "inactive": the system's own question about the camera makes the app inactive too.
    _life = AppLifecycleListener(onHide: () => unawaited(_quietly(_camera.stop)), onShow: () => unawaited(_quietly(_camera.start)));
  }

  /// What goes wrong with the camera itself stands in its state, and is shown from there.
  static Future<void> _quietly(Future<void> Function() go) async {
    try {
      await go();
    } on MobileScannerException {
      // (it was starting already, or is gone)
    }
  }

  @override
  void dispose() {
    _life.dispose();
    unawaited(_camera.dispose());
    super.dispose();
  }

  void _sees(BarcodeCapture seen) {
    if (_isFound || !mounted) return;
    for (final b in seen.barcodes) {
      final p = Pairing.code(b.rawValue ?? '', allowEmulator: kDebugMode, kind: widget.kind);
      if (p == null) continue;
      _isFound = true;
      Navigator.of(context).pop(p);
      return;
    }
    if (seen.barcodes.isNotEmpty && !_isOther) setState(() => _isOther = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.close), tooltip: L('ปิด', 'Close'), onPressed: () => Navigator.of(context).pop()),
        title: Text(L('สแกน QR จากคอม', 'Scan the code')),
      ),
      body: Column(
        children: [
          Expanded(
            child: MobileScanner(
              controller: _camera,
              onDetect: _sees,
              placeholderBuilder: (_) => ColoredBox(color: c.surface),
              errorBuilder: (_, e) => _NoCamera(isDenied: e.errorCode == MobileScannerErrorCode.permissionDenied),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                widget.kind == ServerKind.purr
                    ? (_isOther
                          ? L('QR นี้ไม่มีรหัสของ purrclaws', 'That code is not from purrclaws')
                          : L('ส่องกล้องไปที่ QR ของ purrclaws', 'Point the camera at the code of purrclaws'))
                    : _isOther
                    ? L('QR นี้ไม่ใช่ของ Oracle One เปิด ตั้งค่า > iPad บน Mac', 'That code is not from Oracle One. On the Mac open Settings > iPad')
                    : L(
                        'ใน Oracle One บน Mac เปิด ตั้งค่า > iPad แล้วส่องกล้องไปที่ QR',
                        'In Oracle One on the Mac open Settings > iPad and point the camera at the code',
                      ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NoCamera extends StatelessWidget {
  const _NoCamera({required this.isDenied});
  final bool isDenied;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surface,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, size: 40),
            const SizedBox(height: 16),
            Text(L('ใช้กล้องไม่ได้', 'No camera'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              isDenied
                  ? L('อนุญาตกล้องใน การตั้งค่า หรือวางลิงก์แทน', 'Allow the camera in Settings, or paste the link instead')
                  : L('ปิดหน้านี้ แล้ววางลิงก์แทน', 'Close this, and paste the link instead'),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}
