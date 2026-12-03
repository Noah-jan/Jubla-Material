import 'storage.dart';

Future<BlobStorage> createPlatformStorage() =>
    throw UnsupportedError('Keine Speicherung auf dieser Plattform.');
