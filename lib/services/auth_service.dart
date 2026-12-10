import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

enum BiometricKind { none, fingerprint, face, generic }

/// App PIN (salted + stretched SHA-256 in the platform keystore) and
/// biometric unlock via local_auth.
class AuthService {
  AuthService({FlutterSecureStorage? storage, LocalAuthentication? localAuth})
      : _storage = storage ?? const FlutterSecureStorage(),
        _auth = localAuth ?? LocalAuthentication();

  final FlutterSecureStorage _storage;
  final LocalAuthentication _auth;

  static const _pinKey = 'ep_pin_hash_v1';
  static const _pinLengthKey = 'ep_pin_len_v1';
  static const _iterations = 20000;

  Future<bool> hasPin() async {
    try {
      return (await _storage.read(key: _pinKey)) != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> setPin(String pin) async {
    _validate(pin);
    final salt = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    final hash = _derive(pin, salt);
    await _storage.write(key: _pinKey, value: '${base64Encode(salt)}:${base64Encode(hash)}');
    await _storage.write(key: _pinLengthKey, value: '${pin.length}');
  }

  /// Length of the stored PIN so the lock screen can verify automatically.
  Future<int> pinLength() async {
    try {
      return int.tryParse(await _storage.read(key: _pinLengthKey) ?? '') ?? 4;
    } catch (_) {
      return 4;
    }
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await _storage.read(key: _pinKey);
    if (stored == null) return false;
    final parts = stored.split(':');
    if (parts.length != 2) return false;
    final salt = base64Decode(parts[0]);
    final expected = base64Decode(parts[1]);
    final actual = _derive(pin, salt);
    // Constant-time comparison.
    if (actual.length != expected.length) return false;
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  Future<void> clearPin() async {
    await _storage.delete(key: _pinKey);
    await _storage.delete(key: _pinLengthKey);
  }

  static void _validate(String pin) {
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      throw ArgumentError('PIN must be 4 to 6 digits');
    }
  }

  static List<int> _derive(String pin, List<int> salt) {
    var digest = sha256.convert([...salt, ...utf8.encode(pin)]).bytes;
    for (var i = 1; i < _iterations; i++) {
      digest = sha256.convert([...digest, ...salt]).bytes;
    }
    return digest;
  }

  Future<BiometricKind> biometricKind() async {
    try {
      if (!await _auth.isDeviceSupported() || !await _auth.canCheckBiometrics) {
        return BiometricKind.none;
      }
      final types = await _auth.getAvailableBiometrics();
      if (types.isEmpty) return BiometricKind.none;
      if (types.contains(BiometricType.face)) return BiometricKind.face;
      if (types.contains(BiometricType.fingerprint)) return BiometricKind.fingerprint;
      return BiometricKind.generic;
    } catch (e) {
      debugPrint('Biometric check failed: $e');
      return BiometricKind.none;
    }
  }

  Future<bool> authenticateBiometric() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock SpendChat',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      debugPrint('Biometric auth failed: $e');
      return false;
    }
  }
}
