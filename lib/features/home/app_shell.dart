import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/dependencies.dart';
import '../../app/router.dart';
import '../../core/platform/share_intake.dart';
import '../../core/widgets/motion.dart';
import '../document_import/import_actions.dart';

/// Bottom navigation: Home, History, Library, Privacy (PRD §6).
///
/// The shell also opens anything shared to ShareLess from another app. It is
/// only built after onboarding, and stays mounted under pushed pages, so a
/// share waits until the user can review it.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late final ShareIntake _intake = context.services.shareIntake;

  @override
  void initState() {
    super.initState();
    _intake
      ..listen()
      ..arrivals.addListener(_takeShare);
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeShare());
  }

  @override
  void dispose() {
    _intake.arrivals.removeListener(_takeShare);
    super.dispose();
  }

  Future<void> _takeShare() async {
    final item = await _intake.take();
    if (item == null || !mounted) return;
    // Start from Home so Back after the review returns there.
    context.go(Routes.home);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ImportActions.openShared(context, item);
    });
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    return Scaffold(
      body: FadeOnChange(changeKey: shell.currentIndex, child: shell),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).dividerTheme.color!)),
        ),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.history), label: 'History'),
            NavigationDestination(
              icon: Icon(Icons.folder_outlined),
              selectedIcon: Icon(Icons.folder),
              label: 'Library',
            ),
            NavigationDestination(icon: Icon(Icons.lock_outline), selectedIcon: Icon(Icons.lock), label: 'Privacy'),
          ],
        ),
      ),
    );
  }
}

/// Centers page content on wide screens (web/tablet).
class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.maxWidth = 680});
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    // heightFactor: 1 keeps this from expanding vertically (e.g. in a
    // Scaffold's bottomNavigationBar slot).
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: child,
      ),
    );
  }
}
