import 'package:scolapay/features/auth/domain/app_user.dart';

/// Contrat du repository d'authentification et de gestion de session.
abstract interface class AuthRepository {
  Stream<String?> watchAuthUid();
  Stream<AppUser?> watchUserProfile(String uid);
  Stream<List<AppUser>> watchAllUsers();

  Future<void> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  Future<void> sendPasswordResetEmail({required String email});

  /// Modifie le mot de passe de l'utilisateur connecté après ré-authentification
  /// (permet à un étudiant de remplacer son mot de passe provisoire).
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  });

  Future<void> signOut();

  Future<void> updateFullName({
    required String uid,
    required String fullName,
  });

  Future<String> createAdminAccount({
    required String email,
    required String password,
    required String fullName,
  });

  Future<void> manageUserAccess({
    required String targetUid,
    UserRole? role,
    bool? isActive,
    String? studentId,
    required String reason,
  });

  Future<void> syncUserAuthState({required String targetUid});
}
