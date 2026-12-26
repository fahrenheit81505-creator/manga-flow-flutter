import 'package:material_ui/material_ui.dart';
import '../state/app_controller.dart';
import 'bookshelf_screen.dart';
import 'history_screen.dart';
import 'import_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  final AppController controller;

  const HomeShell({super.key, required this.controller});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  void _switchTab(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      BookshelfScreen(
        controller: widget.controller,
        onGoToImport: () => _switchTab(1),
      ),
      ImportScreen(
        controller: widget.controller,
        onAddedToShelf: () => _switchTab(0),
      ),
      HistoryScreen(controller: widget.controller),
      SettingsScreen(controller: widget.controller),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _switchTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            selectedIcon: Icon(Icons.auto_stories),
            label: '書架',
          ),
          NavigationDestination(
            icon: Icon(Icons.add_link_outlined),
            selectedIcon: Icon(Icons.link),
            label: '匯入網址',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: '紀錄',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: '設定',
          ),
        ],
      ),
    );
  }
}
