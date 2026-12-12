import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/presentation/payment_providers.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/presentation/receipt_providers.dart';
import 'package:scolapay/features/receipts/presentation/receipt_viewer_screen.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

/// Tableau de bord personnel moderne de l'espace Étudiant.
class StudentDashboardScreen extends ConsumerWidget {
  const StudentDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppUser? user = ref.watch(currentUserProvider).value;
    final Student? student = ref.watch(currentStudentProfileProvider).value;
    final List<TuitionFee> fees =
        ref.watch(currentStudentTuitionFeesProvider).value ??
        const <TuitionFee>[];
    final List<Payment> payments =
        ref.watch(currentStudentPaymentsProvider).value ?? const <Payment>[];
    final List<Receipt> receipts =
        ref.watch(currentStudentReceiptsProvider).value ?? const <Receipt>[];
    final List<InstallmentItem> installments =
        ref.watch(currentStudentInstallmentsProvider).value ??
        const <InstallmentItem>[];
    final int unreadNotifs = ref.watch(unreadNotificationsCountProvider);

    final TuitionBalanceSummary summary = TuitionCalculator.compute(
      fees: fees,
      payments: payments,
    );

    final DateTime now = DateTime.now();
    final List<TuitionFee> activeFees = fees
        .where((TuitionFee f) => !f.isArchived)
        .toList(growable: false);
    final InstallmentItem? nextActiveInstallment = installments
        .where((InstallmentItem i) => i.isPayable)
        .firstOrNull;
    final TuitionFee? nextUnpaidFee = activeFees
        .where((TuitionFee f) => f.remainingAmountCents > 0)
        .firstOrNull;
    final int readyReceiptsCount = receipts
        .where((Receipt r) => r.isReady)
        .length;

    final List<Payment> recentPayments = payments.take(4).toList(
      growable: false,
    );
    final Map<String, Receipt> receiptMap = <String, Receipt>{
      for (final Receipt r in receipts) r.paymentId: r,
    };

    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    final String firstName =
        student?.firstName ??
        (user?.fullName.split(' ').first ?? 'Étudiant');

