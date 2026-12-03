import 'dart:async';
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/item.dart';
import '../models/loan.dart';
import '../models/reservation.dart';
import 'storage/storage.dart';

const _uuid = Uuid();

const defaultCategories = <String>[
  'Zelte & Blachen',
  'Kochen & Küche',
  'Spiel & Sport',
  'Werkzeug',
  'Basteln',
  'Licht & Strom',
  'Erste Hilfe',
  'Sonstiges',
];

enum ImportMode {
  /// Alles Bestehende wird durch das Backup ersetzt.
  replace,

  /// Backup wird mit dem Bestand zusammengeführt (neuere Einträge gewinnen).
  merge,
}

class ImportResult {
  const ImportResult({
    required this.items,
    required this.loans,
    this.reservations = 0,
    this.overbooked = const [],
  });
  final int items;
  final int loans;
  final int reservations;

  /// Materialien, die nach dem Import in einem Zeitraum mehrfach belegt sind
  /// (z.B. weil auf zwei Geräten gleichzeitig reserviert wurde).
  final List<Item> overbooked;
}

/// Wird geworfen, wenn eine Reservation/Ausleihe mehr Material bräuchte, als
/// im gewünschten Zeitraum frei ist.
class BookingConflict implements Exception {
  const BookingConflict(this.available, this.message);
  final int available;
  final String message;
  @override
  String toString() => message;
}

/// Eine Belegung (Ausleihe oder Reservation) als Zeitraum in ganzen Tagen.
/// [end] == null bedeutet: offen, bis das Material zurück ist.
class Booking {
  const Booking({
    required this.start,
    required this.end,
    required this.quantity,
    required this.label,
    this.loan,
    this.reservation,
  });
  final DateTime start;
  final DateTime? end;
  final int quantity;
  final String label;
  final Loan? loan;
  final Reservation? reservation;

  bool covers(DateTime day) =>
      !day.isBefore(start) && (end == null || !day.isAfter(end!));

  bool overlaps(DateTime from, DateTime? to) =>
      (to == null || !start.isAfter(to)) &&
      (end == null || !end!.isBefore(from));
}

const _dataKey = 'data.json';
String _photoKey(String name) => 'photos/$name';

/// Zentrale Datenhaltung der App. Alles wird lokal gespeichert: auf dem Handy
/// als JSON-Datei plus Foto-Ordner, im Browser in dessen Datenbank.
class Store extends ChangeNotifier {
  Store(this.storage);

  final BlobStorage storage;

  final List<Item> _items = [];
  final List<Loan> _loans = [];
  final List<Reservation> _reservations = [];
  final List<String> _categories = [];

  /// Zwischenspeicher für geladene Fotos (Dateiname → Bytes).
  final Map<String, Future<Uint8List?>> _photoCache = {};

  /// Speichervorgänge laufen nacheinander, nie gleichzeitig.
  Future<void> _saveQueue = Future.value();

  List<Item> get items => List.unmodifiable(_items);
  List<Loan> get loans => List.unmodifiable(_loans);
  List<Reservation> get reservations => List.unmodifiable(_reservations);
  List<String> get categories => List.unmodifiable(_categories);

  // ---------------------------------------------------------------------------
  // Laden & Speichern
  // ---------------------------------------------------------------------------

  Future<void> load() async {
    _items.clear();
    _loans.clear();
    _reservations.clear();
    _categories.clear();
    _photoCache.clear();
    _photoLoaded.clear();
    final bytes = await storage.read(_dataKey);
    if (bytes != null) {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      _applyJson(json);
    } else {
      _categories.addAll(defaultCategories);
    }
    notifyListeners();
  }

  void _applyJson(Map<String, dynamic> json) {
    _items.addAll(
      (json['items'] as List? ?? []).map(
        (e) => Item.fromJson(Map<String, dynamic>.from(e as Map)),
      ),
    );
    _loans.addAll(
      (json['loans'] as List? ?? []).map(
        (e) => Loan.fromJson(Map<String, dynamic>.from(e as Map)),
      ),
    );
    _reservations.addAll(
      (json['reservations'] as List? ?? []).map(
        (e) => Reservation.fromJson(Map<String, dynamic>.from(e as Map)),
      ),
    );
    _categories.addAll((json['categories'] as List? ?? []).cast<String>());
  }

