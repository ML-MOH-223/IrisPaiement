import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/notifications/domain/app_notification.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';

enum _NotifFilter { all, unread, payments, reminders }

/// Centre de notifications temps réel moderne connecté à Firestore (`notifications/{id}`).
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  _NotifFilter _filter = _NotifFilter.all;

  static String _formatCompactTime(DateTime date) {
    final DateTime now = DateTime.now();
    final bool isToday =
        date.year == now.year &&
        date.month == now.month &&
        date.day == now.day;
    final DateTime yesterday = now.subtract(const Duration(days: 1));
    final bool isYesterday =
        date.year == yesterday.year &&
        date.month == yesterday.month &&
        date.day == yesterday.day;

    final String hh = date.hour.toString().padLeft(2, '0');
    final String mm = date.minute.toString().padLeft(2, '0');
    if (isToday) {
      return 'Aujourd’hui · $hh:$mm';
    }
    if (isYesterday) {
      return 'Hier · $hh:$mm';
    }
    return AppDateFormatter.formatDateTime(date);
  }

  static bool _isPaymentType(NotificationType type) {
    return type == NotificationType.paymentRecorded ||
        type == NotificationType.paymentCancelled ||
        type == NotificationType.receiptReady;
  }

  static bool _isReminderType(NotificationType type) {
    return type == NotificationType.paymentReminder ||
        type == NotificationType.installmentUpcoming ||
        type == NotificationType.installmentDueToday ||
        type == NotificationType.installmentOverdue ||
        type == NotificationType.installmentPlanUpdated;
  }

  @override
  Widget build(BuildContext context) {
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
              padding: const EdgeInsets.only(right: 10),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  backgroundColor: AppColors.primaryContainer,
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadii.pill),
                  ),
                ),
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
                icon: const Icon(Icons.done_all_rounded, size: 16),
                label: Text(
                  'Tout lire',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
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

          final int paymentsCount = items
              .where((AppNotification n) => _isPaymentType(n.type))
              .length;
          final int remindersCount = items
              .where((AppNotification n) => _isReminderType(n.type))
              .length;

          final List<AppNotification> filtered = items
              .where((AppNotification n) {
                return switch (_filter) {
                  _NotifFilter.all => true,
                  _NotifFilter.unread => !n.isRead,
                  _NotifFilter.payments => _isPaymentType(n.type),
                  _NotifFilter.reminders => _isReminderType(n.type),
                };
              })
              .toList(growable: false);

          return Column(
            children: <Widget>[
              // Barre de filtres compacts
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
                child: AppPageContainer(
                  maxWidth: 780,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: FilterPillBar<_NotifFilter>(
                      selectedValue: _filter,
                      onSelected: (_NotifFilter v) =>
                          setState(() => _filter = v),
                      options: <FilterPillOption<_NotifFilter>>[
                        FilterPillOption<_NotifFilter>(
                          value: _NotifFilter.all,
                          label: 'Toutes',
                          count: items.length,
                        ),
                        FilterPillOption<_NotifFilter>(
                          value: _NotifFilter.unread,
                          label: 'Non lues',
                          count: unreadItems.length,
                        ),
                        FilterPillOption<_NotifFilter>(
                          value: _NotifFilter.payments,
                          label: 'Paiements',
                          count: paymentsCount,
                        ),
                        FilterPillOption<_NotifFilter>(
                          value: _NotifFilter.reminders,
                          label: 'Rappels',
                          count: remindersCount,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.mark_chat_read_outlined,
                        title: 'Aucune notification dans ce filtre',
                        subtitle:
                            'Toutes vos notifications de cette catégorie sont déjà traitées.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 28),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (BuildContext context, int index) {
                          final AppNotification notif = filtered[index];
                          final (
                            IconData icon,
                            Color accentBg,
                            Color accentFg,
                            String tagLabel,
                          ) = switch (notif.type) {
                            NotificationType.paymentRecorded => (
                              Icons.check_circle_rounded,
                              semantic.paymentValidatedContainer,
                              semantic.paymentValidated,
                              'Paiement validé',
                            ),
                            NotificationType.receiptReady => (
                              Icons.picture_as_pdf_rounded,
                              AppColors.secondaryContainer,
                              AppColors.secondary,
                              'Reçu PDF',
                            ),
                            NotificationType.paymentCancelled => (
                              Icons.cancel_rounded,
                              theme.colorScheme.errorContainer,
                              theme.colorScheme.error,
                              'Annulation',
                            ),
                            NotificationType.paymentReminder => (
                              Icons.notifications_active_rounded,
                              AppColors.irisYellowSoft,
                              AppColors.warning,
                              'Rappel',
                            ),
                            NotificationType.installmentUpcoming => (
                              Icons.event_rounded,
                              AppColors.secondaryContainer,
                              AppColors.secondary,
                              'Échéance proche',
                            ),
                            NotificationType.installmentDueToday => (
                              Icons.today_rounded,
                              AppColors.irisYellowSoft,
                              AppColors.warning,
                              'Échéance du jour',
                            ),
                            NotificationType.installmentOverdue => (
                              Icons.warning_amber_rounded,
                              theme.colorScheme.errorContainer,
                              theme.colorScheme.error,
                              'En retard',
                            ),
                            NotificationType.installmentPlanUpdated => (
                              Icons.calendar_month_rounded,
                              AppColors.primaryContainer,
                              AppColors.primary,
                              'Échéancier',
                            ),
                          };

                          return AppPageContainer(
                            maxWidth: 780,
                            child: _ModernNotificationCard(
                              notif: notif,
                              icon: icon,
                              accentBg: accentBg,
                              accentFg: accentFg,
                              tagLabel: tagLabel,
                              timeLabel: _formatCompactTime(notif.createdAt),
                              onTap: notif.isRead
                                  ? null
                                  : () async {
                                      try {
                                        await ref
                                            .read(
                                              notificationRepositoryProvider,
                                            )
                                            .markAsRead(notif.id);
                                      } on AppFailure catch (failure) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(failure.message),
                                            ),
                                          );
                                        }
                                      }
                                    },
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Carte de notification mobile moderne :
/// - Liseré latéral coloré discret selon le type
/// - En-tête compact (icône + étiquette + heure alignée à droite + point non lu)
/// - Titre et message pleine largeur pour une lecture confortable sur smartphone
class _ModernNotificationCard extends StatelessWidget {
  const _ModernNotificationCard({
    required this.notif,
    required this.icon,
    required this.accentBg,
    required this.accentFg,
    required this.tagLabel,
    required this.timeLabel,
    required this.onTap,
  });

  final AppNotification notif;
  final IconData icon;
  final Color accentBg;
  final Color accentFg;
  final String tagLabel;
  final String timeLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool unread = !notif.isRead;

    return Material(
      color: unread
          ? AppColors.surface
          : AppColors.surface.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: unread
                  ? accentFg.withValues(alpha: 0.32)
                  : AppColors.borderCard,
              width: unread ? 1.25 : 1.0,
            ),
            boxShadow: unread ? AppShadows.cardSoft : null,
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Liseré latéral fin coloré
                Container(
                  width: 4,
                  color: unread
                      ? accentFg
                      : accentFg.withValues(alpha: 0.28),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        // 1. Ligne en-tête : icône + badge catégorie + heure + point non lu
                        Row(
                          children: <Widget>[
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: accentBg,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Icon(icon, color: accentFg, size: 17),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: accentBg,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                tagLabel,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: accentFg,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Text(
                              timeLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (unread) ...<Widget>[
                              const SizedBox(width: 7),
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: accentFg,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),

                        // 2. Titre pleine largeur
                        Text(
                          notif.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppColors.primary,
                            fontSize: 14.5,
                            fontWeight: unread
                                ? FontWeight.w800
                                : FontWeight.w700,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 5),

                        // 3. Message pleine largeur (plus de texte écrasé à droite d'une icône)
                        Text(
                          notif.body,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: unread
                                ? AppColors.textPrimary
                                : AppColors.textSecondary,
                            fontSize: 13,
                            height: 1.42,
                          ),
                        ),

                        if (unread) ...<Widget>[
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: <Widget>[
                              Icon(
                                Icons.done_rounded,
                                size: 13,
                                color: accentFg,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Appuyer pour marquer comme lu',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: accentFg,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
