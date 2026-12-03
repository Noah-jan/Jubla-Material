import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/store.dart';
import '../../models/item.dart';
import '../../platform.dart';
import '../nfc_ui.dart';
import '../theme.dart';
import '../widgets.dart';
import 'item_detail_screen.dart';
import 'item_edit_screen.dart';

enum Grouping { category, location, none }

enum StatusFilter { lowStock, attention, loaned }

class ItemsScreen extends StatefulWidget {
  const ItemsScreen({super.key});

  @override
  State<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends State<ItemsScreen> {
  final _search = TextEditingController();
  String _query = '';
  String? _category;
  StatusFilter? _status;
  Grouping _grouping = Grouping.category;

  /// Ausgewähltes Material in der zweispaltigen Ansicht (grosser Bildschirm).
  String? _selectedId;

  void _open(BuildContext context, String id) {
    if (isWide(context)) {
      setState(() => _selectedId = id);
    } else {
      openItem(context, id);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(Store store, Item i) {
    if (_category != null && i.category != _category) return false;
    switch (_status) {
      case StatusFilter.lowStock:
        if (!i.isBelowMinimum) return false;
      case StatusFilter.attention:
        if (!i.condition.needsAttention) return false;
      case StatusFilter.loaned:
        if (store.loanedQuantity(i) == 0) return false;
      case null:
        break;
    }
    if (_query.isEmpty) return true;
    final q = _query.toLowerCase();
    return i.name.toLowerCase().contains(q) ||
        i.location.toLowerCase().contains(q) ||
        i.category.toLowerCase().contains(q) ||
        i.notes.toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) return _buildList(context, wide: false);
    final store = context.watch<Store>();
    final selected = _selectedId == null ? null : store.itemById(_selectedId!);
    return Row(
      children: [
        SizedBox(width: 440, child: _buildList(context, wide: true)),
        const VerticalDivider(width: 1),
        Expanded(
          child: selected == null
              ? Scaffold(
                  body: EmptyState(
                    icon: Icons.touch_app_outlined,
                    title: store.items.isEmpty
                        ? 'Willkommen!'
                        : 'Material auswählen',
                    message: store.items.isEmpty
                        ? 'Erfasse links dein erstes Material.'
                        : 'Wähle links ein Material, um Details, Ausleihe '
                              'und Bestand zu sehen.',
                  ),
                )
              : ItemDetailScreen(
                  key: ValueKey(selected.id),
                  itemId: selected.id,
                  embedded: true,
                  onDeleted: () => setState(() => _selectedId = null),
                ),
        ),
      ],
    );
  }

  Widget _buildList(BuildContext context, {required bool wide}) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final all = store.items;
    final items = all.where((i) => _matches(store, i)).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final lowCount = all.where((i) => i.isBelowMinimum).length;
    final attentionCount = all.where((i) => i.condition.needsAttention).length;
    final loanedCount = all.where((i) => store.loanedQuantity(i) > 0).length;
    final usedCategories = [
      for (final c in store.categories)
        if (all.any((i) => i.category == c)) c,
    ];

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Material',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            all.isEmpty
                                ? 'Noch nichts erfasst'
                                : '${all.length} ${all.length == 1 ? 'Eintrag' : 'Einträge'} · ${all.fold<int>(0, (s, i) => s + i.quantity)} Stück total',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (nfcSupported)
                      IconButton(
                        tooltip: 'NFC-Sticker scannen',
                        icon: const Icon(Icons.nfc),
                        onPressed: () => scanAndOpen(context),
                      ),
                    PopupMenuButton<Grouping>(
                      tooltip: 'Gruppieren',
                      icon: const Icon(Icons.view_agenda_outlined),
                      initialValue: _grouping,
                      onSelected: (g) => setState(() => _grouping = g),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: Grouping.category,
                          child: Text('Nach Kategorie'),
                        ),
                        PopupMenuItem(
                          value: Grouping.location,
                          child: Text('Nach Lagerort'),
                        ),
                        PopupMenuItem(
                          value: Grouping.none,
                          child: Text('Alphabetisch'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (all.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: SearchBar(
                    controller: _search,
                    hintText: 'Material, Lagerort, Notiz suchen …',
                    leading: const Icon(Icons.search),
                    elevation: const WidgetStatePropertyAll(0),
                    backgroundColor: WidgetStatePropertyAll(
                      theme.colorScheme.surfaceContainerHigh,
                    ),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 16),
                    ),
                    trailing: [
                      if (_query.isNotEmpty)
                        IconButton(
                          tooltip: 'Suche löschen',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                        ),
                    ],
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                ),
              ),
              if (lowCount + attentionCount + loanedCount > 0)
                SliverToBoxAdapter(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(
                      children: [
                        if (lowCount > 0)
                          _StatusChip(
                            icon: Icons.trending_down,
                            label: '$lowCount unter Mindestbestand',
                            color: warningColor(context),
                            selected: _status == StatusFilter.lowStock,
                            onTap: () => _toggleStatus(StatusFilter.lowStock),
                          ),
                        if (attentionCount > 0)
                          _StatusChip(
                            icon: Icons.build_outlined,
                            label: '$attentionCount defekt / Reparatur',
                            color: theme.colorScheme.error,
                            selected: _status == StatusFilter.attention,
                            onTap: () => _toggleStatus(StatusFilter.attention),
                          ),
                        if (loanedCount > 0)
                          _StatusChip(
                            icon: Icons.outbox_outlined,
                            label: '$loanedCount ausgeliehen',
                            color: theme.colorScheme.primary,
                            selected: _status == StatusFilter.loaned,
                            onTap: () => _toggleStatus(StatusFilter.loaned),
                          ),
                      ],
                    ),
                  ),
                ),
              if (usedCategories.isNotEmpty)
                SliverToBoxAdapter(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: const Text('Alle'),
                            selected: _category == null,
                            onSelected: (_) => setState(() => _category = null),
                          ),
                        ),
                        for (final c in usedCategories)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              avatar: Icon(categoryIcon(c), size: 18),
                              label: Text(c),
                              selected: _category == c,
                              onSelected: (sel) =>
                                  setState(() => _category = sel ? c : null),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
            if (all.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  title: 'Noch kein Material erfasst',
                  message: 'Erfasse dein erstes Material mit Foto, Lagerort und Menge.',
                  action: FilledButton.icon(
                    onPressed: () => _create(context),
                    icon: const Icon(Icons.add),
                    label: const Text('Material erfassen'),
                  ),
                ),
              )
            else if (items.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.search_off,
                  title: 'Nichts gefunden',
                  message: 'Passe die Suche oder die Filter an.',
                ),
              )
            else
              ..._buildGroups(context, items, wide: wide),
            const SliverToBoxAdapter(child: SizedBox(height: 96)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab-items',
        onPressed: () => _create(context),
        icon: const Icon(Icons.add),
        label: const Text('Material'),
      ),
    );
  }

  void _toggleStatus(StatusFilter f) =>
      setState(() => _status = _status == f ? null : f);

  List<Widget> _buildGroups(
    BuildContext context,
    List<Item> items, {
    required bool wide,
  }) {
    if (_grouping == Grouping.none) {
      return [
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (_, i) => ItemTile(
            item: items[i],
            selected: wide && items[i].id == _selectedId,
            onTap: () => _open(context, items[i].id),
          ),
        ),
      ];
    }
    final byCategory = _grouping == Grouping.category;
    final groups = <String, List<Item>>{};
    for (final i in items) {
      final key = byCategory ? i.category : i.location.trim();
      groups.putIfAbsent(key, () => []).add(i);
    }
    final store = context.read<Store>();
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a.isEmpty) return 1;
        if (b.isEmpty) return -1;
        if (byCategory) {
          final ia = store.categories.indexOf(a);
          final ib = store.categories.indexOf(b);
          if (ia != ib) return (ia < 0 ? 999 : ia).compareTo(ib < 0 ? 999 : ib);
        }
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    return [
      for (final k in keys) ...[
        SliverToBoxAdapter(
          child: SectionHeader(
            k.isEmpty ? (byCategory ? 'Ohne Kategorie' : 'Ohne Lagerort') : k,
            icon: byCategory ? categoryIcon(k) : Icons.place_outlined,
            trailing: '${groups[k]!.length}',
          ),
        ),
        SliverList.builder(
          itemCount: groups[k]!.length,
          itemBuilder: (_, i) {
            final item = groups[k]![i];
            return ItemTile(
              item: item,
              showCategory: !byCategory,
              selected: wide && item.id == _selectedId,
              onTap: () => _open(context, item.id),
            );
          },
        ),
      ],
    ];
  }

  Future<void> _create(BuildContext context) async {
    final item = await Navigator.of(context).push<Item>(
      MaterialPageRoute(
        builder: (_) => ItemEditScreen(presetCategory: _category),
      ),
    );
    if (item != null && context.mounted) _open(context, item.id);
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected
            ? color.withValues(alpha: 0.22)
            : color.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? color : Colors.transparent,
            width: 1.2,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(color: color, fontWeight: FontWeight.w600),
                ),
                if (selected) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.close, size: 16, color: color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
