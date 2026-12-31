import 'package:material_ui/material_ui.dart';

import '../models/professional_contact.dart';
import '../services/contacts_service.dart';
import '../services/follow_up_notifications_service.dart';

class ContactProfileScreen extends StatefulWidget {
  const ContactProfileScreen({
    super.key,
    required this.contact,
    required this.accountEmail,
  });

  final ProfessionalContact contact;
  final String accountEmail;

  @override
  State<ContactProfileScreen> createState() => _ContactProfileScreenState();
}

class _ContactProfileScreenState extends State<ContactProfileScreen> {
  final _contactsService = ContactsService();
  final _notificationsService = FollowUpNotificationsService.instance;
  late final TextEditingController _notesController;
  late String _savedNotes;
  late DateTime? _savedFollowUpDate;
  late bool _savedFollowUpCompleted;
  late List<ContactHistoryEntry> _historyEntries;
  bool _isSaving = false;
  bool _isSavingFollowUp = false;
  bool _isSavingHistory = false;

  bool get _hasUnsavedNotes => _notesController.text.trim() != _savedNotes;

  @override
  void initState() {
    super.initState();
    _savedNotes = widget.contact.notes;
    _savedFollowUpDate = widget.contact.followUpDate;
    _savedFollowUpCompleted = widget.contact.followUpCompleted;
    _historyEntries = List.of(widget.contact.relationshipHistory);
    _notesController = TextEditingController(text: _savedNotes);
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _saveNotes() async {
    if (!_hasUnsavedNotes || _isSaving) return;

    final notes = _notesController.text.trim();
    setState(() => _isSaving = true);
    try {
      await _contactsService.updateNotes(
        widget.accountEmail,
        widget.contact.id,
        notes,
      );
      if (!mounted) return;
      setState(() => _savedNotes = notes);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Conversation notes saved.')),
      );
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _chooseFollowUpDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final firstDate = DateTime(1900);
    final lastDate = DateTime(2100, 12, 31);
    final currentDate = _savedFollowUpDate ?? today;
    final initialDate = currentDate.isBefore(firstDate)
        ? firstDate
        : currentDate.isAfter(lastDate)
            ? lastDate
            : currentDate;
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'Choose a follow-up date',
    );
    if (selectedDate == null || !mounted) return;
    await _saveFollowUpDate(selectedDate);
  }

