enum ContactCategory {
  friends('Friends'),
  professionals('Professionals'),
  mentors('Mentors');

  const ContactCategory(this.label);

  final String label;

  static ContactCategory fromStorage(Object? value) {
    if (value == null) return ContactCategory.professionals;
    for (final category in ContactCategory.values) {
      if (value == category.name) return category;
    }
    throw const FormatException('Saved contact category is invalid.');
  }
}

List<String> normalizeContactTags(Iterable<String> values) {
  final seen = <String>{};
  final tags = <String>[];
  for (final value in values) {
    final tag = value.trim();
    if (tag.isNotEmpty && seen.add(tag.toLowerCase())) {
      tags.add(tag);
    }
  }
  return tags;
}

enum ContactHistoryType {
  connection('Connection'),
  meeting('Meeting'),
  call('Call'),
  email('Email'),
  message('Message'),
  note('Note'),
  other('Other');

  const ContactHistoryType(this.label);

  final String label;

  static ContactHistoryType fromStorage(Object? value) {
    for (final type in ContactHistoryType.values) {
      if (value == type.name) return type;
    }
    throw const FormatException('Saved relationship history type is invalid.');
  }
}

class ContactHistoryEntry {
  const ContactHistoryEntry({
    required this.id,
    required this.type,
    required this.date,
    required this.details,
  });

  final String id;
  final ContactHistoryType type;
  final DateTime date;
  final String details;

  Map<String, Object> toJson() => {
        'id': id,
        'type': type.name,
        'date': date.toIso8601String(),
        'details': details,
      };

  factory ContactHistoryEntry.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['type'] is! String ||
        value['date'] is! String ||
        value['details'] is! String) {
      throw const FormatException('Saved relationship history is invalid.');
    }
    final date = DateTime.tryParse(value['date'] as String);
    if (date == null) {
      throw const FormatException('Saved relationship history date is invalid.');
    }
    return ContactHistoryEntry(
      id: value['id'] as String,
      type: ContactHistoryType.fromStorage(value['type']),
      date: date,
      details: value['details'] as String,
    );
  }
}

class ProfessionalContact {
  const ProfessionalContact({
    required this.id,
    required this.name,
    required this.jobTitle,
    required this.company,
    required this.email,
    required this.phone,
    this.category = ContactCategory.professionals,
    this.notes = '',
    this.connectionDate,
    this.eventDetails = '',
    this.followUpDate,
    this.followUpCompleted = false,
    this.relationshipHistory = const [],
    this.tags = const [],
    this.isFavorite = false,
  });

  final String id;
  final String name;
  final String jobTitle;
  final String company;
  final String email;
  final String phone;
  final ContactCategory category;
  final String notes;
  final DateTime? connectionDate;
  final String eventDetails;
  final DateTime? followUpDate;
  final bool followUpCompleted;
  final List<ContactHistoryEntry> relationshipHistory;
  final List<String> tags;
  final bool isFavorite;

