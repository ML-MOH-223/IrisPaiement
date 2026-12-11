import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/notifications/domain/app_notification.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';

/// Centre de notifications temps réel moderne connecté à Firestore (`notifications/{id}`).
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<AppNotification>> notificationsAsync = ref.watch(
      currentUserNotificationsProvider,
    );
    final List<AppNotification> currentList =
        notificationsAsync.value ?? const <AppNotification>[];
    final List<AppNotification> unreadItems = currentList
        .where((AppNotification n) => !n.isRead)
        .toList(growable: false);

    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: <Widget>[
          if (unreadItems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: () async {
                  try {
                    await ref
                        .read(notificationRepositoryProvider)
                        .markAllAsRead(unreadItems);
                  } on AppFailure catch (failure) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(failure.message)),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.done_all_rounded, size: 18),
                label: const Text('Tout lire'),
              ),
            ),
        ],
      ),
      body: notificationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(error).message,
          onRetry: () => ref.invalidate(currentUserNotificationsProvider),
        ),
        data: (List<AppNotification> items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.notifications_none_rounded,
              title: 'Aucune notification pour le moment',
              subtitle:
                  'Vous serez informé ici de chaque paiement validé, reçu PDF disponible ou rappel d’échéance.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (BuildContext context, int index) {
              final AppNotification notif = items[index];
              final (IconData icon, Color iconBg, Color iconFg) =
                  switch (notif.type) {
                    NotificationType.paymentRecorded => (
                      Icons.check_circle_outline_rounded,
                      semantic.paymentValidatedContainer,
                      semantic.paymentValidated,
                    ),
                    NotificationType.receiptReady => (
                      Icons.picture_as_pdf_outlined,
                      AppColors.secondaryContainer,
                      AppColors.secondary,
                    ),
                    NotificationType.paymentCancelled => (
                      Icons.cancel_outlined,
                      theme.colorScheme.errorContainer,
                      theme.colorScheme.error,
                    ),
                    NotificationType.paymentReminder => (
                      Icons.notifications_active_outlined,
                      semantic.paymentPendingContainer,
                      semantic.paymentPending,
                    ),
                    NotificationType.installmentUpcoming => (
                      Icons.event_rounded,
                      AppColors.secondaryContainer,
                      AppColors.secondary,
                    ),
                    NotificationType.installmentDueToday => (
                      Icons.today_rounded,
                      semantic.paymentPendingContainer,
                      semantic.paymentPending,
                    ),
                    NotificationType.installmentOverdue => (
                      Icons.warning_amber_rounded,
                      theme.colorScheme.errorContainer,
                      theme.colorScheme.error,
                    ),
                    NotificationType.installmentPlanUpdated => (
                      Icons.calendar_month_rounded,
                      AppColors.primaryContainer,
                      AppColors.primary,
                    ),
                  };

              return AppPageContainer(
                maxWidth: 780,
                child: SurfaceCard(
                  color: notif.isRead
                      ? AppColors.surface
                      : AppColors.secondaryContainer.withValues(alpha: 0.45),
                  borderColor: notif.isRead
                      ? AppColors.borderSubtle
                      : AppColors.secondary.withValues(alpha: 0.25),
                  onTap: notif.isRead
                      ? null
                      : () async {
                          try {
                            await ref
                                .read(notificationRepositoryProvider)
                                .markAsRead(notif.id);
                          } on AppFailure catch (failure) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(failure.message)),
                              );
                            }
                          }
                        },
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, color: iconFg, size: 21),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    notif.title,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontSize: 15,
                                          fontWeight: notif.isRead
                                              ? FontWeight.w500
                                              : FontWeight.w700,
                                        ),
                                  ),
                                ),
                                if (!notif.isRead) ...<Widget>[
                                  const SizedBox(width: 8),
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: AppColors.secondary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              notif.body,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: notif.isRead
                                    ? AppColors.textSecondary
                                    : AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: <Widget>[
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 13,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  AppDateFormatter.formatDateTime(
                                    notif.createdAt,
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
