import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/professional_contact.dart';

class ContactStorageException implements Exception {
  const ContactStorageException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ContactsService {
  Future<List<ProfessionalContact>> loadContacts(String accountEmail) async {
    final preferences = await SharedPreferences.getInstance();
    final encodedContacts = preferences.getString(_storageKey(accountEmail));
    if (encodedContacts == null) return [];

    try {
      final decodedContacts = jsonDecode(encodedContacts);
      if (decodedContacts is! List<dynamic>) {
        throw const ContactStorageException('Saved contact data is invalid.');
      }
      final contacts = decodedContacts
          .map(ProfessionalContact.fromJson)
          .toList();
      contacts.sort(
        (first, second) =>
            first.name.toLowerCase().compareTo(second.name.toLowerCase()),
      );
      return contacts;
    } on FormatException {
      throw const ContactStorageException('Saved contact data is invalid.');
    }
  }

  Future<String> exportJsonBackup(String accountEmail) async {
    final contacts = await loadContacts(accountEmail);
    return jsonEncode({
      'format': 'networknook.contacts',
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'contacts': contacts.map((contact) => contact.toJson()).toList(),
    });
  }

  Future<String> exportCsv(String accountEmail) async {
    final contacts = await loadContacts(accountEmail);
    final rows = <List<String>>[
      [
        'name',
        'job_title',
        'company',
        'email',
        'phone',
        'category',
        'tags',
        'connection_date',
        'event_details',
        'conversation_notes',
        'follow_up_date',
        'follow_up_completed',
        'favorite',
        'relationship_history',
      ],
      for (final contact in contacts)
        [
          contact.name,
          contact.jobTitle,
          contact.company,
          contact.email,
          contact.phone,
          contact.category.label,
          contact.tags.join('; '),
          contact.connectionDate?.toIso8601String() ?? '',
          contact.eventDetails,
          contact.notes,
          contact.followUpDate?.toIso8601String() ?? '',
          contact.followUpCompleted.toString(),
          contact.isFavorite.toString(),
          jsonEncode(
            contact.relationshipHistory
                .map((entry) => entry.toJson())
                .toList(),
          ),
        ],
    ];
    return rows
        .map((row) => row.map(_escapeCsvValue).join(','))
        .join('\r\n');
  }

  Future<void> saveContact(
    String accountEmail,
    ProfessionalContact contact,
  ) async {
    if (contact.name.trim().isEmpty) {
      throw const ContactStorageException('A contact name is required.');
    }

    final contacts = await loadContacts(accountEmail);
    final email = contact.email.trim().toLowerCase();
    if (email.isNotEmpty &&
        contacts.any((saved) => saved.email.trim().toLowerCase() == email)) {
      throw const ContactStorageException(
        'A contact with this email is already saved.',
      );
    }
    contacts.add(contact.copyWith(tags: normalizeContactTags(contact.tags)));
    await _writeContacts(accountEmail, contacts);
  }

  Future<ProfessionalContact> updateContact(
    String accountEmail,
    ProfessionalContact updatedContact,
  ) async {
    if (updatedContact.name.trim().isEmpty) {
      throw const ContactStorageException('A contact name is required.');
    }

    final contacts = await loadContacts(accountEmail);
    final index = contacts.indexWhere(
      (contact) => contact.id == updatedContact.id,
    );
    if (index == -1) {
      throw const ContactStorageException(
        'This contact is no longer in your network. Refresh and try again.',
      );
    }
    final email = updatedContact.email.trim().toLowerCase();
    if (email.isNotEmpty &&
        contacts.any(
          (saved) =>
              saved.id != updatedContact.id &&
              saved.email.trim().toLowerCase() == email,
        )) {
      throw const ContactStorageException(
        'A contact with this email is already saved.',
      );
    }

    final savedContact = contacts[index].copyWith(
      name: updatedContact.name.trim(),
      jobTitle: updatedContact.jobTitle.trim(),
      company: updatedContact.company.trim(),
      email: updatedContact.email.trim(),
      phone: updatedContact.phone.trim(),
      category: updatedContact.category,
      connectionDate: updatedContact.connectionDate,
      clearConnectionDate: updatedContact.connectionDate == null,
      eventDetails: updatedContact.eventDetails.trim(),
      tags: normalizeContactTags(updatedContact.tags),
    );
    contacts[index] = savedContact;
    await _writeContacts(accountEmail, contacts);
    return savedContact;
  }

  Future<void> removeContact(String accountEmail, String contactId) async {
    final contacts = await loadContacts(accountEmail);
    final remaining = contacts.where((contact) => contact.id != contactId).toList();
    if (remaining.length == contacts.length) {
      throw const ContactStorageException(
        'This contact is no longer in your network. Refresh and try again.',
      );
    }
    await _writeContacts(accountEmail, remaining);
  }

  Future<void> updateNotes(
    String accountEmail,
    String contactId,
    String notes,
  ) async {
    final contacts = await loadContacts(accountEmail);
    final index = contacts.indexWhere((contact) => contact.id == contactId);
    if (index == -1) {
      throw const ContactStorageException(
        'This contact is no longer in your network. Refresh and try again.',
      );
    }
    contacts[index] = contacts[index].copyWith(notes: notes.trim());
    await _writeContacts(accountEmail, contacts);
  }

  Future<void> updateFollowUpDate(
    String accountEmail,
    String contactId,
    DateTime? followUpDate,
  ) async {
    final contacts = await loadContacts(accountEmail);
    final index = contacts.indexWhere((contact) => contact.id == contactId);
    if (index == -1) {
      throw const ContactStorageException(
        'This contact is no longer in your network. Refresh and try again.',
      );
    }
    final dateOnly = followUpDate == null
        ? null
        : DateTime(followUpDate.year, followUpDate.month, followUpDate.day);
    final previousDate = contacts[index].followUpDate;
    final dateChanged = dateOnly == null ||
        previousDate == null ||
        !DateTime(
          previousDate.year,
          previousDate.month,
          previousDate.day,
        ).isAtSameMomentAs(dateOnly);
    contacts[index] = contacts[index].copyWith(
      followUpDate: dateOnly,
      clearFollowUpDate: dateOnly == null,
      followUpCompleted:
          dateChanged ? false : contacts[index].followUpCompleted,
    );
    await _writeContacts(accountEmail, contacts);
  }

  Future<void> updateFollowUpCompletion(
    String accountEmail,
    String contactId,
    bool completed,
  ) async {
    final contacts = await loadContacts(accountEmail);
    final index = contacts.indexWhere((contact) => contact.id == contactId);
    if (index == -1) {
      throw const ContactStorageException(
        'This contact is no longer in your network. Refresh and try again.',
      );
    }
    if (contacts[index].followUpDate == null) {
      throw const ContactStorageException(
        'Set a follow-up date before updating its completion status.',
      );
    }
    contacts[index] = contacts[index].copyWith(
      followUpCompleted: completed,
    );
    await _writeContacts(accountEmail, contacts);
  }

  Future<void> updateFavorite(
    String accountEmail,
    String contactId,
    bool isFavorite,
  ) async {
    final contacts = await loadContacts(accountEmail);
    final index = contacts.indexWhere((contact) => contact.id == contactId);
    if (index == -1) {
      throw const ContactStorageException(
        'This contact is no longer in your network. Refresh and try again.',
      );
    }
    contacts[index] = contacts[index].copyWith(isFavorite: isFavorite);
    await _writeContacts(accountEmail, contacts);
  }

  Future<void> addRelationshipHistoryEntry(
    String accountEmail,
    String contactId,
    ContactHistoryEntry entry,
  ) async {
    if (entry.details.trim().isEmpty) {
      throw const ContactStorageException(
        'Add details before saving a history entry.',
      );
    }
    final contacts = await loadContacts(accountEmail);
    final index = contacts.indexWhere((contact) => contact.id == contactId);
    if (index == -1) {
      throw const ContactStorageException(
        'This contact is no longer in your network. Refresh and try again.',
      );
    }
    final current = contacts[index];
    if (current.relationshipHistory.any((saved) => saved.id == entry.id)) {
      throw const ContactStorageException(
        'This relationship history entry is already saved.',
      );
    }
    contacts[index] = current.copyWith(
      relationshipHistory: [...current.relationshipHistory, entry],
    );
    await _writeContacts(accountEmail, contacts);
  }

  Future<void> removeRelationshipHistoryEntry(
    String accountEmail,
    String contactId,
    String entryId,
  ) async {
    final contacts = await loadContacts(accountEmail);
    final index = contacts.indexWhere((contact) => contact.id == contactId);
    if (index == -1) {
      throw const ContactStorageException(
        'This contact is no longer in your network. Refresh and try again.',
      );
    }
    final current = contacts[index];
    final remaining = current.relationshipHistory
        .where((entry) => entry.id != entryId)
        .toList();
    if (remaining.length == current.relationshipHistory.length) {
      throw const ContactStorageException(
        'This history entry no longer exists. Refresh and try again.',
      );
    }
    contacts[index] = current.copyWith(relationshipHistory: remaining);
    await _writeContacts(accountEmail, contacts);
  }

  Future<void> _writeContacts(
    String accountEmail,
    List<ProfessionalContact> contacts,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final encodedContacts = jsonEncode(
      contacts.map((contact) => contact.toJson()).toList(),
    );
    if (!await preferences.setString(_storageKey(accountEmail), encodedContacts)) {
      throw const ContactStorageException(
        'Could not save your contacts on this device.',
      );
    }
  }

  static String _storageKey(String email) {
    final accountId = base64Url.encode(utf8.encode(email.trim().toLowerCase()));
    return 'networknook.contacts.$accountId';
  }

  static String _escapeCsvValue(String value) =>
      '"${value.replaceAll('"', '""')}"';
}