  Future<void> _saveFollowUpDate(DateTime? date) async {
    if (_isSavingFollowUp) return;

    final dateOnly = date == null
        ? null
        : DateTime(date.year, date.month, date.day);
    final dateChanged = dateOnly == null ||
        _savedFollowUpDate == null ||
        !dateOnly.isAtSameMomentAs(DateUtils.dateOnly(_savedFollowUpDate!));
    setState(() => _isSavingFollowUp = true);
    try {
      await _contactsService.updateFollowUpDate(
        widget.accountEmail,
        widget.contact.id,
        dateOnly,
      );
      if (!mounted) return;
      setState(() {
        _savedFollowUpDate = dateOnly;
        if (dateChanged) _savedFollowUpCompleted = false;
      });
      try {
        final notificationResult = await _notificationsService.syncReminder(
          widget.accountEmail,
          widget.contact.copyWith(
            followUpDate: dateOnly,
            clearFollowUpDate: dateOnly == null,
            followUpCompleted:
                dateChanged ? false : _savedFollowUpCompleted,
          ),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _followUpNotificationMessage(notificationResult, dateOnly),
            ),
          ),
        );
      } on FollowUpNotificationException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Follow-up saved, but its device notification failed: ${error.message}',
            ),
          ),
        );
      }
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isSavingFollowUp = false);
    }
  }

  Future<void> _saveFollowUpCompletion(bool completed) async {
    if (_isSavingFollowUp || _savedFollowUpDate == null) return;

    setState(() => _isSavingFollowUp = true);
    try {
      await _contactsService.updateFollowUpCompletion(
        widget.accountEmail,
        widget.contact.id,
        completed,
      );
      if (!mounted) return;
      setState(() => _savedFollowUpCompleted = completed);
      try {
        final notificationResult = await _notificationsService.syncReminder(
          widget.accountEmail,
          widget.contact.copyWith(
            followUpDate: _savedFollowUpDate,
            followUpCompleted: completed,
          ),
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              completed
                  ? 'Follow-up marked as completed.'
                  : _followUpNotificationMessage(
                      notificationResult,
                      _savedFollowUpDate,
                    ),
            ),
          ),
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
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isSavingFollowUp = false);
    }
  }

  String _followUpNotificationMessage(
    FollowUpNotificationResult result,
    DateTime? date,
  ) {
    if (date == null) return 'Follow-up reminder removed.';
    return switch (result) {
      FollowUpNotificationResult.scheduled =>
        'Follow-up saved. A notification is set for 9:00 AM.',
      FollowUpNotificationResult.cancelled =>
        'Follow-up saved without an active notification.',
      FollowUpNotificationResult.datePassed =>
        'Follow-up saved. No notification is scheduled for a past time.',
      FollowUpNotificationResult.permissionDenied =>
        'Follow-up saved, but notifications are disabled on this device.',
    };
  }

  Future<void> _addHistoryEntry() async {
    final entry = await showModalBottomSheet<ContactHistoryEntry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => const _HistoryEntryFormSheet(),
    );
    if (entry == null || _isSavingHistory) return;

    setState(() => _isSavingHistory = true);
    try {
      await _contactsService.addRelationshipHistoryEntry(
        widget.accountEmail,
        widget.contact.id,
        entry,
      );
      if (!mounted) return;
      setState(() => _historyEntries.add(entry));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('History entry saved.')),
      );
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } finally {
      if (mounted) setState(() => _isSavingHistory = false);
    }
  }

  Future<void> _removeHistoryEntry(ContactHistoryEntry entry) async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete history entry?'),
        content: const Text('This interaction will be removed from the timeline.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (shouldRemove != true) return;

    try {
      await _contactsService.removeRelationshipHistoryEntry(
        widget.accountEmail,
        widget.contact.id,
        entry.id,
      );
      if (!mounted) return;
      setState(
        () => _historyEntries.removeWhere((saved) => saved.id == entry.id),
      );
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final contact = widget.contact;
    final role = contact.roleAndCompany.isEmpty
        ? 'Professional contact'
        : contact.roleAndCompany;
    final today = DateUtils.dateOnly(DateTime.now());
    final followUpDate =
        _savedFollowUpDate == null ? null : DateUtils.dateOnly(_savedFollowUpDate!);
    final followUpStatus = followUpDate == null
        ? null
        : _savedFollowUpCompleted
            ? 'Completed'
            : followUpDate.isBefore(today)
                ? 'Overdue'
                : followUpDate.isAtSameMomentAs(today)
                    ? 'Due today'
                    : 'Upcoming';
    final history = contact.buildRelationshipTimeline(
      historyEntries: _historyEntries,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Contact profile')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 600 ? 20.0 : 36.0;

            return ListView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                28,
                horizontalPadding,
                36,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(28),
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 42,
                                  backgroundColor: colors.primaryContainer,
                                  child: Text(
                                    contact.initials,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(
                                          color: colors.onPrimaryContainer,
                                          fontWeight: FontWeight.w800,
                                        ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  contact.name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  role,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(color: colors.onSurfaceVariant),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primaryContainer.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  child: Text(
                                    contact.category.label,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: colors.primary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          'Contact details',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 12),
                        Card(
                          child: Column(
                            children: [
                              _ProfileDetail(
                                icon: Icons.business_outlined,
                                label: 'Company',
                                value: contact.company,
                              ),
                              const _ProfileDivider(),
                              _ProfileDetail(
                                icon: Icons.badge_outlined,
                                label: 'Job title',
                                value: contact.jobTitle,
                              ),
                              const _ProfileDivider(),
                              _ProfileDetail(
                                icon: Icons.email_outlined,
                                label: 'Email',
                                value: contact.email,
                              ),
                              const _ProfileDivider(),
                              _ProfileDetail(
                                icon: Icons.phone_outlined,
                                label: 'Phone',
                                value: contact.phone,
                              ),
                              const _ProfileDivider(),
                              _ProfileDetail(
                                icon: Icons.calendar_month_outlined,
                                label: 'Connection date',
                                value: contact.connectionDate == null
                                    ? ''
                                    : MaterialLocalizations.of(context)
                                        .formatMediumDate(contact.connectionDate!),
                                selectable: false,
                              ),
                              const _ProfileDivider(),
                              _ProfileDetail(
                                icon: Icons.event_outlined,
                                label: 'Event details',
                                value: contact.eventDetails,
                              ),
                              const _ProfileDivider(),
                              _ProfileDetail(
                                icon: Icons.category_outlined,
                                label: 'Category',
                                value: contact.category.label,
                                selectable: false,
                              ),
                              const _ProfileDivider(),
                              _ProfileDetail(
                                icon: Icons.local_offer_outlined,
                                label: 'Skills and interests',
                                value: contact.tags.join(', '),
                                selectable: false,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Relationship history',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed:
                                  _isSavingHistory ? null : _addHistoryEntry,
                              icon: const Icon(Icons.add),
                              label: const Text('Add entry'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Card(
                          child: history.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Text(
                                    'No history yet. Add the first interaction with this contact.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: colors.onSurfaceVariant,
                                        ),
                                  ),
                                )
                              : Column(
                                  children: [
                                    for (var index = 0;
                                        index < history.length;
                                        index++) ...[
                                      ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor:
                                              colors.primaryContainer,
                                          child: Icon(
                                            _historyIcon(history[index].type),
                                            color: colors.onPrimaryContainer,
                                          ),
                                        ),
                                        title: Text(history[index].type.label),
                                        subtitle: Padding(
                                          padding:
                                              const EdgeInsets.only(top: 4),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${MaterialLocalizations.of(context).formatMediumDate(history[index].date)} · ${history[index].details}',
                                              ),
                                            ],
                                          ),
                                        ),
                                        trailing: history[index].id ==
                                                'connection-${contact.id}'
                                            ? null
                                            : IconButton(
                                                tooltip: 'Delete history entry',
                                                onPressed: () =>
                                                    _removeHistoryEntry(
                                                  history[index],
                                                ),
                                                icon: const Icon(
                                                  Icons.delete_outline,
                                                ),
                                              ),
                                      ),
                                      if (index != history.length - 1)
                                        const _ProfileDivider(),
                                    ],
                                  ],
                                ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          'Follow-up reminder',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 12),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.notifications_active_outlined,
                                      color: followUpStatus == 'Overdue'
                                          ? colors.error
                                          : _savedFollowUpCompleted
                                              ? colors.tertiary
                                              : colors.primary,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            followUpDate == null
                                                ? 'No follow-up date set'
                                                : MaterialLocalizations.of(context)
                                                    .formatMediumDate(followUpDate),
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          if (followUpStatus != null)
                                            Text(
                                              followUpStatus,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(
                                                    color: followUpStatus ==
                                                            'Overdue'
                                                        ? colors.error
                                                        : _savedFollowUpCompleted
                                                            ? colors.tertiary
                                                        : colors.onSurfaceVariant,
                                                  ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: _isSavingFollowUp
                                          ? null
                                          : _chooseFollowUpDate,
                                      icon: const Icon(Icons.calendar_month_outlined),
                                      label: Text(
                                        followUpDate == null
                                            ? 'Set reminder'
                                            : 'Change date',
                                      ),
                                    ),
                                    if (followUpDate != null)
                                      OutlinedButton.icon(
                                        onPressed: _isSavingFollowUp
                                            ? null
                                            : () => _saveFollowUpCompletion(
                                                  !_savedFollowUpCompleted,
                                                ),
                                        icon: Icon(
                                          _savedFollowUpCompleted
                                              ? Icons.replay
                                              : Icons.check_circle_outline,
                                        ),
                                        label: Text(
                                          _savedFollowUpCompleted
                                              ? 'Mark active'
                                              : 'Mark completed',
                                        ),
                                      ),
                                    if (followUpDate != null)
                                      TextButton(
                                        onPressed: _isSavingFollowUp
                                            ? null
                                            : () => _saveFollowUpDate(null),
                                        child: const Text('Clear'),
                                      ),
                                  ],
                                ),
                                if (_isSavingFollowUp) ...[
                                  const SizedBox(height: 12),
                                  const LinearProgressIndicator(),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          'Conversation notes',
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 12),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                TextField(
                                  controller: _notesController,
                                  minLines: 4,
                                  maxLines: 8,
                                  onChanged: (_) => setState(() {}),
                                  decoration: const InputDecoration(
                                    labelText: 'Notes',
                                    hintText:
                                        'Add context, follow-ups, or details from your conversations.',
                                    alignLabelWithHint: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: FilledButton.icon(
                                    onPressed: _isSaving || !_hasUnsavedNotes
                                        ? null
                                        : _saveNotes,
                                    icon: _isSaving
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(Icons.save_outlined),
                                    label: Text(
                                      _isSaving ? 'Saving...' : 'Save notes',
                                    ),
                                  ),
                                ),
                                Text(
                                  'Notes are stored on this device for your account.',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Saved to your NetworkNook contacts.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  IconData _historyIcon(ContactHistoryType type) => switch (type) {
        ContactHistoryType.connection => Icons.handshake_outlined,
        ContactHistoryType.meeting => Icons.groups_outlined,
        ContactHistoryType.call => Icons.call_outlined,
        ContactHistoryType.email => Icons.email_outlined,
        ContactHistoryType.message => Icons.chat_bubble_outline,
        ContactHistoryType.note => Icons.sticky_note_2_outlined,
        ContactHistoryType.other => Icons.history,
      };
}

class _HistoryEntryFormSheet extends StatefulWidget {
  const _HistoryEntryFormSheet();

  @override
  State<_HistoryEntryFormSheet> createState() => _HistoryEntryFormSheetState();
}

class _HistoryEntryFormSheetState extends State<_HistoryEntryFormSheet> {
  final _formKey = GlobalKey<FormState>();
  final _detailsController = TextEditingController();
  ContactHistoryType _type = ContactHistoryType.meeting;
  DateTime _date = DateUtils.dateOnly(DateTime.now());

  @override
  void dispose() {
    _detailsController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      ContactHistoryEntry(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        type: _type,
        date: _date,
        details: _detailsController.text.trim(),
      ),
    );
  }

  Future<void> _chooseDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
    );
    if (selectedDate != null && mounted) {
      setState(() => _date = DateUtils.dateOnly(selectedDate));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        top: 24,
        right: 24,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Add relationship history',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 18),
                  DropdownButtonFormField<ContactHistoryType>(
                    initialValue: _type,
                    decoration: const InputDecoration(
                      labelText: 'Interaction type',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final type in ContactHistoryType.values)
                        if (type != ContactHistoryType.connection)
                          DropdownMenuItem(
                            value: type,
                            child: Text(type.label),
                          ),
                    ],
                    onChanged: (type) {
                      if (type != null) setState(() => _type = type);
                    },
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: _chooseDate,
                    icon: const Icon(Icons.calendar_month_outlined),
                    label: Text(
                      MaterialLocalizations.of(context).formatMediumDate(_date),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _detailsController,
                    minLines: 3,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'What happened? *',
                      hintText: 'Capture the important details from this interaction.',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter interaction details.'
                        : null,
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save entry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileDetail extends StatelessWidget {
  const _ProfileDetail({
    required this.icon,
    required this.label,
    required this.value,
    this.selectable = true,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final displayedValue = value.isEmpty ? 'Not provided' : value;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          Icon(icon, color: colors.primary, size: 21),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 4),
                if (selectable)
                  SelectableText(
                    displayedValue,
                    style: Theme.of(context).textTheme.bodyLarge,
                  )
                else
                  Text(
                    displayedValue,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileDivider extends StatelessWidget {
  const _ProfileDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 56,
      endIndent: 20,
      color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.55),
    );
  }
}
