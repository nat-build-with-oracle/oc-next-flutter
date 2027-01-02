import 'dart:typed_data';

import 'door_client.dart' show Halt;
import 'wire.dart';

/// What answers at an address. Both bring the same screens to life; what one of them does not have is not offered there.
enum ServerKind {
  /// Oracle One of a Mac: every oracle on every computer, in herdr
  one('Oracle One'),

  /// a purrclaws server: its own cats, each in a team
  purr('purrclaws');

  const ServerKind(this.app);

  /// its name, as people know it
  final String app;
}

/// The one line that the store has to whoever answers there. [DoorClient] speaks to a Mac, and PurrDoor (lib/purr) to a purrclaws server.
/// Everything here throws a DoorTrouble.
abstract interface class Door {
  ServerKind get kind;
  Future<Hello> hello();
  Stream<DoorNews> live({Map<String, double> known = const {}, double? every});
  Future<Talk> talk(String id, {int? bytes, String? had, String? after});
  Future<void> say(String id, String text, {List<String> files = const [], bool sleeps = false, bool isLarge = false});
  Future<String> upload(Uint8List bytes, String name);
  Future<String> carry(String path, String name, {String? chat, void Function(double)? tells, Halt? halt});
  Future<Menu?> menu(String id);
  Future<void> choose(String id, Menu menu, {int? option, List<int>? several, String? text, bool cancel = false});
  Future<void> allow(String id, {required bool yes, bool always = false, String? reason});
  Future<void> interrupt(String id);
  Future<void> wake(String id);
  Future<void> sleep(String id, {bool anyway = false});
  Future<void> done({Map<String, String>? marks, Map<String, bool>? pins, List<String>? order, Map<String, double>? talked, Map<String, double>? written});
  Future<Object?> ask(String path, {Map<String, String> query = const {}, Object? body, int wait = 30});
  Future<Uint8List> bytes(String path, {Map<String, String> query = const {}, Uint8List? body, int wait = 60});
  Future<Uint8List> face(String soul);
  Future<Uint8List> picture(String src);
  void renew();
  void close();
}
