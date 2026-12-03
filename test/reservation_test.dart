import 'package:flutter_test/flutter_test.dart';
import 'package:jubla_material/data/storage/storage.dart';
import 'package:jubla_material/data/store.dart';
import 'package:jubla_material/models/item.dart';
import 'package:jubla_material/models/reservation.dart';

void main() {
  late Store store;
  late Item zelt;
  final today = dateOnly(DateTime.now());
  DateTime d(int days) => today.add(Duration(days: days));

  setUp(() async {
    store = Store(MemoryStorage());
    await store.load();
    zelt = Item(id: 'zelt', name: 'Spatz-Zelt', quantity: 10);
    await store.saveItem(zelt);
  });

  test('Reservieren blockiert den Zeitraum', () async {
    await store.reserve(
      item: zelt,
      quantity: 6,
      borrower: 'Sommerlager',
      from: d(10),
      to: d(20),
    );
    expect(store.availableFor(zelt, d(10), d(20)), 4);
    expect(store.availableFor(zelt, d(15), d(15)), 4);
    // Vorher und nachher ist alles frei.
    expect(store.availableFor(zelt, d(0), d(9)), 10);
    expect(store.availableFor(zelt, d(21), d(30)), 10);
    // Teilweise überlappend zählt auch.
    expect(store.availableFor(zelt, d(5), d(12)), 4);
  });

  test('Doppelte Belegung wird verhindert', () async {
    await store.reserve(
      item: zelt,
      quantity: 6,
      borrower: 'Sommerlager',
      from: d(10),
      to: d(20),
    );
    expect(
      () => store.reserve(
        item: zelt,
        quantity: 5,
        borrower: 'Pfila',
        from: d(18),
        to: d(22),
      ),
      throwsA(isA<BookingConflict>().having((e) => e.available, 'frei', 4)),
    );
    // 4 gehen noch.
    await store.reserve(
      item: zelt,
      quantity: 4,
      borrower: 'Pfila',
      from: d(18),
      to: d(22),
    );
    expect(store.availableFor(zelt, d(18), d(20)), 0);
    expect(store.availableFor(zelt, d(21), d(22)), 6);
    expect(store.isOverbooked(zelt), isFalse);
  });

  test(
    'Nicht überlappende Reservationen dürfen dieselben Zelte nutzen',
    () async {
      await store.reserve(
        item: zelt,
        quantity: 10,
        borrower: 'A',
        from: d(1),
        to: d(5),
      );
      await store.reserve(
        item: zelt,
        quantity: 10,
        borrower: 'B',
        from: d(6),
        to: d(9),
      );
      expect(store.availableFor(zelt, d(1), d(9)), 0);
      expect(store.availableFor(zelt, d(10), d(12)), 10);
    },
  );

  test('Höchste Tagesbelegung zählt, nicht die Summe', () async {
    await store.reserve(
      item: zelt,
      quantity: 5,
      borrower: 'A',
      from: d(1),
      to: d(3),
    );
    await store.reserve(
      item: zelt,
      quantity: 5,
      borrower: 'B',
      from: d(4),
      to: d(6),
    );
    // Über den ganzen Zeitraum sind an keinem Tag mehr als 5 belegt.
    expect(store.availableFor(zelt, d(1), d(6)), 5);
    await store.reserve(
      item: zelt,
      quantity: 5,
      borrower: 'C',
      from: d(2),
      to: d(5),
    );
    expect(store.availableFor(zelt, d(1), d(6)), 0);
  });

  test(
    'Ausleihe ohne Rückgabedatum blockiert alle späteren Reservationen',
    () async {
      await store.lend(item: zelt, quantity: 3, borrower: 'Gruppe Wölfe');
      expect(store.availableFor(zelt, d(100), d(110)), 7);
      expect(
        () => store.reserve(
          item: zelt,
          quantity: 8,
          borrower: 'X',
          from: d(50),
          to: d(52),
        ),
        throwsA(isA<BookingConflict>()),
      );
    },
  );

  test('Ausleihe mit Rückgabedatum gibt Material danach wieder frei', () async {
    await store.lend(item: zelt, quantity: 3, borrower: 'Gruppe', due: d(5));
    expect(store.availableFor(zelt, d(0), d(5)), 7);
    expect(store.availableFor(zelt, d(6), d(9)), 10);
  });

  test('Ausleihen berücksichtigt bestehende Reservationen', () async {
    await store.reserve(
      item: zelt,
      quantity: 8,
      borrower: 'Sommerlager',
      from: d(10),
      to: d(20),
    );
    // Bis vor dem Lager dürfen alle 10 raus.
    await store.lend(item: zelt, quantity: 10, borrower: 'Gruppe', due: d(9));
    await store.returnLoan(store.openLoans.single);
    // Ohne Rückgabedatum nur 2, weil sonst das Lager zu wenig hätte.
    expect(
      () => store.lend(item: zelt, quantity: 3, borrower: 'Gruppe'),
      throwsA(isA<BookingConflict>().having((e) => e.available, 'frei', 2)),
    );
    await store.lend(item: zelt, quantity: 2, borrower: 'Gruppe');
  });

  test('Ausgeben macht aus der Reservation eine Ausleihe', () async {
    final r = await store.reserve(
      item: zelt,
      quantity: 6,
      borrower: 'Lager',
      from: d(0),
      to: d(7),
    );
    expect(store.availableQuantity(zelt), 4);
    final loan = await store.pickUp(r);
    expect(r.status, ReservationStatus.pickedUp);
    expect(loan.quantity, 6);
    expect(loan.due, d(7));
    expect(store.loanedQuantity(zelt), 6);
    // Nicht doppelt gezählt.
    expect(store.availableQuantity(zelt), 4);
    expect(store.availableFor(zelt, d(8), d(9)), 10);
  });

  test('Stornieren gibt den Zeitraum frei', () async {
    final r = await store.reserve(
      item: zelt,
      quantity: 10,
      borrower: 'Lager',
      from: d(3),
      to: d(4),
    );
    expect(store.availableFor(zelt, d(3), d(4)), 0);
    await store.cancelReservation(r);
    expect(store.availableFor(zelt, d(3), d(4)), 10);
  });

  test('Bearbeiten prüft ohne die eigene Reservation', () async {
    final r = await store.reserve(
      item: zelt,
      quantity: 6,
      borrower: 'Lager',
      from: d(3),
      to: d(4),
    );
    await store.updateReservation(
      r,
      quantity: 10,
      borrower: 'Lager',
      from: d(3),
      to: d(5),
    );
    expect(r.quantity, 10);
    await store.reserve(
      item: zelt,
      quantity: 1,
      borrower: 'B',
      from: d(6),
      to: d(6),
    );
    expect(
      () => store.updateReservation(
        r,
        quantity: 10,
        borrower: 'Lager',
        from: d(3),
        to: d(6),
      ),
      throwsA(isA<BookingConflict>()),
    );
  });

  test('Reservationen werden gespeichert und geladen', () async {
    final mem = MemoryStorage();
    final a = Store(mem);
    await a.load();
    final i = Item(id: 'x', name: 'Kocher', quantity: 2);
    await a.saveItem(i);
    await a.reserve(
      item: i,
      quantity: 2,
      borrower: 'Pfila',
      from: d(2),
      to: d(3),
      note: 'mit Gas',
    );
    final b = Store(mem);
    await b.load();
    final r = b.activeReservations.single;
    expect(r.borrower, 'Pfila');
    expect(r.from, d(2));
    expect(r.note, 'mit Gas');
    expect(b.availableFor(b.itemById('x')!, d(2), d(3)), 0);
  });

  test('Zusammenführen meldet Doppelbelegungen von zwei Geräten', () async {
    final phone2 = Store(MemoryStorage());
    await phone2.load();
    await phone2.importBackup(await store.exportBackup(), ImportMode.replace);

    // Beide reservieren offline gleichzeitig 6 von 10 Zelten.
    await store.reserve(
      item: zelt,
      quantity: 6,
      borrower: 'Sommerlager',
      from: d(10),
      to: d(20),
    );
    await phone2.reserve(
      item: phone2.itemById('zelt')!,
      quantity: 6,
      borrower: 'Herbstlager',
      from: d(15),
      to: d(25),
    );

    final res = await store.importBackup(
      await phone2.exportBackup(),
      ImportMode.merge,
    );
    expect(res.reservations, 1);
    expect(res.overbooked.map((i) => i.name), ['Spatz-Zelt']);
    expect(store.isOverbooked(zelt), isTrue);
  });

  test('Stornierung wird beim Zusammenführen übernommen', () async {
    final r = await store.reserve(
      item: zelt,
      quantity: 2,
      borrower: 'A',
      from: d(1),
      to: d(2),
    );
    final phone2 = Store(MemoryStorage());
    await phone2.load();
    await phone2.importBackup(await store.exportBackup(), ImportMode.replace);
    await store.cancelReservation(r);
    await phone2.importBackup(await store.exportBackup(), ImportMode.merge);
    expect(phone2.activeReservations, isEmpty);
  });
}
