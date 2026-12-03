import 'dart:js_interop';
import 'dart:typed_data';

import 'package:idb_shim/idb_browser.dart';
import 'package:web/web.dart' as web;

import 'storage.dart';

const _storeName = 'files';

Future<BlobStorage> createPlatformStorage() async {
  final db = await idbFactoryBrowser.open(
    'jubla_material',
    version: 1,
    onUpgradeNeeded: (e) {
      if (!e.database.objectStoreNames.contains(_storeName)) {
        e.database.createObjectStore(_storeName);
      }
    },
  );
  // Browser bitten, die Daten nicht automatisch zu löschen.
  try {
    await web.window.navigator.storage.persist().toDart;
  } catch (_) {}
  return IdbStorage(db);
}

/// Speichert alles in der IndexedDB des Browsers.
class IdbStorage implements BlobStorage {
  IdbStorage(this.db);
  final Database db;

  @override
  Future<Uint8List?> read(String key) async {
    final txn = db.transaction(_storeName, idbModeReadOnly);
    final value = await txn.objectStore(_storeName).getObject(key);
    await txn.completed;
    if (value == null) return null;
    if (value is Uint8List) return value;
    if (value is ByteBuffer) return value.asUint8List();
    if (value is List) return Uint8List.fromList(value.cast<int>());
    return null;
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    final txn = db.transaction(_storeName, idbModeReadWrite);
    await txn.objectStore(_storeName).put(bytes, key);
    await txn.completed;
  }

  @override
  Future<void> delete(String key) async {
    final txn = db.transaction(_storeName, idbModeReadWrite);
    await txn.objectStore(_storeName).delete(key);
    await txn.completed;
  }
}
