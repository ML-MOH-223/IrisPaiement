import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/features/payments/domain/payment.dart';

abstract final class PaymentModel {
  static Payment fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return fromMap(doc.id, data);
  }

  static Payment fromMap(String id, Map<String, dynamic> data) {
    return Payment(
      id: id,
      studentId: (data['studentId'] as String?) ?? '',
      studentUserId: (data['studentUserId'] as String?) ?? '',
      tuitionFeeId: (data['tuitionFeeId'] as String?) ?? '',
      installmentPlanId: data['installmentPlanId'] as String?,
      installmentId: data['installmentId'] as String?,
      amountCents: (data['amountCents'] as int?) ?? 0,
      currency: (data['currency'] as String?) ?? AppConstants.currency,
      paidAt: _toDateTime(data['paidAt']) ?? DateTime.now(),
      method: PaymentMethod.fromValue(data['method'] as String?),
      reference: (data['reference'] as String?) ?? '',
      status: PaymentStatus.fromValue(data['status'] as String?),
      notes: data['notes'] as String?,
      receiptId: (data['receiptId'] as String?) ?? id,
      receiptStatus: ReceiptStatus.fromValue(data['receiptStatus'] as String?),
      recordedBy: (data['recordedBy'] as String?) ?? '',
      cancelledAt: _toDateTime(data['cancelledAt']),
      cancelledBy: data['cancelledBy'] as String?,
      cancellationReason: data['cancellationReason'] as String?,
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
