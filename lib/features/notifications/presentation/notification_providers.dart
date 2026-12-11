import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/notifications/data/fcm_service.dart';
import 'package:scolapay/features/notifications/data/firestore_notification_repository.dart';
import 'package:scolapay/features/notifications/domain/app_notification.dart';
import 'package:scolapay/features/notifications/domain/notification_repository.dart';

final Provider<NotificationRepository> notificationRepositoryProvider =
    Provider<NotificationRepository>(
      (Ref ref) => FirestoreNotificationRepository(
        firestore: ref.watch(firebaseFirestoreProvider),
        functions: ref.watch(firebaseFunctionsProvider),
      ),
    );

final Provider<FcmService> fcmServiceProvider = Provider<FcmService>((Ref ref) {
  final FcmService service = FcmService(
    notificationRepository: ref.watch(notificationRepositoryProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final StreamProvider<List<AppNotification>> currentUserNotificationsProvider =
    StreamProvider<List<AppNotification>>((Ref ref) {
      final String? uid = ref.watch(authUidProvider).value;
      if (uid == null) {
        return Stream<List<AppNotification>>.value(const <AppNotification>[]);
      }
      return ref
          .watch(notificationRepositoryProvider)
          .watchUserNotifications(uid);
    });

final Provider<int> unreadNotificationsCountProvider = Provider<int>((Ref ref) {
  final List<AppNotification> items =
      ref.watch(currentUserNotificationsProvider).value ??
      const <AppNotification>[];
  return items.where((AppNotification n) => !n.isRead).length;
});
