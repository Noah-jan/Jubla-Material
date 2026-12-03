// Erzeugt Vorschaubilder der App:
//   flutter test test_screenshots --update-goldens
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jubla_material/data/storage/storage.dart';
import 'package:jubla_material/data/store.dart';
import 'package:jubla_material/main.dart';
import 'package:jubla_material/models/item.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _loadFonts() async {
  const base = '/opt/sdk/flutter/bin/cache/artifacts/material_fonts';
  // Auf Windows/PC heisst die Standardschrift anders; im Test überall Roboto.
  for (final family in ['Roboto', 'Segoe UI']) {
    final loader = FontLoader(family);
    for (final f in ['Roboto-Regular', 'Roboto-Medium', 'Roboto-Bold']) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(File('$base/$f.ttf').readAsBytesSync()),
        ),
      );
    }
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        ByteData.sublistView(
          File('$base/MaterialIcons-Regular.otf').readAsBytesSync(),
        ),
      ),
    );
  await icons.load();
}

Future<Store> _sampleStore() async {
  final s = Store(MemoryStorage());
  await s.load();
  Future<Item> add(
    String name,
    String cat,
    String loc,
    int qty, {
    int min = 0,
    ItemCondition c = ItemCondition.good,
    String unit = 'Stk.',
    String notes = '',
    String? uid,
  }) async {
    final i = Item(
      id: s.newId(),
      name: name,
      category: cat,
      location: loc,
      quantity: qty,
      minQuantity: min,
      condition: c,
      unit: unit,
      notes: notes,
      nfcUid: uid,
    );
    await s.saveItem(i);
    return i;
  }

  final zelt = await add(
    'Spatz-Zelt 6 Pers.',
    'Zelte & Blachen',
    'Materialraum › Regal 1',
    12,
    notes: 'Zelt Nr. 7: ein Hering fehlt.',
    uid: '04:A2:3F:1A:6C:80:00',
  );
  await add('Blache 4×4 m', 'Zelte & Blachen', 'Materialraum › Regal 1', 8);
  await add('Gaskocher 2-flammig', 'Kochen & Küche', 'Küchenschrank', 3);
  final topf = await add('Kochtopf 20 L', 'Kochen & Küche', 'Küchenschrank', 4);
  await add(
    'Zündhölzer',
    'Kochen & Küche',
    'Küchenschrank',
    3,
    min: 10,
    unit: 'Pack.',
  );
  await add(
    'Fussball',
    'Spiel & Sport',
    'Spielkiste',
    5,
    c: ItemCondition.broken,
  );
  await add('Spielbändel rot/blau', 'Spiel & Sport', 'Spielkiste', 40);
  await add(
    'Klappsäge',
    'Werkzeug',
    'Werkzeugwand',
    2,
    c: ItemCondition.repair,
  );
  await add(
    'Stirnlampe',
    'Licht & Strom',
    'Materialraum › Regal 3',
    15,
    min: 10,
  );
  await add(
    'Erste-Hilfe-Rucksack',
    'Erste Hilfe',
    'Leiterzimmer',
    2,
    uid: '04:11:22:33:44:55:66',
  );
  await s.lend(
    item: zelt,
    quantity: 6,
    borrower: 'Sommerlager 2027',
    due: DateTime.now().add(const Duration(days: 20)),
    note: 'Abholung Fr.',
  );
  await s.lend(item: topf, quantity: 2, borrower: 'Sommerlager 2027');
  return s;
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('Screenshots', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    late Store store;
    await tester.runAsync(() async => store = await _sampleStore());
    await tester.pumpWidget(JublaMaterialApp(store: store));
    await tester.pumpAndSettle();

    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../screenshots/$name.png'),
      );
    }

    await shot('01_materialliste');

    await tester.tap(find.text('Spatz-Zelt 6 Pers.'));
    await tester.pumpAndSettle();
    await shot('02_detail');

    await tester.tap(find.byTooltip('Bearbeiten'));
    await tester.pumpAndSettle();
    await shot('03_bearbeiten');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scannen').last);
    await shot('04_nfc');

    await tester.tap(find.text('Ausleihe').last);
    await shot('05_ausleihe');

    await tester.tap(find.text('Mehr').last);
    await shot('06_mehr');
  });

  testWidgets('Screenshots PC / Browser', (tester) async {
    tester.view.physicalSize = const Size(2880, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;

    late Store store;
    await tester.runAsync(() async => store = await _sampleStore());
    await tester.pumpWidget(JublaMaterialApp(store: store));
    await tester.pumpAndSettle();

    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('../screenshots/$name.png'),
      );
    }

    await tester.tap(find.text('Spatz-Zelt 6 Pers.'));
    await shot('pc_01_material');

    await tester.tap(find.byTooltip('Bearbeiten'));
    await shot('pc_02_bearbeiten');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ausleihe').last);
    await shot('pc_03_ausleihe');
    debugDefaultTargetPlatformOverride = null;
  });
}
