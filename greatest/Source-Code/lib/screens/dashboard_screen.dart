import 'package:material_ui/material_ui.dart';

import '../models/networking_event.dart';
import '../models/professional_contact.dart';
import '../services/contacts_service.dart';
import '../services/follow_up_notifications_service.dart';
import '../services/local_auth_service.dart';
import '../services/networking_events_service.dart';

typedef _DashboardData = ({
  List<ProfessionalContact> contacts,
  List<NetworkingEvent> events,
});

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.user,
    required this.onNavigate,
  });

  final LocalUser user;
  final ValueChanged<int> onNavigate;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  var _statsRevision = 0;

  void _refreshStats() {
    setState(() => _statsRevision++);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final layoutWidth = width > 1440 ? 1440.0 : width;
          final horizontalPadding = layoutWidth < 600 ? 40 : 72;
          final availableWidth = width - horizontalPadding;
          final contentWidth =
              availableWidth > 1440 ? 1440.0 : availableWidth;
          final columns = contentWidth >= 1000
              ? 3
              : contentWidth >= 620
                  ? 2
                  : 1;
          final cardWidth =
              (contentWidth - (columns - 1) * 16) / columns - 8;

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: layoutWidth < 600 ? 20 : 36,
              vertical: 28,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Welcome, ${widget.user.firstName}',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: -0.5,
                                    ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Your networking activity at a glance.',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: colors.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        if (layoutWidth >= 720) ...[
                          FilledButton.icon(
                            onPressed: () => widget.onNavigate(1),
                            icon: const Icon(Icons.person_add_alt_1, size: 18),
                            label: const Text('Add contact'),
                          ),
                        ],
                      ],
                    ),
                    if (layoutWidth < 720) ...[
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => widget.onNavigate(1),
                          icon: const Icon(Icons.person_add_alt_1, size: 18),
                          label: const Text('Add contact'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),
                    _NetworkingStats(
                      key: ValueKey(_statsRevision),
                      accountEmail: widget.user.email,
                      cardWidth: cardWidth,
                    ),
                    const SizedBox(height: 32),
                    _FollowUpRemindersPanel(
                      accountEmail: widget.user.email,
                      onViewContacts: () => widget.onNavigate(1),
                      onChanged: _refreshStats,
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      spacing: 24,
                      runSpacing: 24,
                      crossAxisAlignment: WrapCrossAlignment.start,
                      children: [
                        SizedBox(
                          width: contentWidth >= 1050
                              ? contentWidth * 0.57
                              : contentWidth,
                          child: _WarmIntroductionsPanel(
                            accountEmail: widget.user.email,
                            onViewContacts: () => widget.onNavigate(1),
                          ),
                        ),
                        SizedBox(
                          width: contentWidth >= 1050
                              ? contentWidth * 0.38
                              : contentWidth,
                          child: _EventsPanel(
                            accountEmail: widget.user.email,
                            onViewAll: () => widget.onNavigate(3),
                          ),
                        ),
                      ],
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
}

class _NetworkingStats extends StatefulWidget {
  const _NetworkingStats({
    required this.accountEmail,
    required this.cardWidth,
  });

  final String accountEmail;
  final double cardWidth;

  @override
  State<_NetworkingStats> createState() => _NetworkingStatsState();
}

class _NetworkingStatsState extends State<_NetworkingStats> {
  final _contactsService = ContactsService();
  final _eventsService = NetworkingEventsService();
  late Future<_DashboardData> _data;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    _data = _fetchData();
  }

  Future<_DashboardData> _fetchData() async {
    final contactsFuture = _contactsService.loadContacts(widget.accountEmail);
    final eventsFuture = _eventsService.loadEvents(widget.accountEmail);
    return (
      contacts: await contactsFuture,
      events: await eventsFuture,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return FutureBuilder<_DashboardData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 140,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Could not load dashboard totals: ${snapshot.error}',
                    style: TextStyle(color: colors.error),
                  ),
                  TextButton(
                    onPressed: () => setState(_loadData),
                    child: const Text('Try again'),
                  ),
                ],
              ),
            ),
          );
        }

        final data = snapshot.data!;
        final today = DateUtils.dateOnly(DateTime.now());
        final upcomingEvents = data.events
            .where((event) => !DateUtils.dateOnly(event.date).isBefore(today))
            .length;
        final activeFollowUps = data.contacts
            .where(
              (contact) =>
                  contact.followUpDate != null && !contact.followUpCompleted,
            )
            .length;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _StatCard(
              width: widget.cardWidth,
              label: 'Saved contacts',
              value: data.contacts.length,
              icon: Icons.people_alt_outlined,
              color: const Color(0xFF625BF6),
            ),
            _StatCard(
              width: widget.cardWidth,
              label: 'Upcoming events',
              value: upcomingEvents,
              icon: Icons.event_outlined,
              color: const Color(0xFF159B87),
            ),
            _StatCard(
              width: widget.cardWidth,
              label: 'Active follow-ups',
              value: activeFollowUps,
              icon: Icons.notifications_none,
              color: const Color(0xFFE99A36),
            ),
          ],
        );
      },
    );
  }
}

