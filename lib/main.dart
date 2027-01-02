import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'state/keep.dart';
import 'state/pairing.dart';
import 'ui/arrows.dart';
import 'words.dart';

/// Debug builds only: `--dart-define=MADE_UP=http://127.0.0.1:47993` goes straight to a made-up Mac (tool/made-up-mac.sh), and nothing of
/// it is kept. `--dart-define=OPEN=ID` opens a chat there.
const _madeUp = String.fromEnvironment('MADE_UP'), _open = String.fromEnvironment('OPEN');

/// The first picture is there, and the system had a moment to put the window on the screen.
Future<void> _windowStands() async {
  await WidgetsBinding.instance.waitUntilFirstFrameRasterized;
  await Future<void>.delayed(const Duration(milliseconds: 300));
}

Future<void> main() => start();

/// [isDesk]: as Oracle Desk (main_desk.dart)
Future<void> start({bool isDesk = false}) async {
  if (isDesk) appName = 'Oracle Desk Flutter';
  WidgetsFlutterBinding.ensureInitialized();
  await askTelevision();
  if (kDebugMode && _madeUp.isNotEmpty) {
    return runApp(
      OneApp(
        vault: MemoryVault(Pairing(address: Uri.parse(_madeUp), key: 'stage')),
        keep: MemoryKeep(),
        looks: MemoryKeep(),
        opens: _open.isEmpty ? null : _open,
        isDesk: isDesk,
      ),
    );
  }
  final own = (await getApplicationSupportDirectory()).path;
  runApp(
    OneApp(
      vault: const SecureVault(),
      keep: FileKeep(await keptFolder(own)),
      looks: FileKeep(Directory('$own/looks')),
      stands: Platform.isLinux ? _windowStands : null,
      isDesk: isDesk,
    ),
  );
}
