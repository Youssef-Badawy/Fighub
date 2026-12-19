// Firebase Android registration for T-Shirt Art in the shared company project.
// Firestore application data is isolated in the named database "tshirt-art".
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static const bool isConfigured = true;

  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Firebase web options are not configured.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'Firebase options are not configured for this platform.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDbIwP7W8NOecjM3ezNWF_zkSZHOEa_gC0',
    appId: '1:47188495335:android:f6a57a76f05ddbc2500b42',
    messagingSenderId: '47188495335',
    projectId: 'fighub-egypt-2026',
    storageBucket: 'fighub-egypt-2026.firebasestorage.app',
  );
}
