import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/store.dart';
import '../../models/item.dart';
import '../../models/loan.dart';
import '../../platform.dart';
import '../nfc_ui.dart';
import '../theme.dart';
import '../widgets.dart';
import 'item_edit_screen.dart';
import 'lend_sheet.dart';
import 'reserve_sheet.dart';

class ItemDetailScreen extends StatelessWidget {
  const ItemDetailScreen({
    super.key,
    required this.itemId,
    this.embedded = false,
    this.onDeleted,
  });
  final String itemId;

  /// true = rechts neben der Liste angezeigt (grosser Bildschirm).
  final bool embedded;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final item = store.itemById(itemId);
    if (item == null) {
      return Scaffold(
        appBar: AppBar(automaticallyImplyLeading: !embedded),
        body: const EmptyState(
          icon: Icons.help_outline,
          title: 'Material nicht gefunden',
          message: 'Es wurde gelöscht oder ist auf diesem Handy nicht erfasst.',
        ),
      );
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final photo = item.photo;

    return HeroMode(
      enabled: !embedded,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            final pad = constraints.maxWidth > 792
                ? (constraints.maxWidth - 760) / 2
                : 16.0;
            return CustomScrollView(
              slivers: [
                SliverAppBar(
                  pinned: true,
                  automaticallyImplyLeading: !embedded,
                  leading: (photo != null && !embedded)
                      ? Center(
                          child: IconButton.filledTonal(
                            tooltip: 'Zurück',
                            onPressed: () => Navigator.maybePop(context),
                            icon: const BackButtonIcon(),
                          ),
                        )
                      : null,
                  expandedHeight: photo != null ? (embedded ? 360 : 300) : null,
                  actions: [
                    IconButton(
                      tooltip: 'Bearbeiten',
                      style: photo != null
                          ? IconButton.styleFrom(
                              backgroundColor: scheme.secondaryContainer,
                              foregroundColor: scheme.onSecondaryContainer,
                            )
                          : null,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ItemEditScreen(item: item),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      style: photo != null
                          ? IconButton.styleFrom(
                              backgroundColor: scheme.secondaryContainer,
                              foregroundColor: scheme.onSecondaryContainer,
                            )
                          : null,
                      onSelected: (v) async {
                        if (v == 'delete') {
                          final ok = await confirm(
                            context,
                            title: 'Material löschen?',
                            message:
                                '«${item.name}» wird inklusive Foto und Ausleihen gelöscht.',
                          );
                          if (ok && context.mounted) {
                            if (embedded) {
                              onDeleted?.call();
                            } else {
                              Navigator.pop(context);
                            }
                            await store.deleteItem(item);
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'delete',
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.delete_outline),
                            title: Text('Löschen'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),
                  ],
                  flexibleSpace: photo == null
                      ? null
                      : FlexibleSpaceBar(
                          background: GestureDetector(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => PhotoViewer(
                                  photo: photo,
                                  heroTag: 'thumb-${item.id}',
                                ),
                              ),
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Hero(
                                  tag: 'thumb-${item.id}',
                                  child: StoredPhoto(name: photo),
                                ),
                                // Dunkler Verlauf oben, damit die Symbole lesbar bleiben.
                                const DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.center,
                                      colors: [
                                        Color(0x66000000),
                                        Color(0x00000000),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(pad, 8, pad, 32),
                  sliver: SliverList.list(
                    children: [
                      _Header(item: item),
                      const SizedBox(height: 16),
                      _QuantityCard(item: item),
                      const SizedBox(height: 12),
                      _InfoCard(item: item),
                      const SizedBox(height: 12),
                      _LoanCard(item: item),
                      const SizedBox(height: 12),
                      _ReservationCard(item: item),
                      if (nfcSupported) ...[
                        const SizedBox(height: 12),
                        _NfcCard(item: item),
                      ],
                      const SizedBox(height: 16),
                      Center(
                        child: Text(
                          'Zuletzt geändert am ${formatDate(item.updatedAt)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = conditionColor(context, item.condition);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item.photo == null) ...[
          Hero(
            tag: 'thumb-${item.id}',
            child: ItemThumb(item: item, size: 64),
          ),
          const SizedBox(width: 16),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (item.category.isNotEmpty)
                    Chip(
                      avatar: Icon(categoryIcon(item.category), size: 18),
                      label: Text(item.category),
                      visualDensity: VisualDensity.compact,
                    ),
                  Chip(
                    avatar: Icon(
                      conditionIcon(item.condition),
                      size: 18,
                      color: color,
                    ),
                    label: Text(item.condition.label),
                    labelStyle: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
                    side: BorderSide(color: color.withValues(alpha: 0.5)),
                    backgroundColor: color.withValues(alpha: 0.08),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuantityCard extends StatelessWidget {
  const _QuantityCard({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final loaned = store.loanedQuantity(item);
    final available = store.availableQuantity(item);
    final low = item.isBelowMinimum;
    final reservedToday = item.quantity - loaned - available;
    final overbooked = store.isOverbooked(item);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bestand',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '${item.quantity}',
                            style: theme.textTheme.displaySmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: low ? warningColor(context) : null,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(item.unit, style: theme.textTheme.titleMedium),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Eins weniger',
                  iconSize: 28,
                  onPressed: item.quantity > 0
                      ? () => store.changeQuantity(item, -1)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Eins mehr',
                  iconSize: 28,
                  onPressed: () => store.changeQuantity(item, 1),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (loaned > 0 || reservedToday > 0) ...[
              const SizedBox(height: 8),
              Text(
                [
                  '$available verfügbar',
                  if (loaned > 0) '$loaned ausgeliehen',
                  if (reservedToday > 0) '$reservedToday heute reserviert',
                ].join(' · '),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (overbooked) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: scheme.onErrorContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Doppelt belegt: Ausleihen und Reservationen brauchen '
                        'mehr als den Bestand. Bitte eine Reservation anpassen '
                        'oder stornieren.',
                        style: TextStyle(color: scheme.onErrorContainer),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (low) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: warningColor(context).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: warningColor(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Unter Mindestbestand (${item.minQuantity} ${item.unit}). '
                        'Es fehlen ${item.minQuantity - item.quantity} ${item.unit}.',
                        style: TextStyle(color: warningColor(context)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget row(
      IconData icon,
      String label,
      String value, {
      bool muted = false,
    }) => ListTile(
      leading: Icon(icon, color: scheme.primary),
      title: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      subtitle: Text(
        value,
        style: theme.textTheme.bodyLarge?.copyWith(
          color: muted ? scheme.onSurfaceVariant : scheme.onSurface,
        ),
      ),
    );

    return Card(
      child: Column(
        children: [
          row(
            Icons.place_outlined,
            'Lagerort',
            item.location.isEmpty ? 'Nicht angegeben' : item.location,
            muted: item.location.isEmpty,
          ),
          row(
            Icons.flag_outlined,
            'Mindestbestand',
            item.minQuantity == 0
                ? 'Keiner'
                : '${item.minQuantity} ${item.unit}',
            muted: item.minQuantity == 0,
          ),
          if (item.notes.isNotEmpty)
            row(Icons.notes_outlined, 'Notizen', item.notes),
        ],
      ),
    );
  }
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final loans = store.openLoansFor(item);
    final available = store.availableQuantity(item);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
              child: Row(
                children: [
                  Icon(Icons.outbox_outlined, color: theme.colorScheme.primary),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Ausleihe',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: available > 0
                        ? () => showLendSheet(context, item)
                        : null,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Ausleihen'),
                  ),
                ],
              ),
            ),
            if (loans.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(56, 4, 16, 8),
                child: Text(
                  available > 0
                      ? 'Alles an Lager.'
                      : 'Kein Bestand zum Ausleihen.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final l in loans) _LoanRow(item: item, loan: l),
          ],
        ),
      ),
    );
  }
}

class _LoanRow extends StatelessWidget {
  const _LoanRow({required this.item, required this.loan});
  final Item item;
  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overdue = loan.isOverdue();
    final details = [
      'seit ${formatDate(loan.since)}',
      if (loan.due != null) 'bis ${formatDate(loan.due!)}',
      if (loan.note.isNotEmpty) loan.note,
    ].join(' · ');
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.primaryContainer,
        child: Text(
          '${loan.quantity}',
          style: TextStyle(
            color: theme.colorScheme.onPrimaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(loan.borrower),
      subtitle: Text(
        details,
        style: overdue
            ? TextStyle(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w600,
              )
            : null,
      ),
      trailing: TextButton(
        onPressed: () => returnLoanFlow(context, loan, item),
        child: const Text('Zurück'),
      ),
    );
  }
}

class _ReservationCard extends StatelessWidget {
  const _ReservationCard({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final list = store.activeReservationsFor(item);

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
              child: Row(
                children: [
                  Icon(
                    Icons.event_available_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Reservationen',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: item.quantity > 0
                        ? () => showReserveSheet(context, item)
                        : null,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Reservieren'),
                  ),
                ],
              ),
            ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(56, 4, 16, 8),
                child: Text(
                  'Keine Reservationen.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final r in list) ReservationRow(item: item, reservation: r),
          ],
        ),
      ),
    );
  }
}

class _NfcCard extends StatelessWidget {
  const _NfcCard({required this.item});
  final Item item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final linked = item.nfcUid != null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.nfc,
                  color: linked ? scheme.primary : scheme.outline,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        linked ? 'NFC-Sticker verknüpft' : 'Kein NFC-Sticker',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        linked ? 'Kennung ${item.nfcUid}' : 'Klebe einen Sticker ans Material, um es per Scan zu öffnen.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => writeTagForItem(context, item),
                    icon: const Icon(Icons.edit_note),
                    label: Text(
                      linked ? 'Neu beschreiben' : 'Sticker beschreiben',
                    ),
                  ),
                ),
                if (linked) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: () async {
                      final ok = await confirm(
                        context,
                        title: 'Verknüpfung lösen?',
                        message:
                            'Die gespeicherte Sticker-Kennung wird entfernt. Ein bereits '
                            'beschriebener Sticker zeigt weiterhin auf «${item.name}», '
                            'bis er für ein anderes Material neu beschrieben wird.',
                        action: 'Lösen',
                      );
                      if (ok && context.mounted) {
                        await context.read<Store>().unlinkNfc(item);
                      }
                    },
                    child: const Text('Lösen'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
