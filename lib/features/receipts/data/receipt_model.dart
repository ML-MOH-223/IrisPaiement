import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';

abstract final class ReceiptModel {
  static Receipt fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return fromMap(doc.id, data);
  }

  static Receipt fromMap(String id, Map<String, dynamic> data) {
    return Receipt(
      id: id,
      receiptNumber: (data['receiptNumber'] as String?) ?? '',
      paymentId: (data['paymentId'] as String?) ?? id,
      paymentReference: (data['paymentReference'] as String?) ?? '',
      studentId: (data['studentId'] as String?) ?? '',
      studentUserId: (data['studentUserId'] as String?) ?? '',
      amountCents: (data['amountCents'] as int?) ?? 0,
      currency: (data['currency'] as String?) ?? AppConstants.currency,
      status: ReceiptStatus.fromValue(data['status'] as String?),
      pdfStoragePath: (data['pdfStoragePath'] as String?) ?? '',
      pdfUrl: data['pdfUrl'] as String?,
      generationAttempts: (data['generationAttempts'] as int?) ?? 0,
      lastError: data['lastError'] as String?,
      generatedAt: _toDateTime(data['generatedAt']),
      voidedAt: _toDateTime(data['voidedAt']),
      voidedBy: data['voidedBy'] as String?,
      voidReason: data['voidReason'] as String?,
      issuedAt: _toDateTime(data['issuedAt']) ?? DateTime.now(),
      issuedBy: (data['issuedBy'] as String?) ?? '',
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
