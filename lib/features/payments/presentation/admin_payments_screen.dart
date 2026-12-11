import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/domain/payment_repository.dart';
import 'package:scolapay/features/payments/presentation/payment_providers.dart';
import 'package:scolapay/features/payments/presentation/record_payment_dialog.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/presentation/receipt_providers.dart';
import 'package:scolapay/features/receipts/presentation/receipt_viewer_screen.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

/// Espace Administration Web : registre tabulaire des encaissements, reçus PDF et annulations.
class AdminPaymentsScreen extends ConsumerStatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  ConsumerState<AdminPaymentsScreen> createState() =>
      _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> {
  final TextEditingController _searchController = TextEditingController();
  PaymentStatus? _statusFilter;
  String? _programFilter;
  String? _retryingPaymentId;

  static const List<AdminWebTableColumn> _tableColumns = <AdminWebTableColumn>[
    AdminWebTableColumn(label: 'Date', flex: 2),
    AdminWebTableColumn(label: 'Étudiant & Filière', flex: 3),
    AdminWebTableColumn(label: 'Mode & Référence', flex: 3),
    AdminWebTableColumn(label: 'Statut', flex: 2),
    AdminWebTableColumn(
      label: 'Montant',
      flex: 2,
      alignment: Alignment.centerRight,
    ),
    AdminWebTableColumn(
      label: 'Reçu & Actions',
      flex: 3,
      alignment: Alignment.centerRight,
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  IconData _methodIcon(PaymentMethod method) {
    return switch (method) {
      PaymentMethod.bankTransfer => Icons.account_balance_outlined,
      PaymentMethod.card => Icons.credit_card_rounded,
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.check => Icons.receipt_outlined,
      PaymentMethod.other => Icons.swap_horiz_rounded,
    };
  }

  Future<void> _openNewPayment(
    List<Student> students,
    List<TuitionFee> fees,
  ) async {
    final RecordPaymentResult? result = await showRecordPaymentDialog(
      context,
      ref: ref,
      students: students,
      allFees: fees,
    );
    if (result == null || !mounted) {
      return;
    }
    final String msg = switch (result.receiptStatus) {
      ReceiptStatus.ready =>
        'Paiement enregistré et reçu PDF généré avec succès.',
      ReceiptStatus.failed =>
        'Paiement enregistré, mais la génération du reçu PDF a échoué. Vous pouvez le régénérer.',
      _ => 'Paiement enregistré avec succès.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _cancelPayment(Payment payment) async {
    final String? reason = await showReasonDialog(
      context,
      title: 'Annuler ce paiement ?',
      description:
          'Le paiement ${payment.reference} (${CurrencyFormatter.formatCents(payment.amountCents)}) sera marqué annulé, son reçu sera invalidé et le solde étudiant sera recalculé. En cas d’erreur, enregistrez ensuite un nouveau paiement correctif.',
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
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Paiement annulé avec succès.')),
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

  Future<void> _retryReceipt(String paymentId) async {
    setState(() => _retryingPaymentId = paymentId);
    try {
      final ReceiptStatus status = await ref
          .read(receiptRepositoryProvider)
          .retryReceiptGeneration(paymentId: paymentId);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == ReceiptStatus.ready
                ? 'Reçu PDF généré avec succès.'
                : 'Statut du reçu : ${status.label}.',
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
    } finally {
      if (mounted) {
        setState(() => _retryingPaymentId = null);
      }
    }
  }

  Widget _buildRowActions(
    BuildContext context,
    Payment payment,
    Receipt? receipt,
    bool isRetrying,
  ) {
    final ThemeData theme = Theme.of(context);
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (payment.isValidated)
          TableCircleIconButton(
            icon: Icons.close_rounded,
            tooltip: 'Annuler ce paiement',
            color: theme.colorScheme.error,
            onPressed: () => _cancelPayment(payment),
          ),
        if (payment.isValidated &&
            (payment.receiptStatus == ReceiptStatus.failed ||
                payment.receiptStatus == ReceiptStatus.pending))
          TableCircleIconButton(
            icon: Icons.refresh_rounded,
            tooltip: 'Régénérer le reçu PDF',
            color: AppColors.primary,
            onPressed: isRetrying ? null : () => _retryReceipt(payment.id),
          ),
        if (payment.isValidated && receipt != null && receipt.isReady)
          TablePillActionButton(
            label: 'Voir reçu',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReceiptViewerScreen(receipt: receipt),
                ),
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Payment>> paymentsAsync = ref.watch(
      allPaymentsProvider,
    );
    final List<Student> students =
        ref.watch(allStudentsProvider).value ?? const <Student>[];
    final List<TuitionFee> fees =
        ref.watch(allTuitionFeesProvider).value ?? const <TuitionFee>[];
    final List<Receipt> receipts =
        ref.watch(allReceiptsProvider).value ?? const <Receipt>[];

    final Map<String, Student> studentMap = <String, Student>{
      for (final Student s in students) s.id: s,
    };
    final Map<String, Receipt> receiptMap = <String, Receipt>{
      for (final Receipt r in receipts) r.paymentId: r,
    };

    final List<Payment> allPayments =
        paymentsAsync.value ?? const <Payment>[];
    final List<Payment> validatedList = allPayments
        .where((Payment p) => p.isValidated)
        .toList(growable: false);
    final int validatedVolumeCents = validatedList.fold<int>(
      0,
      (int sum, Payment p) => sum + p.amountCents,
    );
    final int cancelledCount = allPayments
        .where((Payment p) => p.isCancelled)
        .length;
    final int failedReceiptsCount = validatedList
        .where(
          (Payment p) =>
              p.receiptStatus == ReceiptStatus.failed ||
              p.receiptStatus == ReceiptStatus.pending,
        )
        .length;

    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    return Scaffold(
      backgroundColor: AdminWebColors.canvasBg,
      body: paymentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object err, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(err).message,
          onRetry: () => ref.invalidate(allPaymentsProvider),
        ),
        data: (List<Payment> payments) {
          final List<String> availablePrograms = students
              .map((Student s) => s.program?.trim() ?? '')
              .where((String p) => p.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
          final String? activeProgramFilter =
              (_programFilter != null &&
                  availablePrograms.contains(_programFilter))
              ? _programFilter
              : null;

          final String queryText = _searchController.text.trim().toLowerCase();
          final List<Payment> filtered = payments
              .where((Payment p) {
                if (_statusFilter != null && p.status != _statusFilter) {
                  return false;
                }
                final Student? st = studentMap[p.studentId];
                final String studentProgram = st?.program?.trim() ?? '';
                if (activeProgramFilter != null &&
                    studentProgram != activeProgramFilter) {
                  return false;
                }
                if (queryText.isEmpty) {
                  return true;
                }
                final String studentName = st?.fullName.toLowerCase() ?? '';
                final String studentNumber =
                    st?.studentNumber.toLowerCase() ?? '';
                return p.reference.toLowerCase().contains(queryText) ||
                    studentName.contains(queryText) ||
                    studentNumber.contains(queryText) ||
                    studentProgram.toLowerCase().contains(queryText);
              })
              .toList(growable: false);

          final Widget header = AdminWebPageHeader(
            breadcrumb: 'GESTION FINANCIÈRE • JOURNAL',
            title: 'Paiements',
            countBadge: '${allPayments.length}',
            actions: <Widget>[
              ScolaPayPillButton(
                label: 'Nouveau paiement',
                icon: Icons.arrow_forward_rounded,
                variant: ScolaPayPillVariant.primary,
                compact: true,
                height: 42,
                onPressed: () => _openNewPayment(students, fees),
              ),
            ],
          );

          final Widget kpiRow = Row(
            children: <Widget>[
              Expanded(
                child: AdminWebStatCard(
                  label: 'Volume validé',
                  value: CurrencyFormatter.formatCents(validatedVolumeCents),
                  icon: Icons.verified_rounded,
                  accentColor: AdminWebColors.accentEmerald,
                  caption: '${validatedList.length} encaissement(s)',
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: AdminWebStatCard(
                  label: 'Reçus PDF',
                  value:
                      '${validatedList.length - failedReceiptsCount} / ${validatedList.length}',
                  icon: Icons.picture_as_pdf_rounded,
                  accentColor: failedReceiptsCount > 0
                      ? AdminWebColors.accentGold
                      : AdminWebColors.accentIndigo,
                  caption: failedReceiptsCount > 0
                      ? '$failedReceiptsCount à régénérer'
                      : 'Tous prêts',
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: AdminWebStatCard(
                  label: 'Opérations annulées',
                  value: '$cancelledCount',
                  icon: Icons.history_rounded,
                  accentColor: AdminWebColors.accentCoral,
                  caption: 'Historique conservé',
                ),
              ),
            ],
          );

          final Widget toolbar = AdminWebToolbar(
            searchController: _searchController,
            searchHint: 'Rechercher étudiant, filière, matricule ou référence...',
            onSearchChanged: (_) => setState(() {}),
            filters: Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                if (availablePrograms.isNotEmpty)
                  Container(
                    height: 36,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: activeProgramFilter != null
                          ? AppColors.irisYellowSoft
                          : AppColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(
                        color: activeProgramFilter != null
                            ? AppColors.irisYellow
                            : AppColors.borderCard,
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: activeProgramFilter,
                        isDense: true,
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                        items: <DropdownMenuItem<String?>>[
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Toutes les filières'),
                          ),
                          ...availablePrograms.map(
                            (String prog) => DropdownMenuItem<String?>(
                              value: prog,
                              child: Text(prog),
                            ),
                          ),
                        ],
                        onChanged: (String? value) =>
                            setState(() => _programFilter = value),
                      ),
                    ),
                  ),
                FilterPillBar<PaymentStatus?>(
                  selectedValue: _statusFilter,
                  onSelected: (PaymentStatus? status) =>
                      setState(() => _statusFilter = status),
                  options: <FilterPillOption<PaymentStatus?>>[
                    FilterPillOption<PaymentStatus?>(
                      value: null,
                      label: 'Tous',
                      count: allPayments.length,
                    ),
                    FilterPillOption<PaymentStatus?>(
                      value: PaymentStatus.validated,
                      label: 'Validés',
                      count: validatedList.length,
                    ),
                    FilterPillOption<PaymentStatus?>(
                      value: PaymentStatus.cancelled,
                      label: 'Annulés',
                      count: cancelledCount,
                    ),
                  ],
                ),
              ],
            ),
          );

          List<Widget> buildTableRows() {
            return filtered.map((Payment payment) {
              final Student? student = studentMap[payment.studentId];
              final Receipt? receipt = receiptMap[payment.id];
              final bool isRetrying = _retryingPaymentId == payment.id;

              return AdminWebTableRow(
                columns: _tableColumns,
                subBanner:
                    payment.isCancelled && payment.cancellationReason != null
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Text(
                          'Motif d’annulation : ${payment.cancellationReason}',
                          style: theme.textTheme.bodySmall,
                        ),
                      )
                    : null,
                cells: <Widget>[
                  Text(
                    AppDateFormatter.formatDate(payment.paidAt),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Row(
                    children: <Widget>[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: payment.isValidated
                              ? semantic.paymentValidatedContainer
                              : AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          _methodIcon(payment.method),
                          size: 17,
                          color: payment.isValidated
                              ? semantic.paymentValidated
                              : AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              student?.fullName ??
                                  'Étudiant ${payment.studentId}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (student != null)
                              Text(
                                <String>[
                                  if (student.program != null &&
                                      student.program!.trim().isNotEmpty)
                                    student.program!.trim(),
                                  student.studentNumber,
                                ].join(' • '),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11.5,
                                  color: AppColors.textMuted,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        payment.method.label,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Réf. ${payment.reference}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: AppColors.textMuted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                  StatusBadge(
                    label: payment.status.label,
                    tone: payment.isValidated
                        ? StatusBadgeTone.success
                        : StatusBadgeTone.neutral,
                  ),
                  Text(
                    CurrencyFormatter.formatCents(payment.amountCents),
                    style: AppTextStyles.amountMedium(
                      context,
                      color: payment.isValidated
                          ? semantic.paymentValidated
                          : AppColors.textMuted,
                      strikethrough: payment.isCancelled,
                    ),
                  ),
                  _buildRowActions(context, payment, receipt, isRetrying),
                ],
              );
            }).toList(growable: false);
          }

          return LayoutBuilder(
            builder: (BuildContext context, BoxConstraints viewport) {
              final bool fixedDesktopFrame =
                  viewport.maxWidth >= 880 && viewport.maxHeight >= 520;

              if (fixedDesktopFrame) {
                return AdminWebContainer(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      header,
                      kpiRow,
                      const SizedBox(height: 12),
                      toolbar,
                      const SizedBox(height: 14),
                      Expanded(
                        child: filtered.isEmpty
                            ? const SurfaceCard(
                                child: EmptyStateView(
                                  icon: Icons.payments_outlined,
                                  title: 'Aucun paiement trouvé',
                                  subtitle:
                                      'Enregistrez un paiement depuis le bouton « Nouveau paiement ».',
                                ),
                              )
                            : AdminWebTableCard(
                                columns: _tableColumns,
                                scrollableBody: true,
                                footerLabel:
                                    '${filtered.length} paiement(s) affiché(s) sur ${allPayments.length}',
                                rows: buildTableRows(),
                              ),
                      ),
                    ],
                  ),
                );
              }

              return ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: <Widget>[
                  AdminWebContainer(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        header,
                        toolbar,
                        const SizedBox(height: 14),
                        if (filtered.isEmpty)
                          const SurfaceCard(
                            padding: EdgeInsets.all(32),
                            child: EmptyStateView(
                              icon: Icons.payments_outlined,
                              title: 'Aucun paiement trouvé',
                            ),
                          )
                        else
                          for (
                            int i = 0;
                            i < filtered.length;
                            i++
                          ) ...<Widget>[
                            if (i > 0) const SizedBox(height: 10),
                            _CompactPaymentCard(
                              payment: filtered[i],
                              student: studentMap[filtered[i].studentId],
                              methodIcon: _methodIcon(filtered[i].method),
                              actions: _buildRowActions(
                                context,
                                filtered[i],
                                receiptMap[filtered[i].id],
                                _retryingPaymentId == filtered[i].id,
                              ),
                            ),
                          ],
                      ],
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _CompactPaymentCard extends StatelessWidget {
  const _CompactPaymentCard({
    required this.payment,
    required this.student,
    required this.methodIcon,
    required this.actions,
  });

  final Payment payment;
  final Student? student;
  final IconData methodIcon;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    return SurfaceCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: payment.isValidated
                      ? semantic.paymentValidatedContainer
                      : AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  methodIcon,
                  size: 19,
                  color: payment.isValidated
                      ? semantic.paymentValidated
                      : AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      student?.fullName ?? 'Étudiant ${payment.studentId}',
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${payment.method.label} • Réf. ${payment.reference} • ${AppDateFormatter.formatDate(payment.paidAt)}',
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: payment.status.label,
                tone: payment.isValidated
                    ? StatusBadgeTone.success
                    : StatusBadgeTone.neutral,
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: <Widget>[
                Text(
                  CurrencyFormatter.formatCents(payment.amountCents),
                  style: AppTextStyles.amountLarge(
                    context,
                    color: payment.isValidated
                        ? semantic.paymentValidated
                        : AppColors.textMuted,
                    strikethrough: payment.isCancelled,
                  ),
                ),
                actions,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
