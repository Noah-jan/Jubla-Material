import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/store.dart';
import '../../models/item.dart';
import '../../models/loan.dart';
import '../../models/reservation.dart';
import '../nfc_ui.dart';
import '../theme.dart';
import '../widgets.dart';
import 'item_picker_screen.dart';
import 'lend_sheet.dart';
import 'reserve_sheet.dart';

/// Übersicht aller Ausleihen, gruppiert nach Empfänger (z.B. ein Lager).
class LoansScreen extends StatefulWidget {
  const LoansScreen({super.key});

  @override
  State<LoansScreen> createState() => _LoansScreenState();
}

enum _Tab { open, reserved, history }

class _LoansScreenState extends State<LoansScreen> {
  _Tab _tab = _Tab.open;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final wide = isWide(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ausleihe'),
        actions: [
          if (_tab == _Tab.reserved && store.expiredReservations.isNotEmpty)
            IconButton(
              tooltip: 'Abgelaufene Reservationen entfernen',
              icon: const Icon(Icons.event_busy_outlined),
              onPressed: () async {
                final n = store.expiredReservations.length;
                final ok = await confirm(
                  context,
                  title: 'Abgelaufene entfernen?',
                  message:
                      '$n Reservation(en), deren Zeitraum vorbei ist und die '
                      'nie ausgegeben wurden, werden entfernt.',
                  action: 'Entfernen',
                );
                if (ok) await store.clearExpiredReservations();
              },
            ),
          if (_tab == _Tab.history && store.returnedLoans.isNotEmpty)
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
              child: SegmentedButton<_Tab>(
                showSelectedIcon: wide,
                segments: [
                  ButtonSegment(
                    value: _Tab.open,
                    icon: wide ? const Icon(Icons.outbox_outlined) : null,
                    label: Text('Offen (${store.openLoans.length})'),
                  ),
                  ButtonSegment(
                    value: _Tab.reserved,
                    icon: wide
                        ? const Icon(Icons.event_available_outlined)
                        : null,
                    label: Text(
                      'Reserviert (${store.activeReservations.length})',
                    ),
                  ),
                  ButtonSegment(
                    value: _Tab.history,
                    icon: wide ? const Icon(Icons.history) : null,
                    label: const Text('Verlauf'),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
            ),
          ),
        ),
      ),
      body: switch (_tab) {
        _Tab.open => const _OpenLoans(),
        _Tab.reserved => const _Reservations(),
        _Tab.history => const _History(),
      },
      floatingActionButton: switch (_tab) {
        _Tab.open => FloatingActionButton.extended(
          heroTag: 'fab-loans',
          onPressed: () => _newLoan(context),
          icon: const Icon(Icons.add),
          label: const Text('Ausleihen'),
        ),
        _Tab.reserved => FloatingActionButton.extended(
          heroTag: 'fab-reserve',
          onPressed: () => _newReservation(context),
          icon: const Icon(Icons.event_available_outlined),
          label: const Text('Reservieren'),
        ),
        _Tab.history => null,
      },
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

Future<void> _newReservation(
  BuildContext context, {
  String? borrower,
  DateTimeRange? range,
}) async {
  final item = await Navigator.of(context).push<Item>(
    MaterialPageRoute(
      builder: (_) => const ItemPickerScreen(title: 'Was wird reserviert?'),
    ),
  );
  if (item == null || !context.mounted) return;
  await showReserveSheet(context, item, borrower: borrower, range: range);
}

class _Reservations extends StatelessWidget {
  const _Reservations();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final list = store.activeReservations;
    if (list.isEmpty) {
      return EmptyState(
        icon: Icons.event_available_outlined,
        title: 'Keine Reservationen',
        message:
            'Reserviere Material im Voraus, z.B. für ein Lager. Reserviertes '
            'Material kann im gleichen Zeitraum nicht nochmals vergeben werden.',
        action: FilledButton.icon(
          onPressed: () => _newReservation(context),
          icon: const Icon(Icons.add),
          label: const Text('Material reservieren'),
        ),
      );
    }
    // Gruppiert nach Empfänger und Zeitraum (z.B. «Sommerlager, 10.–20.7.»).
    final groups = <String, List<Reservation>>{};
    for (final r in list) {
      groups
          .putIfAbsent(
            '${r.borrower}|${r.from.toIso8601String()}|${r.to.toIso8601String()}',
            () => [],
          )
          .add(r);
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(pageSide(context), 8, pageSide(context), 96),
      children: [
        for (final g in groups.values) ...[
          _ReservationGroupCard(list: g),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _ReservationGroupCard extends StatelessWidget {
  const _ReservationGroupCard({required this.list});
  final List<Reservation> list;

  String _packingList(Store store) {
    final first = list.first;
    final b = StringBuffer(
      'Reservation: ${first.borrower}\n${formatRange(first.from, first.to)}\n\n',
    );
    for (final r in list) {
      final item = store.itemById(r.itemId);
      if (item == null) continue;
      b.write('☐ ${r.quantity} ${item.unit} ${item.name}');
      if (item.location.isNotEmpty) b.write('  (${item.location})');
      b.writeln();
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final first = list.first;
    final total = list.fold<int>(0, (s, r) => s + r.quantity);
    final started = first.hasStarted();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: scheme.secondaryContainer.withValues(alpha: 0.55),
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
            child: Row(
              children: [
                Icon(Icons.event_available_outlined, color: scheme.secondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        first.borrower,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${formatRange(first.from, first.to)} · '
                        '${list.length} Material · $total Stück'
                        '${started ? ' · Abholung fällig' : ''}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: started
                              ? scheme.tertiary
                              : scheme.onSurfaceVariant,
                          fontWeight: started ? FontWeight.w600 : null,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Aktionen',
                  onSelected: (v) async {
                    switch (v) {
                      case 'add':
                        await _newReservation(
                          context,
                          borrower: first.borrower,
                          range: DateTimeRange(
                            start: first.from,
                            end: first.to,
                          ),
                        );
                      case 'share':
                        await SharePlus.instance.share(
                          ShareParams(
                            text: _packingList(store),
                            subject: first.borrower,
                          ),
                        );
                      case 'pickup':
                        final ok = await confirm(
                          context,
                          title: 'Alles ausgeben?',
                          message:
                              'Alle ${list.length} reservierten Materialien für '
                              '«${first.borrower}» werden jetzt ausgeliehen '
                              '(Rückgabe bis ${formatDate(first.to)}).',
                          action: 'Ausgeben',
                          destructive: false,
                        );
                        if (!ok) return;
                        final failed = await store.pickUpAll(list);
                        if (context.mounted) {
                          showMessage(
                            context,
                            failed.isEmpty
                                ? 'Alles an «${first.borrower}» ausgegeben.'
                                : 'Nicht verfügbar und darum nicht ausgegeben: '
                                      '${failed.join(', ')}',
                          );
                        }
                      case 'cancel':
                        final ok = await confirm(
                          context,
                          title: 'Alle stornieren?',
                          message:
                              'Alle ${list.length} Reservationen für '
                              '«${first.borrower}» werden freigegeben.',
                          action: 'Stornieren',
                        );
                        if (!ok) return;
                        for (final r in list) {
                          await store.cancelReservation(r);
                        }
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
                      value: 'pickup',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.outbox_outlined),
                        title: Text('Alles ausgeben'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'cancel',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.event_busy_outlined),
                        title: Text('Alle stornieren'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          for (final r in list)
            if (store.itemById(r.itemId) case final item?)
              ReservationRow(
                item: item,
                reservation: r,
                showItem: true,
                onTap: () => openItem(context, item.id),
              ),
        ],
      ),
    );
  }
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
