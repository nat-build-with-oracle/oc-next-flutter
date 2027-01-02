import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../door/door.dart';
import '../door/door_client.dart';
import '../door/trouble.dart';

/// Which Mac, and the key it gave to this device.
///
/// The key is read by the door alone. It stands in no log, no file and no text that somebody might print, so this has no words for it.
class Pairing {
  const Pairing({required this.address, required this.key, this.kind = ServerKind.one});
  final Uri address;

  /// '' only with purrclaws: there the owner of the tailnet needs none
  final String key;
  final ServerKind kind;

  /// what people call it: the first word of its address, and "127.0.0.1" as it is
  String get name {
    final h = address.host;
    return h.contains(':') || RegExp(r'^[\d.]+$').hasMatch(h) ? h : h.split('.').first;
  }

  /// Oracle One's own port: the code always names it, and whoever types an address leaves it out.
  static const usualPort = 4749;

  /// Where it listens on the Mac itself, without https: Tailscale stands before it at the other one.
  static const herePort = 4750;

  /// The same two of a purrclaws server.
  static const purrPort = 4748, purrHerePort = 4747;

  /// Whose port that is. null: anybody's. The key of a Mac never goes out as it is, so the port of a Mac stands over what was chosen.
  static ServerKind? kindAt(Uri address) => switch (address.port) {
    usualPort || herePort => ServerKind.one,
    purrPort || purrHerePort => ServerKind.purr,
    _ => null,
  };

  /// What was typed, pasted or scanned: https://HOST:4749/?pair=KEY, also in the middle of a sentence, or an address alone; then there is
  /// no key. Throws a DoorTrouble (badAddress) when it is none of them.
  static ({Uri address, String? key}) read(String said, {bool allowEmulator = false, ServerKind kind = ServerKind.one}) {
    const bad = DoorTrouble(TroubleKind.badAddress);
    var s = said.trim();
    if (RegExp(r'https?://\S+', caseSensitive: false).firstMatch(s) case final m?) s = _bare(m[0]!);
    if (s.isEmpty || s.contains(RegExp(r'\s'))) throw bad;
    // this very computer has no certificate
    if (!s.contains('://')) s = '${RegExp(r'^(localhost|127\.0\.0\.1|10\.0\.2\.2)([:/?]|$)').hasMatch(s) ? 'http' : 'https'}://$s';
    final a = DoorClient.address(s, allowEmulator: allowEmulator);
    if (!a.host.contains('.') && !a.host.contains(':') && a.host != 'localhost') throw bad;
    // (a Uri forgets a port that is the usual one of its scheme, and somebody may have meant just that one)
    final hasPort = RegExp(r'^\w+://[^/?#]*:\d+([/?#]|$)').hasMatch(s);
    final (here, usual) = kind == ServerKind.one ? (herePort, usualPort) : (purrHerePort, purrPort);
    return (address: hasPort ? a : a.replace(port: a.scheme == 'http' ? here : usual), key: _key(s));
  }

  /// The full stop, the bracket or the quotation mark after a link belongs to the sentence: a key has letters and digits only.
  static String _bare(String link) =>
      // (the bracket of https://[::1] is its own)
      link.replaceFirst(RegExp(link.contains('[') ? r'''[.,;:!?)}>"'”’»]+$''' : r'''[.,;:!?)\]}>"'”’»]+$'''), '');

  /// The whole code, or null: any other code in the room is not ours.
  static Pairing? code(String said, {bool allowEmulator = false, ServerKind kind = ServerKind.one}) {
    try {
      final r = read(said, allowEmulator: allowEmulator, kind: kind);
      return switch (r.key) {
        final k? => Pairing(address: r.address, key: k, kind: kindAt(r.address) ?? kind),
        _ => null,
      };
    } on DoorTrouble {
      return null;
    }
  }

  static String? _key(String link) {
    try {
      final k = Uri.parse(link).queryParameters['pair'];
      return k == null || k.isEmpty ? null : k;
    } catch (_) {
      // (the exception would say the whole link, and the key with it)
      throw const DoorTrouble(TroubleKind.badAddress);
    }
  }

  @override
  String toString() => 'Pairing($address)';
}

