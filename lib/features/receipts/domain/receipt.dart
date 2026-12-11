import 'package:equatable/equatable.dart';
import 'package:scolapay/features/payments/domain/payment.dart';

/// Entité métier d'un reçu de paiement (`receipts/{receiptId}`).
class Receipt extends Equatable {
  const Receipt({
    required this.id,
    required this.receiptNumber,
    required this.paymentId,
    required this.paymentReference,
    required this.studentId,
    required this.studentUserId,
    required this.amountCents,
    required this.currency,
    required this.status,
    required this.pdfStoragePath,
    required this.pdfUrl,
    required this.generationAttempts,
    required this.lastError,
    required this.generatedAt,
    required this.voidedAt,
    required this.voidedBy,
    required this.voidReason,
    required this.issuedAt,
    required this.issuedBy,
    required this.updatedAt,
  });

  final String id;
  final String receiptNumber;
  final String paymentId;
  final String paymentReference;
  final String studentId;
  final String studentUserId;
  final int amountCents;
  final String currency;
  final ReceiptStatus status;
  final String pdfStoragePath;
  final String? pdfUrl;
  final int generationAttempts;
  final String? lastError;
  final DateTime? generatedAt;
  final DateTime? voidedAt;
  final String? voidedBy;
  final String? voidReason;
  final DateTime issuedAt;
  final String issuedBy;
  final DateTime updatedAt;

  bool get isReady => status == ReceiptStatus.ready;
  bool get isFailed => status == ReceiptStatus.failed;
  bool get isVoided => status == ReceiptStatus.voided;

  @override
  List<Object?> get props => <Object?>[
    id,
    receiptNumber,
    paymentId,
    paymentReference,
    studentId,
    studentUserId,
    amountCents,
    currency,
    status,
    pdfStoragePath,
    pdfUrl,
    generationAttempts,
    lastError,
    generatedAt,
    voidedAt,
    voidedBy,
    voidReason,
    issuedAt,
    issuedBy,
    updatedAt,
  ];
}
