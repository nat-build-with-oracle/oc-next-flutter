import 'dart:convert';

import 'package:crypto/crypto.dart';

/// How a device and the Mac know each other without ever saying the key. The same letters as DoorSeal.swift in oc-next.
///
/// The Mac has a new word for every start of its app. A device asks for it and gets it with a proof that only somebody
/// who has the key can make; every request after that carries a seal over what it asks for.
abstract final class DoorSeal {
  static String proof(String key, {required String word, required String nonce}) => _mac(key, ['door', word, nonce]);

  /// [path]: as it stands in the request, with its question mark. [body]: the sum of what is sent along.
  static String seal(String key, {required String word, required String method, required String path, required String body}) =>
      _mac(key, ['ask', word, method, path, body]);

  static String sum(List<int> data) => sha256.convert(data).toString();

  /// Takes as long for a near miss as for a far one.
  static bool same(String a, String b) => sha256.convert(utf8.encode(a)) == sha256.convert(utf8.encode(b));

  static String _mac(String key, List<String> said) => Hmac(sha256, utf8.encode(key)).convert(utf8.encode(said.join('\n'))).toString();
}