class _FollowUpRemindersPanel extends StatefulWidget {
  const _FollowUpRemindersPanel({
    required this.accountEmail,
    required this.onViewContacts,
    required this.onChanged,
  });

  final String accountEmail;
  final VoidCallback onViewContacts;
  final VoidCallback onChanged;

  @override
  State<_FollowUpRemindersPanel> createState() =>
      _FollowUpRemindersPanelState();
}

class _FollowUpRemindersPanelState extends State<_FollowUpRemindersPanel> {
  final _contactsService = ContactsService();
  final _notificationsService = FollowUpNotificationsService.instance;
  final Set<String> _updatingContactIds = {};
  late Future<List<ProfessionalContact>> _contacts;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  void _loadContacts() {
    _contacts = _contactsService.loadContacts(widget.accountEmail);
  }

  Future<void> _updateCompletion(
    ProfessionalContact contact,
    bool completed,
  ) async {
    if (_updatingContactIds.contains(contact.id)) return;
    setState(() => _updatingContactIds.add(contact.id));
    try {
      await _contactsService.updateFollowUpCompletion(
        widget.accountEmail,
        contact.id,
        completed,
      );
      if (!mounted) return;
      try {
        final notificationResult = await _notificationsService.syncReminder(
          widget.accountEmail,
          contact.copyWith(followUpCompleted: completed),
        );
        if (!mounted) return;
        final message = completed
            ? 'Follow-up marked as completed.'
            : switch (notificationResult) {
                FollowUpNotificationResult.scheduled =>
                  'Follow-up reactivated. A notification is set for 9:00 AM.',
                FollowUpNotificationResult.cancelled =>
                  'Follow-up reactivated without an active notification.',
                FollowUpNotificationResult.datePassed =>
                  'Follow-up reactivated. No notification is scheduled for a past time.',
                FollowUpNotificationResult.permissionDenied =>
                  'Follow-up reactivated, but notifications are disabled on this device.',
              };
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      } on FollowUpNotificationException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              completed
                  ? 'Follow-up completed, but its notification could not be cancelled: ${error.message}'
                  : 'Follow-up reactivated, but its notification failed: ${error.message}',
            ),
          ),
        );
      }
      if (mounted) {
        setState(_loadContacts);
        widget.onChanged();
      }
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) {
        setState(() => _updatingContactIds.remove(contact.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Follow-up reminders',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onViewContacts,
                  child: const Text('View contacts'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FutureBuilder<List<ProfessionalContact>>(
              future: _contacts,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Could not load follow-up reminders: ${snapshot.error}',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: colors.error),
                      ),
                      TextButton(
                        onPressed: () => setState(_loadContacts),
                        child: const Text('Try again'),
                      ),
                    ],
                  );
                }

                final today = DateUtils.dateOnly(DateTime.now());
                final reminders = (snapshot.data ?? [])
                    .where((contact) => contact.followUpDate != null)
                    .toList()
                  ..sort(
                    (first, second) =>
                        first.followUpDate!.compareTo(second.followUpDate!),
                  );
                final completed = reminders
                    .where((contact) => contact.followUpCompleted)
                    .toList();
                final active = reminders
                    .where((contact) => !contact.followUpCompleted)
                    .toList();
                final overdue = active
                    .where(
                      (contact) => DateUtils.dateOnly(
                        contact.followUpDate!,
                      ).isBefore(today),
                    )
                    .toList();
                final upcoming = active
                    .where(
                      (contact) => !DateUtils.dateOnly(
                        contact.followUpDate!,
                      ).isBefore(today),
                    )
                    .toList();

                if (reminders.isEmpty) {
                  return Text(
                    'No follow-up reminders yet. Set one from a contact profile.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant),
                  );
                }

                return Column(
                  children: [
                    if (completed.isNotEmpty) ...[
                      _ReminderGroup(
                        title: 'Completed',
                        contacts: completed,
                        isOverdue: false,
                        isCompleted: true,
                        updatingContactIds: _updatingContactIds,
                        onOpenContacts: widget.onViewContacts,
                        onCompletionChanged: _updateCompletion,
                      ),
                      Divider(
                        height: 24,
                        color: colors.outlineVariant.withValues(alpha: 0.55),
                      ),
                    ],
                    _ReminderGroup(
                      title: 'Overdue',
                      contacts: overdue,
                      isOverdue: true,
                      isCompleted: false,
                      updatingContactIds: _updatingContactIds,
                      onOpenContacts: widget.onViewContacts,
                      onCompletionChanged: _updateCompletion,
                    ),
                    Divider(
                      height: 24,
                      color: colors.outlineVariant.withValues(alpha: 0.55),
                    ),
                    _ReminderGroup(
                      title: 'Upcoming',
                      contacts: upcoming,
                      isOverdue: false,
                      isCompleted: false,
                      updatingContactIds: _updatingContactIds,
                      onOpenContacts: widget.onViewContacts,
                      onCompletionChanged: _updateCompletion,
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ReminderGroup extends StatelessWidget {
  const _ReminderGroup({
    required this.title,
    required this.contacts,
    required this.isOverdue,
    required this.isCompleted,
    required this.updatingContactIds,
    required this.onOpenContacts,
    required this.onCompletionChanged,
  });

  final String title;
  final List<ProfessionalContact> contacts;
  final bool isOverdue;
  final bool isCompleted;
  final Set<String> updatingContactIds;
  final VoidCallback onOpenContacts;
  final void Function(ProfessionalContact contact, bool completed)
      onCompletionChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$title (${contacts.length})',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: isOverdue ? colors.error : colors.primary,
                fontWeight: FontWeight.w700,
              ),
        ),
        if (contacts.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              isOverdue
                  ? 'No overdue follow-ups.'
                  : 'No upcoming follow-ups.',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          )
        else
          for (final contact in contacts)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: CircleAvatar(
                radius: 20,
                backgroundColor: isOverdue
                    ? colors.errorContainer
                    : isCompleted
                        ? colors.tertiaryContainer
                        : colors.primaryContainer,
                child: Text(
                  contact.initials,
                  style: TextStyle(
                    color: isOverdue
                        ? colors.onErrorContainer
                        : isCompleted
                            ? colors.onTertiaryContainer
                            : colors.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(
                contact.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                MaterialLocalizations.of(context)
                    .formatMediumDate(contact.followUpDate!),
              ),
              trailing: Tooltip(
                message: contact.followUpCompleted
                    ? 'Mark follow-up active'
                    : 'Mark follow-up completed',
                child: Checkbox(
                  value: contact.followUpCompleted,
                  onChanged: updatingContactIds.contains(contact.id)
                      ? null
                      : (completed) {
                          if (completed != null) {
                            onCompletionChanged(contact, completed);
                          }
                        },
                ),
              ),
              onTap: onOpenContacts,
            ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.width,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final double width;
  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                    ),
                  ),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, size: 21, color: color),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                '$value',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WarmIntroductionsPanel extends StatefulWidget {
  const _WarmIntroductionsPanel({
    required this.accountEmail,
    required this.onViewContacts,
  });

  final String accountEmail;
  final VoidCallback onViewContacts;

  @override
  State<_WarmIntroductionsPanel> createState() =>
      _WarmIntroductionsPanelState();
}

class _WarmIntroductionsPanelState extends State<_WarmIntroductionsPanel> {
  final _contactsService = ContactsService();
  late Future<List<ProfessionalContact>> _contacts;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  void _loadContacts() {
    _contacts = _contactsService.loadContacts(widget.accountEmail);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Warm introductions',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onViewContacts,
                  child: const Text('View network'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FutureBuilder<List<ProfessionalContact>>(
              future: _contacts,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Could not load introduction suggestions: ${snapshot.error}',
                        style: TextStyle(color: colors.error),
                      ),
                      TextButton(
                        onPressed: () => setState(_loadContacts),
                        child: const Text('Try again'),
                      ),
                    ],
                  );
                }

                final suggestions = _buildIntroductionSuggestions(
                  snapshot.data ?? [],
                );
                if (suggestions.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Add company or job-title details to your contacts to find potential introductions.',
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  );
                }

                return Column(
                  children: [
                    for (var index = 0; index < suggestions.length; index++) ...[
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: colors.primaryContainer,
                          child: Icon(
                            Icons.people_alt_outlined,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        title: Text(
                          '${suggestions[index].first.name} + ${suggestions[index].second.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(suggestions[index].reason),
                        onTap: widget.onViewContacts,
                      ),
                      if (index != suggestions.length - 1)
                        Divider(
                          height: 1,
                          color: colors.outlineVariant.withValues(alpha: 0.55),
                        ),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Suggestions use shared companies, matching job titles, or tags.',
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  List<_IntroductionSuggestion> _buildIntroductionSuggestions(
    List<ProfessionalContact> contacts,
  ) {
    final suggestions = <_IntroductionSuggestion>[];
    for (var firstIndex = 0; firstIndex < contacts.length; firstIndex++) {
      for (var secondIndex = firstIndex + 1;
          secondIndex < contacts.length;
          secondIndex++) {
        final first = contacts[firstIndex];
        final second = contacts[secondIndex];
        final company = first.company.trim();
        final sameCompany = company.isNotEmpty &&
            company.toLowerCase() == second.company.trim().toLowerCase();
        final role = first.jobTitle.trim();
        final sameRole = role.isNotEmpty &&
            _normalizeMatchText(role) == _normalizeMatchText(second.jobTitle);
        final secondTags =
            second.tags.map((tag) => tag.toLowerCase()).toSet();
        final sharedTags = first.tags
            .where((tag) => secondTags.contains(tag.toLowerCase()))
            .toList();
        if (!sameCompany && !sameRole && sharedTags.isEmpty) continue;

        final sharedContext = [
          if (sameCompany) 'Both work at $company',
          if (sameRole) 'Both are $role',
          if (sharedTags.isNotEmpty)
            'Shared tags: ${sharedTags.join(', ')}',
        ].join(' · ');
        suggestions.add(
          _IntroductionSuggestion(
            first: first,
            second: second,
            reason: sharedContext,
            score: (sameCompany ? 2 : 0) +
                (sameRole ? 1 : 0) +
                sharedTags.length,
          ),
        );
      }
    }
    suggestions.sort((first, second) {
      final scoreOrder = second.score.compareTo(first.score);
      if (scoreOrder != 0) return scoreOrder;
      return first.first.name.toLowerCase().compareTo(
            second.first.name.toLowerCase(),
          );
    });
    return suggestions.take(3).toList();
  }

  String _normalizeMatchText(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

class _IntroductionSuggestion {
  const _IntroductionSuggestion({
    required this.first,
    required this.second,
    required this.reason,
    required this.score,
  });

  final ProfessionalContact first;
  final ProfessionalContact second;
  final String reason;
  final int score;
}

class _EventsPanel extends StatefulWidget {
  const _EventsPanel({
    required this.accountEmail,
    required this.onViewAll,
  });

  final String accountEmail;
  final VoidCallback onViewAll;

  @override
  State<_EventsPanel> createState() => _EventsPanelState();
}

class _EventsPanelState extends State<_EventsPanel> {
  final _eventsService = NetworkingEventsService();
  late Future<List<NetworkingEvent>> _events;

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  void _loadEvents() {
    _events = _eventsService.loadEvents(widget.accountEmail);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Upcoming events',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                TextButton(
                  onPressed: widget.onViewAll,
                  child: const Text('View all'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<NetworkingEvent>>(
              future: _events,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Could not load events: ${snapshot.error}',
                        style: TextStyle(color: colors.error),
                      ),
                      TextButton(
                        onPressed: () => setState(_loadEvents),
                        child: const Text('Try again'),
                      ),
                    ],
                  );
                }

                final today = DateUtils.dateOnly(DateTime.now());
                final events = (snapshot.data ?? [])
                    .where(
                      (event) =>
                          !DateUtils.dateOnly(event.date).isBefore(today),
                    )
                    .toList()
                  ..sort((first, second) => first.date.compareTo(second.date));
                if (events.isEmpty) {
                  return Text(
                    'No upcoming events yet. Add an event to see it here.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant),
                  );
                }

                return Column(
                  children: [
                    for (var index = 0;
                        index < events.take(3).length;
                        index++) ...[
                      _EventTile(
                        event: events[index],
                        color: index.isEven
                            ? colors.primary
                            : const Color(0xFF159B87),
                      ),
                      if (index != events.take(3).length - 1) ...[
                        const SizedBox(height: 14),
                        Divider(
                          color: colors.outlineVariant.withValues(alpha: 0.55),
                        ),
                        const SizedBox(height: 14),
                      ],
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.event,
    required this.color,
  });

  final NetworkingEvent event;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final date = event.date;
    final location = event.location.trim();

    return Row(
      children: [
        Container(
          width: 50,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Text(
                MaterialLocalizations.of(context)
                    .formatShortMonthDay(date)
                    .split(' ')
                    .first
                    .toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                '${date.day}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                event.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                '${MaterialLocalizations.of(context).formatMediumDate(date)}${location.isEmpty ? '' : ' · $location'}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
