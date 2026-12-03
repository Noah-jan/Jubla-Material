import 'package:flutter/foundation.dart';

bool get isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
bool get isIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// NFC gibt es nur in der Handy-App (nicht im Browser).
bool get nfcSupported => isAndroid || isIOS;

/// Kamera-Aufnahme direkt aus der App (im Browser wird ein Bild gewählt).
bool get cameraSupported => isAndroid || isIOS;
