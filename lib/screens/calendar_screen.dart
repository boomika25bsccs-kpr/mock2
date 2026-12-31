import 'package:material_ui/material_ui.dart';

import '../models/networking_event.dart';
import '../models/professional_contact.dart';
import '../services/contacts_service.dart';
import '../services/local_auth_service.dart';
import '../services/networking_events_service.dart';

typedef _CalendarActivities = ({
  List<NetworkingEvent> events,
  List<ProfessionalContact> contacts,
});

typedef _DatedContactHistory = ({
  ProfessionalContact contact,
  ContactHistoryEntry entry,
});

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    required this.user,
    required this.onNavigate,
  });

  final LocalUser user;
  final ValueChanged<int> onNavigate;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final _eventsService = NetworkingEventsService();
  final _contactsService = ContactsService();
  late DateTime _selectedDate;
  late Future<_CalendarActivities> _activities;

  @override
  void initState() {
    super.initState();
    _selectedDate = DateUtils.dateOnly(DateTime.now());
    _activities = _loadActivities();
  }

  Future<_CalendarActivities> _loadActivities() async {
    final events = await _eventsService.loadEvents(widget.user.email);
    final contacts = await _contactsService.loadContacts(widget.user.email);
    return (events: events, contacts: contacts);
  }

  void _refreshActivities() {
    setState(() => _activities = _loadActivities());
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth < 600 ? 20.0 : 36.0;
          final isWide = constraints.maxWidth >= 960;

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 28,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Networking calendar',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Browse networking events and contact follow-ups by date.',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => widget.onNavigate(3),
                          icon: const Icon(Icons.event_outlined),
                          label: const Text('Manage events'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => widget.onNavigate(1),
                          icon: const Icon(Icons.people_outline),
                          label: const Text('Manage contacts'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    FutureBuilder<_CalendarActivities>(
                      future: _activities,
                      builder: (context, snapshot) {
                        if (snapshot.connectionState != ConnectionState.done) {
                          return const SizedBox(
                            height: 220,
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        if (snapshot.hasError) {
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Could not load calendar activities: ${snapshot.error}',
                                    style: TextStyle(color: colors.error),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton(
                                    onPressed: _refreshActivities,
                                    child: const Text('Try again'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        final activities = snapshot.data!;
                        final selectedEvents = activities.events.where(
                          (event) => _isSameDay(event.date, _selectedDate),
                        );
                        final selectedContacts = activities.contacts.where(
                          (contact) =>
                              contact.followUpDate != null &&
                              _isSameDay(
                                contact.followUpDate!,
                                _selectedDate,
                              ),
                        );
                        final selectedHistory = <_DatedContactHistory>[];
                        for (final contact in activities.contacts) {
                          for (final entry
                              in contact.buildRelationshipTimeline()) {
                            if (_isSameDay(entry.date, _selectedDate)) {
                              selectedHistory.add((
                                contact: contact,
                                entry: entry,
                              ));
                            }
                          }
                        }
                        selectedHistory.sort(
                          (first, second) =>
                              second.entry.date.compareTo(first.entry.date),
                        );
                        final monthEvents = activities.events.where(
                          (event) =>
                              event.date.year == _selectedDate.year &&
                              event.date.month == _selectedDate.month,
                        );
                        final monthFollowUps = activities.contacts.where(
                          (contact) =>
                              contact.followUpDate?.year == _selectedDate.year &&
                              contact.followUpDate?.month == _selectedDate.month,
                        );
                        final monthInteractions = activities.contacts.fold<int>(
                          0,
                          (count, contact) =>
                              count +
                              (contact.connectionDate?.year == _selectedDate.year &&
                                      contact.connectionDate?.month ==
                                          _selectedDate.month
                                  ? 1
                                  : 0) +
                              contact.relationshipHistory
                                  .where(
                                    (entry) =>
                                        entry.date.year == _selectedDate.year &&
                                        entry.date.month == _selectedDate.month,
                                  )
                                  .length,
                        );

                        final calendar = Card(
                          child: Column(
                            children: [
                              CalendarDatePicker(
                                initialDate: _selectedDate,
                                firstDate: DateTime(1900),
                                lastDate: DateTime(2100, 12, 31),
                                onDateChanged: (date) => setState(
                                  () => _selectedDate = DateUtils.dateOnly(date),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                child: Text(
                                  '${monthEvents.length} events · ${monthFollowUps.length} follow-ups · $monthInteractions interactions this month',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: colors.onSurfaceVariant),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        );
                        final activityList = _SelectedDayActivities(
                          date: _selectedDate,
                          events: selectedEvents.toList(),
                          contacts: selectedContacts.toList(),
                          history: selectedHistory,
                        );

                        if (isWide) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 380, child: calendar),
                              const SizedBox(width: 20),
                              Expanded(child: activityList),
                            ],
                          );
                        }
                        return Column(
                          children: [
                            calendar,
                            const SizedBox(height: 16),
                            activityList,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Calendar data is stored on this device for your account.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  bool _isSameDay(DateTime first, DateTime second) =>
      DateUtils.dateOnly(first).isAtSameMomentAs(DateUtils.dateOnly(second));
}

class _SelectedDayActivities extends StatelessWidget {
  const _SelectedDayActivities({
    required this.date,
    required this.events,
    required this.contacts,
    required this.history,
  });

  final DateTime date;
  final List<NetworkingEvent> events;
  final List<ProfessionalContact> contacts;
  final List<_DatedContactHistory> history;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final today = DateUtils.dateOnly(DateTime.now());

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localizations.formatMediumDate(date),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            if (events.isEmpty && contacts.isEmpty && history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No networking activities on this day.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: colors.onSurfaceVariant),
                ),
              ),
            for (final event in events)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event_outlined, color: colors.primary),
                title: Text(event.title),
                subtitle: Text(
                  event.location.isEmpty ? 'Networking event' : event.location,
                ),
              ),
            for (final contact in contacts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  contact.followUpCompleted
                      ? Icons.check_circle_outline
                      : Icons.person_outline,
                  color: contact.followUpCompleted
                      ? colors.tertiary
                      : colors.primary,
                ),
                title: Text(contact.name),
                subtitle: const Text('Contact follow-up'),
                trailing: Text(
                  contact.followUpCompleted
                      ? 'Completed'
                      : DateUtils.dateOnly(date).isBefore(today)
                          ? 'Overdue'
                          : DateUtils.dateOnly(date).isAtSameMomentAs(today)
                              ? 'Today'
                              : 'Upcoming',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: contact.followUpCompleted
                            ? colors.tertiary
                            : DateUtils.dateOnly(date).isBefore(today)
                                ? colors.error
                                : colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
            for (final item in history)
                ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history),
                      title: Text(
                        '${item.contact.name} · ${item.entry.type.label}',
                      ),
                      subtitle: Text(item.entry.details),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
