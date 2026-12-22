import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// Toggle with `--dart-define=USE_EMULATOR=false` to point at live Firebase.
const bool kUseFirebaseEmulator =
    bool.fromEnvironment('USE_EMULATOR', defaultValue: true);

Future<void> configureFirebaseEmulators() async {
  if (!kDebugMode || !kUseFirebaseEmulator) return;

  final host = kIsWeb
      ? '127.0.0.1'
      : (defaultTargetPlatform == TargetPlatform.android
          ? '10.0.2.2'
          : '127.0.0.1');

  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
  FirebaseFunctions.instance.useFunctionsEmulator(host, 5001);
}