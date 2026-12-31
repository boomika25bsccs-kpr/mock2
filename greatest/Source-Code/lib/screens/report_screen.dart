import 'package:material_ui/material_ui.dart';

import '../models/networking_event.dart';
import '../models/professional_contact.dart';
import '../services/contacts_service.dart';
import '../services/local_auth_service.dart';
import '../services/networking_events_service.dart';

typedef _ReportData = ({
  List<ProfessionalContact> contacts,
  List<NetworkingEvent> events,
});

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.user});

  final LocalUser user;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final _contactsService = ContactsService();
  final _eventsService = NetworkingEventsService();
  late Future<_ReportData> _report;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  void _loadReport() {
    _report = _fetchReport();
  }

  Future<_ReportData> _fetchReport() async {
    final contacts = await _contactsService.loadContacts(widget.user.email);
    final events = await _eventsService.loadEvents(widget.user.email);
    return (contacts: contacts, events: events);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final padding = constraints.maxWidth < 600 ? 20.0 : 36.0;
          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: padding, vertical: 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1050),
                child: FutureBuilder<_ReportData>(
                  future: _report,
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
                                'Could not create your activity report: ${snapshot.error}',
                                style: TextStyle(color: colors.error),
                              ),
                              TextButton(
                                onPressed: () => setState(_loadReport),
                                child: const Text('Try again'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    final data = snapshot.data!;
                    final contacts = data.contacts;
                    final events = data.events;
                    final today = DateUtils.dateOnly(DateTime.now());
                    final reminders = contacts
                        .where((contact) => contact.followUpDate != null)
                        .toList();
                    final overdue = reminders.where(
                      (contact) =>
                          !contact.followUpCompleted &&
                          DateUtils.dateOnly(contact.followUpDate!)
                              .isBefore(today),
                    );
                    final upcoming = reminders.where(
                      (contact) =>
                          !contact.followUpCompleted &&
                          !DateUtils.dateOnly(contact.followUpDate!)
                              .isBefore(today),
                    );
                    final completed = reminders.where(
                      (contact) => contact.followUpCompleted,
                    );
                    final history = [
                      for (final contact in contacts)
                        for (final entry in contact.buildRelationshipTimeline())
                          (contact: contact, entry: entry),
                    ]..sort(
                        (first, second) =>
                            second.entry.date.compareTo(first.entry.date),
                      );
                    final monthAgo = today.subtract(const Duration(days: 29));
                    final recentHistory = history.where((item) {
                      final date = DateUtils.dateOnly(item.entry.date);
                      return !date.isBefore(monthAgo) &&
                          !date.isAfter(today);
                    }).toList();
                    final categoryCounts = {
                      for (final category in ContactCategory.values)
                        category: contacts
                            .where((contact) => contact.category == category)
                            .length,
                    };

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Personal networking activity',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'A snapshot of your contacts, follow-ups, events, and recent interactions.',
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Generated ${MaterialLocalizations.of(context).formatMediumDate(today)}',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 24),
                        LayoutBuilder(
                          builder: (context, metricConstraints) {
                            final count = metricConstraints.maxWidth >= 850
                                ? 4
                                : metricConstraints.maxWidth >= 540
                                    ? 2
                                    : 1;
                            final gap = 12.0;
                            final metricWidth =
                                (metricConstraints.maxWidth - gap * (count - 1)) /
                                    count;
                            return Wrap(
                              spacing: gap,
                              runSpacing: gap,
                              children: [
                                _ReportMetric(
                                  width: metricWidth,
                                  label: 'Contacts',
                                  value: contacts.length,
                                  icon: Icons.people_outline,
                                ),
                                _ReportMetric(
                                  width: metricWidth,
                                  label: 'Favorites',
                                  value: contacts
                                      .where((contact) => contact.isFavorite)
                                      .length,
                                  icon: Icons.star_outline,
                                ),
                                _ReportMetric(
                                  width: metricWidth,
                                  label: 'Upcoming follow-ups',
                                  value: upcoming.length,
                                  icon: Icons.notifications_none,
                                ),
                                _ReportMetric(
                                  width: metricWidth,
                                  label: 'Overdue follow-ups',
                                  value: overdue.length,
                                  icon: Icons.notification_important_outlined,
                                ),
                                _ReportMetric(
                                  width: metricWidth,
                                  label: 'Completed follow-ups',
                                  value: completed.length,
                                  icon: Icons.check_circle_outline,
                                ),
                                _ReportMetric(
                                  width: metricWidth,
                                  label: 'Networking events',
                                  value: events.length,
                                  icon: Icons.event_outlined,
                                ),
                                _ReportMetric(
                                  width: metricWidth,
                                  label: 'History entries',
                                  value: history.length,
                                  icon: Icons.history,
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 24),
                        _ReportSection(
                          title: 'Contacts by category',
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              for (final category in ContactCategory.values)
                                Chip(
                                  label: Text(
                                    '${category.label}: ${categoryCounts[category]}',
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        _ReportSection(
                          title: 'Recent relationship history',
                          subtitle: 'Interactions from the last 30 days.',
                          child: recentHistory.isEmpty
                              ? Text(
                                  'No interactions have been recorded in the last 30 days.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                )
                              : Column(
                                  children: [
                                    for (final item in recentHistory)
                                      ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(
                                          Icons.history,
                                        ),
                                        title: Text(
                                          '${item.contact.name} · ${item.entry.type.label}',
                                        ),
                                        subtitle: Text(
                                          '${MaterialLocalizations.of(context).formatMediumDate(item.entry.date)} · ${item.entry.details}',
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 16),
                        _ReportSection(
                          title: 'Upcoming events',
                          child: events
                                  .where(
                                    (event) =>
                                        !DateUtils.dateOnly(event.date)
                                            .isBefore(today),
                                  )
                                  .isEmpty
                              ? Text(
                                  'No upcoming networking events.',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                )
                              : Column(
                                  children: [
                                    for (final event in events.where(
                                      (event) =>
                                          !DateUtils.dateOnly(event.date)
                                              .isBefore(today),
                                    ))
                                      ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(Icons.event_outlined),
                                        title: Text(event.title),
                                        subtitle: Text(
                                          '${MaterialLocalizations.of(context).formatMediumDate(event.date)}${event.location.isEmpty ? '' : ' · ${event.location}'}',
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Report data is stored on this device for your account.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ReportMetric extends StatelessWidget {
  const _ReportMetric({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
  });

  final double width;
  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, color: colors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$value',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                    Text(
                      label,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({
    required this.title,
    required this.child,
    this.subtitle,
  });

  final String title;
  final Widget child;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}
