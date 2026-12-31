import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/networking_event.dart';

class EventStorageException implements Exception {
  const EventStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class NetworkingEventsService {
  Future<List<NetworkingEvent>> loadEvents(String accountEmail) async {
    final preferences = await SharedPreferences.getInstance();
    final encodedEvents = preferences.getString(_storageKey(accountEmail));
    if (encodedEvents == null) return [];

    try {
      final decodedEvents = jsonDecode(encodedEvents);
      if (decodedEvents is! List<dynamic>) {
        throw const EventStorageException('Saved event data is invalid.');
      }
      final events = decodedEvents.map(NetworkingEvent.fromJson).toList();
      events.sort((first, second) => first.date.compareTo(second.date));
      return events;
    } on FormatException {
      throw const EventStorageException('Saved event data is invalid.');
    }
  }

  Future<void> saveEvent(String accountEmail, NetworkingEvent event) async {
    if (event.title.trim().isEmpty) {
      throw const EventStorageException('An event title is required.');
    }

    final events = await loadEvents(accountEmail);
    if (events.any((saved) => saved.id == event.id)) {
      throw const EventStorageException('This event is already saved.');
    }
    events.add(event);
    await _writeEvents(accountEmail, events);
  }

  Future<void> updateEvent(String accountEmail, NetworkingEvent event) async {
    final events = await loadEvents(accountEmail);
    final index = events.indexWhere((saved) => saved.id == event.id);
    if (index == -1) {
      throw const EventStorageException(
        'This event no longer exists. Refresh and try again.',
      );
    }
    events[index] = event;
    await _writeEvents(accountEmail, events);
  }

  Future<void> removeEvent(String accountEmail, String eventId) async {
    final events = await loadEvents(accountEmail);
    final remaining = events.where((event) => event.id != eventId).toList();
    if (remaining.length == events.length) {
      throw const EventStorageException(
        'This event no longer exists. Refresh and try again.',
      );
    }
    await _writeEvents(accountEmail, remaining);
  }

  Future<void> _writeEvents(
    String accountEmail,
    List<NetworkingEvent> events,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final encodedEvents = jsonEncode(
      events.map((event) => event.toJson()).toList(),
    );
    if (!await preferences.setString(_storageKey(accountEmail), encodedEvents)) {
      throw const EventStorageException(
        'Could not save your events on this device.',
      );
    }
  }

  static String _storageKey(String email) {
    final accountId = base64Url.encode(utf8.encode(email.trim().toLowerCase()));
    return 'networknook.events.$accountId';
  }
}
