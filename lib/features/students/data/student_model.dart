import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scolapay/features/students/domain/student.dart';

abstract final class StudentModel {
  static Student fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return fromMap(doc.id, data);
  }

  static Student fromMap(String id, Map<String, dynamic> data) {
    return Student(
      id: id,
      userId: (data['userId'] as String?) ?? '',
      studentNumber: (data['studentNumber'] as String?) ?? '',
      firstName: (data['firstName'] as String?) ?? '',
      lastName: (data['lastName'] as String?) ?? '',
      email: (data['email'] as String?) ?? '',
      phone: data['phone'] as String?,
      program: data['program'] as String?,
      academicYear: (data['academicYear'] as String?) ?? '',
      isActive: (data['isActive'] as bool?) ?? true,
      installmentAuthorizationStatus: InstallmentAuthorizationStatus.fromValue(
        data['installmentAuthorizationStatus'] as String?,
      ),
      installmentAuthUpdatedAt: _toDateTime(data['installmentAuthUpdatedAt']),
      installmentAuthUpdatedBy: data['installmentAuthUpdatedBy'] as String?,
      installmentAuthReason: data['installmentAuthReason'] as String?,
      createdAt: _toDateTime(data['createdAt']) ?? DateTime.now(),
      updatedAt: _toDateTime(data['updatedAt']) ?? DateTime.now(),
    );
  }

  static DateTime? _toDateTime(Object? raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    return null;
  }
}
