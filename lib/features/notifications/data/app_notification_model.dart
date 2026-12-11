import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:scolapay/features/notifications/domain/app_notification.dart';

abstract final class AppNotificationModel {
  static AppNotification fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final Map<String, dynamic> data = doc.data() ?? <String, dynamic>{};
    return fromMap(doc.id, data);
  }

  static AppNotification fromMap(String id, Map<String, dynamic> data) {
    return AppNotification(
      id: id,
      userId: (data['userId'] as String?) ?? '',
      title: (data['title'] as String?) ?? '',
      body: (data['body'] as String?) ?? '',
      type: NotificationType.fromValue(data['type'] as String?),
      relatedPaymentId: data['relatedPaymentId'] as String?,
      relatedTuitionFeeId: data['relatedTuitionFeeId'] as String?,
      relatedInstallmentPlanId: data['relatedInstallmentPlanId'] as String?,
      relatedInstallmentId: data['relatedInstallmentId'] as String?,
      isRead: (data['isRead'] as bool?) ?? false,
      readAt: _toDateTime(data['readAt']),
      createdAt: _toDateTime(data['createdAt']) ?? DateTime.now(),
    );
  }

  static DateTime? _toDateTime(Object? raw) {
    if (raw is Timestamp) {
      return raw.toDate();
    }
    return null;
  }
}
