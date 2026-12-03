import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jubla_material/data/storage/storage.dart';
import 'package:jubla_material/data/storage/storage_io.dart';
import 'package:jubla_material/data/store.dart';
import 'package:jubla_material/models/item.dart';

void main() {
  late Directory dir;
  late Store store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jubla_test');
    store = Store(FileStorage(dir));
    await store.load();
  });

  tearDown(() => dir.delete(recursive: true));

  Future<Item> addItem(
    String name, {
    int qty = 5,
    int min = 0,
    String loc = 'Regal 1',
  }) async {
    final i = Item(
      id: store.newId(),
      name: name,
      quantity: qty,
      minQuantity: min,
      location: loc,
      category: 'Werkzeug',
    );
    await store.saveItem(i);
    return i;
  }

  test('neue Datenbank hat Standardkategorien', () {
    expect(store.categories, defaultCategories);
    expect(store.items, isEmpty);
  });

  test('speichern und neu laden', () async {
    final i = await addItem('Hammer', qty: 3);
    i.condition = ItemCondition.repair;
    i.notes = 'Stiel locker';
    await store.saveItem(i);

    final reloaded = Store(FileStorage(dir));
    await reloaded.load();
    final r = reloaded.itemById(i.id)!;
    expect(r.name, 'Hammer');
    expect(r.quantity, 3);
    expect(r.condition, ItemCondition.repair);
    expect(r.notes, 'Stiel locker');
    expect(reloaded.locations, ['Regal 1']);
  });

  test('Mindestbestand', () async {
    final i = await addItem('Kerzen', qty: 4, min: 10);
    expect(i.isBelowMinimum, isTrue);
    await store.changeQuantity(i, 6);
    expect(i.isBelowMinimum, isFalse);
    await store.changeQuantity(i, -100);
    expect(i.quantity, 0);
  });

  test('Ausleihe, Teilrückgabe und Verfügbarkeit', () async {
    final zelt = await addItem('Spatz-Zelt', qty: 10);
    final loan = await store.lend(
      item: zelt,
      quantity: 6,
      borrower: 'Sommerlager 2027',
    );
    expect(store.loanedQuantity(zelt), 6);
    expect(store.availableQuantity(zelt), 4);

    await store.returnLoan(loan, quantity: 2);
    expect(store.loanedQuantity(zelt), 4);
    expect(store.returnedLoans.single.quantity, 2);

    await store.lend(item: zelt, quantity: 1, borrower: 'Gruppe Wölfe');
    expect(store.borrowers, containsAll(['Sommerlager 2027', 'Gruppe Wölfe']));

    await store.returnAllFor('Sommerlager 2027');
    expect(store.loanedQuantity(zelt), 1);
    expect(store.openLoans.single.borrower, 'Gruppe Wölfe');
  });

  test('überfällige Ausleihe', () async {
    final i = await addItem('Ball');
    final l = await store.lend(
      item: i,
      quantity: 1,
      borrower: 'X',
      due: DateTime.now().subtract(const Duration(days: 2)),
    );
    expect(l.isOverdue(), isTrue);
    await store.returnLoan(l);
    expect(l.isOverdue(), isFalse);
  });

  test('Kategorie umbenennen und löschen', () async {
    final i = await addItem('Säge');
    await store.renameCategory('Werkzeug', 'Werkzeug & Pionier');
    expect(i.category, 'Werkzeug & Pionier');
    expect(store.categories, contains('Werkzeug & Pionier'));
    await store.deleteCategory('Werkzeug & Pionier');
    expect(i.category, '');
  });

  test('Lagerort umbenennen', () async {
    final a = await addItem('A', loc: 'Keller');
    final b = await addItem('B', loc: 'Keller');
    await store.renameLocation('Keller', 'Keller › Regal 2');
    expect(a.location, 'Keller › Regal 2');
    expect(b.location, 'Keller › Regal 2');
  });

  test('NFC-Kennung ist eindeutig', () async {
    final a = await addItem('A');
    final b = await addItem('B');
    await store.linkNfc(a, '04:aa:bb');
    expect(store.itemByNfcUid('04:AA:BB'), same(a));
    await store.linkNfc(b, '04:AA:BB');
    expect(a.nfcUid, isNull);
    expect(store.itemByNfcUid('04:aa:bb'), same(b));
  });

  test('Löschen entfernt Foto und Ausleihen', () async {
    final i = await addItem('Lampe');
    i.photo = await store.importPhoto(Uint8List.fromList([1, 2, 3]));
    await store.saveItem(i);
    final photo = File('${dir.path}/photos/${i.photo}');
    expect(photo.existsSync(), isTrue);
    expect(await store.photoBytes(i.photo!), [1, 2, 3]);
    await store.lend(item: i, quantity: 1, borrower: 'X');
    await store.deleteItem(i);
    expect(photo.existsSync(), isFalse);
    expect(store.loans, isEmpty);
  });

  test('Backup: exportieren und auf anderem Handy ersetzen', () async {
    final i = await addItem('Gaskocher', qty: 2);
    i.photo = await store.importPhoto(
      Uint8List.fromList([9, 9, 9]),
      extension: 'png',
    );
    expect(i.photo, endsWith('.png'));
    await store.saveItem(i);
    await store.lend(item: i, quantity: 1, borrower: 'Pfingstlager');
    final zip = await store.exportBackup();

    // Zweites Gerät: z.B. Browser (Speicher im Arbeitsspeicher simuliert).
    final other = Store(MemoryStorage());
    await other.load();
    final old = Item(id: other.newId(), name: 'Alt');
    await other.saveItem(old);

    final res = await other.importBackup(zip, ImportMode.replace);
    expect(res.items, 1);
    expect(other.itemById(old.id), isNull);
    final imported = other.itemById(i.id)!;
    expect(await other.photoBytes(imported.photo!), [9, 9, 9]);
    expect(other.loanedQuantity(imported), 1);
  });

  test('Backup: zusammenführen, neuerer Stand gewinnt', () async {
    final i = await addItem('Seil', qty: 5);
    final other = Store(MemoryStorage());
    await other.load();
    await other.importBackup(await store.exportBackup(), ImportMode.replace);
    final otherOnly = Item(id: other.newId(), name: 'Nur auf Handy 2');
    await other.saveItem(otherOnly);

    // Handy 1 ändert später die Menge.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await store.changeQuantity(i, 3);
    final loan = await store.lend(item: i, quantity: 2, borrower: 'Lager');

    final res = await other.importBackup(
      await store.exportBackup(),
      ImportMode.merge,
    );
    expect(res.items, 1);
    expect(other.itemById(i.id)!.quantity, 8);
    expect(other.itemById(otherOnly.id), isNotNull);
    expect(other.loanedQuantity(other.itemById(i.id)!), 2);

    // Rückgabe auf Handy 1 wird beim nächsten Abgleich übernommen.
    await store.returnLoan(loan);
    await other.importBackup(await store.exportBackup(), ImportMode.merge);
    expect(other.loanedQuantity(other.itemById(i.id)!), 0);
  });

  test('Speicher im Browser-Modus: speichern und neu laden', () async {
    final mem = MemoryStorage();
    final a = Store(mem);
    await a.load();
    final i = Item(id: a.newId(), name: 'Seil 20 m', quantity: 4);
    i.photo = await a.importPhoto(Uint8List.fromList([5, 6]));
    await a.saveItem(i);
    final b = Store(mem);
    await b.load();
    expect(b.itemById(i.id)!.name, 'Seil 20 m');
    expect(await b.photoBytes(i.photo!), [5, 6]);
  });

  test('ungültiges Backup wird abgelehnt', () async {
    expect(
      () => store.importBackup(Uint8List.fromList([1, 2, 3]), ImportMode.merge),
      throwsA(isA<FormatException>()),
    );
  });
}
