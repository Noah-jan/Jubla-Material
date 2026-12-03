import 'dart:typed_data';

/// Nur im Browser verfügbar.
Future<void> downloadBytes(Uint8List bytes, String fileName, String mimeType) =>
    throw UnsupportedError('Download nur im Browser');
