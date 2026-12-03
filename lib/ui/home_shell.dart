import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../platform.dart';
import '../services/nfc_service.dart';
import 'nfc_ui.dart';
import 'screens/items_screen.dart';
import 'screens/loans_screen.dart';
import 'screens/more_screen.dart';
import 'screens/scan_screen.dart';
import 'widgets.dart';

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
    final pages = <_Page>[
      const _Page(
        'Material',
        Icons.inventory_2_outlined,
        Icons.inventory_2,
        ItemsScreen(),
      ),
      if (nfcSupported)
        const _Page('Scannen', Icons.nfc_outlined, Icons.nfc, ScanScreen()),
      const _Page(
        'Ausleihe',
        Icons.outbox_outlined,
        Icons.outbox,
        LoansScreen(),
      ),
      const _Page('Mehr', Icons.more_horiz, Icons.more_horiz, MoreScreen()),
    ];
    final index = _index.clamp(0, pages.length - 1);
    final body = IndexedStack(
      index: index,
      children: [for (final p in pages) p.child],
    );

    if (isWide(context)) {
      final theme = Theme.of(context);
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: index,
              labelType: NavigationRailLabelType.all,
              backgroundColor: theme.colorScheme.surfaceContainer,
              onDestinationSelected: (i) => setState(() => _index = i),
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  children: [
                    Icon(
                      Icons.inventory_2,
                      color: theme.colorScheme.primary,
                      size: 32,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Jubla\nMaterial',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
              destinations: [
                for (final p in pages)
                  NavigationRailDestination(
                    icon: Icon(p.icon),
                    selectedIcon: Icon(p.selectedIcon),
                    label: Text(p.label),
                  ),
              ],
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final p in pages)
            NavigationDestination(
              icon: Icon(p.icon),
              selectedIcon: Icon(p.selectedIcon),
              label: p.label,
            ),
        ],
      ),
    );
  }
}

class _Page {
  const _Page(this.label, this.icon, this.selectedIcon, this.child);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget child;
}
