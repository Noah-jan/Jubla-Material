import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/store.dart';
import '../../models/item.dart';
import '../../models/loan.dart';
import '../nfc_ui.dart';
import '../theme.dart';
import '../widgets.dart';
import 'item_picker_screen.dart';
import 'lend_sheet.dart';

/// Übersicht aller Ausleihen, gruppiert nach Empfänger (z.B. ein Lager).
class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});

  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

class _LoansScreenState extends State<LoansScreen> {
  bool _history = false;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ausleihe'),
        actions: [
          if (_history && store.returnedLoans.isNotEmpty)
            IconButton(
              tooltip: 'Verlauf leeren',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: 'Verlauf leeren?',
                  message: 'Alle zurückgegebenen Ausleihen werden entfernt.',
                  action: 'Leeren',
                );
                if (ok) await store.clearReturnedLoans();
              },
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<bool>(
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.outbox_outlined),
                    label: Text('Offen (${store.openLoans.length})'),
                  ),
                  const ButtonSegment(
                    value: true,
                    icon: Icon(Icons.history),
                    label: Text('Verlauf'),
                  ),
                ],
                selected: {_history},
                onSelectionChanged: (s) => setState(() => _history = s.first),
              ),
            ),
          ),
        ),
      ),
      body: _history ? const _History() : const _OpenLoans(),
      floatingActionButton: _history
          ? null
          : FloatingActionButton.extended(
              heroTag: 'fab-loans',
              onPressed: () => _newLoan(context),
              icon: const Icon(Icons.add),
              label: const Text('Ausleihen'),
            ),
    );
  }
}

Future<void> _newLoan(BuildContext context, {String? borrower}) async {
  final item = await Navigator.of(context).push<Item>(
    MaterialPageRoute(
      builder: (_) => const ItemPickerScreen(title: 'Was wird ausgeliehen?'),
    ),
  );
  if (item == null || !context.mounted) return;
  if (context.read<Store>().availableQuantity(item) < 1) {
    showMessage(context, '«${item.name}» ist nicht mehr verfügbar.');
    return;
  }
  await showLendSheet(context, item, borrower: borrower);
}

class _OpenLoans extends StatelessWidget {
  const _OpenLoans();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final open = store.openLoans;
    if (open.isEmpty) {
      return EmptyState(
        icon: Icons.outbox_outlined,
        title: 'Nichts ausgeliehen',
        message:
            'Hier siehst du, welches Material z.B. im Lager oder bei '
            'einer Gruppe ist.',
        action: FilledButton.icon(
          onPressed: () => _newLoan(context),
          icon: const Icon(Icons.add),
          label: const Text('Material ausleihen'),
        ),
      );
    }
    final groups = <String, List<Loan>>{};
    for (final l in open) {
      groups.putIfAbsent(l.borrower, () => []).add(l);
    }
    final names = groups.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return ListView(
      padding: EdgeInsets.fromLTRB(pageSide(context), 8, pageSide(context), 96),
      children: [
        for (final n in names) ...[
          _BorrowerCard(borrower: n, loans: groups[n]!),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _BorrowerCard extends StatelessWidget {
  const _BorrowerCard({required this.borrower, required this.loans});
  final String borrower;
  final List<Loan> loans;

  String _packingList(Store store) {
    final b = StringBuffer('Materialliste: $borrower\n\n');
    for (final l in loans) {
      final item = store.itemById(l.itemId);
      if (item == null) continue;
      b.write('☐ ${l.quantity} ${item.unit} ${item.name}');
      if (item.location.isNotEmpty) b.write('  (${item.location})');
      b.writeln();
    }
    final due = loans.map((l) => l.due).whereType<DateTime>().toList()..sort();
    if (due.isNotEmpty) b.write('\nRückgabe bis ${formatDate(due.first)}');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = loans.fold<int>(0, (s, l) => s + l.quantity);
    final overdue = loans.any((l) => l.isOverdue());

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: scheme.primaryContainer.withValues(alpha: 0.45),
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
            child: Row(
              children: [
                Icon(Icons.groups_outlined, color: scheme.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        borrower,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${loans.length} Material · $total Stück'
                        '${overdue ? ' · überfällig' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: overdue
                              ? scheme.error
                              : scheme.onSurfaceVariant,
                          fontWeight: overdue ? FontWeight.w600 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (v) async {
                    switch (v) {
                      case 'add':
                        await _newLoan(context, borrower: borrower);
                      case 'share':
                        await SharePlus.instance.share(
                          ShareParams(
                            text: _packingList(store),
                            subject: borrower,
                          ),
                        );
                      case 'return':
                        final ok = await confirm(
                          context,
                          title: 'Alles zurück?',
                          message:
                              'Alle ${loans.length} Ausleihen von «$borrower» als zurückgegeben markieren?',
                          action: 'Alles zurück',
                          destructive: false,
                        );
                        if (ok) await store.returnAllFor(borrower);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'add',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.add),
                        title: Text('Material hinzufügen'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'share',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.share_outlined),
                        title: Text('Liste teilen'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'return',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.assignment_return_outlined),
                        title: Text('Alles zurück'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          for (final l in loans) _LoanTile(loan: l),
        ],
      ),
    );
  }
}

class _LoanTile extends StatelessWidget {
  const _LoanTile({required this.loan});
  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final store = context.read<Store>();
    final theme = Theme.of(context);
    final item = store.itemById(loan.itemId);
    if (item == null) return const SizedBox.shrink();
    final overdue = loan.isOverdue();
    final details = [
      if (item.location.isNotEmpty) item.location,
      if (loan.due != null) 'bis ${formatDate(loan.due!)}',
      if (loan.note.isNotEmpty) loan.note,
    ].join(' · ');

    return ListTile(
      onTap: () => openItem(context, item.id),
      leading: ItemThumb(item: item, size: 44),
      title: Text(
        '${loan.quantity}× ${item.name}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: details.isEmpty
          ? null
          : Text(
              details,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: overdue
                  ? TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    )
                  : null,
            ),
      trailing: IconButton(
        tooltip: 'Zurückgeben',
        icon: const Icon(Icons.assignment_return_outlined),
        onPressed: () => returnLoanFlow(context, loan, item),
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final returned = store.returnedLoans;
    if (returned.isEmpty) {
      return const EmptyState(
        icon: Icons.history,
        title: 'Noch kein Verlauf',
        message: 'Zurückgegebene Ausleihen erscheinen hier.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: returned.length,
      separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
      itemBuilder: (_, i) {
        final l = returned[i];
        final item = store.itemById(l.itemId);
        return ListTile(
          leading: item == null
              ? const CircleAvatar(child: Icon(Icons.help_outline))
              : ItemThumb(item: item, size: 44),
          title: Text('${l.quantity}× ${item?.name ?? 'Gelöschtes Material'}'),
          subtitle: Text(
            '${l.borrower} · ${formatDate(l.since)} – ${formatDate(l.returnedAt!)}',
          ),
          onTap: item == null ? null : () => openItem(context, item.id),
        );
      },
    );
  }
}
