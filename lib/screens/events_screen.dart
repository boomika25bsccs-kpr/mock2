import 'package:material_ui/material_ui.dart';

import '../models/networking_event.dart';
import '../services/local_auth_service.dart';
import '../services/networking_events_service.dart';

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key, required this.user});

  final LocalUser user;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  final _eventsService = NetworkingEventsService();
  late Future<List<NetworkingEvent>> _events;

  @override
  void initState() {
    super.initState();
    _events = _eventsService.loadEvents(widget.user.email);
  }

  void _refreshEvents() {
    setState(() {
      _events = _eventsService.loadEvents(widget.user.email);
    });
  }

  Future<void> _editEvent({NetworkingEvent? event}) async {
    final updatedEvent = await showModalBottomSheet<NetworkingEvent>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _EventFormSheet(event: event),
    );
    if (updatedEvent == null) return;

    try {
      if (event == null) {
        await _eventsService.saveEvent(widget.user.email, updatedEvent);
      } else {
        await _eventsService.updateEvent(widget.user.email, updatedEvent);
      }
      if (mounted) _refreshEvents();
    } on EventStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _removeEvent(NetworkingEvent event) async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove event?'),
        content: Text('${event.title} will be removed from your events.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (shouldRemove != true) return;

    try {
      await _eventsService.removeEvent(widget.user.email, event.id);
      if (mounted) _refreshEvents();
    } on EventStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth < 600 ? 20.0 : 36.0;

          return SingleChildScrollView(
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 28,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1050),
                child: FutureBuilder<List<NetworkingEvent>>(
                  future: _events,
                  builder: (context, snapshot) {
                    final events = snapshot.data ?? [];

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Events',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    snapshot.hasData
                                        ? '${events.length} networking ${events.length == 1 ? 'event' : 'events'}'
                                        : 'Plan meetups and keep event details together.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: colors.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            if (constraints.maxWidth >= 540) ...[
                              const SizedBox(width: 12),
                              FilledButton.icon(
                                onPressed: _editEvent,
                                icon: const Icon(Icons.add, size: 20),
                                label: const Text('Add event'),
                              ),
                            ],
                          ],
                        ),
                        if (constraints.maxWidth < 540) ...[
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _editEvent,
                              icon: const Icon(Icons.add, size: 20),
                              label: const Text('Add event'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        if (snapshot.connectionState != ConnectionState.done)
                          const SizedBox(
                            height: 180,
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (snapshot.hasError)
                          _EventsError(
                            error: snapshot.error!,
                            onRetry: _refreshEvents,
                          )
                        else if (events.isEmpty)
                          _EmptyEvents(onAddEvent: _editEvent)
                        else
                          Card(
                            child: Column(
                              children: [
                                for (var index = 0; index < events.length; index++) ...[
                                  _EventTile(
                                    event: events[index],
                                    onEdit: () => _editEvent(event: events[index]),
                                    onRemove: () => _removeEvent(events[index]),
                                  ),
                                  if (index != events.length - 1)
                                    Divider(
                                      height: 1,
                                      indent: 84,
                                      endIndent: 20,
                                      color: colors.outlineVariant.withValues(alpha: 0.55),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        const SizedBox(height: 18),
                        Text(
                          'Events are saved on this device for your account.',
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

enum _EventAction { edit, remove }

class _EventTile extends StatelessWidget {
  const _EventTile({
    required this.event,
    required this.onEdit,
    required this.onRemove,
  });

  final NetworkingEvent event;
  final VoidCallback onEdit;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final date = DateUtils.dateOnly(event.date);
    final today = DateUtils.dateOnly(DateTime.now());
    final isPast = date.isBefore(today);
    final dateLabel = MaterialLocalizations.of(context).formatMediumDate(date);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 54,
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: (isPast ? colors.surfaceContainerHighest : colors.primaryContainer)
                  .withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(13),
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
                        color: isPast ? colors.onSurfaceVariant : colors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${date.day}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: isPast ? colors.onSurfaceVariant : colors.primary,
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  event.location.isEmpty ? dateLabel : '$dateLabel · ${event.location}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
                if (event.details.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    event.details,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  isPast ? 'Past event' : 'Upcoming',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: isPast ? colors.onSurfaceVariant : colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
          PopupMenuButton<_EventAction>(
            tooltip: 'Event actions',
            onSelected: (action) {
              if (action == _EventAction.edit) onEdit();
              if (action == _EventAction.remove) onRemove();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _EventAction.edit,
                child: Text('Edit event'),
              ),
              PopupMenuItem(
                value: _EventAction.remove,
                child: Text('Remove event'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyEvents extends StatelessWidget {
  const _EmptyEvents({required this.onAddEvent});

  final VoidCallback onAddEvent;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
          child: Column(
            children: [
              Icon(Icons.event_outlined, size: 42, color: colors.primary),
              const SizedBox(height: 14),
              Text(
                'Bring your network together',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Create an event to keep its date, location, and details in one place.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: onAddEvent,
                icon: const Icon(Icons.add),
                label: const Text('Create your first event'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventsError extends StatelessWidget {
  const _EventsError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.error_outline, color: colors.error, size: 32),
            const SizedBox(height: 12),
            Text('Could not load events: $error', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _EventFormSheet extends StatefulWidget {
  const _EventFormSheet({this.event});

  final NetworkingEvent? event;

  @override
  State<_EventFormSheet> createState() => _EventFormSheetState();
}

class _EventFormSheetState extends State<_EventFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _locationController;
  late final TextEditingController _detailsController;
  late DateTime _date;

  @override
  void initState() {
    super.initState();
    final event = widget.event;
    _titleController = TextEditingController(text: event?.title ?? '');
    _locationController = TextEditingController(text: event?.location ?? '');
    _detailsController = TextEditingController(text: event?.details ?? '');
    _date = event?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    Navigator.pop(
      context,
      NetworkingEvent(
        id: widget.event?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        title: _titleController.text.trim(),
        date: _date,
        location: _locationController.text.trim(),
        details: _detailsController.text.trim(),
      ),
    );
  }

  Future<void> _chooseDate() async {
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (selectedDate != null && mounted) {
      setState(() => _date = selectedDate);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.event != null;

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
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isEditing ? 'Edit event' : 'Create networking event',
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: _titleController,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Event name *',
                      prefixIcon: Icon(Icons.event_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        value == null || value.trim().isEmpty ? 'Enter an event name.' : null,
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: _chooseDate,
                    borderRadius: BorderRadius.circular(4),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Date',
                        prefixIcon: Icon(Icons.calendar_month_outlined),
                        border: OutlineInputBorder(),
                      ),
                      child: Text(
                        MaterialLocalizations.of(context).formatMediumDate(_date),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _locationController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Location',
                      prefixIcon: Icon(Icons.location_on_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _detailsController,
                    minLines: 3,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Event details',
                      hintText: 'Add a description, agenda, or other details.',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: Icon(isEditing ? Icons.save_outlined : Icons.add),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(isEditing ? 'Save changes' : 'Save event'),
                    ),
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
