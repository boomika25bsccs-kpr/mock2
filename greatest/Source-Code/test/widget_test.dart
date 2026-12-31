import 'dart:convert';

import 'package:flutter/material.dart'
    show Checkbox, DateUtils, Size, SizedBox, TextField, TextFormField;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:rainwater_calculator/app.dart';
import 'package:rainwater_calculator/models/networking_event.dart';
import 'package:rainwater_calculator/models/professional_contact.dart';
import 'package:rainwater_calculator/services/contacts_service.dart';
import 'package:rainwater_calculator/services/follow_up_notifications_service.dart';
import 'package:rainwater_calculator/services/local_auth_service.dart';
import 'package:rainwater_calculator/services/networking_events_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _notificationsChannel =
    MethodChannel('dexterous.com/flutter/local_notifications');
const _timezoneChannel = MethodChannel('flutter_timezone');
final _notificationMethodCalls = <String>[];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    _notificationMethodCalls.clear();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      _notificationsChannel,
      (call) async {
        _notificationMethodCalls.add(call.method);
        if (call.method == 'initialize' ||
            call.method == 'requestNotificationsPermission') {
          return true;
        }
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      _timezoneChannel,
      (call) async => 'Etc/UTC',
    );
  });

  testWidgets('Users can sign up, log out, sign in, and restore their session', (tester) async {
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    await tester.tap(find.text('New to NetworkNook? Create an account'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Jordan Davis');
    await tester.enterText(fields.at(1), 'jordan@example.com');
    await tester.enterText(fields.at(2), 'secure-pass-123');
    await tester.enterText(fields.at(3), 'secure-pass-123');
    await tester.ensureVisible(find.text('Create account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome, Jordan'), findsOneWidget);
    final preferences = await SharedPreferences.getInstance();
    final storedUsers = preferences.getString('networknook.local_users.v1')!;
    expect(storedUsers, isNot(contains('secure-pass-123')));

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Log out'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);

    final loginFields = find.byType(TextFormField);
    await tester.enterText(loginFields.at(0), ' JORDAN@example.com ');
    await tester.enterText(loginFields.at(1), 'secure-pass-123');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome, Jordan'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();
    expect(find.text('Welcome, Jordan'), findsOneWidget);
  });

  testWidgets('Wide layout keeps the sidebar visible', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();

    expect(find.text('NetworkNook'), findsOneWidget);
    expect(find.text('My network'), findsOneWidget);

    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    expect(
      find.text('Create an event to keep its date, location, and details in one place.'),
      findsOneWidget,
    );
  });

  testWidgets('Professional contacts can be saved and restored', (tester) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My network'));
    await tester.pumpAndSettle();
    expect(find.text('Your network starts here'), findsOneWidget);

    await tester.tap(find.text('Add contact'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Avery Morgan');
    await tester.enterText(fields.at(1), 'Product Designer');
    await tester.enterText(fields.at(2), 'Northstar');
    await tester.enterText(fields.at(3), 'avery@example.com');
    await tester.enterText(fields.at(4), '555-0100');
    await tester.tap(find.text('Professionals'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mentors'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(5), 'Met at the product summit.');
    await tester.enterText(fields.at(6), 'AI, Product Strategy');
    await tester.ensureVisible(find.text('Save contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save contact'));
    await tester.pumpAndSettle();

    expect(find.text('Avery Morgan'), findsOneWidget);
    expect(find.text('Product Designer at Northstar'), findsOneWidget);
    expect(find.text('avery@example.com'), findsOneWidget);
    expect(find.text('555-0100'), findsOneWidget);
    expect(find.text('Mentors'), findsOneWidget);

    final searchField = find.byType(TextField);
    await tester.enterText(searchField, 'NORTHSTAR');
    await tester.pumpAndSettle();
    expect(find.text('Avery Morgan'), findsOneWidget);
    await tester.enterText(searchField, 'avery@example.com');
    await tester.pumpAndSettle();
    expect(find.text('Avery Morgan'), findsOneWidget);
    await tester.enterText(searchField, '555-0100');
    await tester.pumpAndSettle();
    expect(find.text('Avery Morgan'), findsOneWidget);
    await tester.enterText(searchField, 'AI');
    await tester.pumpAndSettle();
    expect(find.text('Avery Morgan'), findsOneWidget);
    await tester.enterText(searchField, 'no-such-contact');
    await tester.pumpAndSettle();
    expect(find.text('No contacts match "no-such-contact".'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Friends (0)'));
    await tester.pumpAndSettle();
    expect(find.text('No contacts in Friends yet.'), findsOneWidget);
    await tester.tap(find.text('Mentors (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Avery Morgan'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'AI'));
    await tester.pumpAndSettle();
    expect(find.text('Avery Morgan'), findsOneWidget);
    await tester.tap(find.text('All tags'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Avery Morgan'));
    await tester.pumpAndSettle();
    expect(find.text('Contact profile'), findsOneWidget);
    expect(find.text('Northstar'), findsOneWidget);
    expect(find.text('avery@example.com'), findsOneWidget);
    expect(find.text('555-0100'), findsOneWidget);
    expect(find.text('Met at the product summit.'), findsNWidgets(2));
    expect(find.text('Connection date'), findsOneWidget);
    expect(find.text('Skills and interests'), findsOneWidget);
    expect(find.text('AI, Product Strategy'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'Discussed the upcoming launch and next steps.',
    );
    await tester.tap(find.text('Save notes'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    final savedContact =
        (await ContactsService().loadContacts('jordan@example.com')).single;
    expect(savedContact.notes, 'Discussed the upcoming launch and next steps.');
    expect(savedContact.eventDetails, 'Met at the product summit.');
    expect(savedContact.connectionDate, isNotNull);

    final listSearch = find.byType(TextField);
    await tester.enterText(listSearch, 'upcoming launch');
    await tester.pumpAndSettle();
    expect(find.text('Avery Morgan'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My network'));
    await tester.pumpAndSettle();
    expect(find.text('Avery Morgan'), findsOneWidget);
    expect(find.text('Mentors'), findsOneWidget);
  });

  testWidgets('Dashboard separates overdue and upcoming follow-up reminders', (
    tester,
  ) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    final today = DateUtils.dateOnly(DateTime.now());
    final contacts = ContactsService();
    await contacts.saveContact(
      'jordan@example.com',
      ProfessionalContact(
        id: 'overdue-contact',
        name: 'Casey Overdue',
        jobTitle: '',
        company: '',
        email: '',
        phone: '',
        followUpDate: today.subtract(const Duration(days: 1)),
      ),
    );
    await contacts.saveContact(
      'jordan@example.com',
      ProfessionalContact(
        id: 'upcoming-contact',
        name: 'Morgan Upcoming',
        jobTitle: '',
        company: '',
        email: '',
        phone: '',
        followUpDate: today,
      ),
    );
    await NetworkingEventsService().saveEvent(
      'jordan@example.com',
      NetworkingEvent(
        id: 'dashboard-event',
        title: 'Local networking breakfast',
        date: today.add(const Duration(days: 1)),
        location: 'Downtown',
        details: '',
      ),
    );

    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();

    expect(find.text('Saved contacts'), findsOneWidget);
    expect(find.text('Upcoming events'), findsNWidgets(2));
    expect(find.text('Active follow-ups'), findsOneWidget);
    expect(find.text('Local networking breakfast'), findsOneWidget);
    final activeFollowUpsCard = find.ancestor(
      of: find.text('Active follow-ups'),
      matching: find.byType(Card),
    );
    expect(
      find.descendant(
        of: activeFollowUpsCard,
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(find.text('Overdue (1)'), findsOneWidget);
    expect(find.text('Casey Overdue'), findsOneWidget);
    expect(find.text('Upcoming (1)'), findsOneWidget);
    expect(find.text('Morgan Upcoming'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);

    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('Completed (1)'), findsOneWidget);
    expect(find.text('Overdue (0)'), findsOneWidget);
    expect(
      find.descendant(
        of: activeFollowUpsCard,
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(
      (await contacts.loadContacts('jordan@example.com'))
          .singleWhere((contact) => contact.id == 'overdue-contact')
          .followUpCompleted,
      isTrue,
    );
  });

  test('Upcoming follow-ups schedule local notifications', () async {
    final today = DateUtils.dateOnly(DateTime.now());
    const contact = ProfessionalContact(
      id: 'notification-contact',
      name: 'Casey Reminder',
      jobTitle: '',
      company: '',
      email: '',
      phone: '',
    );
    final notifications = FollowUpNotificationsService.instance;
    final result = await notifications.syncReminder(
      'jordan@example.com',
      contact.copyWith(followUpDate: today.add(const Duration(days: 1))),
    );

    expect(result, FollowUpNotificationResult.scheduled);
    expect(_notificationMethodCalls, contains('requestNotificationsPermission'));
    expect(_notificationMethodCalls, contains('zonedSchedule'));

    await notifications.syncReminder(
      'jordan@example.com',
      contact.copyWith(
        followUpDate: today.add(const Duration(days: 1)),
        followUpCompleted: true,
      ),
    );
    expect(_notificationMethodCalls.where((method) => method == 'cancel'), hasLength(2));
  });

  testWidgets('Calendar displays events and contact follow-ups by date', (
    tester,
  ) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    final today = DateUtils.dateOnly(DateTime.now());
    await ContactsService().saveContact(
      'jordan@example.com',
      ProfessionalContact(
        id: 'calendar-contact',
        name: 'Casey Calendar',
        jobTitle: '',
        company: '',
        email: '',
        phone: '',
        followUpDate: today,
      ),
    );
    await NetworkingEventsService().saveEvent(
      'jordan@example.com',
      NetworkingEvent(
        id: 'calendar-event',
        title: 'Community networking night',
        date: today,
        location: 'Downtown',
        details: 'Meet local founders.',
      ),
    );

    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();

    expect(find.text('Networking calendar'), findsOneWidget);
    expect(find.text('Community networking night'), findsOneWidget);
    expect(find.text('Casey Calendar'), findsOneWidget);
    expect(find.text('Contact follow-up'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('Dashboard suggests introductions for shared companies', (
    tester,
  ) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    final contacts = ContactsService();
    await contacts.saveContact(
      'jordan@example.com',
      const ProfessionalContact(
        id: 'contact-1',
        name: 'Avery Morgan',
        jobTitle: 'Product Designer',
        company: 'Northstar',
        email: 'avery@example.com',
        phone: '',
      ),
    );
    await contacts.saveContact(
      'jordan@example.com',
      const ProfessionalContact(
        id: 'contact-2',
        name: 'Riley Kim',
        jobTitle: 'Founder',
        company: 'northstar',
        email: 'riley@example.com',
        phone: '',
      ),
    );

    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();

    expect(find.text('Warm introductions'), findsOneWidget);
    expect(find.text('Avery Morgan + Riley Kim'), findsOneWidget);
    expect(find.text('Both work at Northstar'), findsOneWidget);
  });

  testWidgets('Contacts can be edited and deleted without losing other data', (
    tester,
  ) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    final contact = ProfessionalContact(
      id: 'editable-contact',
      name: 'Avery Morgan',
      jobTitle: 'Designer',
      company: 'Northstar',
      email: 'avery@example.com',
      phone: '555-0100',
      notes: 'Keep in touch about the launch.',
      connectionDate: DateUtils.dateOnly(DateTime.now()),
      eventDetails: 'Met at the product summit.',
      followUpDate: DateUtils.dateOnly(DateTime.now()),
      followUpCompleted: true,
      relationshipHistory: const [
        ContactHistoryEntry(
          id: 'history-1',
          type: ContactHistoryType.meeting,
          date: DateTime(2026, 1, 1),
          details: 'Talked about product design.',
        ),
      ],
      tags: const ['Design', 'AI'],
      isFavorite: true,
    );
    final contacts = ContactsService();
    await contacts.saveContact('jordan@example.com', contact);

    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My network'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Contact actions for Avery Morgan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit contact'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Avery Lee');
    await tester.ensureVisible(find.text('Save changes'));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Avery Lee'), findsOneWidget);

    final updated = (await contacts.loadContacts('jordan@example.com')).single;
    expect(updated.name, 'Avery Lee');
    expect(updated.notes, contact.notes);
    expect(updated.followUpDate, contact.followUpDate);
    expect(updated.followUpCompleted, isTrue);
    expect(updated.relationshipHistory.single.details, 'Talked about product design.');
    expect(updated.tags, ['Design', 'AI']);
    expect(updated.isFavorite, isTrue);

    await tester.tap(find.byTooltip('Contact actions for Avery Lee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete contact'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Your network starts here'), findsOneWidget);
    expect(await contacts.loadContacts('jordan@example.com'), isEmpty);
  });

  testWidgets('Contact relationship history can be created and removed', (
    tester,
  ) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    final contacts = ContactsService();
    await contacts.saveContact(
      'jordan@example.com',
      ProfessionalContact(
        id: 'history-contact',
        name: 'Riley Kim',
        jobTitle: 'Founder',
        company: 'Brightside',
        email: 'riley@example.com',
        phone: '',
      ),
    );
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My network'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riley Kim'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Add entry'));
    await tester.tap(find.text('Add entry'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'Discussed a possible partnership.',
    );
    await tester.tap(find.text('Save entry'));
    await tester.pumpAndSettle();
    expect(find.text('Discussed a possible partnership.'), findsOneWidget);
    expect(
      (await contacts.loadContacts('jordan@example.com'))
          .single
          .relationshipHistory
          .single
          .details,
      'Discussed a possible partnership.',
    );

    await tester.ensureVisible(find.byTooltip('Delete history entry'));
    await tester.tap(find.byTooltip('Delete history entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(
      (await contacts.loadContacts('jordan@example.com'))
          .single
          .relationshipHistory,
      isEmpty,
    );
  });

  testWidgets('Favorites section shows and removes important contacts', (
    tester,
  ) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    await ContactsService().saveContact(
      'jordan@example.com',
      const ProfessionalContact(
        id: 'favorite-contact',
        name: 'Casey Star',
        jobTitle: '',
        company: '',
        email: '',
        phone: '',
      ),
    );
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My network'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add Casey Star to favorites'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorites'));
    await tester.pumpAndSettle();

    expect(find.text('Casey Star'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Casey Star from favorites'));
    await tester.pumpAndSettle();
    expect(find.text('No favorite contacts yet.'), findsOneWidget);
  });

  testWidgets('Activity report summarizes account networking data', (
    tester,
  ) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    final today = DateUtils.dateOnly(DateTime.now());
    await ContactsService().saveContact(
      'jordan@example.com',
      ProfessionalContact(
        id: 'report-contact',
        name: 'Taylor Report',
        jobTitle: 'Mentor',
        company: 'Northstar',
        email: 'taylor@example.com',
        phone: '',
        category: ContactCategory.mentors,
        connectionDate: today,
        eventDetails: 'Met at the founders roundtable.',
        followUpDate: today.subtract(const Duration(days: 1)),
        isFavorite: true,
        relationshipHistory: [
          ContactHistoryEntry(
            id: 'report-history',
            type: ContactHistoryType.call,
            date: today,
            details: 'Reviewed the business plan.',
          ),
        ],
      ),
    );
    await NetworkingEventsService().saveEvent(
      'jordan@example.com',
      NetworkingEvent(
        id: 'report-event',
        title: 'Founders roundtable',
        date: today.add(const Duration(days: 1)),
        location: 'Online',
        details: '',
      ),
    );
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();

    expect(find.text('Personal networking activity'), findsOneWidget);
    expect(find.text('Overdue follow-ups'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('Taylor Report · Call'), findsOneWidget);
    expect(find.text('Taylor Report · Connection'), findsOneWidget);
    expect(find.text('Founders roundtable'), findsOneWidget);
  });

  test('Contact records are scoped to the account email', () async {
    const contact = ProfessionalContact(
      id: 'contact-1',
      name: 'Avery Morgan',
      jobTitle: 'Product Designer',
      company: 'Northstar',
      email: 'avery@example.com',
      phone: '',
    );
    final contacts = ContactsService();

    await contacts.saveContact('jordan@example.com', contact);

    final savedContacts = await contacts.loadContacts('jordan@example.com');
    expect(savedContacts, hasLength(1));
    expect(savedContacts.single.name, contact.name);
    expect(savedContacts.single.email, contact.email);
    expect(savedContacts.single.phone, contact.phone);
    expect(savedContacts.single.company, contact.company);
    expect(savedContacts.single.category, ContactCategory.professionals);
    expect(await contacts.loadContacts('riley@example.com'), isEmpty);

    await contacts.removeContact('jordan@example.com', contact.id);
    expect(await contacts.loadContacts('jordan@example.com'), isEmpty);
  });

  test('Contact backup and CSV export include organizer fields', () async {
    const contact = ProfessionalContact(
      id: 'export-contact',
      name: 'Jordan "JD", Davis',
      jobTitle: 'Founder',
      company: 'Northstar',
      email: 'jordan@example.com',
      phone: '555-0100',
      tags: ['AI', 'Mentoring'],
      isFavorite: true,
      relationshipHistory: [
        ContactHistoryEntry(
          id: 'export-history',
          type: ContactHistoryType.call,
          date: DateTime(2026, 1, 1),
          details: 'Discussed the launch.',
        ),
      ],
    );
    final contacts = ContactsService();
    await contacts.saveContact('jordan@example.com', contact);

    final backup = jsonDecode(
      await contacts.exportJsonBackup('jordan@example.com'),
    ) as Map<String, dynamic>;
    final backupContact = (backup['contacts'] as List<dynamic>).single
        as Map<String, dynamic>;
    expect(backup['format'], 'networknook.contacts');
    expect(backupContact['tags'], ['AI', 'Mentoring']);
    expect(backupContact['isFavorite'], isTrue);
    expect(
      (backupContact['relationshipHistory'] as List<dynamic>).length,
      1,
    );

    final csv = await contacts.exportCsv('jordan@example.com');
    expect(csv, contains('"Jordan ""JD"", Davis"'));
    expect(csv, contains('"AI; Mentoring"'));
    expect(csv, contains('"true"'));
  });

  testWidgets('Networking events can be created, edited, and removed', (tester) async {
    await LocalAuthService().signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );
    await tester.pumpWidget(const NetworkNookApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add event'));
    await tester.pumpAndSettle();
    var fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Product makers meetup');
    await tester.enterText(fields.at(1), 'San Francisco');
    await tester.enterText(fields.at(2), 'A casual evening for local founders.');
    await tester.ensureVisible(find.text('Save event'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save event'));
    await tester.pumpAndSettle();
    expect(find.text('Product makers meetup'), findsOneWidget);

    await tester.tap(find.byTooltip('Event actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit event'));
    await tester.pumpAndSettle();
    fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Product and makers meetup');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Product and makers meetup'), findsOneWidget);

    await tester.tap(find.byTooltip('Event actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove event'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Bring your network together'), findsOneWidget);
  });

  test('Local auth rejects duplicate accounts and incorrect passwords', () async {
    final auth = LocalAuthService();
    await auth.signUp(
      name: 'Jordan Davis',
      email: 'jordan@example.com',
      password: 'secure-pass-123',
    );

    await expectLater(
      auth.signUp(
        name: 'Another Jordan',
        email: ' JORDAN@example.com ',
        password: 'another-pass-123',
      ),
      throwsA(isA<AuthException>()),
    );
    await expectLater(
      auth.signIn(email: 'jordan@example.com', password: 'incorrect-pass'),
      throwsA(isA<AuthException>()),
    );
  });
}
