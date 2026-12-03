import 'dart:typed_data';

export 'storage_stub.dart'
    if (dart.library.io) 'storage_io.dart'
    if (dart.library.js_interop) 'storage_web.dart';

/// Einfacher Schlüssel-Wert-Speicher für Binärdaten (JSON-Datei, Fotos).
///
/// Auf dem Handy liegen die Daten als Dateien im App-Ordner, im Browser in
/// der IndexedDB-Datenbank des Browsers.
abstract class BlobStorage {
  Future<Uint8List?> read(String key);
  Future<void> write(String key, Uint8List bytes);
  Future<void> delete(String key);
}

/// Speicher im Arbeitsspeicher (für Tests).
class MemoryStorage implements BlobStorage {
  final Map<String, Uint8List> data = {};

  @override
  Future<Uint8List?> read(String key) async => data[key];

  @override
  Future<void> write(String key, Uint8List bytes) async =>
      data[key] = Uint8List.fromList(bytes);

  @override
  Future<void> delete(String key) async => data.remove(key);
}
