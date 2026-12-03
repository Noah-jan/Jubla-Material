import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/nfc_service.dart';
import 'nfc_ui.dart';
import 'screens/items_screen.dart';
import 'screens/loans_screen.dart';
import 'screens/more_screen.dart';
import 'screens/scan_screen.dart';

const _launchChannel = MethodChannel('jubla_material/launch');

/// Grundgerüst mit unterer Navigationsleiste.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Android: Wurde die App über einen NFC-Sticker geöffnet?
    _launchChannel.setMethodCallHandler((call) async {
      if (call.method == 'onUri') _openUri(call.arguments as String?);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final uri = await _launchChannel.invokeMethod<String>('takeInitialUri');
        _openUri(uri);
      } on MissingPluginException {
        // iOS / Tests: kein Kanal vorhanden.
      } on PlatformException {
        // ignorieren
      }
    });
  }

  void _openUri(String? uri) {
    final id = itemIdFromUri(uri);
    if (id == null || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    openItem(context, id);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          ItemsScreen(),
          ScanScreen(),
          LoansScreen(),
          MoreScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: 'Material',
          ),
          NavigationDestination(
            icon: Icon(Icons.nfc_outlined),
            selectedIcon: Icon(Icons.nfc),
            label: 'Scannen',
          ),
          NavigationDestination(
            icon: Icon(Icons.outbox_outlined),
            selectedIcon: Icon(Icons.outbox),
            label: 'Ausleihe',
          ),
          NavigationDestination(
            icon: Icon(Icons.more_horiz),
            selectedIcon: Icon(Icons.more_horiz),
            label: 'Mehr',
          ),
        ],
      ),
    );
  }
}
