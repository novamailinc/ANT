/// Bridge to the native Android secure store.
///
/// Seed words and node credentials are encrypted with a key held in the
/// Android Keystore. Plain values cross this channel only in memory,
/// only when the user asked for the action, and are never logged.
library;

import 'package:flutter/services.dart';

class SecureStore {
  static const MethodChannel _channel =
      MethodChannel('store.novamail.ant/secure');

  Future<bool> hasSeed() async {
    return await _channel.invokeMethod<bool>('hasSeed') ?? false;
  }

  Future<void> storeSeed(List<String> words) async {
    await _channel.invokeMethod('storeSeed', {'words': words.join(' ')});
  }

  /// Reads the stored seed. Call only behind a biometric or password
  /// check and only on a secure screen.
  Future<List<String>?> readSeed() async {
    final joined = await _channel.invokeMethod<String>('readSeed');
    if (joined == null || joined.isEmpty) return null;
    return joined.split(' ');
  }

  Future<void> deleteSeed() async {
    await _channel.invokeMethod('deleteSeed');
  }

  Future<void> storeSecret(String key, String value) async {
    await _channel.invokeMethod('storeSecret', {'key': key, 'value': value});
  }

  Future<String?> readSecret(String key) async {
    return _channel.invokeMethod<String>('readSecret', {'key': key});
  }

  Future<void> deleteSecret(String key) async {
    await _channel.invokeMethod('deleteSecret', {'key': key});
  }

  Future<bool> biometricAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('biometricAvailable') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> authenticate(String title, String subtitle) async {
    try {
      return await _channel.invokeMethod<bool>('authenticate', {
            'title': title,
            'subtitle': subtitle,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  /// Blocks screenshots and screen recording while seed words show.
  Future<void> setSecureScreen(bool enabled) async {
    try {
      await _channel.invokeMethod('setSecureScreen', {'enabled': enabled});
    } on PlatformException {
      // The screen still works. The warning copy stays on screen.
    }
  }
}
