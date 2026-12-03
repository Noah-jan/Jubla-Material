import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/store.dart';
import '../../models/item.dart';
import '../../models/reservation.dart';
import '../theme.dart';
import '../widgets.dart';

/// Formular zum Reservieren (oder Bearbeiten einer Reservation).
Future<void> showReserveSheet(
  BuildContext context,
  Item item, {
  Reservation? existing,
  String? borrower,
  DateTimeRange? range,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => _ReserveSheet(
      item: item,
      existing: existing,
      borrower: borrower,
      range: range,
    ),
  );
}

String formatRange(DateTime from, DateTime to) =>
    from == to ? formatDate(from) : '${formatDate(from)} – ${formatDate(to)}';

class _ReserveSheet extends StatefulWidget {
  const _ReserveSheet({
    required this.item,
    this.existing,
    this.borrower,
    this.range,
  });
  final Item item;
  final Reservation? existing;
  final String? borrower;
  final DateTimeRange? range;

  @override
  State<_ReserveSheet> createState() => _ReserveSheetState();
}

class _ReserveSheetState extends State<_ReserveSheet> {
  late final TextEditingController _borrower = TextEditingController(
    text: widget.existing?.borrower ?? widget.borrower ?? '',
  );
  late final TextEditingController _note = TextEditingController(
    text: widget.existing?.note ?? '',
  );
  late int _qty = widget.existing?.quantity ?? 1;
  DateTime? _from;
  DateTime? _to;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    final today = dateOnly(DateTime.now());
    if (r != null) {
      _from = r.from.isBefore(today) ? today : r.from;
      _to = r.to;
    } else if (widget.range != null) {
      final s = dateOnly(widget.range!.start);
      _from = s.isBefore(today) ? today : s;
      _to = dateOnly(widget.range!.end);
      if (_to!.isBefore(_from!)) _to = _from;
    }
  }

  @override
  void dispose() {
    _borrower.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(today.year + 3),
      initialDateRange: _from == null
          ? null
          : DateTimeRange(start: _from!, end: _to!),
      helpText: 'Zeitraum der Reservation',
      saveText: 'Übernehmen',
    );
    if (picked != null) {
      setState(() {
        _from = dateOnly(picked.start);
        _to = dateOnly(picked.end);
      });
    }
  }

  Future<void> _save(Store store) async {
    setState(() => _saving = true);
    try {
      if (widget.existing == null) {
        await store.reserve(
          item: widget.item,
          quantity: _qty,
          borrower: _borrower.text,
          from: _from!,
          to: _to!,
          note: _note.text,
        );
      } else {
        await store.updateReservation(
          widget.existing!,
          quantity: _qty,
          borrower: _borrower.text,
          from: _from!,
          to: _to!,
          note: _note.text,
        );
      }
      if (mounted) {
        Navigator.pop(context);
        showMessage(
          context,
          '$_qty ${widget.item.unit} «${widget.item.name}» reserviert '
          '(${formatRange(_from!, _to!)}).',
        );
      }
    } on BookingConflict catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = widget.item;
    final hasRange = _from != null && _to != null;
    final free = hasRange
        ? store.availableFor(
            item,
            _from!,
            _to!,
            excludeReservationId: widget.existing?.id,
          )
        : item.quantity;
    final conflicts = hasRange
        ? store.conflictsFor(
            item,
            _from!,
            _to!,
            excludeReservationId: widget.existing?.id,
          )
        : const <Booking>[];
    final suggestions = store.borrowers.take(6).toList();
    final valid =
        hasRange &&
        _borrower.text.trim().isNotEmpty &&
        _qty >= 1 &&
        _qty <= free &&
        !_saving;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null
                    ? '«${item.name}» reservieren'
                    : 'Reservation bearbeiten',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Bestand: ${item.quantity} ${item.unit}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _borrower,
                autofocus: widget.existing == null && widget.borrower == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Für wen / wofür?',
                  hintText: 'z.B. Sommerlager 2027, Gruppe Wölfe',
                  prefixIcon: Icon(Icons.groups_outlined),
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final s in suggestions)
                      ActionChip(
                        label: Text(s),
                        onPressed: () => setState(() => _borrower.text = s),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Material(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: const Icon(Icons.date_range_outlined),
                  title: Text(
                    hasRange ? formatRange(_from!, _to!) : 'Zeitraum wählen',
                    style: hasRange
                        ? theme.textTheme.titleMedium
                        : theme.textTheme.titleMedium?.copyWith(
                            color: scheme.primary,
                          ),
                  ),
                  subtitle: hasRange
                      ? Text('${_to!.difference(_from!).inDays + 1} Tage')
                      : const Text('Von – bis (ganze Tage)'),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: _pickRange,
                ),
              ),
              if (hasRange) ...[
                const SizedBox(height: 12),
                _Availability(free: free, item: item, conflicts: conflicts),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text('Menge', style: theme.textTheme.titleSmall),
                  ),
                  QuantityStepper(
                    value: _qty,
                    min: 1,
                    max: free < 1 ? 1 : free,
                    onChanged: (v) => setState(() => _qty = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notiz (optional)',
                  prefixIcon: Icon(Icons.notes_outlined),
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: valid ? () => _save(store) : null,
                  icon: const Icon(Icons.event_available_outlined),
                  label: Text(
                    widget.existing == null
                        ? 'Reservieren'
                        : 'Änderungen speichern',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Zeigt, wie viel im Zeitraum frei ist und was es belegt.
class _Availability extends StatelessWidget {
  const _Availability({
    required this.free,
    required this.item,
    required this.conflicts,
  });
  final int free;
  final Item item;
  final List<Booking> conflicts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ok = free > 0;
    final color = ok
        ? (free == item.quantity
              ? conditionColor(context, ItemCondition.good)
              : warningColor(context))
        : scheme.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ok ? Icons.check_circle_outline : Icons.block,
                color: color,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  ok
                      ? '$free von ${item.quantity} ${item.unit} frei'
                      : 'In diesem Zeitraum ist alles belegt',
                  style: theme.textTheme.titleSmall?.copyWith(color: color),
                ),
              ),
            ],
          ),
          for (final b in conflicts)
            Padding(
              padding: const EdgeInsets.only(left: 28, top: 4),
              child: Text(
                '${b.quantity} ${item.unit} · ${b.label} · '
                '${b.end == null ? 'ab ${formatDate(b.start)}, bis zur Rückgabe' : formatRange(b.start, b.end!)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Reservation ausgeben (abholen): wird zur Ausleihe.
Future<void> pickUpFlow(BuildContext context, Reservation r) async {
  final store = context.read<Store>();
  final item = store.itemById(r.itemId);
  if (item == null) return;
  final early = !r.hasStarted();
  if (early) {
    final ok = await confirm(
      context,
      title: 'Schon jetzt ausgeben?',
      message:
          'Die Reservation beginnt erst am ${formatDate(r.from)}. '
          'Das Material wird ab heute bis ${formatDate(r.to)} ausgeliehen.',
      action: 'Ausgeben',
      destructive: false,
    );
    if (!ok || !context.mounted) return;
  }
  try {
    await store.pickUp(r);
    if (context.mounted) {
      showMessage(
        context,
        '${r.quantity} ${item.unit} «${item.name}» an ${r.borrower} ausgegeben.',
      );
    }
  } on BookingConflict catch (e) {
    if (context.mounted) showMessage(context, e.message);
  }
}

Future<void> cancelReservationFlow(BuildContext context, Reservation r) async {
  final store = context.read<Store>();
  final item = store.itemById(r.itemId);
  final ok = await confirm(
    context,
    title: 'Reservation stornieren?',
    message:
        '${r.quantity} ${item?.unit ?? ''} «${item?.name ?? ''}» für '
        '${r.borrower} (${formatRange(r.from, r.to)}) wird freigegeben.',
    action: 'Stornieren',
  );
  if (ok) await store.cancelReservation(r);
}

/// Eine Reservation als Listenzeile mit Aktionen (Ausgeben, Bearbeiten,
/// Stornieren). [showItem]: Materialname statt Empfänger als Titel.
class ReservationRow extends StatelessWidget {
  const ReservationRow({
    super.key,
    required this.item,
    required this.reservation,
    this.showItem = false,
    this.onTap,
  });
  final Item item;
  final Reservation reservation;
  final bool showItem;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final r = reservation;
    final due = r.hasStarted();
    final details = [
      if (!showItem) formatRange(r.from, r.to),
      if (showItem) '${r.quantity} ${item.unit}',
      if (r.note.isNotEmpty) r.note,
    ].join(' · ');
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: due
            ? scheme.tertiaryContainer
            : scheme.secondaryContainer,
        child: Text(
          '${r.quantity}',
          style: TextStyle(
            color: due
                ? scheme.onTertiaryContainer
                : scheme.onSecondaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      title: Text(showItem ? item.name : r.borrower),
      subtitle: Text(
        due ? '$details\nAbholung fällig' : details,
        style: due
            ? TextStyle(color: scheme.tertiary, fontWeight: FontWeight.w600)
            : null,
      ),
      isThreeLine: due,
      trailing: PopupMenuButton<String>(
        tooltip: 'Aktionen',
        onSelected: (v) {
          switch (v) {
            case 'pickup':
              pickUpFlow(context, r);
            case 'edit':
              showReserveSheet(context, item, existing: r);
            case 'cancel':
              cancelReservationFlow(context, r);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'pickup',
            child: ListTile(
              leading: Icon(Icons.outbox_outlined),
              title: Text('Ausgeben'),
            ),
          ),
          PopupMenuItem(
            value: 'edit',
            child: ListTile(
              leading: Icon(Icons.edit_outlined),
              title: Text('Bearbeiten'),
            ),
          ),
          PopupMenuItem(
            value: 'cancel',
            child: ListTile(
              leading: Icon(Icons.event_busy_outlined),
              title: Text('Stornieren'),
            ),
          ),
        ],
      ),
    );
  }
}
