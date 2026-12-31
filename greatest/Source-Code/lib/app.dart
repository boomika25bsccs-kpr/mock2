import 'package:material_ui/material_ui.dart';

import 'screens/auth_screen.dart';
import 'screens/calendar_screen.dart';
import 'screens/contacts_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/events_screen.dart';
import 'screens/report_screen.dart';
import 'services/local_auth_service.dart';
import 'theme/app_theme.dart';

const _destinations = [
  _Destination(
    'Dashboard',
    Icons.space_dashboard_outlined,
    'Your networking activity at a glance.',
  ),
  _Destination(
    'My network',
    Icons.people_outline,
    'View and manage your saved professional contacts.',
  ),
  _Destination(
    'Messages',
    Icons.chat_bubble_outline,
    'Your conversations will appear here.',
  ),
  _Destination(
    'Events',
    Icons.event_outlined,
    'Create and manage your networking events.',
  ),
  _Destination(
    'Calendar',
    Icons.calendar_month_outlined,
    'Review networking events and contact follow-ups by date.',
  ),
  _Destination(
    'Favorites',
    Icons.star_outline,
    'Keep important contacts easy to find.',
  ),
  _Destination(
    'Reports',
    Icons.insights_outlined,
    'Review your personal networking activity.',
  ),
];

class NetworkNookApp extends StatefulWidget {
  const NetworkNookApp({super.key});

  @override
  State<NetworkNookApp> createState() => _NetworkNookAppState();
}

class _NetworkNookAppState extends State<NetworkNookApp> {
  final _authService = LocalAuthService();
  late Future<LocalUser?> _startupUser;
  int _selectedIndex = 0;
  LocalUser? _user;
  bool _authResolved = false;

  @override
  void initState() {
    super.initState();
    _startupUser = _authService.currentUser();
  }

  void _selectDestination(int index) {
    setState(() => _selectedIndex = index);
  }

  void _handleAuthenticated(LocalUser user) {
    setState(() {
      _user = user;
      _authResolved = true;
    });
  }

  Future<void> _signOut(BuildContext context) async {
    try {
      await _authService.signOut();
      if (!mounted) return;
      setState(() {
        _user = null;
        _selectedIndex = 0;
        _authResolved = true;
      });
    } on AuthException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NetworkNook',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      home: _authResolved
          ? _user == null
              ? _buildAuthScreen()
              : _buildAuthenticatedApp(_user!)
          : FutureBuilder<LocalUser?>(
              future: _startupUser,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Scaffold(
                    body: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snapshot.hasError) {
                  return _AuthLoadError(
                    error: snapshot.error!,
                    onRetry: () => setState(
                      () => _startupUser = _authService.currentUser(),
                    ),
                  );
                }
                final user = snapshot.data;
                if (user == null) return _buildAuthScreen();
                return _buildAuthenticatedApp(user);
              },
            ),
    );
  }

  Widget _buildAuthScreen() {
    return AuthScreen(
      authService: _authService,
      onAuthenticated: _handleAuthenticated,
    );
  }

  Widget _buildAuthenticatedApp(LocalUser user) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 850;
        final page = _selectedIndex == 0
            ? DashboardScreen(
                user: user,
                onNavigate: _selectDestination,
              )
            : _selectedIndex == 1
                ? ContactsScreen(user: user)
                  : _selectedIndex == 3
                      ? EventsScreen(user: user)
                      : _selectedIndex == 4
                          ? CalendarScreen(
                              user: user,
                              onNavigate: _selectDestination,
                            )
                          : _selectedIndex == 5
                              ? ContactsScreen(
                                  user: user,
                                  favoritesOnly: true,
                                )
                              : _selectedIndex == 6
                                  ? ReportScreen(user: user)
                                  : _SectionScreen(
                                      destination:
                                          _destinations[_selectedIndex],
                                    );
        final sidebar = _Sidebar(
          selectedIndex: _selectedIndex,
          user: user,
          onDestinationSelected: _selectDestination,
          onLogout: () => _signOut(context),
        );

        if (isWide) {
          return Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 256,
                  child: sidebar,
                ),
                Expanded(child: page),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'NetworkNook',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            leading: Builder(
              builder: (context) => IconButton(
                tooltip: 'Open navigation menu',
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
          ),
          drawer: Drawer(
            width: 280,
            child: _Sidebar(
              selectedIndex: _selectedIndex,
              user: user,
              onDestinationSelected: (index) {
                _selectDestination(index);
                Navigator.pop(context);
              },
              onLogout: () => _signOut(context),
            ),
          ),
          body: page,
        );
      },
    );
  }
}

class _AuthLoadError extends StatelessWidget {
  const _AuthLoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, size: 40, color: colors.error),
              const SizedBox(height: 16),
              Text(
                'Could not load your local account.',
                style: Theme.of(context).textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(error.toString(), textAlign: TextAlign.center),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Destination {
  const _Destination(this.label, this.icon, this.description);

  final String label;
  final IconData icon;
  final String description;
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.selectedIndex,
    required this.user,
    required this.onDestinationSelected,
    required this.onLogout,
  });

  final int selectedIndex;
  final LocalUser user;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      color: colors.surface,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 20, 32),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.hub_outlined,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Text(
                    'NetworkNook',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 16, 10),
              child: Text(
                'WORKSPACE',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
              ),
            ),
            ...List.generate(
              _destinations.length,
              (index) => _SidebarItem(
                destination: _destinations[index],
                selected: selectedIndex == index,
                onTap: () => onDestinationSelected(index),
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: colors.primaryContainer,
                      child: Text(
                        user.initials,
                        style: TextStyle(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            'Free plan',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Log out',
                      onPressed: onLogout,
                      icon: Icon(
                        Icons.logout,
                        size: 19,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.destination,
    required this.selected,
    required this.onTap,
  });

  final _Destination destination;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Material(
        color: selected ? colors.primaryContainer.withValues(alpha: 0.65) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(
                  destination.icon,
                  size: 20,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 13),
                Text(
                  destination.label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: selected ? colors.primary : colors.onSurfaceVariant,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionScreen extends StatelessWidget {
  const _SectionScreen({required this.destination});

  final _Destination destination;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(destination.icon, size: 40, color: colors.primary),
            const SizedBox(height: 16),
            Text(
              destination.label,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              destination.description,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
