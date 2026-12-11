import 'package:equatable/equatable.dart';

enum NotificationType {
  paymentRecorded('payment_recorded', 'Paiement validé'),
  paymentCancelled('payment_cancelled', 'Paiement annulé'),
  receiptReady('receipt_ready', 'Reçu disponible'),
  paymentReminder('payment_reminder', 'Rappel d’échéance'),
  installmentUpcoming('installment_upcoming', 'Échéance dans 5 jours'),
  installmentDueToday('installment_due_today', 'Échéance aujourd’hui'),
  installmentOverdue('installment_overdue', 'Échéance en retard'),
  installmentPlanUpdated('installment_plan_updated', 'Échéancier mis à jour');

  const NotificationType(this.value, this.label);
  final String value;
  final String label;

  static NotificationType fromValue(String? raw) {
    for (final NotificationType type in values) {
      if (type.value == raw) {
        return type;
      }
    }
    return NotificationType.paymentReminder;
  }
}

/// Entité métier d'une notification in-app (`notifications/{notificationId}`).
class AppNotification extends Equatable {
  const AppNotification({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.type,
    required this.relatedPaymentId,
    required this.relatedTuitionFeeId,
    this.relatedInstallmentPlanId,
    this.relatedInstallmentId,
    required this.isRead,
    required this.readAt,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String title;
  final String body;
  final NotificationType type;
  final String? relatedPaymentId;
  final String? relatedTuitionFeeId;
  final String? relatedInstallmentPlanId;
  final String? relatedInstallmentId;
  final bool isRead;
  final DateTime? readAt;
  final DateTime createdAt;

  @override
  List<Object?> get props => <Object?>[
    id,
    userId,
    title,
    body,
    type,
    relatedPaymentId,
    relatedTuitionFeeId,
    relatedInstallmentPlanId,
    relatedInstallmentId,
    isRead,
    readAt,
    createdAt,
  ];
}
