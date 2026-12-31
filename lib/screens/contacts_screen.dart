import 'dart:convert';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../models/professional_contact.dart';
import '../services/contacts_service.dart';
import '../services/follow_up_notifications_service.dart';
import '../services/local_auth_service.dart';
import 'contact_profile_screen.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({
    super.key,
    required this.user,
    this.favoritesOnly = false,
  });

  final LocalUser user;
  final bool favoritesOnly;

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final _contactsService = ContactsService();
  final _notificationsService = FollowUpNotificationsService.instance;
  final _searchController = TextEditingController();
  late Future<List<ProfessionalContact>> _contacts;
  ContactCategory? _selectedCategory;
  String? _selectedTag;

  @override
  void initState() {
    super.initState();
    _contacts = _contactsService.loadContacts(widget.user.email);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _refreshContacts({bool clearCategoryFilter = false}) {
    setState(() {
      if (clearCategoryFilter) {
        _selectedCategory = null;
        _selectedTag = null;
        _searchController.clear();
      }
      _contacts = _contactsService.loadContacts(widget.user.email);
    });
  }

  Future<void> _addContact() async {
    final contact = await showModalBottomSheet<ProfessionalContact>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => const _AddContactSheet(),
    );
    if (contact == null) return;

    try {
      await _contactsService.saveContact(widget.user.email, contact);
      if (mounted) _refreshContacts(clearCategoryFilter: true);
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _editContact(ProfessionalContact contact) async {
    final updatedContact = await showModalBottomSheet<ProfessionalContact>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _AddContactSheet(contact: contact),
    );
    if (updatedContact == null) return;

    try {
      await _contactsService.updateContact(widget.user.email, updatedContact);
      if (mounted) _refreshContacts();
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _toggleFavorite(ProfessionalContact contact) async {
    try {
      await _contactsService.updateFavorite(
        widget.user.email,
        contact.id,
        !contact.isFavorite,
      );
      if (mounted) _refreshContacts();
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _exportContacts(_ContactExportAction action) async {
    try {
      final isBackup = action == _ContactExportAction.json;
      final contents = isBackup
          ? await _contactsService.exportJsonBackup(widget.user.email)
          : await _contactsService.exportCsv(widget.user.email);
      final fileName = isBackup
          ? 'networknook_contacts_backup.json'
          : 'networknook_contacts.csv';
      final result = await SharePlus.instance.share(
        ShareParams(
          title: isBackup ? 'Contacts JSON backup' : 'Contacts CSV export',
          files: [
            XFile.fromData(
              utf8.encode(contents),
              mimeType: isBackup ? 'application/json' : 'text/csv',
              name: fileName,
            ),
          ],
          fileNameOverrides: [fileName],
        ),
      );
      if (!mounted || result.status != ShareResultStatus.success) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contacts export shared successfully.')),
      );
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not export contacts: ${error.message ?? error.code}',
          ),
        ),
      );
    } on MissingPluginException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contact export is unavailable here.')),
      );
    }
  }

  Future<void> _removeContact(ProfessionalContact contact) async {
    final shouldRemove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove contact?'),
        content: Text('${contact.name} will be removed from your network.'),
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
      await _contactsService.removeContact(widget.user.email, contact.id);
      if (!mounted) return;
      try {
        await _notificationsService.cancelReminder(
          widget.user.email,
          contact.id,
        );
      } on FollowUpNotificationException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
      if (mounted) _refreshContacts();
    } on ContactStorageException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  Future<void> _openContact(ProfessionalContact contact) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => ContactProfileScreen(
          contact: contact,
          accountEmail: widget.user.email,
        ),
      ),
    );
    if (mounted) _refreshContacts();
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
                child: FutureBuilder<List<ProfessionalContact>>(
                  future: _contacts,
                  builder: (context, snapshot) {
                    final contacts = snapshot.data ?? [];
                    final networkContacts = contacts
                        .where(
                          (contact) =>
                              !widget.favoritesOnly || contact.isFavorite,
                        )
                        .toList();
                    final availableTags = networkContacts
                        .expand((contact) => contact.tags)
                        .toSet()
                        .toList()
                      ..sort((first, second) =>
                          first.toLowerCase().compareTo(second.toLowerCase()));
                    final selectedCategory = _selectedCategory;
                    final selectedTag = _selectedTag;
                    final query = _searchController.text.trim().toLowerCase();
                    final visibleContacts = networkContacts.where((contact) {
                      final matchesCategory = selectedCategory == null ||
                          contact.category == selectedCategory;
                      final matchesTag = selectedTag == null ||
                          contact.tags.any(
                            (tag) =>
                                tag.toLowerCase() == selectedTag.toLowerCase(),
                          );
                      final matchesQuery = query.isEmpty ||
                          [
                            contact.name,
                            contact.jobTitle,
                            contact.company,
                            contact.email,
                            contact.phone,
                            contact.category.label,
                            contact.notes,
                            contact.eventDetails,
                            contact.connectionDate?.toIso8601String() ?? '',
                            contact.followUpDate?.toIso8601String() ?? '',
                            ...contact.tags,
                          ].any((field) => field.toLowerCase().contains(query));
                      return matchesCategory && matchesTag && matchesQuery;
                    }).toList();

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
                                    widget.favoritesOnly
                                        ? 'Favorites'
                                        : 'My network',
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineSmall
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    snapshot.hasData
                                        ? widget.favoritesOnly
                                            ? '${networkContacts.length} favorite ${networkContacts.length == 1 ? 'contact' : 'contacts'}'
                                            : '${networkContacts.length} professional ${networkContacts.length == 1 ? 'contact' : 'contacts'}'
                                        : 'Keep your professional relationships organized.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: colors.onSurfaceVariant),
                                  ),
                                ],
                              ),
                            ),
                            if (constraints.maxWidth >= 540 &&
                                !widget.favoritesOnly) ...[
                              const SizedBox(width: 12),
                              FilledButton.icon(
                                onPressed: _addContact,
                                icon: const Icon(Icons.person_add_alt_1, size: 18),
                                label: const Text('Add contact'),
                              ),
                            ],
                            if (!widget.favoritesOnly)
                              PopupMenuButton<_ContactExportAction>(
                                tooltip: 'Export contacts',
                                onSelected: _exportContacts,
                                itemBuilder: (context) => const [
                                  PopupMenuItem(
                                    value: _ContactExportAction.json,
                                    child: Text('JSON backup'),
                                  ),
                                  PopupMenuItem(
                                    value: _ContactExportAction.csv,
                                    child: Text('CSV export'),
                                  ),
                                ],
                                icon: const Icon(Icons.ios_share),
                              ),
                          ],
                        ),
                        if (constraints.maxWidth < 540 &&
                            !widget.favoritesOnly) ...[
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _addContact,
                              icon: const Icon(Icons.person_add_alt_1, size: 18),
                              label: const Text('Add contact'),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        if (networkContacts.isNotEmpty) ...[
                          TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Search contacts',
                              hintText: 'Name, company, email, phone, or tag',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _searchController.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {});
                                      },
                                      icon: const Icon(Icons.close),
                                    ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              ChoiceChip(
                                label: Text('All (${networkContacts.length})'),
                                selected: _selectedCategory == null,
                                onSelected: (_) =>
                                    setState(() => _selectedCategory = null),
                              ),
                              for (final category in ContactCategory.values)
                                ChoiceChip(
                                  label: Text(
                                    '${category.label} (${networkContacts.where((contact) => contact.category == category).length})',
                                  ),
                                  selected: _selectedCategory == category,
                                  onSelected: (_) => setState(
                                    () => _selectedCategory = category,
                                  ),
                                ),
                            ],
                          ),
                          if (availableTags.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Filter by tag',
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ChoiceChip(
                                  label: const Text('All tags'),
                                  selected: selectedTag == null,
                                  onSelected: (_) =>
                                      setState(() => _selectedTag = null),
                                ),
                                for (final tag in availableTags)
                                  ChoiceChip(
                                    label: Text(tag),
                                    selected: selectedTag == tag,
                                    onSelected: (_) => setState(
                                      () => _selectedTag =
                                          selectedTag == tag ? null : tag,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 16),
                        ],
                        if (snapshot.connectionState != ConnectionState.done)
                          const SizedBox(
                            height: 180,
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (snapshot.hasError)
                          _ContactsError(
                            error: snapshot.error!,
                            onRetry: _refreshContacts,
                          )
                        else if (networkContacts.isEmpty &&
                            widget.favoritesOnly)
                          const _EmptyFavorites()
                        else if (networkContacts.isEmpty)
                          _EmptyContacts(onAddContact: _addContact)
                        else if (visibleContacts.isEmpty && query.isNotEmpty)
                          _EmptySearchResults(
                            query: query,
                            category: selectedCategory,
                            onClear: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        else if (visibleContacts.isEmpty && selectedTag != null)
                          _EmptyTagResults(tag: selectedTag)
                        else if (visibleContacts.isEmpty && selectedCategory != null)
                          _EmptyCategory(category: selectedCategory)
                        else
                          Card(
                            child: Column(
                              children: [
                                for (var index = 0;
                                    index < visibleContacts.length;
                                    index++) ...[
                                  _ContactTile(
                                    contact: visibleContacts[index],
                                    onOpen: () => _openContact(visibleContacts[index]),
                                    onEdit: () =>
                                        _editContact(visibleContacts[index]),
                                    onToggleFavorite: () =>
                                        _toggleFavorite(visibleContacts[index]),
                                    onRemove: () =>
                                        _removeContact(visibleContacts[index]),
                                  ),
                                  if (index != visibleContacts.length - 1)
                                    Divider(
                                      height: 1,
                                      indent: 76,
                                      endIndent: 20,
                                      color: colors.outlineVariant.withValues(alpha: 0.55),
                                    ),
                                ],
                              ],
                            ),
                          ),
                        const SizedBox(height: 18),
                        Text(
                          'Contacts are saved on this device for your account.',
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

enum _ContactExportAction { json, csv }

enum _ContactAction { edit, remove }

class _ContactTile extends StatelessWidget {
  const _ContactTile({
    required this.contact,
    required this.onOpen,
    required this.onEdit,
    required this.onToggleFavorite,
    required this.onRemove,
  });

  final ProfessionalContact contact;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onToggleFavorite;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: colors.primaryContainer,
              child: Text(
                contact.initials,
                style: TextStyle(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    contact.name,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  if (contact.roleAndCompany.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      contact.roleAndCompany,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                    ),
                  ],
                  const SizedBox(height: 7),
                  _CategoryBadge(category: contact.category),
                  if (contact.tags.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final tag in contact.tags.take(3))
                          _TagBadge(tag: tag),
                        if (contact.tags.length > 3)
                          _TagBadge(tag: '+${contact.tags.length - 3}'),
                      ],
                    ),
                  ],
                  if (contact.email.isNotEmpty || contact.phone.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 16,
                      runSpacing: 4,
                      children: [
                        if (contact.email.isNotEmpty)
                          _ContactDetail(
                            icon: Icons.email_outlined,
                            value: contact.email,
                          ),
                        if (contact.phone.isNotEmpty)
                          _ContactDetail(
                            icon: Icons.phone_outlined,
                            value: contact.phone,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: contact.isFavorite
                  ? 'Remove ${contact.name} from favorites'
                  : 'Add ${contact.name} to favorites',
              onPressed: onToggleFavorite,
              icon: Icon(
                contact.isFavorite ? Icons.star : Icons.star_border,
                color: contact.isFavorite
                    ? colors.tertiary
                    : colors.onSurfaceVariant,
              ),
            ),
            PopupMenuButton<_ContactAction>(
              tooltip: 'Contact actions for ${contact.name}',
              onSelected: (action) {
                if (action == _ContactAction.edit) onEdit();
                if (action == _ContactAction.remove) onRemove();
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: _ContactAction.edit,
                  child: Text('Edit contact'),
                ),
                PopupMenuItem(
                  value: _ContactAction.remove,
                  child: Text('Delete contact'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TagBadge extends StatelessWidget {
  const _TagBadge({required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.secondaryContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        tag,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colors.onSecondaryContainer,
            ),
      ),
    );
  }
}

class _CategoryBadge extends StatelessWidget {
  const _CategoryBadge({required this.category});

  final ContactCategory category;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: colors.primaryContainer.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          category.label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
        ),
      ),
    );
  }
}

class _ContactDetail extends StatelessWidget {
  const _ContactDetail({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: colors.onSurfaceVariant),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
          ),
        ),
      ],
    );
  }
}

