import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import '../models/professional_contact.dart';

enum FollowUpNotificationResult {
  scheduled,
  cancelled,
  datePassed,
  permissionDenied,
}

class FollowUpNotificationException implements Exception {
  const FollowUpNotificationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class FollowUpNotificationsService {
  FollowUpNotificationsService._();

  static final instance = FollowUpNotificationsService._();
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<FollowUpNotificationResult> syncReminder(
    String accountEmail,
    ProfessionalContact contact,
  ) async {
    await _ensureInitialized();
    final id = _notificationId(accountEmail, contact.id);
    try {
      await _plugin.cancel(id);
      final date = contact.followUpDate;
      if (date == null || contact.followUpCompleted) {
        return FollowUpNotificationResult.cancelled;
      }

      final scheduledDate = timezone.TZDateTime(
        timezone.local,
        date.year,
        date.month,
        date.day,
        9,
      );
      if (!scheduledDate.isAfter(timezone.TZDateTime.now(timezone.local))) {
        return FollowUpNotificationResult.datePassed;
      }

      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (await android?.requestNotificationsPermission() == false) {
        return FollowUpNotificationResult.permissionDenied;
      }

      await _plugin.zonedSchedule(
        id: id,
        title: 'NetworkNook follow-up',
        body: 'It is time to follow up with ${contact.name}.',
        scheduledDate: scheduledDate,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'networknook_follow_ups',
            'Networking follow-ups',
            channelDescription:
                'Local reminders for saved professional contacts.',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
      return FollowUpNotificationResult.scheduled;
    } on PlatformException catch (error) {
      throw FollowUpNotificationException(
        error.message ?? 'The device could not schedule this notification.',
      );
    } on MissingPluginException {
      throw const FollowUpNotificationException(
        'Device notifications are unavailable on this platform.',
      );
    }
  }

  Future<void> cancelReminder(String accountEmail, String contactId) async {
    await _ensureInitialized();
    try {
      await _plugin.cancel(_notificationId(accountEmail, contactId));
    } on PlatformException catch (error) {
      throw FollowUpNotificationException(
        error.message ?? 'The device could not cancel this notification.',
      );
    } on MissingPluginException {
      throw const FollowUpNotificationException(
        'Device notifications are unavailable on this platform.',
      );
    }
  }

  Future<void> _ensureInitialized() async {
    if (_initialized) return;

    try {
      timezone_data.initializeTimeZones();
      final timezoneInfo = await FlutterTimezone.getLocalTimezone();
      final location =
          timezone.timeZoneDatabase.locations[timezoneInfo.identifier];
      if (location == null) {
        throw const FollowUpNotificationException(
          'The device time zone could not be identified.',
        );
      }
      timezone.setLocalLocation(location);
      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      _initialized = true;
    } on FollowUpNotificationException {
      rethrow;
    } on PlatformException catch (error) {
      throw FollowUpNotificationException(
        error.message ?? 'Device notifications could not be initialized.',
      );
    } on MissingPluginException {
      throw const FollowUpNotificationException(
        'Device notifications are unavailable on this platform.',
      );
    }
  }

  int _notificationId(String accountEmail, String contactId) {
    final value = '${accountEmail.trim().toLowerCase()}|$contactId';
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash = ((hash ^ codeUnit) * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }
}
