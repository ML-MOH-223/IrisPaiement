import 'package:scolapay/features/notifications/domain/app_notification.dart';

abstract interface class NotificationRepository {
  Stream<List<AppNotification>> watchUserNotifications(String userId);

  Future<void> markAsRead(String notificationId);

  Future<void> markAllAsRead(List<AppNotification> unreadNotifications);

  Future<void> sendPaymentReminder({
    required String tuitionFeeId,
    String? message,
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