  Map<String, dynamic> _toJson() => {
    'version': 1,
    'exportedAt': DateTime.now().toIso8601String(),
    'categories': _categories,
    'items': _items.map((e) => e.toJson()).toList(),
    'loans': _loans.map((e) => e.toJson()).toList(),
    'reservations': _reservations.map((e) => e.toJson()).toList(),
  };

  Future<void> _save() {
    notifyListeners();
    final bytes = utf8.encode(
      const JsonEncoder.withIndent(' ').convert(_toJson()),
    );
    return _saveQueue = _saveQueue
        .catchError((_) {})
        .then((_) => storage.write(_dataKey, bytes));
  }

  // ---------------------------------------------------------------------------
  // Material
  // ---------------------------------------------------------------------------

  String newId() => _uuid.v4();

  Item? itemById(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  Item? itemByNfcUid(String uid) {
    final needle = uid.toUpperCase();
    for (final i in _items) {
      if (i.nfcUid?.toUpperCase() == needle) return i;
    }
    return null;
  }

  final Map<String, Uint8List> _photoLoaded = {};

  /// Lädt die Bytes eines Fotos (mit Zwischenspeicher).
  Future<Uint8List?> photoBytes(String name) => _photoCache.putIfAbsent(
    name,
    () => storage.read(_photoKey(name)).then((b) {
      if (b != null) _photoLoaded[name] = b;
      return b;
    }),
  );

  /// Bereits geladenes Foto ohne Warten (oder null).
  Uint8List? cachedPhoto(String name) => _photoLoaded[name];

  Future<void> saveItem(Item item) async {
    item.updatedAt = DateTime.now();
    if (item.category.isNotEmpty && !_categories.contains(item.category)) {
      _categories.add(item.category);
    }
    final idx = _items.indexWhere((e) => e.id == item.id);
    if (idx >= 0) {
      _items[idx] = item;
    } else {
      _items.add(item);
    }
    await _save();
  }

  Future<void> deleteItem(Item item) async {
    _items.removeWhere((e) => e.id == item.id);
    _loans.removeWhere((l) => l.itemId == item.id);
    _reservations.removeWhere((r) => r.itemId == item.id);
    await _deletePhoto(item.photo);
    await _save();
  }

  Future<void> changeQuantity(Item item, int delta) async {
    item.quantity = (item.quantity + delta).clamp(0, 999999);
    await saveItem(item);
  }

  /// Speichert ein Foto und gibt den neuen Dateinamen zurück.
  Future<String> importPhoto(
    Uint8List bytes, {
    String extension = '.jpg',
  }) async {
    var ext = extension.toLowerCase();
    if (!ext.startsWith('.')) ext = '.$ext';
    if (ext.length < 2 || ext.length > 5) ext = '.jpg';
    final name = '${_uuid.v4()}$ext';
    await _writePhoto(name, bytes);
    return name;
  }

  Future<void> _writePhoto(String name, Uint8List bytes) async {
    await storage.write(_photoKey(name), bytes);
    _photoCache[name] = Future.value(bytes);
    _photoLoaded[name] = bytes;
  }

  Future<void> _deletePhoto(String? name) async {
    if (name == null) return;
    final stillUsed = _items.any((i) => i.photo == name);
    if (stillUsed) return;
    _photoCache.remove(name);
    _photoLoaded.remove(name);
    await storage.delete(_photoKey(name));
  }

  /// Entfernt ein nicht mehr benötigtes Foto (z.B. nach Ersetzen im Formular).
  Future<void> discardPhoto(String? name) => _deletePhoto(name);

  /// Verknüpft einen NFC-Sticker mit einem Material. Ein Sticker kann nur zu
  /// einem Material gehören; eine alte Verknüpfung wird gelöst.
  Future<void> linkNfc(Item item, String uid) async {
    for (final other in _items) {
      if (other.id != item.id &&
          other.nfcUid?.toUpperCase() == uid.toUpperCase()) {
        other.nfcUid = null;
        other.updatedAt = DateTime.now();
      }
    }
    item.nfcUid = uid.toUpperCase();
    await saveItem(item);
  }

  Future<void> unlinkNfc(Item item) async {
    item.nfcUid = null;
    await saveItem(item);
  }

  // ---------------------------------------------------------------------------
  // Kategorien & Lagerorte
  // ---------------------------------------------------------------------------

  Future<void> addCategory(String name) async {
    name = name.trim();
    if (name.isEmpty || _categories.contains(name)) return;
    _categories.add(name);
    await _save();
  }

  Future<void> renameCategory(String oldName, String newName) async {
    newName = newName.trim();
    if (newName.isEmpty || oldName == newName) return;
    final idx = _categories.indexOf(oldName);
    if (_categories.contains(newName)) {
      _categories.removeAt(idx);
    } else if (idx >= 0) {
      _categories[idx] = newName;
    }
    for (final i in _items.where((i) => i.category == oldName)) {
      i.category = newName;
      i.updatedAt = DateTime.now();
    }
    await _save();
  }

  Future<void> deleteCategory(String name) async {
    _categories.remove(name);
    for (final i in _items.where((i) => i.category == name)) {
      i.category = '';
      i.updatedAt = DateTime.now();
    }
    await _save();
  }

  /// Verschiebt eine Kategorie; [newIndex] bezieht sich auf die Liste ohne
  /// das verschobene Element.
  Future<void> reorderCategory(int oldIndex, int newIndex) async {
    final c = _categories.removeAt(oldIndex);
    _categories.insert(newIndex, c);
    await _save();
  }

  int countInCategory(String name) =>
      _items.where((i) => i.category == name).length;

  /// Alle verwendeten Lagerorte, alphabetisch.
  List<String> get locations {
    final set = <String>{
      for (final i in _items)
        if (i.location.trim().isNotEmpty) i.location.trim(),
    };
    final list = set.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  int countAtLocation(String location) =>
      _items.where((i) => i.location.trim() == location).length;

  Future<void> renameLocation(String oldName, String newName) async {
    newName = newName.trim();
    if (newName.isEmpty || newName == oldName) return;
    for (final i in _items.where((i) => i.location.trim() == oldName)) {
      i.location = newName;
      i.updatedAt = DateTime.now();
    }
    await _save();
  }

  // ---------------------------------------------------------------------------
  // Ausleihe
  // ---------------------------------------------------------------------------

  List<Loan> openLoansFor(Item item) =>
      _loans.where((l) => l.itemId == item.id && l.isOpen).toList()
        ..sort((a, b) => a.since.compareTo(b.since));

  int loanedQuantity(Item item) =>
      openLoansFor(item).fold(0, (sum, l) => sum + l.quantity);

  /// Heute frei verfügbar (abzüglich Ausleihen und heute laufender Reservationen).
  int availableQuantity(Item item) {
    final today = dateOnly(DateTime.now());
    return availableFor(item, today, today);
  }

  List<Loan> get openLoans => _loans.where((l) => l.isOpen).toList();

  List<Loan> get returnedLoans =>
      _loans.where((l) => !l.isOpen).toList()
        ..sort((a, b) => b.returnedAt!.compareTo(a.returnedAt!));

  /// Alle bisher verwendeten Empfänger (für Vorschläge), zuletzt genutzte zuerst.
  List<String> get borrowers {
    final entries = <(DateTime, String)>[
      for (final l in _loans) (l.since, l.borrower),
      for (final r in _reservations) (r.createdAt, r.borrower),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    final seen = <String>{};
    return [
      for (final e in entries)
        if (e.$2.trim().isNotEmpty && seen.add(e.$2.trim())) e.$2.trim(),
    ];
  }

  Future<Loan> lend({
    required Item item,
    required int quantity,
    required String borrower,
    DateTime? due,
    String note = '',
  }) async {
    final today = dateOnly(DateTime.now());
    final end = due == null || dateOnly(due).isBefore(today)
        ? null
        : dateOnly(due);
    _checkFree(item, today, end, quantity);
    final loan = Loan(
      id: newId(),
      itemId: item.id,
      quantity: quantity,
      borrower: borrower.trim(),
      due: due,
      note: note.trim(),
    );
    _loans.add(loan);
    await _save();
    return loan;
  }

  /// Gibt eine Ausleihe (ganz oder teilweise) zurück.
  Future<void> returnLoan(Loan loan, {int? quantity}) async {
    final qty = quantity ?? loan.quantity;
    final now = DateTime.now();
    if (qty >= loan.quantity) {
      loan.returnedAt = now;
    } else if (qty > 0) {
      loan.quantity -= qty;
      _loans.add(
        Loan(
          id: newId(),
          itemId: loan.itemId,
          quantity: qty,
          borrower: loan.borrower,
          since: loan.since,
          due: loan.due,
          returnedAt: now,
          note: loan.note,
        ),
      );
    }
    await _save();
  }

  Future<void> returnAllFor(String borrower) async {
    final now = DateTime.now();
    for (final l in _loans.where((l) => l.isOpen && l.borrower == borrower)) {
      l.returnedAt = now;
    }
    await _save();
  }

  Future<void> deleteLoan(Loan loan) async {
    _loans.removeWhere((l) => l.id == loan.id);
    await _save();
  }

  Future<void> clearReturnedLoans() async {
    _loans.removeWhere((l) => !l.isOpen);
    await _save();
  }

  // ---------------------------------------------------------------------------
  // Belegung & Reservationen
  // ---------------------------------------------------------------------------

  /// Alle Belegungen eines Materials: offene Ausleihen und aktive Reservationen.
  ///
  /// Eine offene Ausleihe ohne Rückgabedatum oder mit überschrittenem
  /// Rückgabedatum gilt als belegt, bis sie zurückgegeben ist.
  List<Booking> bookingsFor(Item item, {String? excludeReservationId}) {
    final today = dateOnly(DateTime.now());
    return [
      for (final l in _loans)
        if (l.itemId == item.id && l.isOpen)
          Booking(
            start: dateOnly(l.since).isAfter(today) ? today : dateOnly(l.since),
            end: l.due == null || dateOnly(l.due!).isBefore(today)
                ? null
                : dateOnly(l.due!),
            quantity: l.quantity,
            label: 'Ausgeliehen: ${l.borrower}',
            loan: l,
          ),
      for (final r in _reservations)
        if (r.itemId == item.id &&
            r.isActive &&
            !r.isPast() &&
            r.id != excludeReservationId)
          Booking(
            start: r.from,
            end: r.to,
            quantity: r.quantity,
            label: 'Reserviert: ${r.borrower}',
            reservation: r,
          ),
    ];
  }

  /// Höchste gleichzeitige Belegung an einem Tag im Zeitraum [from]–[to]
  /// ([to] == null: ab [from] ohne Ende).
  int bookedMax(
    Item item,
    DateTime from,
    DateTime? to, {
    String? excludeReservationId,
  }) {
    from = dateOnly(from);
    if (to != null) to = dateOnly(to);
    final relevant = bookingsFor(
      item,
      excludeReservationId: excludeReservationId,
    ).where((b) => b.overlaps(from, to)).toList();
    // Die Belegung ändert sich nur an Anfangstagen von Belegungen.
    final days = <DateTime>{
      from,
      for (final b in relevant)
        if (b.start.isAfter(from)) b.start,
    };
    var max = 0;
    for (final d in days) {
      final sum = relevant
          .where((b) => b.covers(d))
          .fold<int>(0, (s, b) => s + b.quantity);
      if (sum > max) max = sum;
    }
    return max;
  }

  /// Wie viel im ganzen Zeitraum frei ist.
  int availableFor(
    Item item,
    DateTime from,
    DateTime? to, {
    String? excludeReservationId,
  }) {
    final free =
        item.quantity -
        bookedMax(item, from, to, excludeReservationId: excludeReservationId);
    return free < 0 ? 0 : free;
  }

  /// Belegungen, die den Zeitraum überschneiden (für Hinweise in der App).
  List<Booking> conflictsFor(
    Item item,
    DateTime from,
    DateTime? to, {
    String? excludeReservationId,
  }) =>
      bookingsFor(item, excludeReservationId: excludeReservationId)
          .where(
            (b) => b.overlaps(dateOnly(from), to == null ? null : dateOnly(to)),
          )
          .toList()
        ..sort((a, b) => a.start.compareTo(b.start));

  /// Ist das Material irgendwann ab heute mehrfach belegt?
  bool isOverbooked(Item item) =>
      bookedMax(item, DateTime.now(), null) > item.quantity;

  void _checkFree(
    Item item,
    DateTime from,
    DateTime? to,
    int quantity, {
    String? excludeReservationId,
  }) {
    final free = availableFor(
      item,
      from,
      to,
      excludeReservationId: excludeReservationId,
    );
    if (quantity > free) {
      throw BookingConflict(
        free,
        free == 0
            ? '«${item.name}» ist in diesem Zeitraum bereits vollständig belegt.'
            : 'In diesem Zeitraum sind nur noch $free ${item.unit} von «${item.name}» frei.',
      );
    }
  }

  List<Reservation> activeReservationsFor(Item item) =>
      _reservations
          .where((r) => r.itemId == item.id && r.isActive && !r.isPast())
          .toList()
        ..sort((a, b) => a.from.compareTo(b.from));

  /// Aktive Reservationen (nicht abgelaufen), nach Beginn sortiert.
  List<Reservation> get activeReservations =>
      _reservations.where((r) => r.isActive && !r.isPast()).toList()
        ..sort((a, b) => a.from.compareTo(b.from));

  /// Abgelaufene Reservationen, die nie abgeholt wurden.
  List<Reservation> get expiredReservations =>
      _reservations.where((r) => r.isActive && r.isPast()).toList()
        ..sort((a, b) => b.to.compareTo(a.to));

  int reservedQuantity(Item item) =>
      activeReservationsFor(item).fold(0, (s, r) => s + r.quantity);

  Future<Reservation> reserve({
    required Item item,
    required int quantity,
    required String borrower,
    required DateTime from,
    required DateTime to,
    String note = '',
  }) async {
    if (quantity < 1) throw ArgumentError('Menge muss mindestens 1 sein');
    if (dateOnly(to).isBefore(dateOnly(from))) {
      throw ArgumentError('Ende liegt vor dem Beginn');
    }
    _checkFree(item, from, to, quantity);
    final r = Reservation(
      id: newId(),
      itemId: item.id,
      quantity: quantity,
      borrower: borrower.trim(),
      from: from,
      to: to,
      note: note.trim(),
    );
    _reservations.add(r);
    await _save();
    return r;
  }

  Future<void> updateReservation(
    Reservation r, {
    required int quantity,
    required String borrower,
    required DateTime from,
    required DateTime to,
    String note = '',
  }) async {
    final item = itemById(r.itemId);
    if (item == null) return;
    _checkFree(item, from, to, quantity, excludeReservationId: r.id);
    r
      ..quantity = quantity
      ..borrower = borrower.trim()
      ..from = dateOnly(from)
      ..to = dateOnly(to)
      ..note = note.trim()
      ..updatedAt = DateTime.now();
    await _save();
  }

  Future<void> cancelReservation(Reservation r) async {
    r
      ..status = ReservationStatus.cancelled
      ..updatedAt = DateTime.now();
    await _save();
  }

  /// Material wird abgeholt: aus der Reservation wird eine Ausleihe bis zum
  /// Ende des reservierten Zeitraums.
  Future<Loan> pickUp(Reservation r) async {
    final item = itemById(r.itemId);
    if (item == null) throw StateError('Material nicht gefunden');
    final today = dateOnly(DateTime.now());
    _checkFree(
      item,
      today,
      r.to.isBefore(today) ? null : r.to,
      r.quantity,
      excludeReservationId: r.id,
    );
    final loan = Loan(
      id: newId(),
      itemId: r.itemId,
      quantity: r.quantity,
      borrower: r.borrower,
      due: r.to,
      note: r.note,
    );
    _loans.add(loan);
    r
      ..status = ReservationStatus.pickedUp
      ..updatedAt = DateTime.now();
    await _save();
    return loan;
  }

  /// Gibt alle (fälligen) Reservationen einer Gruppe auf einmal aus.
  /// Liefert die Namen der Materialien, die nicht ausgegeben werden konnten.
  Future<List<String>> pickUpAll(List<Reservation> list) async {
    final failed = <String>[];
    for (final r in list) {
      try {
        await pickUp(r);
      } on BookingConflict {
        failed.add(itemById(r.itemId)?.name ?? '?');
      }
    }
    return failed;
  }

  Future<void> clearExpiredReservations() async {
    _reservations.removeWhere((r) => !r.isActive || r.isPast());
    await _save();
  }

  // ---------------------------------------------------------------------------
  // Backup (ZIP mit data.json und Fotos)
  // ---------------------------------------------------------------------------

  Future<Uint8List> exportBackup() async {
    final archive = Archive();
    final data = utf8.encode(
      const JsonEncoder.withIndent(' ').convert(_toJson()),
    );
    archive.addFile(ArchiveFile.bytes('data.json', data));
    for (final name in _items.map((i) => i.photo).whereType<String>().toSet()) {
      final bytes = await photoBytes(name);
      if (bytes != null) {
        archive.addFile(ArchiveFile.bytes(_photoKey(name), bytes));
      }
    }
    return ZipEncoder().encodeBytes(archive);
  }

  Future<ImportResult> importBackup(Uint8List zipBytes, ImportMode mode) async {
    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes);
    } catch (_) {
      throw const FormatException('Die Datei ist kein gültiges Backup (ZIP).');
    }
    final dataFile = archive.findFile('data.json');
    if (dataFile == null) {
      throw const FormatException('Im Backup fehlt die Datei data.json.');
    }
    final json =
        jsonDecode(utf8.decode(dataFile.content)) as Map<String, dynamic>;
    final incoming = Store(MemoryStorage()).._applyJson(json);

    Future<void> copyPhoto(String? name) async {
      if (name == null) return;
      final f = archive.findFile(_photoKey(name));
      if (f == null) return;
      await _writePhoto(name, f.content);
    }

    var itemCount = 0;
    var loanCount = 0;
    var reservationCount = 0;

    if (mode == ImportMode.replace) {
      final oldPhotos = _items.map((i) => i.photo).whereType<String>().toSet();
      _items
        ..clear()
        ..addAll(incoming._items);
      _loans
        ..clear()
        ..addAll(incoming._loans);
      _reservations
        ..clear()
        ..addAll(incoming._reservations);
      _categories
        ..clear()
        ..addAll(incoming._categories);
      for (final i in _items) {
        await copyPhoto(i.photo);
      }
      final newPhotos = _items.map((i) => i.photo).whereType<String>().toSet();
      for (final name in oldPhotos.difference(newPhotos)) {
        _photoCache.remove(name);
        _photoLoaded.remove(name);
        await storage.delete(_photoKey(name));
      }
      itemCount = _items.length;
      loanCount = _loans.length;
      reservationCount = _reservations.length;
    } else {
      for (final inc in incoming._items) {
        final idx = _items.indexWhere((e) => e.id == inc.id);
        if (idx < 0) {
          _items.add(inc);
          await copyPhoto(inc.photo);
          itemCount++;
        } else if (inc.updatedAt.isAfter(_items[idx].updatedAt)) {
          final oldPhoto = _items[idx].photo;
          _items[idx] = inc;
          await copyPhoto(inc.photo);
          if (oldPhoto != inc.photo) await _deletePhoto(oldPhoto);
          itemCount++;
        }
      }
      for (final inc in incoming._loans) {
        if (itemById(inc.itemId) == null) continue;
        final idx = _loans.indexWhere((e) => e.id == inc.id);
        if (idx < 0) {
          _loans.add(inc);
          loanCount++;
        } else if (_loans[idx].isOpen && !inc.isOpen) {
          // Eine Rückgabe ist endgültig und gewinnt.
          _loans[idx] = inc;
          loanCount++;
        } else if (_loans[idx].isOpen &&
            inc.isOpen &&
            inc.quantity != _loans[idx].quantity) {
          _loans[idx] = inc;
          loanCount++;
        }
      }
      for (final inc in incoming._reservations) {
        if (itemById(inc.itemId) == null) continue;
        final idx = _reservations.indexWhere((e) => e.id == inc.id);
        if (idx < 0) {
          _reservations.add(inc);
          reservationCount++;
          continue;
        }
        final local = _reservations[idx];
        // Abgeholt/storniert ist endgültig und gewinnt; sonst der neuere Stand.
        final takeIncoming =
            (local.isActive && !inc.isActive) ||
            (local.isActive == inc.isActive &&
                inc.updatedAt.isAfter(local.updatedAt));
        if (takeIncoming) {
          _reservations[idx] = inc;
          reservationCount++;
        }
      }
      for (final c in incoming._categories) {
        if (!_categories.contains(c)) _categories.add(c);
      }
    }
    await _save();
    return ImportResult(
      items: itemCount,
      loans: loanCount,
      reservations: reservationCount,
      overbooked: _items.where(isOverbooked).toList(),
    );
  }
}
