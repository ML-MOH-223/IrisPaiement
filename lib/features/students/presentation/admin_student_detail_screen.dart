import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/domain/installment_repository.dart';
import 'package:scolapay/features/installments/presentation/installment_dialogs.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/domain/payment_repository.dart';
import 'package:scolapay/features/payments/presentation/payment_providers.dart';
import 'package:scolapay/features/payments/presentation/record_payment_dialog.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/presentation/receipt_providers.dart';
import 'package:scolapay/features/receipts/presentation/receipt_viewer_screen.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_dialogs.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_dialogs.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

/// Espace Administration Web : dossier 360° Master-Detail d'un étudiant.
class AdminStudentDetailScreen extends ConsumerStatefulWidget {
  const AdminStudentDetailScreen({
    super.key,
    required this.studentId,
  });

  final String studentId;

  @override
  ConsumerState<AdminStudentDetailScreen> createState() =>
      _AdminStudentDetailScreenState();
}

class _AdminStudentDetailScreenState
    extends ConsumerState<AdminStudentDetailScreen> {
  String? _retryingPaymentId;
  int _selectedTab = 0;

  Future<void> _setInstallmentAuthorization(
    Student student,
    InstallmentAuthorizationStatus targetStatus,
  ) async {
    final bool authorizing =
        targetStatus == InstallmentAuthorizationStatus.authorized;
    final String? reason = await showReasonDialog(
      context,
      title: authorizing
          ? 'Autoriser le paiement en échéances ?'
          : 'Refuser le paiement en échéances ?',
      description: authorizing
          ? 'L’administration pourra créer des échéanciers personnalisés sur les frais de ${student.fullName}. Cette décision est historisée.'
          : 'Aucun nouvel échéancier ne pourra être créé pour ${student.fullName}. Les échéanciers déjà en cours restent consultables.',
      confirmLabel: authorizing ? 'Autoriser' : 'Refuser',
      isDestructive: !authorizing,
    );
    if (reason == null || !mounted) {
      return;
    }

    try {
      await ref
          .read(installmentRepositoryProvider)
          .setStudentInstallmentAuthorization(
            studentId: student.id,
            status: targetStatus,
            reason: reason,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              authorizing
                  ? 'Paiement en plusieurs échéances autorisé.'
                  : 'Autorisation d’échelonnement refusée.',
            ),
          ),
        );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    }
  }

  Future<void> _changePlanStatus(
    InstallmentPlan plan,
    InstallmentPlanStatusAction action,
  ) async {
    final (String title, String desc, String btn, bool destructive) =
        switch (action) {
          InstallmentPlanStatusAction.suspend => (
            'Suspendre cet échéancier ?',
            'Les rappels automatiques seront mis en pause et aucun paiement ne pourra être enregistré sur ce plan tant qu’il est suspendu.',
            'Suspendre',
            false,
          ),
          InstallmentPlanStatusAction.resume => (
            'Réactiver cet échéancier ?',
            'Les rappels automatiques et l’enregistrement des paiements par échéance reprendront.',
            'Réactiver',
            false,
          ),
          InstallmentPlanStatusAction.close => (
            'Clôturer définitivement cet échéancier ?',
            'L’historique financier reste conservé et le frais repasse en règlement libre.',
            'Clôturer',
            true,
          ),
        };

    final String? reason = await showReasonDialog(
      context,
      title: title,
      description: desc,
      confirmLabel: btn,
      isDestructive: destructive,
    );
    if (reason == null || !mounted) {
      return;
    }

    try {
      await ref
          .read(installmentRepositoryProvider)
          .setInstallmentPlanStatus(
            planId: plan.id,
            action: action,
            reason: reason,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Statut de l’échéancier mis à jour.')),
        );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    }
  }

  Future<void> _toggleFeeArchive(TuitionFee fee) async {
    final bool targetArchive = !fee.isArchived;
    final String? reason = await showReasonDialog(
      context,
      title: targetArchive
          ? 'Archiver ce frais de scolarité ?'
          : 'Réactiver ce frais de scolarité ?',
      description: targetArchive
          ? 'Un frais archivé n’accepte plus aucun nouveau paiement et reste conservé dans l’historique.'
          : 'La réactivation sera enregistrée dans le journal d’audit (lifecycle_logs) et autorisera à nouveau les paiements.',
      confirmLabel: targetArchive ? 'Archiver' : 'Réactiver',
    );
    if (reason == null || !mounted) {
      return;
    }
    try {
      await ref
          .read(tuitionRepositoryProvider)
          .setArchiveState(
            feeId: fee.id,
            archive: targetArchive,
            reason: reason,
          );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            targetArchive
                ? 'Frais archivé avec succès.'
                : 'Frais réactivé et journalisé avec succès.',
          ),
        ),
      );
    } on AppFailure catch (failure) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(failure.message)),
      );
    }
  }

  Future<void> _recordPayment(
    Student student,
    List<TuitionFee> fees, {
    TuitionFee? preselectedFee,
    InstallmentItem? preselectedInstallment,
  }) async {
    final RecordPaymentResult? result = await showRecordPaymentDialog(
      context,
      ref: ref,
      students: <Student>[student],
      allFees: fees,
      preselectedStudent: student,
      preselectedFee: preselectedFee,
      preselectedInstallment: preselectedInstallment,
    );
    if (result == null || !mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.receiptStatus == ReceiptStatus.ready
              ? 'Paiement enregistré et reçu PDF généré.'
              : 'Paiement enregistré (statut reçu : ${result.receiptStatus.label}).',
        ),
      ),
    );
  }

  Future<void> _cancelPayment(Payment payment) async {
    final String? reason = await showReasonDialog(
      context,
      title: 'Annuler ce paiement ?',
      description:
          'Le paiement ${payment.reference} (${CurrencyFormatter.formatCents(payment.amountCents)}) sera annulé et son reçu sera invalidé.',
      confirmLabel: 'Annuler le paiement',
      isDestructive: true,
    );
    if (reason == null || !mounted) {
      return;
    }
    try {
      await ref
          .read(paymentRepositoryProvider)
          .cancelPayment(paymentId: payment.id, reason: reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Paiement annulé avec succès.')),
        );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    }
  }

  Future<void> _sendReminder(TuitionFee fee) async {
    try {
      await ref
          .read(notificationRepositoryProvider)
          .sendPaymentReminder(tuitionFeeId: fee.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Rappel de paiement envoyé à l’étudiant.'),
          ),
        );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    }
  }

  Future<void> _retryReceipt(String paymentId) async {
    setState(() => _retryingPaymentId = paymentId);
    try {
      final ReceiptStatus status = await ref
          .read(receiptRepositoryProvider)
          .retryReceiptGeneration(paymentId: paymentId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == ReceiptStatus.ready
                  ? 'Reçu PDF régénéré avec succès.'
                  : 'Statut du reçu : ${status.label}.',
            ),
          ),
        );
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _retryingPaymentId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<Student?> studentAsync = ref.watch(
      studentByIdProvider(widget.studentId),
    );
    final AsyncValue<List<TuitionFee>> feesAsync = ref.watch(
      studentTuitionFeesByIdProvider(widget.studentId),
    );
    final AsyncValue<List<InstallmentPlan>> plansAsync = ref.watch(
      studentInstallmentPlansByIdProvider(widget.studentId),
    );
    final AsyncValue<List<InstallmentItem>> installmentsAsync = ref.watch(
      studentInstallmentsByIdProvider(widget.studentId),
    );
    final AsyncValue<List<Payment>> paymentsAsync = ref.watch(
      studentPaymentsByIdProvider(widget.studentId),
    );
    final AsyncValue<List<Receipt>> receiptsAsync = ref.watch(
      studentReceiptsByIdProvider(widget.studentId),
    );
    final AppUser? currentAdmin = ref.watch(currentUserProvider).value;

    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final DateTime now = DateTime.now();

    return studentAsync.when(
      loading: () => const Scaffold(
        backgroundColor: AdminWebColors.canvasBg,
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (Object err, StackTrace _) => Scaffold(
        backgroundColor: AdminWebColors.canvasBg,
        body: ErrorStateView(
          message: FirebaseErrorMapper.fromException(err).message,
        ),
      ),
      data: (Student? student) {
        if (student == null) {
          return Scaffold(
            backgroundColor: AdminWebColors.canvasBg,
            body: AdminWebContainer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AdminWebPageHeader(
                    breadcrumb: 'ÉTUDIANTS • DOSSIER',
                    title: 'Étudiant introuvable',
                    onBack: () => context.pop(),
                  ),
                  const SurfaceCard(
                    padding: EdgeInsets.all(36),
                    child: EmptyStateView(
                      icon: Icons.person_off_outlined,
                      title: 'Étudiant introuvable',
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        final List<TuitionFee> fees = feesAsync.value ?? const <TuitionFee>[];
        final List<InstallmentPlan> plans =
            plansAsync.value ?? const <InstallmentPlan>[];
        final List<InstallmentItem> studentInstallments =
            installmentsAsync.value ?? const <InstallmentItem>[];
        final List<Payment> payments =
            paymentsAsync.value ?? const <Payment>[];
        final List<Receipt> receipts =
            receiptsAsync.value ?? const <Receipt>[];
        final TuitionBalanceSummary summary = TuitionCalculator.compute(
          fees: fees,
        );

        final Map<String, List<InstallmentItem>> itemsByPlan =
            <String, List<InstallmentItem>>{};
        for (final InstallmentItem item in studentInstallments) {
          if (!item.isSuperseded) {
            itemsByPlan
                .putIfAbsent(item.planId, () => <InstallmentItem>[])
                .add(item);
          }
        }
        for (final List<InstallmentItem> list in itemsByPlan.values) {
          list.sort(
            (InstallmentItem a, InstallmentItem b) =>
                a.sequenceNumber.compareTo(b.sequenceNumber),
          );
        }

        final Map<String, TuitionFee> feeById = <String, TuitionFee>{
          for (final TuitionFee f in fees) f.id: f,
        };

        final StatusBadgeTone authTone =
            switch (student.installmentAuthorizationStatus) {
              InstallmentAuthorizationStatus.authorized =>
                StatusBadgeTone.success,
              InstallmentAuthorizationStatus.refused => StatusBadgeTone.error,
              InstallmentAuthorizationStatus.notAuthorized =>
                StatusBadgeTone.neutral,
            };

        final Map<String, InstallmentPlan> activePlanByFeeId =
            <String, InstallmentPlan>{
              for (final InstallmentPlan p in plans)
                if (p.isActive || p.isSuspended) p.tuitionFeeId: p,
            };

        // Prochaine échéance payable (tous plans actifs confondus) pour action 1 clic
        InstallmentItem? nextPayableInstallment;
        TuitionFee? nextPayableFee;
        for (final InstallmentPlan p in plans.where(
          (InstallmentPlan p) => p.isActive,
        )) {
          final List<InstallmentItem> items =
              itemsByPlan[p.id] ?? const <InstallmentItem>[];
          for (final InstallmentItem item in items) {
            if (item.isPayable) {
              nextPayableInstallment = item;
              nextPayableFee = feeById[p.tuitionFeeId];
              break;
            }
          }
          if (nextPayableInstallment != null) {
            break;
          }
        }

        final Widget leftProfileRail = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // 1. Carte Identité + Statut Échéances intégrée (compacte sans scroll)
            SurfaceCard(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          student.initials,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppColors.irisYellow,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              student.fullName,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              student.studentNumber,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.secondary,
                                fontWeight: FontWeight.w700,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      TableCircleIconButton(
                        icon: Icons.edit_outlined,
                        tooltip: 'Modifier la fiche étudiant',
                        color: AppColors.primary,
                        onPressed: () => showEditStudentDialog(
                          context,
                          ref: ref,
                          student: student,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  const SizedBox(height: 9),
                  _InfoRow(
                    icon: Icons.mail_outline_rounded,
                    label: student.email,
                  ),
                  if (student.phone != null &&
                      student.phone!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 5),
                    _InfoRow(
                      icon: Icons.phone_outlined,
                      label: student.phone!,
                    ),
                  ],
                  const SizedBox(height: 5),
                  _InfoRow(
                    icon: Icons.school_outlined,
                    label:
                        '${student.academicYear}${student.program != null && student.program!.isNotEmpty ? ' • ${student.program}' : ''}',
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      const Icon(
                        Icons.calendar_month_outlined,
                        size: 15,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Échéances',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      StatusBadge(
                        label: student.installmentAuthorizationStatus.label,
                        tone: authTone,
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          foregroundColor: student.isInstallmentAuthorized
                              ? AppColors.error
                              : semantic.paymentValidated,
                        ),
                        onPressed: () => _setInstallmentAuthorization(
                          student,
                          student.isInstallmentAuthorized
                              ? InstallmentAuthorizationStatus.refused
                              : InstallmentAuthorizationStatus.authorized,
                        ),
                        child: Text(
                          student.isInstallmentAuthorized
                              ? 'Refuser'
                              : 'Autoriser',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // 2. Carte Synthèse Financière Navy + Action 1 clic sur prochaine échéance
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: AppGradients.heroNavy,
                borderRadius: BorderRadius.circular(18),
                boxShadow: AppShadows.cardElevated,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'SOLDE RESTANT DÛ',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.68),
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                        ),
                      ),
                      StatusBadge(
                        label: '${(summary.completionRate * 100).round()} %',
                        tone: StatusBadgeTone.success,
                        onDark: true,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    CurrencyFormatter.formatCents(summary.remainingAmountCents),
                    style: AppTextStyles.amountHero(
                      context,
                      color: Colors.white,
                    ).copyWith(fontSize: 25),
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: summary.completionRate,
                      minHeight: 5,
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.irisYellow,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Total facturé',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.65),
                                fontSize: 11,
                              ),
                            ),
                            Text(
                              CurrencyFormatter.formatCents(
                                summary.totalAmountCents,
                              ),
                              style: AppTextStyles.amountSmall(
                                context,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            Text(
                              'Total payé',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.65),
                                fontSize: 11,
                              ),
                            ),
                            Text(
                              CurrencyFormatter.formatCents(
                                summary.paidAmountCents,
                              ),
                              style: AppTextStyles.amountSmall(
                                context,
                                color: AppColors.successBright,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (nextPayableInstallment != null &&
                      nextPayableFee != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.irisYellow.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                const Text(
                                  'PROCHAINE ÉCHÉANCE',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                    color: AppColors.irisYellow,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${InstallmentScheduleHelper.formatDateKeyFr(nextPayableInstallment.dueDateKey)} • ${CurrencyFormatter.formatCents(nextPayableInstallment.remainingAmountCents)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          TablePillActionButton(
                            label: 'Encaisser',
                            backgroundColor: AppColors.irisYellow,
                            hoverColor: const Color(0xFFFFD84D),
                            onPressed: () => _recordPayment(
                              student,
                              fees,
                              preselectedFee: nextPayableFee,
                              preselectedInstallment: nextPayableInstallment,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );

        final int safeTab = _selectedTab.clamp(0, 2);

        final Widget tabBar = Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderSubtle),
            boxShadow: AppShadows.cardSoft,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                _DetailTabPill(
                  label: 'Scolarité & Échéances (${fees.length})',
                  icon: Icons.account_balance_wallet_outlined,
                  selected: safeTab == 0,
                  onTap: () => setState(() => _selectedTab = 0),
                ),
                const SizedBox(width: 4),
                _DetailTabPill(
                  label: 'Paiements (${payments.length})',
                  icon: Icons.payments_outlined,
                  selected: safeTab == 1,
                  onTap: () => setState(() => _selectedTab = 1),
                ),
                const SizedBox(width: 4),
                _DetailTabPill(
                  label: 'Reçus (${receipts.length})',
                  icon: Icons.receipt_long_outlined,
                  selected: safeTab == 2,
                  onTap: () => setState(() => _selectedTab = 2),
                ),
              ],
            ),
          ),
        );

        final Widget tabContent = AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: KeyedSubtree(
            key: ValueKey<int>(safeTab),
            child: safeTab == 0
                ? _buildFeesSection(
                    context,
                    student: student,
                    fees: fees,
                    activePlanByFeeId: activePlanByFeeId,
                    itemsByPlan: itemsByPlan,
                    now: now,
                  )
                : safeTab == 1
                ? _buildPaymentsSection(context, payments: payments)
                : _buildReceiptsSection(context, receipts: receipts),
          ),
        );

        final Widget pageHeader = AdminWebPageHeader(
          breadcrumb: 'ÉTUDIANTS • DOSSIER',
          title: student.fullName,
          subtitle:
              '${student.studentNumber} • ${student.academicYear}${student.program != null && student.program!.isNotEmpty ? ' • ${student.program}' : ''}',
          onBack: () => context.pop(),
          actions: <Widget>[
            ScolaPayPillButton(
              label: 'Nouveau frais',
              icon: Icons.add_rounded,
              variant: ScolaPayPillVariant.irisGold,
              compact: true,
              height: 40,
              onPressed: currentAdmin == null
                  ? null
                  : () => showCreateTuitionFeeDialog(
                      context,
                      ref: ref,
                      student: student,
                      adminUid: currentAdmin.uid,
                    ),
            ),
            const SizedBox(width: 10),
            ScolaPayPillButton(
              label: 'Enregistrer paiement',
              icon: Icons.add_card_rounded,
              variant: ScolaPayPillVariant.primary,
              compact: true,
              height: 40,
              onPressed: () => _recordPayment(
                student,
                fees,
                preselectedFee: nextPayableFee,
                preselectedInstallment: nextPayableInstallment,
              ),
            ),
          ],
        );

        return Scaffold(
          backgroundColor: AdminWebColors.canvasBg,
          body: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints viewport) {
              final bool fixedDesktopFrame =
                  viewport.maxWidth >= 1020 && viewport.maxHeight >= 520;

              if (fixedDesktopFrame) {
                return AdminWebContainer(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      pageHeader,
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            SizedBox(width: 316, child: leftProfileRail),
                            const SizedBox(width: 20),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  tabBar,
                                  const SizedBox(height: 12),
                                  Expanded(
                                    child: ClipRect(child: tabContent),
                                  ),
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

              return ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: <Widget>[
                  AdminWebContainer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        pageHeader,
                        leftProfileRail,
                        const SizedBox(height: 16),
                        tabBar,
                        const SizedBox(height: 12),
                        tabContent,
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildFeesSection(
    BuildContext context, {
    required Student student,
    required List<TuitionFee> fees,
    required Map<String, InstallmentPlan> activePlanByFeeId,
    required Map<String, List<InstallmentItem>> itemsByPlan,
    required DateTime now,
  }) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    if (fees.isEmpty) {
      return const SurfaceCard(
        padding: EdgeInsets.all(36),
        child: EmptyStateView(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Aucun frais créé',
          subtitle:
              'Cliquez sur « Nouveau frais » en haut à droite pour définir la scolarité et sa formule (1×, 3×, 7× ou 10×).',
        ),
      );
    }

    return Column(
      children: <Widget>[
        for (int i = 0; i < fees.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 14),
          Builder(
            builder: (BuildContext context) {
              final TuitionFee fee = fees[i];
              final bool overdue = !fee.isArchived && fee.isOverdueAt(now);
              final InstallmentPlan? plan = activePlanByFeeId[fee.id];
              final List<InstallmentItem> planItems = plan != null
                  ? (itemsByPlan[plan.id] ?? const <InstallmentItem>[])
                  : const <InstallmentItem>[];

              return SurfaceCard(
                borderColor: overdue
                    ? theme.colorScheme.error.withValues(alpha: 0.3)
                    : null,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // En-tête épuré du frais + actions principales sans encombrement
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                fee.label,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Année ${fee.academicYear} • Échéance ${AppDateFormatter.formatDate(fee.dueDate)}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            if (plan != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.irisYellowSoft,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: AppColors.irisYellow.withValues(
                                      alpha: 0.7,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  'Formule ${plan.installmentsCount}×',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                            StatusBadge(
                              label: fee.isArchived
                                  ? 'Archivé'
                                  : overdue
                                  ? 'En retard'
                                  : fee.status.label,
                              tone: fee.isArchived
                                  ? StatusBadgeTone.neutral
                                  : overdue
                                  ? StatusBadgeTone.error
                                  : fee.status == TuitionStatus.paid
                                  ? StatusBadgeTone.success
                                  : StatusBadgeTone.warning,
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Plus d’actions',
                              icon: const Icon(
                                Icons.more_horiz_rounded,
                                size: 20,
                                color: AppColors.textMuted,
                              ),
                              onSelected: (String value) {
                                switch (value) {
                                  case 'reminder':
                                    _sendReminder(fee);
                                  case 'edit':
                                    showEditTuitionFeeDialog(
                                      context,
                                      ref: ref,
                                      fee: fee,
                                    );
                                  case 'archive':
                                    _toggleFeeArchive(fee);
                                  case 'audit':
                                    showTuitionLifecycleLogsSheet(
                                      context,
                                      fee: fee,
                                    );
                                }
                              },
                              itemBuilder: (BuildContext context) =>
                                  <PopupMenuEntry<String>>[
                                    if (!fee.isArchived &&
                                        fee.remainingAmountCents > 0)
                                      const PopupMenuItem<String>(
                                        value: 'reminder',
                                        child: Text('Envoyer un rappel'),
                                      ),
                                    if (!fee.isArchived)
                                      const PopupMenuItem<String>(
                                        value: 'edit',
                                        child: Text('Modifier le frais'),
                                      ),
                                    PopupMenuItem<String>(
                                      value: 'archive',
                                      child: Text(
                                        fee.isArchived
                                            ? 'Réactiver le frais'
                                            : 'Archiver le frais',
                                      ),
                                    ),
                                    const PopupMenuItem<String>(
                                      value: 'audit',
                                      child: Text('Journal d’audit'),
                                    ),
                                  ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TuitionProgressBar(progress: fee.progress, height: 6),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          'Payé ${CurrencyFormatter.formatCents(fee.paidAmountCents)} / ${CurrencyFormatter.formatCents(fee.totalAmountCents)}',
                          style: AppTextStyles.amountSmall(
                            context,
                            color: semantic.paymentValidated,
                          ),
                        ),
                        Text(
                          'Reste ${CurrencyFormatter.formatCents(fee.remainingAmountCents)}',
                          style: AppTextStyles.amountSmall(
                            context,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),

                    // Si le frais N'A PAS d'échéancier : 2 actions simples en 1 clic
                    if (plan == null &&
                        !fee.isArchived &&
                        fee.remainingAmountCents > 0) ...<Widget>[
                      const SizedBox(height: 14),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          TablePillActionButton(
                            label: 'Encaisser',
                            onPressed: () => _recordPayment(
                              student,
                              fees,
                              preselectedFee: fee,
                            ),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              shape: const StadiumBorder(),
                              minimumSize: const Size(0, 34),
                            ),
                            onPressed: () async {
                              if (!student.isInstallmentAuthorized) {
                                try {
                                  await ref
                                      .read(installmentRepositoryProvider)
                                      .setStudentInstallmentAuthorization(
                                        studentId: student.id,
                                        status: InstallmentAuthorizationStatus
                                            .authorized,
                                        reason:
                                            'Autorisation automatique pour choisir une formule 3×/7×/10×.',
                                      );
                                } on AppFailure catch (failure) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(failure.message)),
                                    );
                                  }
                                  return;
                                }
                              }
                              if (!context.mounted) {
                                return;
                              }
                              final bool created =
                                  await showCreateInstallmentPlanDialog(
                                    context,
                                    ref: ref,
                                    student: student,
                                    fee: fee,
                                  );
                              if (created && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Échéancier créé avec calcul automatique.',
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(
                              Icons.calendar_month_outlined,
                              size: 16,
                            ),
                            label: const Text('Définir 3× / 7× / 10×'),
                          ),
                        ],
                      ),
                    ],

                    // Si le frais DISPOSE d'un échéancier actif : grille 2 colonnes intégrée directement !
                    if (plan != null && planItems.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          const Icon(
                            Icons.calendar_month_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Calendrier des mensualités (${planItems.where((InstallmentItem e) => e.isPaid).length}/${planItems.length} payées)',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          if (plan.isEditable)
                            TableCircleIconButton(
                              icon: Icons.edit_outlined,
                              tooltip: 'Modifier l’échéancier',
                              color: AppColors.primary,
                              onPressed: () async {
                                final bool ok =
                                    await showEditInstallmentPlanDialog(
                                      context,
                                      ref: ref,
                                      plan: plan,
                                      existingInstallments: planItems,
                                    );
                                if (ok && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Échéancier mis à jour et historisé.',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          const SizedBox(width: 6),
                          TableCircleIconButton(
                            icon: plan.isActive
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            tooltip: plan.isActive ? 'Suspendre' : 'Réactiver',
                            color: const Color(0xFFB45309),
                            onPressed: () => _changePlanStatus(
                              plan,
                              plan.isActive
                                  ? InstallmentPlanStatusAction.suspend
                                  : InstallmentPlanStatusAction.resume,
                            ),
                          ),
                          const SizedBox(width: 6),
                          TableCircleIconButton(
                            icon: Icons.history_rounded,
                            tooltip: 'Historique de l’échéancier',
                            color: const Color(0xFF64748B),
                            onPressed: () => showInstallmentPlanHistorySheet(
                              context,
                              plan: plan,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Grille compacte 5 colonnes sur desktop -> 10 échéances en 2 lignes sans scroll !
                      LayoutBuilder(
                        builder: (BuildContext context, BoxConstraints c) {
                          final int cols = c.maxWidth >= 760
                              ? 5
                              : c.maxWidth >= 520
                              ? 3
                              : 2;
                          const double gap = 8;
                          final double itemWidth =
                              (c.maxWidth - gap * (cols - 1)) / cols;
                          return Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: planItems.map((InstallmentItem item) {
                              final bool itemOverdue = item.isOverdueAt(now);
                              return SizedBox(
                                width: itemWidth,
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: item.isPaid
                                        ? semantic.paymentValidatedContainer
                                              .withValues(alpha: 0.35)
                                        : itemOverdue
                                        ? AppColors.errorContainer.withValues(
                                            alpha: 0.45,
                                          )
                                        : const Color(0xFFF8FAFD),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: item.isPaid
                                          ? semantic.paymentValidated
                                                .withValues(alpha: 0.35)
                                          : itemOverdue
                                          ? AppColors.error.withValues(
                                              alpha: 0.35,
                                            )
                                          : const Color(0xFFE5ECF5),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: <Widget>[
                                          Text(
                                            'Éch. ${item.sequenceNumber}/${planItems.length}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          if (item.isPaid)
                                            Icon(
                                              Icons.check_circle_rounded,
                                              size: 14,
                                              color: semantic.paymentValidated,
                                            )
                                          else if (itemOverdue)
                                            const Icon(
                                              Icons.warning_amber_rounded,
                                              size: 14,
                                              color: AppColors.error,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        InstallmentScheduleHelper.formatDateKeyFr(
                                          item.dueDateKey,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.textMuted,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        CurrencyFormatter.formatCents(
                                          item.amountCents,
                                        ),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.textPrimary,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 7),
                                      if (item.isPayable)
                                        SizedBox(
                                          height: 26,
                                          child: FilledButton(
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  AppColors.primary,
                                              foregroundColor: Colors.white,
                                              padding: EdgeInsets.zero,
                                              shape: const StadiumBorder(),
                                              textStyle: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            onPressed: () => _recordPayment(
                                              student,
                                              fees,
                                              preselectedFee: fee,
                                              preselectedInstallment: item,
                                            ),
                                            child: const Text('ENCAISSER'),
                                          ),
                                        )
                                      else
                                        Container(
                                          height: 26,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: item.isPaid
                                                ? semantic.paymentValidated
                                                      .withValues(alpha: 0.14)
                                                : AppColors.surfaceSubtle,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            item.isPaid
                                                ? 'PAYÉE'
                                                : item.status.label
                                                      .toUpperCase(),
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: item.isPaid
                                                  ? semantic.paymentValidated
                                                  : AppColors.textMuted,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(growable: false),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildPaymentsSection(
    BuildContext context, {
    required List<Payment> payments,
  }) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    if (payments.isEmpty) {
      return const SurfaceCard(
        padding: EdgeInsets.all(36),
        child: EmptyStateView(
          icon: Icons.payments_outlined,
          title: 'Aucun paiement enregistré',
        ),
      );
    }

    const List<AdminWebTableColumn> cols = <AdminWebTableColumn>[
      AdminWebTableColumn(label: 'Date', flex: 2),
      AdminWebTableColumn(label: 'Mode & Référence', flex: 3),
      AdminWebTableColumn(label: 'Statut', flex: 2),
      AdminWebTableColumn(
        label: 'Montant',
        flex: 2,
        alignment: Alignment.centerRight,
      ),
      AdminWebTableColumn(
        label: 'Action',
        flex: 2,
        alignment: Alignment.centerRight,
      ),
    ];

    return AdminWebTableCard(
      columns: cols,
      rows: payments.map((Payment p) {
        return AdminWebTableRow(
          columns: cols,
          cells: <Widget>[
            Text(
              AppDateFormatter.formatDate(p.paidAt),
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  p.method.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Réf. ${p.reference}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
            StatusBadge(
              label: p.status.label,
              tone: p.isValidated
                  ? StatusBadgeTone.success
                  : StatusBadgeTone.neutral,
            ),
            Text(
              CurrencyFormatter.formatCents(p.amountCents),
              style: AppTextStyles.amountSmall(
                context,
                color: p.isValidated
                    ? semantic.paymentValidated
                    : AppColors.textMuted,
              ).copyWith(
                decoration: p.isCancelled ? TextDecoration.lineThrough : null,
              ),
            ),
            if (p.isValidated)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                onPressed: () => _cancelPayment(p),
                child: const Text('Annuler'),
              )
            else
              Text(
                '—',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
          ],
        );
      }).toList(growable: false),
    );
  }

  Widget _buildReceiptsSection(
    BuildContext context, {
    required List<Receipt> receipts,
  }) {
    if (receipts.isEmpty) {
      return const SurfaceCard(
        padding: EdgeInsets.all(36),
        child: EmptyStateView(
          icon: Icons.receipt_long_outlined,
          title: 'Aucun reçu généré',
        ),
      );
    }

    return Column(
      children: <Widget>[
        for (int i = 0; i < receipts.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 12),
          ReceiptListCard(
            receipt: receipts[i],
            isRetrying: _retryingPaymentId == receipts[i].paymentId,
            onOpenPdf: receipts[i].isReady
                ? () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ReceiptViewerScreen(receipt: receipts[i]),
                      ),
                    );
                  }
                : null,
            onRetryGeneration:
                (receipts[i].isFailed ||
                    receipts[i].status == ReceiptStatus.pending)
                ? () => _retryReceipt(receipts[i].paymentId)
                : null,
          ),
        ],
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 16, color: AppColors.textMuted),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _DetailTabPill extends StatelessWidget {
  const _DetailTabPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: selected ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppColors.textSecondary,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: selected ? Colors.white : AppColors.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
