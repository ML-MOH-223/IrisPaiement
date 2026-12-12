import 'package:equatable/equatable.dart';

enum UserRole {
  admin('admin', 'Administration'),
  student('student', 'Étudiant');

  const UserRole(this.value, this.label);

  final String value;
  final String label;

  static UserRole fromValue(String? raw) {
    return raw == 'admin' ? UserRole.admin : UserRole.student;
  }
}

enum AuthSyncStatus {
  synced('synced', 'Synchronisé'),
  pending('pending', 'En attente'),
  failed('failed', 'Échec synchro');

  const AuthSyncStatus(this.value, this.label);

  final String value;
  final String label;

  static AuthSyncStatus fromValue(String? raw) {
    return switch (raw) {
      'pending' => AuthSyncStatus.pending,
      'failed' => AuthSyncStatus.failed,
      _ => AuthSyncStatus.synced,
    };
  }
}

/// Représente un compte utilisateur ScolaPay (`users/{uid}`).
class AppUser extends Equatable {
  const AppUser({
    required this.uid,
    required this.email,
    required this.fullName,
    required this.role,
    required this.studentId,
    required this.isActive,
    required this.fcmTokens,
    required this.authSyncStatus,
    required this.authSyncError,
    required this.lastAccessChangeAt,
    required this.lastAccessChangeBy,
    required this.lastAccessChangeReason,
    required this.createdAt,
    required this.updatedAt,
    this.mustChangePassword = false,
  });

  final String uid;
  final String email;
  final String fullName;
  final UserRole role;
  final String? studentId;
  final bool isActive;
  final List<String> fcmTokens;
  final AuthSyncStatus authSyncStatus;
  final String? authSyncError;
  final DateTime? lastAccessChangeAt;
  final String? lastAccessChangeBy;
  final String? lastAccessChangeReason;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool mustChangePassword;

  bool get isAdmin => role == UserRole.admin;
  bool get isStudent => role == UserRole.student;

  @override
  List<Object?> get props => <Object?>[
    uid,
    email,
    fullName,
    role,
    studentId,
    isActive,
    fcmTokens,
    authSyncStatus,
    authSyncError,
    lastAccessChangeAt,
    lastAccessChangeBy,
    lastAccessChangeReason,
    createdAt,
    updatedAt,
    mustChangePassword,
  ];
}
