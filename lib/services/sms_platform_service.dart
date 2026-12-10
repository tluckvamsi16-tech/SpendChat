import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Raw SMS handed over by the Android side.
class RawSms {
  const RawSms({required this.hash, required this.sender, required this.body, required this.receivedAt});

  final String hash;
  final String sender;
  final String body;
  final DateTime receivedAt;

  factory RawSms.fromMap(Map<Object?, Object?> m) => RawSms(
        hash: m['hash']! as String,
        sender: (m['sender'] as String?) ?? '',
        body: (m['body'] as String?) ?? '',
        receivedAt: DateTime.fromMillisecondsSinceEpoch((m['receivedAt']! as num).toInt()),
      );
}

class PendingSmsBatch {
  const PendingSmsBatch(this.messages, this.ignoredHashes);
  final List<RawSms> messages;
  final List<String> ignoredHashes;
  static const empty = PendingSmsBatch([], []);
}

/// Action chosen on the native "Transaction Detected" notification.
class SmsNotificationAction {
  const SmsNotificationAction({required this.action, required this.hash});
  final String action; // save | edit | review
  final String hash;

  static SmsNotificationAction? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final action = raw['action'] as String?;
    final hash = raw['hash'] as String?;
    if (action == null || hash == null) return null;
    return SmsNotificationAction(action: action, hash: hash);
  }
}

/// Dart side of the `spendchat/sms` method channel (Android only).
/// iOS does not allow apps to read SMS, so every call is a no-op there.
class SmsPlatformService {
  SmsPlatformService() {
    if (isSupported) {
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'onNotificationAction') {
          final a = SmsNotificationAction.fromMap(call.arguments);
          if (a != null) _actions.add(a);
        }
        return null;
      });
    }
  }

  static const _channel = MethodChannel('spendchat/sms');
  final _actions = StreamController<SmsNotificationAction>.broadcast();

  bool get isSupported => !kIsWeb && Platform.isAndroid;

  /// Notification actions received while the app is running.
  Stream<SmsNotificationAction> get actions => _actions.stream;

  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    return await _invoke<bool>('hasPermission') ?? false;
  }

  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    return await _invoke<bool>('requestPermission') ?? false;
  }

  /// Native receiver ignores incoming SMS while disabled.
  Future<void> setEnabled(bool enabled) async {
    if (!isSupported) return;
    await _invoke<void>('setEnabled', {'enabled': enabled});
  }

  /// Messages captured by the background receiver since the last call.
  Future<PendingSmsBatch> takePending() async {
    if (!isSupported) return PendingSmsBatch.empty;
    final raw = await _invoke<Map<Object?, Object?>>('takePending');
    if (raw == null) return PendingSmsBatch.empty;
    final msgs = (raw['pending'] as List<Object?>? ?? const [])
        .whereType<Map<Object?, Object?>>()
        .map(RawSms.fromMap)
        .toList();
    final ignored = (raw['ignored'] as List<Object?>? ?? const []).whereType<String>().toList();
    return PendingSmsBatch(msgs, ignored);
  }

  /// Reads transaction-like messages from the inbox (requires READ_SMS).
  Future<List<RawSms>> readInbox({required DateTime since, int limit = 500}) async {
    if (!isSupported) return const [];
    final raw = await _invoke<List<Object?>>(
        'readInbox', {'since': since.millisecondsSinceEpoch, 'limit': limit});
    return (raw ?? const []).whereType<Map<Object?, Object?>>().map(RawSms.fromMap).toList();
  }

  /// Action that cold-started the app from a notification, if any.
  Future<SmsNotificationAction?> takeLaunchAction() async {
    if (!isSupported) return null;
    return SmsNotificationAction.fromMap(await _invoke<Object?>('takeLaunchAction'));
  }

  Future<void> cancelNotification(String hash) async {
    if (!isSupported) return;
    await _invoke<void>('cancelNotification', {'hash': hash});
  }

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      debugPrint('SMS channel $method failed: ${e.message}');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  void dispose() => _actions.close();
}
