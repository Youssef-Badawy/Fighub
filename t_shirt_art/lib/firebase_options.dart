// T-Shirt Art uses the company's shared Firebase project and Authentication.
// Generate this app's Android registration with FlutterFire CLI using the
// existing company project; Firestore data remains isolated in database
// 'tshirt-art'.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static const bool isConfigured = false;

  static FirebaseOptions get currentPlatform {
    if (!isConfigured) {
      throw UnsupportedError(
        'T-Shirt Art Firebase app registration is not configured. Register '
        'com.tshirtart.app in the shared company Firebase project and run '
        'FlutterFire CLI before enabling backend features.',
      );
    }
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

  // Replace using FlutterFire CLI output for the T-Shirt Art Android app
  // registered inside the shared company Firebase project.
  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'REPLACE_WITH_T_SHIRT_ART_API_KEY',
    appId: 'REPLACE_WITH_T_SHIRT_ART_ANDROID_APP_ID',
    messagingSenderId: 'REPLACE_WITH_T_SHIRT_ART_SENDER_ID',
    projectId: 'REPLACE_WITH_T_SHIRT_ART_PROJECT_ID',
    storageBucket: 'REPLACE_WITH_T_SHIRT_ART_STORAGE_BUCKET',
  );
}