    return Scaffold(
      appBar: AppBar(
        leading: ShellDrawerScope.appBarLeading(context),
        actions: <Widget>[
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => context.push('/student/notifications'),
            icon: Badge(
              isLabelVisible: unreadNotifs > 0,
              label: Text('$unreadNotifs'),
              child: const Icon(Icons.notifications_none_rounded),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: 'Mon profil',
              onPressed: () => context.push('/student/profile'),
              icon: CircleAvatar(
                radius: 15,
                backgroundColor: AppColors.primaryContainer,
                child: Text(
                  student?.initials ??
                      (firstName.isNotEmpty ? firstName[0].toUpperCase() : 'E'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          AppPageContainer(
            maxWidth: 920,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Bonjour, $firstName',
                  style: theme.textTheme.headlineMedium,
                ),
                if (student != null) ...<Widget>[
                  const SizedBox(height: 10),
                  _StudentIdentityStrip(
                    studentNumber: student.studentNumber,
                    academicYear: student.academicYear,
                    program: student.program,
                  ),
                ],
                const SizedBox(height: 16),

                // Alerte automatique de paiement (3 alertes avant fin de mois + relance toutes les 6h)
                // S'arrête et disparaît instantanément dès que le paiement est réglé.
                if (nextActiveInstallment != null)
                  _StudentPaymentAlertBanner(
                    installment: nextActiveInstallment,
                    now: now,
                    onTap: () => context.go('/student/installments'),
                  ),

                // Carte principale de solde étudiant (style néobanque)
                HeroBalanceCard(
                  eyebrow: 'Reste à payer',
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
                        ? StatusBadgeTone.warning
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
                      label: 'Montant payé',
                      value: CurrencyFormatter.formatCents(
                        summary.paidAmountCents,
                      ),
                      highlight: true,
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Raccourcis synthétiques adaptatifs (2 colonnes ou 1 sur très petit écran)
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints c) {
                    final Widget feesKpi = KpiCard(
                      label: 'Frais actifs',
                      value: '${activeFees.length}',
                      icon: Icons.account_balance_wallet_outlined,
                      accentColor: AppColors.primary,
                      subtitle: summary.overdueFeesCount > 0
                          ? '${summary.overdueFeesCount} en retard'
                          : 'Voir le détail',
                      onTap: () => context.go('/student/tuition'),
                    );
                    final Widget receiptsKpi = KpiCard(
                      label: 'Reçus PDF',
                      value: '$readyReceiptsCount',
                      icon: Icons.picture_as_pdf_outlined,
                      accentColor: semantic.paymentValidated,
                      subtitle: 'Prêts à télécharger',
                      onTap: () => context.go('/student/receipts'),
                    );
                    if (c.maxWidth < 310) {
                      return Column(
                        children: <Widget>[
                          feesKpi,
                          const SizedBox(height: 10),
                          receiptsKpi,
                        ],
                      );
                    }
                    return Row(
                      children: <Widget>[
                        Expanded(child: feesKpi),
                        const SizedBox(width: 12),
                        Expanded(child: receiptsKpi),
                      ],
                    );
                  },
                ),

                if (nextActiveInstallment != null) ...<Widget>[
                  const SizedBox(height: 22),
                  SectionHeader(
                    title: 'Prochaine échéance',
                    trailing: TextButton(
                      onPressed: () => context.go('/student/installments'),
                      child: const Text('Voir l’échéancier'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (BuildContext context) {
                      final bool isOverdue = nextActiveInstallment.isOverdueAt(
                        now,
                      );
                      return SurfaceCard(
                        onTap: () => context.go('/student/installments'),
                        borderColor: isOverdue
                            ? theme.colorScheme.error.withValues(alpha: 0.35)
                            : null,
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: isOverdue
                                        ? AppColors.errorContainer
                                        : AppColors.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    isOverdue
                                        ? Icons.warning_amber_rounded
                                        : Icons.calendar_month_rounded,
                                    color: isOverdue
                                        ? AppColors.error
                                        : AppColors.secondary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        '${nextActiveInstallment.label} • ${nextActiveInstallment.feeLabel}',
                                        style: theme.textTheme.titleMedium,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Date limite : ${InstallmentScheduleHelper.formatDateKeyFr(nextActiveInstallment.dueDateKey)}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: isOverdue
                                                  ? AppColors.error
                                                  : AppColors.textSecondary,
                                              fontWeight: isOverdue
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 112,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: <Widget>[
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          CurrencyFormatter.formatCents(
                                            nextActiveInstallment
                                                .remainingAmountCents,
                                          ),
                                          style: AppTextStyles.amountMedium(
                                            context,
                                            color: isOverdue
                                                ? AppColors.error
                                                : AppColors.primary,
                                          ),
                                        ),
                                      ),
                                      if (isOverdue)
                                        Text(
                                          'En retard',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                              color: AppColors.error,
                                              fontWeight: FontWeight.w700,
                                              fontSize: 11.5,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            TuitionProgressBar(
                              progress: nextActiveInstallment.progress,
                              height: 6,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ] else if (nextUnpaidFee != null) ...<Widget>[
                  const SizedBox(height: 22),
                  const SectionHeader(title: 'Prochaine échéance'),
                  const SizedBox(height: 10),
                  Builder(
                    builder: (BuildContext context) {
                      final bool isOverdue = nextUnpaidFee.isOverdueAt(now);
                      return SurfaceCard(
                        onTap: () => context.go('/student/tuition'),
                        borderColor: isOverdue
                            ? theme.colorScheme.error.withValues(alpha: 0.35)
                            : null,
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: isOverdue
                                        ? AppColors.errorContainer
                                        : AppColors.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    isOverdue
                                        ? Icons.warning_amber_rounded
                                        : Icons.event_note_rounded,
                                    color: isOverdue
                                        ? AppColors.error
                                        : AppColors.secondary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        nextUnpaidFee.label,
                                        style: theme.textTheme.titleMedium,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Échéance : ${AppDateFormatter.formatDate(nextUnpaidFee.dueDate)}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: isOverdue
                                                  ? AppColors.error
                                                  : AppColors.textSecondary,
                                              fontWeight: isOverdue
                                                  ? FontWeight.w600
                                                  : FontWeight.w400,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 112,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: <Widget>[
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          CurrencyFormatter.formatCents(
                                            nextUnpaidFee.remainingAmountCents,
                                          ),
                                          style: AppTextStyles.amountMedium(
                                            context,
                                            color: isOverdue
                                                ? AppColors.error
                                                : AppColors.primary,
                                          ),
                                        ),
                                      ),
                                      if (isOverdue)
                                        Text(
                                          'En retard',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: AppColors.error,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 11.5,
                                              ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            TuitionProgressBar(
                              progress: nextUnpaidFee.progress,
                              height: 6,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],

                const SizedBox(height: 24),
                SectionHeader(
                  title: 'Derniers paiements',
                  count: payments.length,
                  trailing: TextButton(
                    onPressed: () => context.go('/student/payments'),
                    child: const Text('Historique'),
                  ),
                ),
                const SizedBox(height: 10),
                if (recentPayments.isEmpty)
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 28,
                    ),
                    child: Column(
                      children: <Widget>[
                        const Icon(
                          Icons.payments_outlined,
                          size: 32,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Aucun paiement enregistré pour le moment.',
                          style: theme.textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  )
                else
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      children: <Widget>[
                        for (
                          int i = 0;
                          i < recentPayments.length;
                          i++
                        ) ...<Widget>[
                          if (i > 0)
                            const Divider(indent: 70, endIndent: 16, height: 1),
                          Builder(
                            builder: (BuildContext context) {
                              final Payment payment = recentPayments[i];
                              final Receipt? receipt = receiptMap[payment.id];
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: <Widget>[
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: payment.isValidated
                                            ? semantic.paymentValidatedContainer
                                            : AppColors.surfaceSubtle,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        payment.isValidated
                                            ? Icons.check_rounded
                                            : Icons.close_rounded,
                                        color: payment.isValidated
                                            ? semantic.paymentValidated
                                            : AppColors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            CurrencyFormatter.formatCents(
                                              payment.amountCents,
                                            ),
                                            style: AppTextStyles.amountMedium(
                                              context,
                                              color: payment.isValidated
                                                  ? semantic.paymentValidated
                                                  : AppColors.textMuted,
                                              strikethrough:
                                                  payment.isCancelled,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${payment.method.label} • ${AppDateFormatter.formatDate(payment.paidAt)}',
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (payment.isValidated &&
                                        receipt != null &&
                                        receipt.isReady)
                                      IconButton.filledTonal(
                                        tooltip: 'Voir le reçu PDF',
                                        style: IconButton.styleFrom(
                                          backgroundColor:
                                              AppColors.secondaryContainer,
                                          foregroundColor: AppColors.secondary,
                                        ),
                                        onPressed: () {
                                          Navigator.of(context).push(
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  ReceiptViewerScreen(
                                                    receipt: receipt,
                                                  ),
                                            ),
                                          );
                                        },
                                        icon: const Icon(
                                          Icons.picture_as_pdf_rounded,
                                          size: 20,
                                        ),
                                      )
                                    else
                                      StatusBadge(
                                        label: payment.status.label,
                                        tone: payment.isValidated
                                            ? StatusBadgeTone.success
                                            : StatusBadgeTone.neutral,
                                      ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ],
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

/// Carte compacte et alignée présentant le matricule, l'année scolaire et la filière
/// de l'étudiant sans empilement anarchique de pilules sur mobile.
class _StudentIdentityStrip extends StatelessWidget {
  const _StudentIdentityStrip({
    required this.studentNumber,
    required this.academicYear,
    this.program,
  });

  final String studentNumber;
  final String academicYear;
  final String? program;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool hasProgram = program != null && program!.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderCard),
        boxShadow: AppShadows.cardSoft,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Ligne 1 : Matricule à gauche + Année scolaire à droite
          Row(
            children: <Widget>[
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.badge_outlined,
                  size: 15,
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  studentNumber,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.irisYellowSoft,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: AppColors.irisYellow.withValues(alpha: 0.65),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.calendar_today_rounded,
                      size: 11.5,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      academicYear,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (hasProgram) ...<Widget>[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 9),
              child: Divider(height: 1, color: AppColors.borderSubtle),
            ),
            // Ligne 2 : Filière pleine largeur bien alignée
            Row(
              children: <Widget>[
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.school_outlined,
                    size: 15,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    program!.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Bandeau d'alerte automatique affiché côté Étudiant (Web & Mobile) :
/// - Alerte 1/3 (J-10 à J-6), Alerte 2/3 (J-5 à J-1), Alerte 3/3 (J0),
/// - Alerte urgente toutes les 6h si toujours impayé après les 3 alertes.
/// Disparaît instantanément dès que le paiement est validé.
class _StudentPaymentAlertBanner extends StatelessWidget {
  const _StudentPaymentAlertBanner({
    required this.installment,
    required this.now,
    required this.onTap,
  });

  final InstallmentItem installment;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (installment.isPaid || installment.remainingAmountCents <= 0) {
      return const SizedBox.shrink();
    }

    final DateTime due = InstallmentScheduleHelper.fromDateKey(
      installment.dueDateKey,
    );
    final DateTime todayMidnight = DateTime(now.year, now.month, now.day);
    final DateTime dueMidnight = DateTime(due.year, due.month, due.day);
    final int diffDays = dueMidnight.difference(todayMidnight).inDays;

    if (diffDays > 10) {
      return const SizedBox.shrink();
    }

    final bool isUrgentSixHour = diffDays < 0;
    final bool isThirdAlert = diffDays == 0;
    final bool isSecondAlert = diffDays >= 1 && diffDays <= 5;

    final String badgeText = isUrgentSixHour
        ? 'ALERTE URGENTE • TOUTES LES 6H'
        : isThirdAlert
        ? 'DERNIÈRE ALERTE 3 / 3'
        : isSecondAlert
        ? 'ALERTE PAIEMENT 2 / 3'
        : 'ALERTE PAIEMENT 1 / 3';

    final String dueFr = InstallmentScheduleHelper.formatDateKeyFr(
      installment.dueDateKey,
    );
    final String amountFr = CurrencyFormatter.formatCents(
      installment.remainingAmountCents,
    );

    final String message = isUrgentSixHour
        ? '${installment.label} échue depuis le $dueFr ($amountFr). Relance automatique toutes les 6 heures jusqu’au règlement.'
        : isThirdAlert
        ? '${installment.label} attendue aujourd’hui ($dueFr) : $amountFr à régler pour éviter les alertes toutes les 6 heures.'
        : '${installment.label} à régler avant le $dueFr ($amountFr). Les alertes s’arrêteront automatiquement dès le paiement.';

    final Color bgColor = isUrgentSixHour
        ? const Color(0xFFFEF2F2)
        : isThirdAlert
        ? const Color(0xFFFFF7ED)
        : AppColors.irisYellowSoft;
    final Color borderColor = isUrgentSixHour
        ? const Color(0xFFFCA5A5)
        : isThirdAlert
        ? const Color(0xFFFDBA74)
        : AppColors.irisYellow;
    final Color accentColor = isUrgentSixHour
        ? AppColors.error
        : isThirdAlert
        ? const Color(0xFFC2410C)
        : AppColors.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1.3),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isUrgentSixHour
                      ? Icons.notifications_active_rounded
                      : Icons.alarm_rounded,
                  size: 20,
                  color: accentColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      message,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: accentColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
