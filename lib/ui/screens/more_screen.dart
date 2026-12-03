import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/store.dart';
import '../../services/download/download.dart';
import '../nfc_ui.dart';
import '../theme.dart';
import '../widgets.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = store.items.fold<int>(0, (s, i) => s + i.quantity);

    Widget group(List<Widget> tiles) => Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 56),
            tiles[i],
          ],
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Mehr')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          pageSide(context),
          8,
          pageSide(context),
          32,
        ),
        children: [
          Card(
            color: scheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _Stat(value: '${store.items.length}', label: 'Materialien'),
                  _Stat(value: '$total', label: 'Stück'),
                  _Stat(value: '${store.locations.length}', label: 'Lagerorte'),
                ],
              ),
            ),
          ),
          const SectionHeader('Verwaltung'),
          group([
            ListTile(
              leading: const Icon(Icons.category_outlined),
              title: const Text('Kategorien'),
              subtitle: Text('${store.categories.length} Kategorien'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CategoriesScreen()),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.place_outlined),
              title: const Text('Lagerorte'),
              subtitle: const Text('Übersicht und umbenennen'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LocationsScreen()),
              ),
            ),
          ]),
          const SectionHeader('Daten & Austausch'),
          group([
            ListTile(
              leading: Icon(kIsWeb ? Icons.download : Icons.ios_share),
              title: const Text('Backup exportieren'),
              subtitle: Text(
                kIsWeb
                    ? 'ZIP mit allen Daten und Fotos herunterladen'
                    : 'ZIP mit allen Daten und Fotos teilen',
              ),
              onTap: () => _export(context),
            ),
            ListTile(
              leading: const Icon(Icons.upload_file_outlined),
              title: const Text('Backup importieren'),
              subtitle: const Text('Daten von einem anderen Gerät übernehmen'),
              onTap: () => _import(context),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Text(
              kIsWeb
                  ? 'Die Daten liegen nur in diesem Browser auf diesem PC. '
                        'Exportiere regelmässig ein Backup: so kannst du den Stand '
                        'aufs Handy übertragen, und nichts geht verloren, falls '
                        'der Browserverlauf gelöscht wird.'
                  : 'Alle Daten liegen nur auf diesem Handy. Um den Bestand mit '
                        'anderen Leiter*innen oder dem PC zu teilen, exportiere ein '
                        'Backup (z.B. per WhatsApp, Mail oder Cloud) und importiere '
                        'es auf dem anderen Gerät.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SectionHeader('Info'),
          group([
            const ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Jubla Material'),
              subtitle: Text(
                'Materialverwaltung für die Jungwacht Blauring · Version 1.0',
              ),
            ),
          ]),
        ],
      ),
    );
  }

  Future<void> _export(BuildContext context) async {
    final store = context.read<Store>();
    try {
      final bytes = await store.exportBackup();
      final now = DateTime.now();
      final stamp =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final fileName = 'jubla-material-backup-$stamp.zip';
      if (kIsWeb) {
        await downloadBytes(bytes, fileName, 'application/zip');
        if (context.mounted) {
          showMessage(context, 'Backup «$fileName» wurde heruntergeladen.');
        }
        return;
      }
      if (!context.mounted) return;
      final box = context.findRenderObject() as RenderBox?;
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, name: fileName, mimeType: 'application/zip'),
          ],
          fileNameOverrides: [fileName],
          subject: 'Jubla Material Backup $stamp',
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (e) {
      if (context.mounted) showMessage(context, 'Export fehlgeschlagen: $e');
    }
  }

  Future<void> _import(BuildContext context) async {
    final store = context.read<Store>();
    final file = await FilePicker.pickFile();
    if (file == null || !context.mounted) return;

    final mode = await showDialog<ImportMode>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.download_outlined),
        title: const Text('Backup importieren'),
        content: const Text(
          'Zusammenführen: Neues Material wird ergänzt, bei doppelten '
          'Einträgen gewinnt der neuere Stand.\n\n'
          'Ersetzen: Der ganze Bestand auf diesem Handy wird durch das Backup ersetzt.',
        ),
        actionsOverflowDirection: VerticalDirection.up,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Abbrechen'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, ImportMode.replace),
            child: const Text('Ersetzen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ImportMode.merge),
            child: const Text('Zusammenführen'),
          ),
        ],
      ),
    );
    if (mode == null || !context.mounted) return;
    if (mode == ImportMode.replace) {
      final ok = await confirm(
        context,
        title: 'Wirklich ersetzen?',
        message:
            'Alle ${store.items.length} Materialien auf diesem Handy werden überschrieben.',
        action: 'Ersetzen',
      );
      if (!ok) return;
    }
    try {
      final bytes = await file.readAsBytes();
      final result = await store.importBackup(bytes, mode);
      if (!context.mounted) return;
      showMessage(
        context,
        mode == ImportMode.replace
            ? 'Backup geladen: ${result.items} Materialien.'
            : '${result.items} Materialien, ${result.loans} Ausleihen und '
                  '${result.reservations} Reservationen übernommen.',
      );
      if (result.overbooked.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            icon: const Icon(Icons.error_outline),
            title: const Text('Doppelt belegtes Material'),
            content: Text(
              'Nach dem Zusammenführen ist folgendes Material im gleichen '
              'Zeitraum mehrfach reserviert oder ausgeliehen (vermutlich auf '
              'zwei Geräten gleichzeitig):\n\n'
              '${result.overbooked.map((i) => '• ${i.name}').join('\n')}\n\n'
              'Diese Materialien sind in der Liste rot markiert. Bitte passe '
              'eine der Reservationen an oder storniere sie.',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    } on FormatException catch (e) {
      if (context.mounted) showMessage(context, e.message);
    } catch (e) {
      if (context.mounted) showMessage(context, 'Import fehlgeschlagen: $e');
    }
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onPrimaryContainer;
    return Column(
      children: [
        Text(
          value,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        Text(label, style: theme.textTheme.labelMedium?.copyWith(color: color)),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Kategorien
// -----------------------------------------------------------------------------

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final cats = store.categories;
    return Scaffold(
      appBar: AppBar(title: const Text('Kategorien')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final name = await askText(
            context,
            title: 'Neue Kategorie',
            hint: 'z.B. Pioniermaterial',
            confirm: 'Hinzufügen',
          );
          if (name != null && name.isNotEmpty) await store.addCategory(name);
        },
        icon: const Icon(Icons.add),
        label: const Text('Kategorie'),
      ),
      body: MaxWidth(
        child: cats.isEmpty
            ? const EmptyState(
                icon: Icons.category_outlined,
                title: 'Keine Kategorien',
              )
            : ReorderableListView.builder(
                padding: const EdgeInsets.only(bottom: 96),
                itemCount: cats.length,
                onReorderItem: store.reorderCategory,
                itemBuilder: (context, i) {
                  final c = cats[i];
                  final n = store.countInCategory(c);
                  return ListTile(
                    key: ValueKey(c),
                    leading: Icon(categoryIcon(c)),
                    title: Text(c),
                    subtitle: Text(n == 1 ? '1 Material' : '$n Materialien'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'rename') {
                              final name = await askText(
                                context,
                                title: 'Kategorie umbenennen',
                                initial: c,
                              );
                              if (name != null) {
                                await store.renameCategory(c, name);
                              }
                            } else if (v == 'delete') {
                              final ok = await confirm(
                                context,
                                title: 'Kategorie löschen?',
                                message: n == 0
                                    ? '«$c» wird gelöscht.'
                                    : '«$c» wird gelöscht. $n Materialien '
                                          'bleiben erhalten, aber ohne Kategorie.',
                              );
                              if (ok) await store.deleteCategory(c);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Umbenennen'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Löschen'),
                            ),
                          ],
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Lagerorte
// -----------------------------------------------------------------------------

class LocationsScreen extends StatelessWidget {
  const LocationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final locs = store.locations;
    return Scaffold(
      appBar: AppBar(title: const Text('Lagerorte')),
      body: MaxWidth(
        child: locs.isEmpty
            ? const EmptyState(
                icon: Icons.place_outlined,
                title: 'Noch keine Lagerorte',
                message:
                    'Lagerorte entstehen automatisch, wenn du sie beim '
                    'Material einträgst.',
              )
            : ListView.separated(
                itemCount: locs.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, indent: 56),
                itemBuilder: (_, i) {
                  final l = locs[i];
                  final n = store.countAtLocation(l);
                  return ListTile(
                    leading: const Icon(Icons.place_outlined),
                    title: Text(l),
                    subtitle: Text(n == 1 ? '1 Material' : '$n Materialien'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => LocationDetailScreen(location: l),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class LocationDetailScreen extends StatefulWidget {
  const LocationDetailScreen({super.key, required this.location});
  final String location;

  @override
  State<LocationDetailScreen> createState() => _LocationDetailScreenState();
}

class _LocationDetailScreenState extends State<LocationDetailScreen> {
  late String _location = widget.location;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final items =
        store.items.where((i) => i.location.trim() == _location).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    return Scaffold(
      appBar: AppBar(
        title: Text(_location),
        actions: [
          IconButton(
            tooltip: 'Umbenennen',
            icon: const Icon(Icons.drive_file_rename_outline),
            onPressed: () async {
              final name = await askText(
                context,
                title: 'Lagerort umbenennen',
                initial: _location,
              );
              if (name == null || name.isEmpty) return;
              await store.renameLocation(_location, name);
              setState(() => _location = name);
            },
          ),
        ],
      ),
      body: MaxWidth(
        child: items.isEmpty
            ? const EmptyState(icon: Icons.place_outlined, title: 'Leer')
            : ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, i) => ItemTile(
                  item: items[i],
                  showCategory: true,
                  onTap: () => openItem(context, items[i].id),
                ),
              ),
      ),
    );
  }
}
