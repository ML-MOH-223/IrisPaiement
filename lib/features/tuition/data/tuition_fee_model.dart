import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';

abstract final class TuitionFeeModel {
  static TuitionFee fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return fromMap(doc.id, data);
  }

  static TuitionFee fromMap(String id, Map<String, dynamic> data) {
    return TuitionFee(
      id: id,
      studentId: (data['studentId'] as String?) ?? '',
      studentUserId: (data['studentUserId'] as String?) ?? '',
      label: (data['label'] as String?) ?? '',
      academicYear: (data['academicYear'] as String?) ?? '',
      totalAmountCents: (data['totalAmountCents'] as int?) ?? 0,
      paidAmountCents: (data['paidAmountCents'] as int?) ?? 0,
      currency: (data['currency'] as String?) ?? AppConstants.currency,
      dueDate: _toDateTime(data['dueDate']) ?? DateTime.now(),
      isArchived: (data['isArchived'] as bool?) ?? false,
      archivedAt: _toDateTime(data['archivedAt']),
      archivedBy: data['archivedBy'] as String?,
      archiveReason: data['archiveReason'] as String?,
      reactivatedAt: _toDateTime(data['reactivatedAt']),
      reactivatedBy: data['reactivatedBy'] as String?,
      reactivationReason: data['reactivationReason'] as String?,
      reactivationCount: (data['reactivationCount'] as int?) ?? 0,
      activeInstallmentPlanId: data['activeInstallmentPlanId'] as String?,
      createdBy: (data['createdBy'] as String?) ?? '',
      createdAt: _toDateTime(data['createdAt']) ?? DateTime.now(),
      updatedAt: _toDateTime(data['updatedAt']) ?? DateTime.now(),
    );
  }

  static TuitionLifecycleLog lifecycleLogFromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return TuitionLifecycleLog(
      id: doc.id,
      action: LifecycleAction.fromValue(data['action'] as String?),
      performedBy: (data['performedBy'] as String?) ?? '',
      performedAt: _toDateTime(data['performedAt']) ?? DateTime.now(),
      reason: (data['reason'] as String?) ?? '',
      previousIsArchived: (data['previousIsArchived'] as bool?) ?? false,
      newIsArchived: (data['newIsArchived'] as bool?) ?? false,
    );
  }

  static DateTime? _toDateTime(Object? raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    return null;
  }
}
