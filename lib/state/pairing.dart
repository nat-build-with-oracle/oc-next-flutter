import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../door/door_client.dart';
import '../door/trouble.dart';

/// Which Mac, and the key it gave to this device.
///
/// The key is read by the door alone. It stands in no log, no file and no text that somebody might print, so this has no words for it.
class Pairing {
  const Pairing({required this.address, required this.key});
  final Uri address;
  final String key;

  /// Oracle One's own port: the code always names it, and whoever types an address leaves it out.
  static const usualPort = 4749;

  /// Where it listens on the Mac itself, without https: Tailscale stands before it at the other one.
  static const herePort = 4750;

  /// What was typed, pasted or scanned: https://HOST:4749/?pair=KEY, also in the middle of a sentence, or an address alone; then there is
  /// no key. Throws a DoorTrouble (badAddress) when it is none of them.
  static ({Uri address, String? key}) read(String said, {bool allowEmulator = false}) {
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
    return (address: hasPort ? a : a.replace(port: a.scheme == 'http' ? herePort : usualPort), key: _key(s));
  }

  /// The full stop, the bracket or the quotation mark after a link belongs to the sentence: a key has letters and digits only.
  static String _bare(String link) =>
      // (the bracket of https://[::1] is its own)
      link.replaceFirst(RegExp(link.contains('[') ? r'''[.,;:!?)}>"'”’»]+$''' : r'''[.,;:!?)\]}>"'”’»]+$'''), '');

  /// The whole code, or null: any other code in the room is not ours.
  static Pairing? code(String said, {bool allowEmulator = false}) {
    try {
      final r = read(said, allowEmulator: allowEmulator);
      return switch (r.key) {
        final k? => Pairing(address: r.address, key: k),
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

/// Where the pairing stays while the app is closed. Each of these may throw a [VaultTrouble].
abstract interface class PairingVault {
  Future<Pairing?> read();
  Future<void> write(Pairing p);
  Future<void> clear();
}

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
  Future<Pairing?> read() async {
    final String? kept;
    try {
      kept = await _store.read(key: _name);
    } catch (_) {
      throw const VaultTrouble();
    }
    if (kept == null) return null;
    try {
      if (jsonDecode(kept) case {'address': final String a, 'key': final String k} when k.isNotEmpty) return Pairing(address: Uri.parse(a), key: k);
    } on FormatException {
      // nobody can read it: the same as none
    }
    return null;
  }

  /// Both in one entry: there is never an address with the key of another Mac.
  @override
  Future<void> write(Pairing p) async {
    try {
      await _store.write(key: _name, value: jsonEncode({'address': '${p.address}', 'key': p.key}));
    } catch (_) {
      throw const VaultTrouble();
    }
  }

  @override
  Future<void> clear() async {
    try {
      await _store.delete(key: _name);
    } catch (_) {
      throw const VaultTrouble();
    }
  }
}

/// For tests, and for a look around that leaves nothing behind.
class MemoryVault implements PairingVault {
  MemoryVault([this._kept]);
  Pairing? _kept;
  @override
  Future<Pairing?> read() async => _kept;
  @override
  Future<void> write(Pairing p) async => _kept = p;
  @override
  Future<void> clear() async => _kept = null;
}
