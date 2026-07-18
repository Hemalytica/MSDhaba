// File generated manually based on the config files downloaded from the
// Firebase console (google-services.json for Android, GoogleService-Info.plist
// for iOS), since the `flutterfire configure` CLI could not be authorized in
// this environment. Mirrors the structure FlutterFire CLI normally produces.
//
// If you ever do get the CLI working, you can safely overwrite this file by
// running `flutterfire configure` again — it will regenerate the same shape.

// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

/// Default [FirebaseOptions] for use with your Firebase apps.
///
/// Example:
/// ```dart
/// import 'firebase_options.dart';
/// // ...
/// await Firebase.initializeApp(
///   options: DefaultFirebaseOptions.currentPlatform,
/// );
/// ```
class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    // IMPORTANT: kIsWeb must be checked first. On Flutter web,
    // defaultTargetPlatform reports the *host OS* (e.g. windows, macOS),
    // not android/iOS, so it would otherwise fall through to the error below
    // even when running in a browser.
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not configured for this platform '
          '(${defaultTargetPlatform.name}). Add a config for it in '
          'lib/firebase_options.dart, or run flutterfire configure again '
          'once you have CLI access.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDn34yLwS86wQV873uoy9X1qbBTiSU8sso',
    appId: '1:379971097495:web:111a685eefc6e236132ad2',
    messagingSenderId: '379971097495',
    projectId: 'hotelpos-f4d54',
    authDomain: 'hotelpos-f4d54.firebaseapp.com',
    storageBucket: 'hotelpos-f4d54.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAjkexWyNsVEP64qdywBi5SsareMddr7bw',
    appId: '1:379971097495:android:f58353fbe14ba20a132ad2',
    messagingSenderId: '379971097495',
    projectId: 'hotelpos-f4d54',
    storageBucket: 'hotelpos-f4d54.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyC4lWcsnlrPPkJWkzLoGxttRC9-cJhzbsk',
    appId: '1:379971097495:ios:4a50a1df04776c7e132ad2',
    messagingSenderId: '379971097495',
    projectId: 'hotelpos-f4d54',
    storageBucket: 'hotelpos-f4d54.firebasestorage.app',
    iosBundleId: 'com.example.hotelpos',
  );
}
