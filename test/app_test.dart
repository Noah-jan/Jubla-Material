import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jubla_material/data/storage/storage.dart';
import 'package:jubla_material/data/store.dart';
import 'package:jubla_material/main.dart';
import 'package:jubla_material/models/item.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory dir;
  late Store store;

  void phoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('jubla_widget');
    store = Store(MemoryStorage());
    await store.load();
  });

  tearDown(() => dir.deleteSync(recursive: true));

  testWidgets('Leerer Start zeigt Hinweis und Navigation', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(JublaMaterialApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Noch kein Material erfasst'), findsOneWidget);
    expect(find.text('Scannen'), findsWidgets);
    expect(find.text('Ausleihe'), findsWidgets);
  });

  testWidgets('Material erfassen und in der Liste sehen', (tester) async {
    phoneSize(tester);
    await tester.pumpWidget(JublaMaterialApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Material erfassen'));
    await tester.pumpAndSettle();
    expect(find.text('Neues Material'), findsOneWidget);

    // Speichern ohne Namen zeigt Fehler.
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();
    expect(find.text('Bitte eine Bezeichnung eingeben'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Bezeichnung *'),
      'Blache 4x4',
    );
    final location = find.widgetWithText(TextFormField, 'Lagerort');
    await tester.scrollUntilVisible(
      location,
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.enterText(location, 'Estrich');
    await tester.pumpAndSettle();
    final plus = find.byTooltip('Mehr').first;
    await tester.ensureVisible(plus);
    await tester.pumpAndSettle();
    await tester.tap(plus);
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tap(find.text('Speichern'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    // Nach dem Speichern öffnet sich die Detailansicht.
    expect(store.items.single.name, 'Blache 4x4');
    expect(store.items.single.quantity, 2);
    expect(find.text('Estrich'), findsOneWidget);
    expect(find.text('Sticker beschreiben'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Blache 4x4'), findsOneWidget);
    expect(find.text('Ohne Kategorie'), findsOneWidget);
  });

  testWidgets('Warnungen und Filter', (tester) async {
    phoneSize(tester);
    await tester.runAsync(() async {
      await store.saveItem(
        Item(
          id: 'a',
          name: 'Zündhölzer',
          quantity: 2,
          minQuantity: 10,
          category: 'Kochen & Küche',
        ),
      );
      await store.saveItem(
        Item(
          id: 'b',
          name: 'Fussball',
          quantity: 3,
          condition: ItemCondition.broken,
          category: 'Spiel & Sport',
        ),
      );
      await store.saveItem(
        Item(id: 'c', name: 'Hammer', quantity: 1, category: 'Werkzeug'),
      );
    });
    await tester.pumpWidget(JublaMaterialApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('1 unter Mindestbestand'), findsOneWidget);
    expect(find.text('1 defekt / Reparatur'), findsOneWidget);
    await tester.tap(find.text('1 unter Mindestbestand'));
    await tester.pumpAndSettle();
    expect(find.text('Zündhölzer'), findsOneWidget);
    expect(find.text('Hammer'), findsNothing);

    await tester.tap(find.text('1 unter Mindestbestand'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(SearchBar), 'hamm');
    await tester.pumpAndSettle();
    expect(find.text('Hammer'), findsOneWidget);
    expect(find.text('Fussball'), findsNothing);
  });

  testWidgets('Grosser Bildschirm: Seitenleiste und Liste mit Details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await tester.runAsync(() async {
      await store.saveItem(
        Item(id: 'a', name: 'Gaskocher', quantity: 3, location: 'Küche'),
      );
      await store.saveItem(
        Item(id: 'b', name: 'Hammer', quantity: 1, location: 'Werkzeugwand'),
      );
    });
    await tester.pumpWidget(JublaMaterialApp(store: store));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    // Ohne NFC (PC/Browser) gibt es keinen Scannen-Tab.
    expect(find.text('Scannen'), findsNothing);
    expect(find.text('Material auswählen'), findsOneWidget);

    await tester.tap(find.text('Hammer'));
    await tester.pumpAndSettle();
    // Details erscheinen rechts, die Liste bleibt sichtbar.
    expect(find.text('Werkzeugwand'), findsWidgets);
    expect(find.text('Gaskocher'), findsOneWidget);
    expect(find.byType(BackButton), findsNothing);
    expect(find.text('Sticker beschreiben'), findsNothing);

    await tester.tap(find.byTooltip('Eins mehr'));
    await tester.pump();
    expect(store.itemById('b')!.quantity, 2);
    debugDefaultTargetPlatformOverride = null;
  });
}
