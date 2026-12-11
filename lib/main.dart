import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/app.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/firebase_options.dart';

const bool _useFirebaseEmulators = bool.fromEnvironment(
  'USE_FIREBASE_EMULATORS',
  defaultValue: false,
);

const String _emulatorHostOverride = String.fromEnvironment(
  'FIREBASE_EMULATOR_HOST',
  defaultValue: '',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  if (_useFirebaseEmulators) {
    await _connectToLocalEmulators();
  } else if (kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: false,
    );
  }

  await _requireFreshAuthenticationOnLaunch();

  runApp(const ProviderScope(child: ScolaPayApp()));
}

/// Garantit que chaque lancement de l'application démarre sur l'écran d'authentification :
/// - Purge toute session antérieure en cache (IndexedDB Web ou stockage local mobile).
/// - Sur navigateur Web, conserve ensuite la session uniquement en mémoire (`Persistence.NONE`)
///   afin qu'un rechargement ou une nouvelle ouverture redemande la connexion.
Future<void> _requireFreshAuthenticationOnLaunch() async {
  try {
    if (kIsWeb) {
      await FirebaseAuth.instance.setPersistence(Persistence.SESSION);
    }
    await FirebaseAuth.instance.signOut();
  } catch (error) {
    debugPrint('Réinitialisation de session au démarrage ignorée : $error');
  }
}

Future<void> _connectToLocalEmulators() async {
  final String host = _emulatorHostOverride.isNotEmpty
      ? _emulatorHostOverride
      : (!kIsWeb && defaultTargetPlatform == TargetPlatform.android
            ? '10.0.2.2'
            : '127.0.0.1');

  await FirebaseAuth.instance.useAuthEmulator(host, 9099);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8085);
  await FirebaseStorage.instance.useStorageEmulator(host, 9199);
  FirebaseFunctions.instanceFor(
    region: AppConstants.functionsRegion,
  ).useFunctionsEmulator(host, 5001);
}
