import 'package:scolapay/features/notifications/domain/app_notification.dart';

/// Destinataire d'une notification groupée de rappel de paiement.
class BulkNotificationRecipient {
  const BulkNotificationRecipient({
    required this.studentUserId,
    required this.studentName,
    required this.remainingAmountCents,
    required this.isOverdue,
    this.relatedTuitionFeeId,
  });

  final String studentUserId;
  final String studentName;
  final int remainingAmountCents;
  final bool isOverdue;
  final String? relatedTuitionFeeId;
}

abstract interface class NotificationRepository {
  Stream<List<AppNotification>> watchUserNotifications(String userId);

  Future<void> markAsRead(String notificationId);

  Future<void> markAllAsRead(List<AppNotification> unreadNotifications);

  Future<void> sendPaymentReminder({
    required String tuitionFeeId,
    String? message,
  });

  /// Envoie une notification groupée à un ensemble d'étudiants non à jour.
  /// Retourne le nombre de notifications effectivement créées.
  Future<int> sendGroupPaymentReminder({
    required List<BulkNotificationRecipient> recipients,
    required String title,
    required String message,
  });

  Future<void> registerDeviceFcmToken({
    required String uid,
    required String token,
  });

  Future<void> unregisterDeviceFcmToken({
    required String uid,
    required String token,
  });
}
