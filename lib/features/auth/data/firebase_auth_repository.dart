import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/features/auth/data/app_user_model.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/domain/auth_repository.dart';
import 'package:scolapay/firebase_options.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required FirebaseFunctions functions,
  }) : this._(auth, firestore, functions);

  FirebaseAuthRepository._(this._auth, this._firestore, this._functions);

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final FirebaseFunctions _functions;

  CollectionReference<Map<String, dynamic>> get _usersRef =>
      _firestore.collection(FirestoreCollections.users);

  @override
  Stream<String?> watchAuthUid() {
    return _auth.idTokenChanges().map((User? user) => user?.uid).distinct();
  }

  @override
  Stream<AppUser?> watchUserProfile(String uid) async* {
    // S'assure que le jeton JWT Auth est prêt avant la lecture Cloud Firestore Web.
    try {
      await _auth.currentUser?.getIdToken();
    } catch (_) {
      // Ignore si hors ligne ou en test unitaire.
    }

    // Lecture immédiate avec timeout pour ne jamais rester bloqué sur l'écran de chargement.
    final DocumentSnapshot<Map<String, dynamic>> initialDoc = await _usersRef
        .doc(uid)
        .get()
        .timeout(const Duration(seconds: 12));
    yield initialDoc.exists ? AppUserModel.fromFirestore(initialDoc) : null;

    // Puis abonnement temps réel aux modifications du profil.
    yield* _usersRef.doc(uid).snapshots().map(
      (DocumentSnapshot<Map<String, dynamic>> doc) {
        if (!doc.exists) {
          return null;
        }
        return AppUserModel.fromFirestore(doc);
      },
    );
  }

  @override
  Stream<List<AppUser>> watchAllUsers() {
    return _usersRef.orderBy('fullName').snapshots().map(
      (QuerySnapshot<Map<String, dynamic>> snap) =>
          snap.docs.map(AppUserModel.fromFirestore).toList(growable: false),
    );
  }

  @override
  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      final UserCredential cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      // Force la propagation immédiate du jeton JWT Auth vers Cloud Firestore Web
      // avant l'ouverture du listener `users/{uid}`.
      await cred.user?.getIdToken(true);
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final User? user = _auth.currentUser;
    final String? email = user?.email;
    if (user == null || email == null || email.trim().isEmpty) {
      throw const AppFailure(
        code: 'unauthenticated',
        message: 'Session expirée. Veuillez vous reconnecter.',
      );
    }
    if (newPassword.length < 8) {
      throw const AppFailure(
        code: 'weak-password',
        message: 'Le nouveau mot de passe doit contenir au moins 8 caractères.',
      );
    }
    if (newPassword == currentPassword) {
      throw const AppFailure(
        code: 'invalid-argument',
        message: 'Le nouveau mot de passe doit être différent de l’actuel.',
      );
    }
    try {
      final AuthCredential credential = EmailAuthProvider.credential(
        email: email.trim(),
        password: currentPassword,
      );
      await user.reauthenticateWithCredential(credential);
      await user.updatePassword(newPassword);

      // Lève l'obligation de changement de mot de passe de première connexion
      // si elle était active sur `users/{uid}`.
      try {
        final DocumentReference<Map<String, dynamic>> userRef = _usersRef.doc(
          user.uid,
        );
        final DocumentSnapshot<Map<String, dynamic>> snap = await userRef.get();
        if (snap.exists && (snap.data()?['mustChangePassword'] == true)) {
          await userRef.update(<String, dynamic>{
            'mustChangePassword': false,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      } catch (_) {
        // Si le champ n'était pas à true ou déjà levé, le mot de passe Auth est bien à jour.
      }
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        throw const AppFailure(
          code: 'wrong-password',
          message: 'Le mot de passe actuel (ou provisoire) est incorrect.',
        );
      }
      if (e.code == 'weak-password') {
        throw const AppFailure(
          code: 'weak-password',
          message:
              'Le nouveau mot de passe est trop faible (8 caractères minimum).',
        );
      }
      throw FirebaseErrorMapper.fromException(e);
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> updateFullName({
    required String uid,
    required String fullName,
  }) async {
    try {
      await _usersRef.doc(uid).update(<String, dynamic>{
        'fullName': fullName.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<String> createAdminAccount({
    required String email,
    required String password,
    required String fullName,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'createUserAccount',
        );
        final HttpsCallableResult<dynamic> result = await callable.call(
          <String, dynamic>{
            'email': email.trim(),
            'password': password,
            'fullName': fullName.trim(),
            'role': UserRole.admin.value,
          },
        );
        final Map<String, dynamic> data = Map<String, dynamic>.from(
          result.data as Map<dynamic, dynamic>,
        );
        return data['uid'] as String;
      }

      // Mode Spark (sans Cloud Functions) : utilise une instance FirebaseApp secondaire
      // afin de ne jamais déconnecter l'administrateur courant.
      final String appName =
          'scolapay_admin_create_${DateTime.now().microsecondsSinceEpoch}';
      final FirebaseApp secondaryApp = await Firebase.initializeApp(
        name: appName,
        options: DefaultFirebaseOptions.currentPlatform,
      );
      try {
        final FirebaseAuth secondaryAuth = FirebaseAuth.instanceFor(
          app: secondaryApp,
        );
        final UserCredential cred = await secondaryAuth
            .createUserWithEmailAndPassword(
              email: email.trim(),
              password: password,
            );
        final String newUid = cred.user!.uid;
        final FieldValue now = FieldValue.serverTimestamp();
        await _usersRef.doc(newUid).set(<String, dynamic>{
          'email': email.trim().toLowerCase(),
          'fullName': fullName.trim(),
          'role': UserRole.admin.value,
          'studentId': null,
          'isActive': true,
          'fcmTokens': const <String>[],
          'authSyncStatus': 'synced',
          'authSyncError': null,
          'lastAccessChangeAt': null,
          'lastAccessChangeBy': null,
          'lastAccessChangeReason': null,
          'createdAt': now,
          'updatedAt': now,
        });
        await secondaryAuth.signOut();
        return newUid;
      } finally {
        await secondaryApp.delete();
      }
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> manageUserAccess({
    required String targetUid,
    UserRole? role,
    bool? isActive,
    String? studentId,
    required String reason,
  }) async {
    try {
      if (AppConstants.useCloudFunctions) {
        final HttpsCallable callable = _functions.httpsCallable(
          'manageUserAccess',
        );
        await callable.call(<String, dynamic>{
          'targetUid': targetUid,
          if (role != null) 'role': role.value,
          'isActive': ?isActive,
          'studentId': ?studentId,
          'reason': reason.trim(),
        });
        return;
      }

      final String? callerUid = _auth.currentUser?.uid;
      if (callerUid == null || callerUid == targetUid) {
        throw const AppFailure(
          code: 'failed-precondition',
          message:
              'Un administrateur ne peut pas modifier son propre rôle ni désactiver son propre compte.',
        );
      }

      await _firestore.runTransaction((Transaction tx) async {
        final DocumentReference<Map<String, dynamic>> userRef = _usersRef.doc(
          targetUid,
        );
        final DocumentSnapshot<Map<String, dynamic>> snap = await tx.get(
          userRef,
        );
        if (!snap.exists) {
          throw const AppFailure(
            code: 'not-found',
            message: 'Utilisateur cible introuvable.',
          );
        }
        final Map<String, dynamic> data = snap.data()!;
        final String currentRole = (data['role'] as String?) ?? 'student';
        final bool currentIsActive = data['isActive'] == true;
        final String? currentStudentId = data['studentId'] as String?;

        final String finalRole = role?.value ?? currentRole;
        final bool finalIsActive = isActive ?? currentIsActive;
        final String? finalStudentId = finalRole == 'admin'
            ? null
            : (studentId ?? currentStudentId);

        final FieldValue now = FieldValue.serverTimestamp();
        tx.update(userRef, <String, dynamic>{
          'role': finalRole,
          'studentId': finalStudentId,
          'isActive': finalIsActive,
          'authSyncStatus': 'synced',
          'authSyncError': null,
          'lastAccessChangeAt': now,
          'lastAccessChangeBy': callerUid,
          'lastAccessChangeReason': reason.trim(),
          'updatedAt': now,
        });

        if (finalStudentId != null && finalIsActive != currentIsActive) {
          tx.update(
            _firestore
                .collection(FirestoreCollections.students)
                .doc(finalStudentId),
            <String, dynamic>{'isActive': finalIsActive, 'updatedAt': now},
          );
        }
      });
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }

  @override
  Future<void> syncUserAuthState({required String targetUid}) async {
    if (!AppConstants.useCloudFunctions) {
      return;
    }
    try {
      final HttpsCallable callable = _functions.httpsCallable(
        'syncUserAuthState',
      );
      await callable.call(<String, dynamic>{'targetUid': targetUid});
    } catch (error) {
      throw FirebaseErrorMapper.fromException(error);
    }
  }
}
