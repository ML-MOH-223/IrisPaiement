import 'dart:typed_data';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';

abstract interface class ReceiptRepository {
  Stream<List<Receipt>> watchAllReceipts();
  Stream<List<Receipt>> watchReceiptsByStudentId(String studentId);
  Stream<List<Receipt>> watchReceiptsByStudentUserId(String studentUserId);

  Future<Uint8List> downloadReceiptPdf(Receipt receipt);
  Future<ReceiptStatus> retryReceiptGeneration({required String paymentId});
}
