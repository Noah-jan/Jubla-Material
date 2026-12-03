import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:nfc_manager/ndef_record.dart';
import 'package:nfc_manager/nfc_manager.dart';
import 'package:nfc_manager/nfc_manager_android.dart' as android;
import 'package:nfc_manager/nfc_manager_ios.dart' as ios;
import 'package:nfc_manager_ndef/nfc_manager_ndef.dart';

/// URI-Schema, das auf die Sticker geschrieben wird:
/// `jublamaterial://item/<id>`
const nfcScheme = 'jublamaterial';
const androidPackage = 'ch.materialverwaltung.jubla_material';

/// Ergebnis eines Scans.
class NfcScan {
  const NfcScan({this.itemId, this.uid});

  /// Material-ID, falls der Sticker von dieser App beschrieben wurde.
  final String? itemId;

  /// Hardware-Kennung des Stickers (Hex), falls lesbar.
  final String? uid;
}

/// Ergebnis eines Schreibvorgangs.
class NfcWriteResult {
  const NfcWriteResult({required this.uid, required this.written});
  final String? uid;

  /// true, wenn die Material-ID auf den Sticker geschrieben wurde. false
  /// bedeutet: Sticker ist schreibgeschützt/inkompatibel, wird aber über
  /// seine Kennung (UID) erkannt.
  final bool written;
}

class NfcException implements Exception {
  const NfcException(this.message);
  final String message;
  @override
  String toString() => message;
}

// -----------------------------------------------------------------------------
// Reine Hilfsfunktionen (ohne Hardware, testbar)
// -----------------------------------------------------------------------------

String itemUri(String itemId) => '$nfcScheme://item/$itemId';

/// Liest die Material-ID aus einer URI wie `jublamaterial://item/<id>`.
String? itemIdFromUri(String? uri) {
  if (uri == null) return null;
  final parsed = Uri.tryParse(uri.trim());
  if (parsed == null || parsed.scheme != nfcScheme || parsed.host != 'item') {
    return null;
  }
  final segs = parsed.pathSegments.where((s) => s.isNotEmpty).toList();
  return segs.isEmpty ? null : segs.first;
}

String hexId(Uint8List bytes) => bytes
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join(':')
    .toUpperCase();

/// Baut die NDEF-Nachricht für ein Material: URI-Record plus (für Android)
/// ein Application Record, damit beim Scannen direkt diese App öffnet.
NdefMessage buildItemMessage(String itemId) {
  final uri = utf8.encode(itemUri(itemId));
  return NdefMessage(records: [
    NdefRecord(
      typeNameFormat: TypeNameFormat.wellKnown,
      type: Uint8List.fromList([0x55]), // 'U'
      identifier: Uint8List(0),
      payload: Uint8List.fromList([0x00, ...uri]), // 0x00 = kein Präfix
    ),
    NdefRecord(
      typeNameFormat: TypeNameFormat.external,
      type: Uint8List.fromList(utf8.encode('android.com:pkg')),
      identifier: Uint8List(0),
      payload: Uint8List.fromList(utf8.encode(androidPackage)),
    ),
  ]);
}

const _uriPrefixes = [
  '', 'http://www.', 'https://www.', 'http://', 'https://', 'tel:', 'mailto:',
  'ftp://anonymous:anonymous@', 'ftp://ftp.', 'ftps://', 'sftp://', 'smb://',
  'nfs://', 'ftp://', 'dav://', 'news:', 'telnet://', 'imap:', 'rtsp://',
  'urn:', 'pop:', 'sip:', 'sips:', 'tftp:', 'btspp://', 'btl2cap://',
  'btgoep://', 'tcpobex://', 'irdaobex://', 'file://', 'urn:epc:id:',
  'urn:epc:tag:', 'urn:epc:pat:', 'urn:epc:raw:', 'urn:epc:', 'urn:nfc:',
];

/// Sucht in einer NDEF-Nachricht nach einer Material-URI dieser App.
String? itemIdFromMessage(NdefMessage message) {
  for (final r in message.records) {
    if (r.typeNameFormat == TypeNameFormat.wellKnown &&
        r.type.length == 1 &&
        r.type[0] == 0x55 &&
        r.payload.isNotEmpty) {
      final code = r.payload[0];
      final prefix = code < _uriPrefixes.length ? _uriPrefixes[code] : '';
      final uri = prefix + utf8.decode(r.payload.sublist(1), allowMalformed: true);
      final id = itemIdFromUri(uri);
      if (id != null) return id;
    }
    if (r.typeNameFormat == TypeNameFormat.absoluteUri) {
      final id = itemIdFromUri(utf8.decode(r.type, allowMalformed: true));
      if (id != null) return id;
    }
  }
  return null;
}

// -----------------------------------------------------------------------------
// Hardware-Zugriff
// -----------------------------------------------------------------------------

