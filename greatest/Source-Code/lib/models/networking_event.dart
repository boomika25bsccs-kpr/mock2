class NetworkingEvent {
  const NetworkingEvent({
    required this.id,
    required this.title,
    required this.date,
    required this.location,
    required this.details,
  });

  final String id;
  final String title;
  final DateTime date;
  final String location;
  final String details;

  NetworkingEvent copyWith({
    String? title,
    DateTime? date,
    String? location,
    String? details,
  }) =>
      NetworkingEvent(
        id: id,
        title: title ?? this.title,
        date: date ?? this.date,
        location: location ?? this.location,
        details: details ?? this.details,
      );

  Map<String, Object> toJson() => {
        'id': id,
        'title': title,
        'date': date.toIso8601String(),
        'location': location,
        'details': details,
      };

  factory NetworkingEvent.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['title'] is! String ||
        (value['title'] as String).trim().isEmpty ||
        value['date'] is! String ||
        value['location'] is! String ||
        value['details'] is! String) {
      throw const FormatException('Saved event data is invalid.');
    }

    final date = DateTime.tryParse(value['date'] as String);
    if (date == null) {
      throw const FormatException('Saved event date is invalid.');
    }

    return NetworkingEvent(
      id: value['id'] as String,
      title: (value['title'] as String).trim(),
      date: date,
      location: value['location'] as String,
      details: value['details'] as String,
    );
  }
}
