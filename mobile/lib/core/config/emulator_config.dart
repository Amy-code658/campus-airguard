//in debug mode the app connects with emulator

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';


const bool kUseFirebaseEmulator =
    bool.fromEnvironment('USE_EMULATOR', defaultValue: true);

Future<void> configureFirebaseEmulators() async {
  if (!kDebugMode || !kUseFirebaseEmulator) return;

  // Android emulators reach host localhost via 10.0.2.2; Web/iOS use 127.0.0.1
  final host = kIsWeb
      ? '127.0.0.1'
      : (defaultTargetPlatform == TargetPlatform.android
          ? '10.0.2.2'
          : '127.0.0.1');

  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
}