import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';

abstract final class InstallmentModel {
  static InstallmentPlan planFromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return InstallmentPlan(
      id: doc.id,
      studentId: (data['studentId'] as String?) ?? '',
      studentUserId: (data['studentUserId'] as String?) ?? '',
      tuitionFeeId: (data['tuitionFeeId'] as String?) ?? '',
      feeLabel: (data['feeLabel'] as String?) ?? '',
      academicYear: (data['academicYear'] as String?) ?? '',
      currency: (data['currency'] as String?) ?? AppConstants.currency,
      feeTotalAmountCents: (data['feeTotalAmountCents'] as int?) ?? 0,
      initialFeePaidAmountCents:
          (data['initialFeePaidAmountCents'] as int?) ?? 0,
      plannedAmountCents: (data['plannedAmountCents'] as int?) ?? 0,
      paidAmountCents: (data['paidAmountCents'] as int?) ?? 0,
      installmentsCount: (data['installmentsCount'] as int?) ?? 0,
      status: InstallmentPlanStatus.fromValue(data['status'] as String?),
      version: (data['version'] as int?) ?? 1,
      notes: data['notes'] as String?,
      suspendedAt: _toDateTime(data['suspendedAt']),
      suspendedBy: data['suspendedBy'] as String?,
      suspensionReason: data['suspensionReason'] as String?,
      closedAt: _toDateTime(data['closedAt']),
      closedBy: data['closedBy'] as String?,
      closeReason: data['closeReason'] as String?,
      createdBy: (data['createdBy'] as String?) ?? '',
      updatedBy: (data['updatedBy'] as String?) ?? '',
      createdAt: _toDateTime(data['createdAt']) ?? DateTime.now(),
      updatedAt: _toDateTime(data['updatedAt']) ?? DateTime.now(),
    );
  }

  static InstallmentItem installmentFromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    final DateTime dueDate = _toDateTime(data['dueDate']) ?? DateTime.now();
    return InstallmentItem(
      id: doc.id,
      planId: (data['planId'] as String?) ?? '',
      studentId: (data['studentId'] as String?) ?? '',
      studentUserId: (data['studentUserId'] as String?) ?? '',
      tuitionFeeId: (data['tuitionFeeId'] as String?) ?? '',
      feeLabel: (data['feeLabel'] as String?) ?? '',
      planStatus: InstallmentPlanStatus.fromValue(
        data['planStatus'] as String?,
      ),
      sequenceNumber: (data['sequenceNumber'] as int?) ?? 0,
      label: (data['label'] as String?) ?? '',
      amountCents: (data['amountCents'] as int?) ?? 0,
      paidAmountCents: (data['paidAmountCents'] as int?) ?? 0,
      currency: (data['currency'] as String?) ?? AppConstants.currency,
      dueDate: dueDate,
      dueDateKey:
          (data['dueDateKey'] as String?) ??
          InstallmentScheduleHelper.toDateKey(dueDate),
      status: InstallmentStatus.fromValue(data['status'] as String?),
      paidAt: _toDateTime(data['paidAt']),
      supersededAt: _toDateTime(data['supersededAt']),
      supersededByVersion: data['supersededByVersion'] as int?,
      createdAt: _toDateTime(data['createdAt']) ?? DateTime.now(),
      updatedAt: _toDateTime(data['updatedAt']) ?? DateTime.now(),
    );
  }

  static InstallmentPlanHistoryEntry historyFromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return InstallmentPlanHistoryEntry(
      id: doc.id,
      action: (data['action'] as String?) ?? '',
      version: (data['version'] as int?) ?? 1,
      performedBy: (data['performedBy'] as String?) ?? '',
      performedAt: _toDateTime(data['performedAt']) ?? DateTime.now(),
      reason: (data['reason'] as String?) ?? '',
    );
  }

  static DateTime? _toDateTime(Object? raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    return null;
  }
}
