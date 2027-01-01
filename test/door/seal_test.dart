import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oc_next/door/seal.dart';

/// The expected letters were printed by DoorSeal.swift itself (oc-next 98de523), not worked out here.
void main() {
  const said = '{"id":"1","text":"สวัสดี 🌙"}';
  test('the proof of the Mac', () {
    expect(DoorSeal.proof('stage', word: 'w0rd', nonce: 'abc'), 'b5577d74660f4a16a66f276677885018bb9f20cc3dcfb793d5de9c907cfd5834');
  });
  test('the sum of a body, and of none', () {
    expect(DoorSeal.sum(utf8.encode(said)), 'c50826faeb7bfcf67038109655cb4faa2d03c70b888714ab2f11919f29bf457c');
    expect(DoorSeal.sum(const []), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  });
  test('a seal over words', () {
    expect(
      DoorSeal.seal('stage', word: 'w0rd', method: 'POST', path: '/one/say', body: DoorSeal.sum(utf8.encode(said))),
      '1fb8ce55674a11ebc29f8ce92fe53dd002dcf544be12a7a36b075953768e93dd',
    );
  });
  test('a seal over a question, with a key that is not ASCII', () {
    expect(
      DoorSeal.seal('กุญแจ', word: 'w0rd', method: 'GET', path: '/one/talk?id=a%40b&bytes=100000', body: DoorSeal.sum(const [])),
      '2abb4a9a5efa75dc9926575c809e62cff4e6005491894cc4e1222596f5f37a6c',
    );
  });
}
