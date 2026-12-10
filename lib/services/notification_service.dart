import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Notification id ranges. Kept disjoint so each feature can reschedule
/// its own notifications without touching others.
abstract final class NotificationIds {
  static const missedStart = 1000; // 1000-1013: next 14 evenings
  static const missedEnd = 1013;
  static const remindersStart = 2000; // bills, cards, EMIs
  static const remindersEnd = 5999;
  static const budgetStart = 6000;
  static const budgetEnd = 6999;
}

/// Thin wrapper around flutter_local_notifications so the rest of the app
/// never depends on plugin APIs directly.
class NotificationService {
  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Invoked when the user taps a notification. Payload format is defined
  /// by the caller (e.g. "route:/bills").
  void Function(String? payload)? onTap;

  static const _reminderChannel = AndroidNotificationDetails(
    'reminders',
    'Reminders',
    channelDescription: 'Bill due dates and daily expense reminders',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
  );

  static const _alertChannel = AndroidNotificationDetails(
    'alerts',
    'Budget alerts',
    channelDescription: 'Warnings when you approach a budget limit',
    importance: Importance.high,
    priority: Priority.high,
  );

  Future<void> init() async {
    if (_ready) return;
    try {
      await _initTimezone();
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_spendchat'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );
      await _plugin.initialize(
        settings,
        onDidReceiveNotificationResponse: (response) => onTap?.call(response.payload),
      );
      _ready = true;
    } catch (e, st) {
      debugPrint('Notification init failed: $e\n$st');
    }
  }

  /// Payload of the notification that launched the app, if any.
  Future<String?> launchPayload() async {
    if (!_ready) return null;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details?.didNotificationLaunchApp ?? false) {
        return details!.notificationResponse?.payload;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.requestNotificationsPermission() ?? false;
      final ios = _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(alert: true, badge: true, sound: true) ?? false;
      }
    } catch (e) {
      debugPrint('Notification permission request failed: $e');
    }
    return false;
  }

  Future<void> showNow({
    required int id,
    required String title,
    required String body,
    String? payload,
    bool alert = false,
  }) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id,
        title,
        body,
        NotificationDetails(
          android: alert ? _alertChannel : _reminderChannel,
          iOS: const DarwinNotificationDetails(),
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint('showNow failed: $e');
    }
  }

  /// Schedules a one-shot notification at local wall-clock [when].
  /// Uses inexact alarms so no SCHEDULE_EXACT_ALARM permission is needed.
  Future<void> scheduleAt({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_ready || !when.isAfter(DateTime.now())) return;
    try {
      await _plugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(when, tz.local),
        const NotificationDetails(
          android: _reminderChannel,
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
    } catch (e) {
      debugPrint('scheduleAt failed: $e');
    }
  }

  Future<void> cancel(int id) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id);
    } catch (_) {}
  }

  /// Cancels pending (scheduled) notifications whose id is in [start, end].
  Future<void> cancelRange(int start, int end) async {
    if (!_ready) return;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final p in pending) {
        if (p.id >= start && p.id <= end) await _plugin.cancel(p.id);
      }
    } catch (e) {
      debugPrint('cancelRange failed: $e');
    }
  }

  /// Picks the IANA zone matching the device offset without extra plugins.
  static Future<void> _initTimezone() async {
    tzdata.initializeTimeZones();
    final now = DateTime.now();
    final offset = now.timeZoneOffset;
    const preferred = {
      'IST': 'Asia/Kolkata',
      'GMT+05:30': 'Asia/Kolkata',
      'PKT': 'Asia/Karachi',
      'NPT': 'Asia/Kathmandu',
      'GST': 'Asia/Dubai',
      'SGT': 'Asia/Singapore',
    };
    try {
      final name = preferred[now.timeZoneName];
      if (name != null) {
        tz.setLocalLocation(tz.getLocation(name));
        return;
      }
      tz.Location? offsetOnly;
      for (final loc in tz.timeZoneDatabase.locations.values) {
        final zone = loc.currentTimeZone;
        if (zone.offset != offset.inMilliseconds) continue;
        if (zone.abbreviation == now.timeZoneName) {
          tz.setLocalLocation(loc);
          return;
        }
        offsetOnly ??= loc;
      }
      tz.setLocalLocation(offsetOnly ?? tz.UTC);
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }
  }
}
