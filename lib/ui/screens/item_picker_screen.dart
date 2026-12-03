import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/store.dart';
import '../widgets.dart';

/// Auswahl eines bestehenden Materials (z.B. um einen Sticker zuzuordnen).
class ItemPickerScreen extends StatefulWidget {
  const ItemPickerScreen({super.key, this.title = 'Material wählen'});
  final String title;

  @override
  State<ItemPickerScreen> createState() => _ItemPickerScreenState();
}

class _ItemPickerScreenState extends State<ItemPickerScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final q = _query.toLowerCase();
    final items =
        store.items
            .where(
              (i) =>
                  q.isEmpty ||
                  i.name.toLowerCase().contains(q) ||
                  i.location.toLowerCase().contains(q),
            )
            .toList()
          ..sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SearchBar(
              autoFocus: true,
              hintText: 'Suchen …',
              leading: const Icon(Icons.search),
              elevation: const WidgetStatePropertyAll(0),
              onChanged: (v) => setState(() => _query = v.trim()),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const EmptyState(
                    icon: Icons.search_off,
                    title: 'Kein Material gefunden',
                  )
                : ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (_, i) => ItemTile(
                      item: items[i],
                      onTap: () => Navigator.pop(context, items[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
