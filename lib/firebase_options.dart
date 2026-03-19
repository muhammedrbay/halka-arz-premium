// File generated from GoogleService-Info.plist (iOS)
// DO NOT EDIT — regenerate with: flutterfire configure

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return ios;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return ios;
      case TargetPlatform.macOS:
        return ios; // aynı plist kullan
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'Bu platform için FirebaseOptions tanımlanmadı: $defaultTargetPlatform',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDg6jiNG5IKIAbS07z8b0qAcuyB0v3pQDc',
    appId: '1:306838879846:android:35c95070a2de51641af7a7',
    messagingSenderId: '306838879846',
    projectId: 'halkaarz-fb398',
    databaseURL: 'https://halkaarz-fb398-default-rtdb.europe-west1.firebasedatabase.app',
    storageBucket: 'halkaarz-fb398.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyAXoksNncwpWk6bj1YGPJ1ez7kOXmt7sqc',
    appId: '1:306838879846:ios:36612f15aa354ebf1af7a7',
    messagingSenderId: '306838879846',
    projectId: 'halkaarz-fb398',
    storageBucket: 'halkaarz-fb398.firebasestorage.app',
    iosBundleId: 'com.halkaarz.halkaArz',
  );
}
