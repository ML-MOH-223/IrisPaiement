import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:uuid/uuid.dart';

final Provider<FirebaseAuth> firebaseAuthProvider = Provider<FirebaseAuth>(
  (Ref ref) => FirebaseAuth.instance,
);

final Provider<FirebaseFirestore> firebaseFirestoreProvider =
    Provider<FirebaseFirestore>(
  (Ref ref) => FirebaseFirestore.instance,
);

final Provider<FirebaseStorage> firebaseStorageProvider =
    Provider<FirebaseStorage>(
  (Ref ref) => FirebaseStorage.instance,
);

final Provider<FirebaseFunctions> firebaseFunctionsProvider =
    Provider<FirebaseFunctions>(
  (Ref ref) => FirebaseFunctions.instanceFor(
    region: AppConstants.functionsRegion,
  ),
);

final Provider<Uuid> uuidProvider = Provider<Uuid>(
  (Ref ref) => const Uuid(),
);
