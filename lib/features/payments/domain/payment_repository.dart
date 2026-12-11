import 'package:scolapay/features/payments/domain/payment.dart';

class RecordPaymentInput {
  const RecordPaymentInput({
    required this.clientRequestId,
    required this.tuitionFeeId,
    this.installmentId,
    required this.amountCents,
    required this.paidAt,
    required this.method,
    required this.reference,
    this.notes,
  });

  final String clientRequestId;
  final String tuitionFeeId;
  final String? installmentId;
  final int amountCents;
  final DateTime paidAt;
  final PaymentMethod method;
  final String reference;
  final String? notes;
}

class RecordPaymentResult {
  const RecordPaymentResult({
    required this.paymentId,
    required this.receiptId,
    required this.receiptStatus,
    required this.idempotentReplay,
  });

  final String paymentId;
  final String receiptId;
  final ReceiptStatus receiptStatus;
  final bool idempotentReplay;
}

abstract interface class PaymentRepository {
  Stream<List<Payment>> watchAllPayments();
  Stream<List<Payment>> watchPaymentsByStudentId(String studentId);
  Stream<List<Payment>> watchPaymentsByStudentUserId(String studentUserId);

  Future<RecordPaymentResult> recordPayment(RecordPaymentInput input);
  Future<void> cancelPayment({
    required String paymentId,
    required String reason,
  });
}
