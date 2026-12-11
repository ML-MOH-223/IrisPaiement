import 'package:equatable/equatable.dart';

enum PaymentMethod {
  bankTransfer('bank_transfer', 'Virement bancaire'),
  card('card', 'Carte bancaire'),
  cash('cash', 'Espèces'),
  check('check', 'Chèque'),
  other('other', 'Autre');

  const PaymentMethod(this.value, this.label);
  final String value;
  final String label;

  static PaymentMethod fromValue(String? raw) {
    for (final PaymentMethod method in values) {
      if (method.value == raw) {
        return method;
      }
    }
    return PaymentMethod.other;
  }
}

enum PaymentStatus {
  validated('validated', 'Validé'),
  cancelled('cancelled', 'Annulé');

  const PaymentStatus(this.value, this.label);
  final String value;
  final String label;

  static PaymentStatus fromValue(String? raw) {
    return raw == 'cancelled'
        ? PaymentStatus.cancelled
        : PaymentStatus.validated;
  }
}

enum ReceiptStatus {
  pending('pending', 'En cours'),
  ready('ready', 'Disponible'),
  failed('failed', 'Échec PDF'),
  voided('voided', 'Annulé');

  const ReceiptStatus(this.value, this.label);
  final String value;
  final String label;

  static ReceiptStatus fromValue(String? raw) {
    return switch (raw) {
      'ready' => ReceiptStatus.ready,
      'failed' => ReceiptStatus.failed,
      'voided' => ReceiptStatus.voided,
      _ => ReceiptStatus.pending,
    };
  }
}

/// Entité métier d'un paiement (`payments/{paymentId}`).
class Payment extends Equatable {
  const Payment({
    required this.id,
    required this.studentId,
    required this.studentUserId,
    required this.tuitionFeeId,
    this.installmentPlanId,
    this.installmentId,
    required this.amountCents,
    required this.currency,
    required this.paidAt,
    required this.method,
    required this.reference,
    required this.status,
    required this.notes,
    required this.receiptId,
    required this.receiptStatus,
    required this.recordedBy,
    required this.cancelledAt,
    required this.cancelledBy,
    required this.cancellationReason,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String studentId;
  final String studentUserId;
  final String tuitionFeeId;
  final String? installmentPlanId;
  final String? installmentId;
  final int amountCents;
  final String currency;
  final DateTime paidAt;
  final PaymentMethod method;
  final String reference;
  final PaymentStatus status;
  final String? notes;
  final String receiptId;
  final ReceiptStatus receiptStatus;
  final String recordedBy;
  final DateTime? cancelledAt;
  final String? cancelledBy;
  final String? cancellationReason;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isValidated => status == PaymentStatus.validated;
  bool get isCancelled => status == PaymentStatus.cancelled;

  @override
  List<Object?> get props => <Object?>[
    id,
    studentId,
    studentUserId,
    tuitionFeeId,
    installmentPlanId,
    installmentId,
    amountCents,
    currency,
    paidAt,
    method,
    reference,
    status,
    notes,
    receiptId,
    receiptStatus,
    recordedBy,
    cancelledAt,
    cancelledBy,
    cancellationReason,
    createdAt,
    updatedAt,
  ];
}
