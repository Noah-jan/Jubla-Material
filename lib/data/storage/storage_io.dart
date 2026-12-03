import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'storage.dart';

Future<BlobStorage> createPlatformStorage() async =>
    FileStorage(await getApplicationDocumentsDirectory());

/// Speichert jeden Schlüssel als Datei unterhalb von [dir]
/// (z.B. `data.json`, `photos/abc.jpg`).
class FileStorage implements BlobStorage {
  FileStorage(this.dir);
  final Directory dir;

  File _file(String key) => File(p.joinAll([dir.path, ...key.split('/')]));

  @override
  Future<Uint8List?> read(String key) async {
    final f = _file(key);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> write(String key, Uint8List bytes) async {
    final f = _file(key);
    await f.parent.create(recursive: true);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(f.path);
  }

  @override
  Future<void> delete(String key) async {
    final f = _file(key);
    if (await f.exists()) await f.delete();
  }
}
