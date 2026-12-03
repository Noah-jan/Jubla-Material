import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/store.dart';
import '../../models/item.dart';
import '../../models/loan.dart';
import '../../models/reservation.dart';
import '../theme.dart';
import '../widgets.dart';

/// Formular zum Ausleihen eines Materials.
Future<void> showLendSheet(
  BuildContext context,
  Item item, {
  String? borrower,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (_) => _LendSheet(item: item, borrower: borrower),
  );
}

class _LendSheet extends StatefulWidget {
  const _LendSheet({required this.item, this.borrower});
  final Item item;
  final String? borrower;

  @override
  State<_LendSheet> createState() => _LendSheetState();
}

class _LendSheetState extends State<_LendSheet> {
  late final TextEditingController _borrower = TextEditingController(
    text: widget.borrower ?? '',
  );
  final _note = TextEditingController();
  int _qty = 1;
  DateTime? _due;
  bool _saving = false;

  @override
  void dispose() {
    _borrower.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _due ?? now.add(const Duration(days: 7)),
      firstDate: dateOnly(now),
      lastDate: DateTime(now.year + 3),
      helpText: 'Rückgabe bis',
    );
    if (d != null) setState(() => _due = d);
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<Store>();
    final theme = Theme.of(context);
    final today = dateOnly(DateTime.now());
    final end = _due == null ? null : dateOnly(_due!);
    // Ohne Rückgabedatum ist das Material bis zur Rückgabe belegt: kommende
    // Reservationen begrenzen dann die Menge.
    final available = store.availableFor(widget.item, today, end);
    final freeToday = store.availableQuantity(widget.item);
    final upcoming = store
        .conflictsFor(widget.item, today, end)
        .where((b) => b.reservation != null && b.start.isAfter(today))
        .toList();
    if (_qty > available && available >= 1) _qty = available;
    final suggestions = store.borrowers.take(6).toList();
    final valid =
        _borrower.text.trim().isNotEmpty &&
        _qty >= 1 &&
        _qty <= available &&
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
                '«${widget.item.name}» ausleihen',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                freeToday < 1
                    ? 'Heute ist nichts frei'
                    : '$freeToday ${widget.item.unit} heute verfügbar',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _borrower,
                autofocus: widget.borrower == null,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'An wen / wofür?',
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
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text('Menge', style: theme.textTheme.titleSmall),
                  ),
                  QuantityStepper(
                    value: _qty,
                    min: 1,
                    max: available < 1 ? 1 : available,
                    onChanged: (v) => setState(() => _qty = v),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: const Text('Rückgabe bis'),
                subtitle: Text(_due == null ? 'Optional' : formatDate(_due!)),
                trailing: _due == null
                    ? null
                    : IconButton(
                        tooltip: 'Datum entfernen',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _due = null),
                      ),
                onTap: _pickDue,
              ),
              if (upcoming.isNotEmpty && freeToday > 0)
                _ReservationHint(
                  item: widget.item,
                  available: available,
                  noDue: _due == null,
                  upcoming: upcoming,
                ),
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
                  onPressed: valid
                      ? () async {
                          setState(() => _saving = true);
                          try {
                            await store.lend(
                              item: widget.item,
                              quantity: _qty,
                              borrower: _borrower.text,
                              due: _due,
                              note: _note.text,
                            );
                            if (context.mounted) Navigator.pop(context);
                          } on BookingConflict catch (e) {
                            if (context.mounted) {
                              setState(() => _saving = false);
                              showMessage(context, e.message);
                            }
                          }
                        }
                      : null,
                  icon: const Icon(Icons.outbox_outlined),
                  label: const Text('Ausleihe speichern'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hinweis, dass kommende Reservationen die Ausleihe begrenzen.
class _ReservationHint extends StatelessWidget {
  const _ReservationHint({
    required this.item,
    required this.available,
    required this.noDue,
    required this.upcoming,
  });
  final Item item;
  final int available;
  final bool noDue;
  final List<Booking> upcoming;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = available < 1
        ? theme.colorScheme.error
        : warningColor(context);
    final first = upcoming.first;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.event_busy_outlined, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${available < 1 ? 'Nichts frei' : 'Nur $available ${item.unit} frei'}: '
              '${first.quantity} ${item.unit} sind ab ${formatDate(first.start)} '
              'für ${first.reservation!.borrower} reserviert'
              '${upcoming.length > 1 ? ' (+${upcoming.length - 1} weitere)' : ''}.'
              '${noDue ? ' Wähle ein Rückgabedatum davor, um mehr auszuleihen.' : ''}',
              style: theme.textTheme.bodySmall?.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rückgabe einer Ausleihe; bei Mengen > 1 kann eine Teilmenge zurückgegeben
/// werden.
Future<void> returnLoanFlow(BuildContext context, Loan loan, Item? item) async {
  final store = context.read<Store>();
  var qty = loan.quantity;
  if (loan.quantity > 1) {
    final v = await askNumber(
      context,
      loan.quantity,
      min: 1,
      max: loan.quantity,
      title: 'Wie viele kommen zurück?',
    );
    if (v == null) return;
    qty = v;
  }
  await store.returnLoan(loan, quantity: qty);
  if (context.mounted) {
    showMessage(
      context,
      '$qty ${item?.unit ?? 'Stk.'} ${item?.name ?? ''} zurück an Lager.'
          .trim(),
    );
  }
}
