import 'package:flutter/material.dart';

import '../features/import_flow/import_screen.dart';
import '../features/settings/reminder_setup_sheet.dart';
import '../features/settings/settings_screen.dart';
import '../features/timetable_view/timetable_screen.dart';
import '../features/today/today_screen.dart';
import 'app_state.dart';
import 'theme.dart';
import 'tokens.dart';

class FasdApp extends StatelessWidget {
  const FasdApp({super.key, required this.state, this.themeMode});

  final AppState state;

  /// Tests pin light or dark; otherwise the student's choice in Settings
  /// (default: follow the phone).
  final ThemeMode? themeMode;

  @override
  Widget build(BuildContext context) {
    // Reduced motion (UI-70): no sliding pages, no animated theme change.
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return AppScope(
      state: state,
      // Rebuilds only the theme when the colour choice changes.
      child: ListenableBuilder(
        listenable: state,
        builder: (context, home) {
          final light = themeFor(state.accent, Brightness.light);
          final dark = themeFor(state.accent, Brightness.dark);
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: still ? withoutMotion(light) : light,
            darkTheme: still ? withoutMotion(dark) : dark,
            themeMode: themeMode ?? state.themeMode,
            themeAnimationDuration: still ? Duration.zero : Motion.standard,
            themeAnimationCurve: Motion.easeOut,
            home: home,
          );
        },
        child: const HomeShell(),
      ),
    );
  }
}

/// Four tabs: Today, Timetable, Import, Settings.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => AppScope.of(context).resumed());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  bool _showingSetup = false;

  /// After a save that left a permission missing, the set-up sheet shows once,
  /// when this screen is in front again (the review screen has closed).
  void _maybeOfferSetup(AppState state, bool inFront) {
    if (!state.offerSetup || !inFront || _showingSetup) return;
    _showingSetup = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await state.setupOffered();
      if (!mounted) return;
      await showReminderSetupSheet(context);
      _showingSetup = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final inFront = ModalRoute.of(context)?.isCurrent ?? true;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        _maybeOfferSetup(state, inFront);
        return Scaffold(
        body: IndexedStack(
          index: state.tab.index,
          children: const [TodayScreen(), TimetableScreen(), ImportScreen(), SettingsScreen()],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: state.tab.index,
          onDestinationSelected: (i) => state.selectTab(AppTab.values[i]),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.schedule_outlined), selectedIcon: Icon(Icons.schedule), label: 'Today'),
            NavigationDestination(
                icon: Icon(Icons.calendar_view_week_outlined),
                selectedIcon: Icon(Icons.calendar_view_week),
                label: 'Timetable'),
            NavigationDestination(
                icon: Icon(Icons.download_outlined), selectedIcon: Icon(Icons.download), label: 'Import'),
            NavigationDestination(
                icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
          ],
        ),
      );
      },
    );
  }
}