/// The device's own safe did not take the pairing, or did not give it. It does not say more: what stands in it is a secret.
class VaultTrouble implements Exception {
  const VaultTrouble();
  @override
  String toString() => 'VaultTrouble';
}

/// Where the pairings stay while the app is closed. Each of these may throw a [VaultTrouble].
abstract interface class PairingVault {
  /// the one the app is connected with
  Future<Pairing?> read();

  /// all of them, that one first
  Future<List<Pairing>> all();

  /// From now on the app is connected with this one. The others stay, but for the one at [instead].
  Future<void> write(Pairing p, {Uri? instead});

  /// Takes out the one at [at], and none when it is not there; without it the one the app is connected with.
  Future<void> clear([Uri? at]);
}

List<Pairing> _without(Uri? at, List<Pairing> all) => at == null ? all.skip(1).toList() : all.where((p) => p.address != at).toList();

List<Pairing> _first(Pairing p, List<Pairing> all, Uri? instead) => [
  p,
  for (final o in all)
    if (o.address != p.address && o.address != instead) o,
];

/// The Keychain, the Keystore, the Credential Locker or the keyring.
class SecureVault implements PairingVault {
  const SecureVault();
  static const _name = 'pairing', _account = 'com.buildwithoracle.ocnext.flutter';
  static const _store = FlutterSecureStorage(
    // it stays on this device, and can be read after a restart as soon as it was unlocked once
    iOptions: IOSOptions(accountName: _account, accessibility: KeychainAccessibility.first_unlock_this_device),
    // the data protection keychain wants an entitlement that only a provisioned app gets: an unsigned build could keep nothing
    mOptions: MacOsOptions(accountName: _account, accessibility: KeychainAccessibility.first_unlock_this_device, usesDataProtectionKeychain: false),
  );

  @override
  Future<Pairing?> read() async => (await all()).firstOrNull;

  static Pairing? _read(Object? j) => switch (j) {
    {'address': final String a, 'key': final String k} when k.isNotEmpty || j['kind'] == ServerKind.purr.name => Pairing(
      address: Uri.parse(a),
      key: k,
      kind: j['kind'] == ServerKind.purr.name ? ServerKind.purr : ServerKind.one,
    ),
    _ => null,
  };

  static Map<String, Object> _text(Pairing p) => {'address': '${p.address}', 'key': p.key, if (p.kind != ServerKind.one) 'kind': p.kind.name};

  @override
  Future<List<Pairing>> all() async {
    final String? kept;
    try {
      kept = await _store.read(key: _name);
    } catch (_) {
      throw const VaultTrouble();
    }
    if (kept == null) return const [];
    try {
      final j = jsonDecode(kept), others = j is Map ? j['others'] : null;
      return [
        for (final one in [j, if (others is List) ...others]) ?_read(one),
      ];
    } on FormatException {
      // nobody can read it: the same as none
    }
    return const [];
  }

  /// All in one entry: there is never an address with the key of another Mac. The first one stands as the app before this one wrote it.
  Future<void> _write(List<Pairing> all) => _store.write(
    key: _name,
    value: jsonEncode({
      ..._text(all.first),
      if (all.length > 1) 'others': [for (final p in all.skip(1)) _text(p)],
    }),
  );

  @override
  Future<void> write(Pairing p, {Uri? instead}) async {
    try {
      await _write(_first(p, await all(), instead));
    } catch (_) {
      throw const VaultTrouble();
    }
  }

  @override
  Future<void> clear([Uri? at]) async {
    try {
      final left = _without(at, await all());
      left.isEmpty ? await _store.delete(key: _name) : await _write(left);
    } catch (_) {
      throw const VaultTrouble();
    }
  }
}

/// For tests, and for a look around that leaves nothing behind.
class MemoryVault implements PairingVault {
  MemoryVault([Pairing? kept]) : _kept = [?kept];
  List<Pairing> _kept;
  @override
  Future<Pairing?> read() async => _kept.firstOrNull;
  @override
  Future<List<Pairing>> all() async => _kept;
  @override
  Future<void> write(Pairing p, {Uri? instead}) async => _kept = _first(p, _kept, instead);
  @override
  Future<void> clear([Uri? at]) async => _kept = _without(at, _kept);
}
