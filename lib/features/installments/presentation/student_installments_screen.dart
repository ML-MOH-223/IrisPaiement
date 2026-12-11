import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

enum _StudentInstallmentFilter { all, pending, overdue, paid }

/// Espace Étudiant : consultation en lecture seule de son échéancier personnel.
class StudentInstallmentsScreen extends ConsumerStatefulWidget {
  const StudentInstallmentsScreen({super.key});

  @override
  ConsumerState<StudentInstallmentsScreen> createState() =>
      _StudentInstallmentsScreenState();
}

class _StudentInstallmentsScreenState
    extends ConsumerState<StudentInstallmentsScreen> {
  _StudentInstallmentFilter _filter = _StudentInstallmentFilter.all;

  @override
  Widget build(BuildContext context) {
    final Student? student = ref.watch(currentStudentProfileProvider).value;
    final List<TuitionFee> fees =
        ref.watch(currentStudentTuitionFeesProvider).value ??
        const <TuitionFee>[];
    final AsyncValue<List<InstallmentPlan>> plansAsync = ref.watch(
      currentStudentInstallmentPlansProvider,
    );
    final List<InstallmentItem> allInstallments =
        ref.watch(currentStudentInstallmentsProvider).value ??
        const <InstallmentItem>[];

    final TuitionBalanceSummary summary = TuitionCalculator.compute(fees: fees);
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final DateTime now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        leading: ShellDrawerScope.appBarLeading(context),
        title: const Text('Mon échéancier'),
      ),
      body: plansAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object err, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(err).message,
          onRetry: () => ref.invalidate(currentStudentInstallmentPlansProvider),
        ),
        data: (List<InstallmentPlan> plans) {
          if (plans.isEmpty) {
            final bool authorized = student?.isInstallmentAuthorized ?? false;
            return EmptyStateView(
              icon: Icons.calendar_month_outlined,
              title: 'Aucun échéancier actif',
              subtitle: authorized
                  ? 'Le paiement en plusieurs échéances est autorisé sur votre dossier. L’administration configurera prochainement vos dates limites.'
                  : 'Le règlement en plusieurs échéances est mis en place exclusivement sur décision de l’administration de votre établissement.',
            );
          }

          final Map<String, List<InstallmentItem>> byPlan =
              <String, List<InstallmentItem>>{};
          for (final InstallmentItem item in allInstallments) {
            if (!item.isSuperseded) {
              byPlan
                  .putIfAbsent(item.planId, () => <InstallmentItem>[])
                  .add(item);
            }
          }
          for (final List<InstallmentItem> list in byPlan.values) {
            list.sort(
              (InstallmentItem a, InstallmentItem b) =>
                  a.sequenceNumber.compareTo(b.sequenceNumber),
            );
          }

          final List<InstallmentItem> visibleItems = allInstallments
              .where((InstallmentItem i) => !i.isSuperseded)
              .toList(growable: false);
          final int overdueCount = visibleItems
              .where((InstallmentItem i) => i.isOverdueAt(now))
              .length;
          final int pendingCount = visibleItems
              .where(
                (InstallmentItem i) =>
                    (i.isPending || i.isPartial) && !i.isOverdueAt(now),
              )
              .length;
          final int paidCount = visibleItems
              .where((InstallmentItem i) => i.isPaid)
              .length;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: <Widget>[
              AppPageContainer(
                maxWidth: 920,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Synthèse globale des frais de scolarité
                    HeroBalanceCard(
                      eyebrow: 'Solde global de scolarité',
                      headlineValue: CurrencyFormatter.formatCents(
                        summary.remainingAmountCents,
                      ),
                      progress: summary.completionRate,
                      progressLabel:
                          '${(summary.completionRate * 100).round()} % réglé',
                      badge: StatusBadge(
                        label: overdueCount > 0
                            ? '$overdueCount échéance(s) en retard'
                            : 'À jour',
                        tone: overdueCount > 0
                            ? StatusBadgeTone.error
                            : StatusBadgeTone.success,
                        onDark: true,
                      ),
                      metrics: <HeroMetricItem>[
                        HeroMetricItem(
                          label: 'Total scolarité',
                          value: CurrencyFormatter.formatCents(
                            summary.totalAmountCents,
                          ),
                        ),
                        HeroMetricItem(
                          label: 'Total déjà payé',
                          value: CurrencyFormatter.formatCents(
                            summary.paidAmountCents,
                          ),
                          highlight: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilterPillBar<_StudentInstallmentFilter>(
                      selectedValue: _filter,
                      onSelected: (_StudentInstallmentFilter value) =>
                          setState(() => _filter = value),
                      options: <FilterPillOption<_StudentInstallmentFilter>>[
                        FilterPillOption<_StudentInstallmentFilter>(
                          value: _StudentInstallmentFilter.all,
                          label: 'Toutes',
                          count: visibleItems.length,
                        ),
                        FilterPillOption<_StudentInstallmentFilter>(
                          value: _StudentInstallmentFilter.pending,
                          label: 'En attente',
                          count: pendingCount,
                        ),
                        FilterPillOption<_StudentInstallmentFilter>(
                          value: _StudentInstallmentFilter.overdue,
                          label: 'En retard',
                          count: overdueCount,
                        ),
                        FilterPillOption<_StudentInstallmentFilter>(
                          value: _StudentInstallmentFilter.paid,
                          label: 'Payées',
                          count: paidCount,
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    for (final InstallmentPlan plan in plans) ...<Widget>[
                      _StudentPlanSection(
                        plan: plan,
                        items: (byPlan[plan.id] ?? const <InstallmentItem>[])
                            .where((InstallmentItem item) {
                              return switch (_filter) {
                                _StudentInstallmentFilter.all => true,
                                _StudentInstallmentFilter.pending =>
                                  (item.isPending || item.isPartial) &&
                                      !item.isOverdueAt(now),
                                _StudentInstallmentFilter.overdue =>
                                  item.isOverdueAt(now),
                                _StudentInstallmentFilter.paid => item.isPaid,
                              };
                            })
                            .toList(growable: false),
                        now: now,
                        theme: theme,
                        semantic: semantic,
                      ),
                      const SizedBox(height: 16),
                    ],
                    SurfaceCard(
                      color: AppColors.surfaceSubtle.withValues(alpha: 0.65),
                      showShadow: false,
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: <Widget>[
                          const Icon(
                            Icons.lock_outline_rounded,
                            size: 18,
                            color: AppColors.secondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Votre échéancier est défini et validé exclusivement par l’administration. Chaque paiement validé génère automatiquement une confirmation et un reçu PDF.',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StudentPlanSection extends StatelessWidget {
  const _StudentPlanSection({
    required this.plan,
    required this.items,
    required this.now,
    required this.theme,
    required this.semantic,
  });

  final InstallmentPlan plan;
  final List<InstallmentItem> items;
  final DateTime now;
  final ThemeData theme;
  final AppSemanticColors semantic;

  @override
  Widget build(BuildContext context) {
    final StatusBadgeTone planTone = switch (plan.status) {
      InstallmentPlanStatus.active => StatusBadgeTone.info,
      InstallmentPlanStatus.suspended => StatusBadgeTone.warning,
      InstallmentPlanStatus.completed => StatusBadgeTone.success,
      InstallmentPlanStatus.closed => StatusBadgeTone.neutral,
    };

    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(plan.feeLabel, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(
                      'Année ${plan.academicYear} • ${plan.installmentsCount} échéances',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label: plan.status.label, tone: planTone),
            ],
          ),
          const SizedBox(height: 12),
          TuitionProgressBar(progress: plan.progress, height: 7),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: <Widget>[
                Text(
                  'Payé : ${CurrencyFormatter.formatCents(plan.paidAmountCents)}',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: semantic.paymentValidated,
                  ),
                ),
                Text(
                  'Reste échelonné : ${CurrencyFormatter.formatCents(plan.remainingAmountCents)}',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          if (plan.isSuspended) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Échéancier temporairement suspendu par l’administration. Veuillez contacter le secrétariat.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.onWarningContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Aucune échéance ne correspond au filtre sélectionné.',
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            Column(
              children: <Widget>[
                for (int i = 0; i < items.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(height: 10),
                  _StudentInstallmentTile(
                    item: items[i],
                    now: now,
                    theme: theme,
                    semantic: semantic,
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _StudentInstallmentTile extends StatelessWidget {
  const _StudentInstallmentTile({
    required this.item,
    required this.now,
    required this.theme,
    required this.semantic,
  });

  final InstallmentItem item;
  final DateTime now;
  final ThemeData theme;
  final AppSemanticColors semantic;

  @override
  Widget build(BuildContext context) {
    final bool overdue = item.isOverdueAt(now);
    final bool dueToday = item.isDueTodayAt(now);

    final (String badgeText, StatusBadgeTone tone, Color accent) = item.isPaid
        ? ('Payée', StatusBadgeTone.success, semantic.paymentValidated)
        : overdue
        ? ('En retard', StatusBadgeTone.error, AppColors.error)
        : dueToday
        ? ('Aujourd’hui', StatusBadgeTone.warning, AppColors.warning)
        : item.isPartial
        ? ('Partiel', StatusBadgeTone.warning, AppColors.warning)
        : ('En attente', StatusBadgeTone.info, AppColors.secondary);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: overdue
            ? AppColors.errorContainer.withValues(alpha: 0.4)
            : AppColors.surfaceSubtle.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: overdue
              ? AppColors.error.withValues(alpha: 0.3)
              : AppColors.borderSubtle,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${item.sequenceNumber}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      item.label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Date limite : ${InstallmentScheduleHelper.formatDateKeyFr(item.dueDateKey)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: overdue
                            ? AppColors.error
                            : AppColors.textSecondary,
                        fontWeight: overdue ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label: badgeText, tone: tone),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: <Widget>[
                Text(
                  'Montant : ${CurrencyFormatter.formatCents(item.amountCents)}',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (item.isPaid)
                  Text(
                    item.paidAt != null
                        ? 'Réglée le ${AppDateFormatter.formatDate(item.paidAt!)}'
                        : 'Intégralement réglée',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: semantic.paymentValidated,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                else
                  Text(
                    'Reste : ${CurrencyFormatter.formatCents(item.remainingAmountCents)}',
                    style: AppTextStyles.amountSmall(
                      context,
                      color: overdue ? AppColors.error : AppColors.primary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