  ProfessionalContact copyWith({
    String? name,
    String? jobTitle,
    String? company,
    String? email,
    String? phone,
    ContactCategory? category,
    String? notes,
    DateTime? connectionDate,
    bool clearConnectionDate = false,
    String? eventDetails,
    DateTime? followUpDate,
    bool clearFollowUpDate = false,
    bool? followUpCompleted,
    List<ContactHistoryEntry>? relationshipHistory,
    List<String>? tags,
    bool? isFavorite,
  }) =>
      ProfessionalContact(
        id: id,
        name: name ?? this.name,
        jobTitle: jobTitle ?? this.jobTitle,
        company: company ?? this.company,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        category: category ?? this.category,
        notes: notes ?? this.notes,
        connectionDate: clearConnectionDate
            ? null
            : connectionDate ?? this.connectionDate,
        eventDetails: eventDetails ?? this.eventDetails,
        followUpDate:
            clearFollowUpDate ? null : followUpDate ?? this.followUpDate,
        followUpCompleted: followUpCompleted ?? this.followUpCompleted,
        relationshipHistory: relationshipHistory ?? this.relationshipHistory,
        tags: tags ?? this.tags,
        isFavorite: isFavorite ?? this.isFavorite,
      );

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.take(2).map((part) => part[0].toUpperCase()).join();
  }

  String get roleAndCompany {
    if (jobTitle.isEmpty) return company;
    if (company.isEmpty) return jobTitle;
    return '$jobTitle at $company';
  }

  List<ContactHistoryEntry> buildRelationshipTimeline({
    List<ContactHistoryEntry>? historyEntries,
  }) {
    final timeline = [
      if (connectionDate != null)
        ContactHistoryEntry(
          id: 'connection-$id',
          type: ContactHistoryType.connection,
          date: connectionDate!,
          details: eventDetails.isEmpty
              ? 'First connected with $name.'
              : eventDetails,
        ),
      ...(historyEntries ?? relationshipHistory),
    ]..sort((first, second) => second.date.compareTo(first.date));
    return timeline;
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'jobTitle': jobTitle,
        'company': company,
        'email': email,
        'phone': phone,
        'category': category.name,
        'notes': notes,
        'connectionDate': connectionDate?.toIso8601String(),
        'eventDetails': eventDetails,
        'followUpDate': followUpDate?.toIso8601String(),
        'followUpCompleted': followUpCompleted,
        'relationshipHistory':
            relationshipHistory.map((entry) => entry.toJson()).toList(),
        'tags': tags,
        'isFavorite': isFavorite,
      };

  factory ProfessionalContact.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['id'] is! String ||
        value['name'] is! String ||
        (value['name'] as String).trim().isEmpty ||
        value['jobTitle'] is! String ||
        value['company'] is! String ||
        value['email'] is! String ||
        value['phone'] is! String ||
        (value['notes'] != null && value['notes'] is! String) ||
        (value['connectionDate'] != null &&
            value['connectionDate'] is! String) ||
        (value['eventDetails'] != null && value['eventDetails'] is! String) ||
        (value['followUpDate'] != null && value['followUpDate'] is! String) ||
        (value['followUpCompleted'] != null &&
            value['followUpCompleted'] is! bool) ||
        (value['relationshipHistory'] != null &&
            value['relationshipHistory'] is! List<dynamic>) ||
        (value['tags'] != null &&
            (value['tags'] is! List<dynamic> ||
                (value['tags'] as List<dynamic>).any((tag) => tag is! String))) ||
        (value['isFavorite'] != null && value['isFavorite'] is! bool)) {
      throw const FormatException('Saved contact data is invalid.');
    }

    final category = ContactCategory.fromStorage(value['category']);
    final encodedDate = value['connectionDate'] as String?;
    final connectionDate = encodedDate == null || encodedDate.isEmpty
        ? null
        : DateTime.tryParse(encodedDate);
    if (encodedDate != null && encodedDate.isNotEmpty && connectionDate == null) {
      throw const FormatException('Saved contact date is invalid.');
    }
    final encodedFollowUpDate = value['followUpDate'] as String?;
    final followUpDate = encodedFollowUpDate == null || encodedFollowUpDate.isEmpty
        ? null
        : DateTime.tryParse(encodedFollowUpDate);
    if (encodedFollowUpDate != null &&
        encodedFollowUpDate.isNotEmpty &&
        followUpDate == null) {
      throw const FormatException('Saved follow-up date is invalid.');
    }
    final encodedHistory = value['relationshipHistory'] as List<dynamic>? ?? [];
    final relationshipHistory =
        encodedHistory.map(ContactHistoryEntry.fromJson).toList();
    final encodedTags = value['tags'] as List<dynamic>? ?? [];
    return ProfessionalContact(
      id: value['id'] as String,
      name: (value['name'] as String).trim(),
      jobTitle: value['jobTitle'] as String,
      company: value['company'] as String,
      email: value['email'] as String,
      phone: value['phone'] as String,
      category: category,
      notes: value['notes'] as String? ?? '',
      connectionDate: connectionDate,
      eventDetails: value['eventDetails'] as String? ?? '',
      followUpDate: followUpDate,
      followUpCompleted:
          followUpDate != null && (value['followUpCompleted'] as bool? ?? false),
      relationshipHistory: relationshipHistory,
      tags: normalizeContactTags(encodedTags.cast<String>()),
      isFavorite: value['isFavorite'] as bool? ?? false,
    );
  }
}
