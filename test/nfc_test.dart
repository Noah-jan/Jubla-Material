import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:jubla_material/services/nfc_service.dart';
import 'package:nfc_manager/ndef_record.dart';

void main() {
  test('URI hin und zurück', () {
    expect(itemUri('abc-123'), 'jublamaterial://item/abc-123');
    expect(itemIdFromUri('jublamaterial://item/abc-123'), 'abc-123');
    expect(itemIdFromUri('https://example.com/item/abc'), isNull);
    expect(itemIdFromUri('jublamaterial://other/abc'), isNull);
    expect(itemIdFromUri(null), isNull);
  });

  test('NDEF-Nachricht enthält Material-ID und Android-App-Record', () {
    final msg = buildItemMessage('1234-abcd');
    expect(itemIdFromMessage(msg), '1234-abcd');
    final aar = msg.records[1];
    expect(aar.typeNameFormat, TypeNameFormat.external);
    expect(utf8.decode(aar.payload), androidPackage);
    // Passt locker auf einen NTAG213 (144 Byte Nutzdaten).
    expect(msg.byteLength, lessThan(137));
  });

  test('Kodierte Nachricht lässt sich wieder dekodieren', () {
    final msg = buildItemMessage('e3b0c442-98fc-1c14-9afb-f4c8996fb924');
    final decoded = NdefMessage.decode(msg.encode());
    expect(itemIdFromMessage(decoded), 'e3b0c442-98fc-1c14-9afb-f4c8996fb924');
  });

  test('Fremde Sticker liefern keine ID', () {
    final msg = NdefMessage(
      records: [
        NdefRecord(
          typeNameFormat: TypeNameFormat.wellKnown,
          type: Uint8List.fromList([0x55]),
          identifier: Uint8List(0),
          payload: Uint8List.fromList([0x04, ...utf8.encode('example.com')]),
        ),
      ],
    );
    expect(itemIdFromMessage(msg), isNull);
  });

  test('UID wird als Hex formatiert', () {
    expect(hexId(Uint8List.fromList([4, 0xa1, 0xff])), '04:A1:FF');
  });
}