class NfcService {
  NfcService._();
  static final instance = NfcService._();

  Completer<Object?>? _pending;

  Future<NfcAvailability> availability() async {
    if (!(Platform.isAndroid || Platform.isIOS)) {
      return NfcAvailability.unsupported;
    }
    try {
      return await NfcManager.instance.checkAvailability();
    } catch (_) {
      return NfcAvailability.unsupported;
    }
  }

  /// Bricht einen laufenden Scan-/Schreibvorgang ab.
  Future<void> cancel() async {
    final p = _pending;
    _pending = null;
    if (p != null && !p.isCompleted) p.complete(null);
    try {
      await NfcManager.instance.stopSession();
    } catch (_) {}
  }

  String? _uid(NfcTag tag) {
    final a = android.NfcTagAndroid.from(tag);
    if (a != null && a.id.isNotEmpty) return hexId(a.id);
    final m = ios.MiFareIos.from(tag);
    if (m != null) return hexId(m.identifier);
    final v = ios.Iso15693Ios.from(tag);
    if (v != null) return hexId(v.identifier);
    final s = ios.Iso7816Ios.from(tag);
    if (s != null) return hexId(s.identifier);
    return null;
  }

  Future<T?> _session<T>({
    required String iosPrompt,
    required Future<T> Function(NfcTag tag) onTag,
    required String iosSuccess,
  }) async {
    await cancel();
    final completer = Completer<Object?>();
    _pending = completer;
    await NfcManager.instance.startSession(
      pollingOptions: {NfcPollingOption.iso14443, NfcPollingOption.iso15693},
      alertMessageIos: iosPrompt,
      onSessionErrorIos: (_) {
        if (!completer.isCompleted) completer.complete(null);
      },
      onDiscovered: (tag) async {
        if (completer.isCompleted) return;
        try {
          final result = await onTag(tag);
          await NfcManager.instance.stopSession(alertMessageIos: iosSuccess);
          if (!completer.isCompleted) completer.complete(result);
        } catch (e) {
          final msg = e is NfcException
              ? e.message
              : 'Der Sticker konnte nicht gelesen werden. Bitte nochmals versuchen.';
          try {
            await NfcManager.instance.stopSession(errorMessageIos: msg);
          } catch (_) {}
          if (!completer.isCompleted) completer.completeError(NfcException(msg));
        }
      },
    );
    final result = await completer.future;
    if (identical(_pending, completer)) _pending = null;
    return result as T?;
  }

  /// Wartet auf einen Sticker und liest ihn. Gibt null zurück, wenn abgebrochen.
  Future<NfcScan?> scan() => _session<NfcScan>(
        iosPrompt: 'Halte das iPhone an den NFC-Sticker.',
        iosSuccess: 'Sticker erkannt',
        onTag: (tag) async {
          final uid = _uid(tag);
          String? itemId;
          final ndef = Ndef.from(tag);
          if (ndef != null) {
            var msg = ndef.cachedMessage;
            if (msg == null) {
              try {
                msg = await ndef.read();
              } catch (_) {}
            }
            if (msg != null) itemId = itemIdFromMessage(msg);
          }
          if (uid == null && itemId == null) {
            throw const NfcException('Dieser Sticker wird nicht unterstützt.');
          }
          return NfcScan(itemId: itemId, uid: uid);
        },
      );

  /// Schreibt die Material-ID auf einen Sticker. Gibt null zurück, wenn abgebrochen.
  Future<NfcWriteResult?> writeItem(String itemId) => _session<NfcWriteResult>(
        iosPrompt: 'Halte das iPhone an den Sticker, um ihn zu beschreiben.',
        iosSuccess: 'Sticker beschrieben',
        onTag: (tag) async {
          final uid = _uid(tag);
          final message = buildItemMessage(itemId);
          final ndef = Ndef.from(tag);
          if (ndef != null) {
            if (!ndef.isWritable) {
              if (uid == null) {
                throw const NfcException('Der Sticker ist schreibgeschützt.');
              }
              return NfcWriteResult(uid: uid, written: false);
            }
            if (ndef.maxSize > 0 && message.byteLength > ndef.maxSize) {
              throw const NfcException(
                  'Der Sticker hat zu wenig Speicher. Bitte einen NTAG213/215/216 verwenden.');
            }
            await ndef.write(message: message);
            return NfcWriteResult(uid: uid, written: true);
          }
          final formatable = android.NdefFormatableAndroid.from(tag);
          if (formatable != null) {
            await formatable.format(message);
            return NfcWriteResult(uid: uid, written: true);
          }
          if (uid != null) return NfcWriteResult(uid: uid, written: false);
          throw const NfcException('Dieser Sticker wird nicht unterstützt.');
        },
      );
}
