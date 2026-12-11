import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

/// Espace Étudiant : consultation moderne des frais de scolarité et du reste à payer.
class StudentTuitionScreen extends ConsumerWidget {
  const StudentTuitionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<TuitionFee>> feesAsync = ref.watch(
      currentStudentTuitionFeesProvider,
    );
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: ShellDrawerScope.appBarLeading(context),
        title: const Text('Mes frais de scolarité'),
      ),
      body: feesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(error).message,
          onRetry: () => ref.invalidate(currentStudentTuitionFeesProvider),
        ),
        data: (List<TuitionFee> allFees) {
          final List<TuitionFee> activeFees = allFees
              .where((TuitionFee f) => !f.isArchived)
              .toList(growable: false);

          if (activeFees.isEmpty) {
            return const EmptyStateView(
              icon: Icons.account_balance_wallet_outlined,
              title: 'Aucun frais de scolarité enregistré',
              subtitle:
                  'Vos frais de scolarité et échéances s’afficheront ici dès leur saisie par l’administration.',
            );
          }

          final TuitionBalanceSummary summary = TuitionCalculator.compute(
            fees: activeFees,
          );
          final DateTime now = DateTime.now();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: <Widget>[
              AppPageContainer(
                maxWidth: 920,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    // Carte héro synthèse scolarité
                    HeroBalanceCard(
                      eyebrow: 'Synthèse de scolarité',
                      headlineValue: CurrencyFormatter.formatCents(
                        summary.remainingAmountCents,
                      ),
                      progress: summary.completionRate,
                      progressLabel:
                          '${(summary.completionRate * 100).round()} % réglé',
                      badge: StatusBadge(
                        label: summary.overallStatus.label,
                        tone: summary.overallStatus == TuitionStatus.paid
                            ? StatusBadgeTone.success
                            : summary.overdueFeesCount > 0
                            ? StatusBadgeTone.error
                            : StatusBadgeTone.info,
                        onDark: true,
                      ),
                      metrics: <HeroMetricItem>[
                        HeroMetricItem(
                          label: 'Montant total',
                          value: CurrencyFormatter.formatCents(
                            summary.totalAmountCents,
                          ),
                        ),
                        HeroMetricItem(
                          label: 'Déjà payé',
                          value: CurrencyFormatter.formatCents(
                            summary.paidAmountCents,
                          ),
                          highlight: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SectionHeader(
                      title: 'Détail des frais',
                      count: activeFees.length,
                    ),
                    const SizedBox(height: 12),
                    ...activeFees.map((TuitionFee fee) {
                      final bool overdue = fee.isOverdueAt(now);
                      final StatusBadgeTone tone = switch (fee.status) {
                        TuitionStatus.paid => StatusBadgeTone.success,
                        TuitionStatus.partial => overdue
                            ? StatusBadgeTone.error
                            : StatusBadgeTone.warning,
                        TuitionStatus.unpaid => overdue
                            ? StatusBadgeTone.error
                            : StatusBadgeTone.neutral,
                      };
                      final String badgeLabel = overdue
                          ? 'En retard'
                          : fee.status.label;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: SurfaceCard(
                          borderColor: overdue
                              ? theme.colorScheme.error.withValues(alpha: 0.3)
                              : null,
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: fee.status == TuitionStatus.paid
                                          ? semantic.paymentValidatedContainer
                                          : overdue
                                          ? AppColors.errorContainer
                                          : AppColors.primaryContainer,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      fee.status == TuitionStatus.paid
                                          ? Icons.check_circle_outline_rounded
                                          : overdue
                                          ? Icons.warning_amber_rounded
                                          : Icons
                                                .account_balance_wallet_outlined,
                                      size: 20,
                                      color: fee.status == TuitionStatus.paid
                                          ? semantic.paymentValidated
                                          : overdue
                                          ? AppColors.error
                                          : AppColors.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          fee.label,
                                          style: theme.textTheme.titleMedium,
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          'Année ${fee.academicYear} • Échéance : ${AppDateFormatter.formatDate(fee.dueDate)}',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  StatusBadge(label: badgeLabel, tone: tone),
                                ],
                              ),
                              const SizedBox(height: 16),
                              TuitionProgressBar(
                                progress: fee.progress,
                                height: 7,
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceSubtle.withValues(
                                    alpha: 0.7,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: _FeeMetric(
                                        label: 'Total',
                                        value: CurrencyFormatter.formatCents(
                                          fee.totalAmountCents,
                                        ),
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Expanded(
                                      child: _FeeMetric(
                                        label: 'Payé',
                                        value: CurrencyFormatter.formatCents(
                                          fee.paidAmountCents,
                                        ),
                                        color: semantic.paymentValidated,
                                      ),
                                    ),
                                    Expanded(
                                      child: _FeeMetric(
                                        label: 'Reste à payer',
                                        value: CurrencyFormatter.formatCents(
                                          fee.remainingAmountCents,
                                        ),
                                        color: fee.remainingAmountCents > 0
                                            ? AppColors.primary
                                            : semantic.paymentValidated,
                                        alignEnd: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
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

class _FeeMetric extends StatelessWidget {
  const _FeeMetric({
    required this.label,
    required this.value,
    required this.color,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
          child: Text(
            value,
            style: AppTextStyles.amountSmall(context, color: color),
          ),
        ),
      ],
    );
  }
}