class _EmptyContacts extends StatelessWidget {
  const _EmptyContacts({required this.onAddContact});

  final VoidCallback onAddContact;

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
              Icon(Icons.people_outline, size: 42, color: colors.primary),
              const SizedBox(height: 14),
              Text(
                'Your network starts here',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                'Save the people you meet and keep their professional details close.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: onAddContact,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Add your first contact'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyFavorites extends StatelessWidget {
  const _EmptyFavorites();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            Icon(Icons.star_border, size: 36, color: colors.primary),
            const SizedBox(height: 12),
            Text(
              'No favorite contacts yet.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              'Star a contact in My network to keep important people close.',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyTagResults extends StatelessWidget {
  const _EmptyTagResults({required this.tag});

  final String tag;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Text('No contacts have the "$tag" tag.'),
      ),
    );
  }
}

class _EmptyCategory extends StatelessWidget {
  const _EmptyCategory({required this.category});

  final ContactCategory category;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              Icon(Icons.filter_list, size: 34, color: colors.primary),
              const SizedBox(height: 12),
              Text('No contacts in ${category.label} yet.'),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptySearchResults extends StatelessWidget {
  const _EmptySearchResults({
    required this.query,
    required this.category,
    required this.onClear,
  });

  final String query;
  final ContactCategory? category;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final message = category == null
        ? 'No contacts match "$query".'
        : 'No contacts match "$query" in ${category!.label}.';

    return Card(
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Icon(Icons.search, size: 34),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              TextButton(
                onPressed: onClear,
                child: const Text('Clear search'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactsError extends StatelessWidget {
  const _ContactsError({required this.error, required this.onRetry});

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
            Text('Could not load contacts: $error', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

class _AddContactSheet extends StatefulWidget {
  const _AddContactSheet({this.contact});

  final ProfessionalContact? contact;

  @override
  State<_AddContactSheet> createState() => _AddContactSheetState();
}

class _AddContactSheetState extends State<_AddContactSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _jobTitleController;
  late final TextEditingController _companyController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late final TextEditingController _eventDetailsController;
  late final TextEditingController _tagsController;
  late ContactCategory _category;
  late DateTime _connectionDate;

  @override
  void initState() {
    super.initState();
    final contact = widget.contact;
    _nameController = TextEditingController(text: contact?.name ?? '');
    _jobTitleController = TextEditingController(text: contact?.jobTitle ?? '');
    _companyController = TextEditingController(text: contact?.company ?? '');
    _emailController = TextEditingController(text: contact?.email ?? '');
    _phoneController = TextEditingController(text: contact?.phone ?? '');
    _eventDetailsController =
        TextEditingController(text: contact?.eventDetails ?? '');
    _tagsController = TextEditingController(
      text: contact?.tags.join(', ') ?? '',
    );
    _category = contact?.category ?? ContactCategory.professionals;
    _connectionDate = contact?.connectionDate ?? DateTime.now();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _jobTitleController.dispose();
    _companyController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _eventDetailsController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;

    final contact = widget.contact;
    Navigator.pop(
      context,
      ProfessionalContact(
        id: contact?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
        name: _nameController.text.trim(),
        jobTitle: _jobTitleController.text.trim(),
        company: _companyController.text.trim(),
        email: _emailController.text.trim(),
        phone: _phoneController.text.trim(),
        category: _category,
        notes: contact?.notes ?? '',
        connectionDate: _connectionDate,
        eventDetails: _eventDetailsController.text.trim(),
        followUpDate: contact?.followUpDate,
        followUpCompleted: contact?.followUpCompleted ?? false,
        relationshipHistory: contact?.relationshipHistory ?? const [],
        tags: normalizeContactTags(_tagsController.text.split(',')),
        isFavorite: contact?.isFavorite ?? false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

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
                          widget.contact == null
                              ? 'Add professional contact'
                              : 'Edit professional contact',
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
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Full name *',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) =>
                        value == null || value.trim().isEmpty ? 'Enter a name.' : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _jobTitleController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Job title',
                      prefixIcon: Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _companyController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Company',
                      prefixIcon: Icon(Icons.business_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<ContactCategory>(
                    initialValue: _category,
                    decoration: const InputDecoration(
                      labelText: 'Category',
                      prefixIcon: Icon(Icons.category_outlined),
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final category in ContactCategory.values)
                        DropdownMenuItem(
                          value: category,
                          child: Text(category.label),
                        ),
                    ],
                    onChanged: (category) {
                      if (category != null) {
                        setState(() => _category = category);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (email.isNotEmpty &&
                          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                        return 'Enter a valid email address.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _save(),
                    decoration: const InputDecoration(
                      labelText: 'Phone',
                      prefixIcon: Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: _chooseConnectionDate,
                    borderRadius: BorderRadius.circular(4),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Connection date',
                        prefixIcon: Icon(Icons.calendar_month_outlined),
                        border: OutlineInputBorder(),
                      ),
                      child: Text(
                        MaterialLocalizations.of(context)
                            .formatMediumDate(_connectionDate),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _eventDetailsController,
                    minLines: 2,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      labelText: 'Event details',
                      hintText: 'Where or how did you connect?',
                      prefixIcon: Icon(Icons.event_outlined),
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _tagsController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Skills and interests',
                      hintText: 'Separate tags with commas, e.g. mentoring, AI',
                      prefixIcon: Icon(Icons.local_offer_outlined),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        widget.contact == null ? 'Save contact' : 'Save changes',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Saved contacts stay on this device.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _chooseConnectionDate() async {
    final now = DateTime.now();
    final lastDate = DateTime(now.year, now.month, now.day);
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: DateTime(
        _connectionDate.year,
        _connectionDate.month,
        _connectionDate.day,
      ),
      firstDate: DateTime(1900),
      lastDate: lastDate,
    );
    if (selectedDate != null && mounted) {
      setState(() => _connectionDate = selectedDate);
    }
  }
}
