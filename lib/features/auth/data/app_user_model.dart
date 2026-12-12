import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';

/// Modèle sérialisable Firestore pour `users/{uid}`.
abstract final class AppUserModel {
  static AppUser fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return fromMap(doc.id, data);
  }

  static AppUser fromMap(String uid, Map<String, dynamic> data) {
    final List<dynamic> rawTokens =
        (data['fcmTokens'] as List<dynamic>?) ?? const <dynamic>[];

    return AppUser(
      uid: uid,
      email: (data['email'] as String?) ?? '',
      fullName: (data['fullName'] as String?) ?? '',
      role: UserRole.fromValue(data['role'] as String?),
      studentId: data['studentId'] as String?,
      isActive: (data['isActive'] as bool?) ?? false,
      fcmTokens: rawTokens.whereType<String>().toList(growable: false),
      authSyncStatus: AuthSyncStatus.fromValue(
        data['authSyncStatus'] as String?,
      ),
      authSyncError: data['authSyncError'] as String?,
      lastAccessChangeAt: _toDateTime(data['lastAccessChangeAt']),
      lastAccessChangeBy: data['lastAccessChangeBy'] as String?,
      lastAccessChangeReason: data['lastAccessChangeReason'] as String?,
      createdAt: _toDateTime(data['createdAt']) ?? DateTime.now(),
      updatedAt: _toDateTime(data['updatedAt']) ?? DateTime.now(),
      mustChangePassword: (data['mustChangePassword'] as bool?) ?? false,
    );
  }

  static DateTime? _toDateTime(Object? raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    return null;
  }
}
