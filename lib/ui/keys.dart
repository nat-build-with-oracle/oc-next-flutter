import 'package:flutter/services.dart';

const _device = MethodChannel('oc-next/device');

/// Real keys are connected to this iPad or iPhone (AppDelegate.swift).
Future<bool> hasKeys() async {
  try {
    return await _device.invokeMethod<bool>('hasKeys') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
