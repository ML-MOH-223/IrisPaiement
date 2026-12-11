import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/domain/installment_repository.dart';
import 'package:scolapay/features/installments/presentation/installment_dialogs.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/payments/domain/payment_repository.dart';
import 'package:scolapay/features/payments/presentation/record_payment_dialog.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

enum _InstallmentItemFilter { all, overdue, pending, paid }

/// Espace Administration Web : pilotage global, modification et suivi tabulaire des échéanciers.
class AdminInstallmentsScreen extends ConsumerStatefulWidget {
  const AdminInstallmentsScreen({super.key});

  @override
  ConsumerState<AdminInstallmentsScreen> createState() =>
      _AdminInstallmentsScreenState();
}

class _AdminInstallmentsScreenState
    extends ConsumerState<AdminInstallmentsScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedViewIndex = 0; // 0 = Plans, 1 = Échéances
  InstallmentPlanStatus? _planFilter;
  _InstallmentItemFilter _itemFilter = _InstallmentItemFilter.all;
  bool _runningReminders = false;

  static const List<AdminWebTableColumn> _planColumns = <AdminWebTableColumn>[
    AdminWebTableColumn(label: 'Étudiant', flex: 3),
    AdminWebTableColumn(label: 'Formation & Formule', flex: 3),
    AdminWebTableColumn(label: 'Progression', flex: 3),
    AdminWebTableColumn(
      label: 'Reste dû',
      flex: 2,
      alignment: Alignment.centerRight,
    ),
    AdminWebTableColumn(
      label: 'Statut',
      flex: 2,
      alignment: Alignment.center,
    ),
    AdminWebTableColumn(
      label: 'Actions',
      flex: 3,
      alignment: Alignment.centerRight,
    ),
  ];

  static const List<AdminWebTableColumn> _itemColumns = <AdminWebTableColumn>[
    AdminWebTableColumn(label: 'Étudiant', flex: 3),
    AdminWebTableColumn(label: 'Échéance & Frais', flex: 3),
    AdminWebTableColumn(label: 'Date limite', flex: 2),
    AdminWebTableColumn(
      label: 'Réglé / Montant',
      flex: 2,
      alignment: Alignment.centerRight,
    ),
    AdminWebTableColumn(label: 'Statut', flex: 2),
    AdminWebTableColumn(
      label: 'Action',
      flex: 2,
      alignment: Alignment.centerRight,
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _changePlanStatus(
    InstallmentPlan plan,
    InstallmentPlanStatusAction action,
  ) async {
    final (String title, String desc, String btn, bool destructive) =
        switch (action) {
          InstallmentPlanStatusAction.suspend => (
            'Suspendre cet échéancier ?',
            'Les rappels automatiques seront mis en pause et aucun nouveau paiement ne pourra être enregistré sur ce plan tant qu’il reste suspendu.',
            'Suspendre',
            false,
          ),
          InstallmentPlanStatusAction.resume => (
            'Réactiver cet échéancier ?',
            'Les rappels automatiques et l’enregistrement des paiements par échéance reprendront immédiatement.',
            'Réactiver',
            false,
          ),
          InstallmentPlanStatusAction.close => (
            'Clôturer définitivement cet échéancier ?',
            'Cette opération est définitive : l’historique financier et les paiements passés restent conservés, mais le frais repasse en règlement libre.',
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

  Future<void> _runRemindersCheck() async {
    setState(() => _runningReminders = true);
    try {
      final int sent = await ref
          .read(installmentRepositoryProvider)
          .triggerInstallmentRemindersCheck();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              sent > 0
                  ? '$sent notification(s) de rappel d’échéance envoyée(s).'
                  : 'Aucun nouveau rappel d’échéance à envoyer aujourd’hui.',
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
        setState(() => _runningReminders = false);
      }
    }
  }

  String _initialsOf(String name) {
    final List<String> parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((String p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) {
      return 'ET';
    }
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _openPlanDetails({
    required InstallmentPlan plan,
    required Student? student,
    required TuitionFee? fee,
    required List<InstallmentItem> planItems,
  }) async {
    await showModernFormModal<void>(
      context,
      title: student?.fullName ?? 'Échéancier étudiant',
      subtitle:
          '${plan.feeLabel} • ${plan.installmentsCount} échéances (v${plan.version})',
      icon: Icons.calendar_month_rounded,
      iconColor: AppColors.primary,
      maxWidth: 780,
      builder: (BuildContext modalContext) {
        final DateTime now = DateTime.now();
        final AppSemanticColors semantic = AppSemanticColors.of(modalContext);
        final int paidCount = planItems
            .where((InstallmentItem i) => i.isPaid)
            .length;
        final double progress = plan.plannedAmountCents > 0
            ? (plan.paidAmountCents / plan.plannedAmountCents).clamp(0.0, 1.0)
            : 0.0;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // Hero IRIS Midnight Navy résumé
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    AdminWebColors.sidebarBgTop,
                    AdminWebColors.sidebarBgMid,
                    AdminWebColors.sidebarBgBottom,
                  ],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.irisYellow,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'FORMULE ${plan.installmentsCount}× • $paidCount/${plan.installmentsCount} PAYÉES',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: AppColors.onIrisYellow,
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        'Payé ${CurrencyFormatter.formatCents(plan.paidAmountCents)} / ${CurrencyFormatter.formatCents(plan.plannedAmountCents)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 7,
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.irisYellow,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        '${(progress * 100).round()} % réglé',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AdminWebColors.sidebarMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Reste à payer : ${CurrencyFormatter.formatCents(plan.remainingAmountCents)}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.irisYellow,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Grille responsive 2 colonnes pour afficher 3, 7 ou 10 échéances sans encombrement
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final bool twoCols = c.maxWidth >= 560;
                final double itemWidth = twoCols
                    ? (c.maxWidth - 10) / 2
                    : c.maxWidth;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: planItems.map((InstallmentItem item) {
                    final bool overdue = item.isOverdueAt(now);
                    return SizedBox(
                      width: itemWidth,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: item.isPaid
                              ? semantic.paymentValidatedContainer.withValues(
                                  alpha: 0.35,
                                )
                              : overdue
                              ? AppColors.errorContainer.withValues(alpha: 0.45)
                              : AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: item.isPaid
                                ? semantic.paymentValidated.withValues(
                                    alpha: 0.35,
                                  )
                                : overdue
                                ? AppColors.error.withValues(alpha: 0.35)
                                : AppColors.borderSubtle,
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    item.label,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${InstallmentScheduleHelper.formatDateKeyFr(item.dueDateKey)} • ${CurrencyFormatter.formatCents(item.paidAmountCents)} / ${CurrencyFormatter.formatCents(item.amountCents)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (item.isPayable &&
                                student != null &&
                                fee != null)
                              TablePillActionButton(
                                label: 'Encaisser',
                                onPressed: () {
                                  Navigator.of(modalContext).pop();
                                  _payInstallment(
                                    student: student,
                                    fee: fee,
                                    item: item,
                                  );
                                },
                              )
                            else
                              _InstallmentStatusBadge(item: item, now: now),
                          ],
                        ),
                      ),
                    );
                  }).toList(growable: false),
                );
              },
            ),
            const SizedBox(height: 18),
            const Divider(height: 1),
            const SizedBox(height: 12),

            // Barre d'actions complète du plan
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    if (plan.isEditable)
                      OutlinedButton.icon(
                        onPressed: () async {
                          Navigator.of(modalContext).pop();
                          final bool ok = await showEditInstallmentPlanDialog(
                            context,
                            ref: ref,
                            plan: plan,
                            existingInstallments: planItems,
                          );
                          if (ok && mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Échéancier modifié et historisé.',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Modifier'),
                      ),
                    if (plan.isActive || plan.isSuspended)
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(modalContext).pop();
                          _changePlanStatus(
                            plan,
                            plan.isActive
                                ? InstallmentPlanStatusAction.suspend
                                : InstallmentPlanStatusAction.resume,
                          );
                        },
                        icon: Icon(
                          plan.isActive
                              ? Icons.pause_circle_outline_rounded
                              : Icons.play_circle_outline_rounded,
                          size: 16,
                        ),
                        label: Text(plan.isActive ? 'Suspendre' : 'Réactiver'),
                      ),
                    if (!plan.isClosed)
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.error,
                        ),
                        onPressed: () {
                          Navigator.of(modalContext).pop();
                          _changePlanStatus(
                            plan,
                            InstallmentPlanStatusAction.close,
                          );
                        },
                        icon: const Icon(Icons.lock_outline_rounded, size: 16),
                        label: const Text('Clôturer'),
                      ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.of(modalContext).pop();
                        showInstallmentPlanHistorySheet(context, plan: plan);
                      },
                      icon: const Icon(Icons.history_rounded, size: 16),
                      label: const Text('Audit'),
                    ),
                  ],
                ),
                TablePillActionButton(
                  label: 'Fermer',
                  onPressed: () => Navigator.of(modalContext).pop(),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _payInstallment({
    required Student student,
    required TuitionFee fee,
    required InstallmentItem item,
  }) async {
    final RecordPaymentResult? res = await showRecordPaymentDialog(
      context,
      ref: ref,
      students: <Student>[student],
      allFees: <TuitionFee>[fee],
      preselectedStudent: student,
      preselectedFee: fee,
      preselectedInstallment: item,
    );
    if (res != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paiement d’échéance enregistré avec succès.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<InstallmentPlan>> plansAsync = ref.watch(
      allInstallmentPlansProvider,
    );
    final AsyncValue<List<InstallmentItem>> installmentsAsync = ref.watch(
      allInstallmentsProvider,
    );
    final List<Student> students =
        ref.watch(allStudentsProvider).value ?? const <Student>[];
    final List<TuitionFee> allFees =
        ref.watch(allTuitionFeesProvider).value ?? const <TuitionFee>[];

    final Map<String, Student> studentMap = <String, Student>{
      for (final Student s in students) s.id: s,
    };
    final Map<String, TuitionFee> feeMap = <String, TuitionFee>{
      for (final TuitionFee f in allFees) f.id: f,
    };

    final List<InstallmentPlan> allPlans =
        plansAsync.value ?? const <InstallmentPlan>[];
    final List<InstallmentItem> allItems =
        installmentsAsync.value ?? const <InstallmentItem>[];
    final Map<String, List<InstallmentItem>> itemsByPlan =
        <String, List<InstallmentItem>>{};
    for (final InstallmentItem item in allItems) {
      itemsByPlan.putIfAbsent(item.planId, () => <InstallmentItem>[]).add(item);
    }

    final DateTime now = DateTime.now();
    final List<InstallmentItem> nonSupersededItems = allItems
        .where(
          (InstallmentItem i) =>
              !i.isSuperseded &&
              (i.planStatus == InstallmentPlanStatus.active ||
                  i.planStatus == InstallmentPlanStatus.completed),
        )
        .toList(growable: false);

    final int activePlansCount = allPlans
        .where((InstallmentPlan p) => p.isActive)
        .length;
    final int overdueItemsCount = nonSupersededItems
        .where((InstallmentItem i) => i.isOverdueAt(now))
        .length;
    final int pendingItemsCount = nonSupersededItems
        .where(
          (InstallmentItem i) =>
              (i.isPending || i.isPartial) && !i.isOverdueAt(now),
        )
        .length;
    final int paidItemsCount = nonSupersededItems
        .where((InstallmentItem i) => i.isPaid)
        .length;

    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    final Widget header = AdminWebPageHeader(
      breadcrumb: 'GESTION FINANCIÈRE • ÉCHELONNEMENT',
      title: 'Échéanciers',
      countBadge: '${allPlans.length}',
      actions: <Widget>[
        ScolaPayPillButton(
          label: 'Choisir les mensualités',
          icon: Icons.add_rounded,
          variant: ScolaPayPillVariant.irisGold,
          compact: true,
          height: 42,
          onPressed: () async {
            final bool created = await showQuickCreateInstallmentPlanDialog(
              context,
              ref: ref,
              students: students,
              allFees: allFees,
            );
            if (created && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Échéancier créé avec calcul automatique.'),
                ),
              );
            }
          },
        ),
        const SizedBox(width: 10),
        ScolaPayPillButton(
          label: 'Vérifier les rappels',
          icon: Icons.notifications_active_outlined,
          variant: ScolaPayPillVariant.primary,
          loading: _runningReminders,
          compact: true,
          height: 42,
          onPressed: _runningReminders ? null : _runRemindersCheck,
        ),
      ],
    );

    final Widget kpiRow = Row(
      children: <Widget>[
        Expanded(
          child: AdminWebStatCard(
            label: 'Plans actifs',
            value: '$activePlansCount',
            icon: Icons.calendar_month_rounded,
            accentColor: AdminWebColors.accentIndigo,
            caption: '${allPlans.length} au total',
            onTap: () => setState(() {
              _selectedViewIndex = 0;
              _planFilter = InstallmentPlanStatus.active;
            }),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AdminWebStatCard(
            label: 'En retard',
            value: '$overdueItemsCount',
            icon: Icons.warning_amber_rounded,
            accentColor: AdminWebColors.accentCoral,
            caption: overdueItemsCount > 0 ? 'À relancer' : 'Aucun retard',
            onTap: () => setState(() {
              _selectedViewIndex = 1;
              _itemFilter = _InstallmentItemFilter.overdue;
            }),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AdminWebStatCard(
            label: 'À venir',
            value: '$pendingItemsCount',
            icon: Icons.schedule_rounded,
            accentColor: AdminWebColors.accentGold,
            caption: 'Rappels J-5 & J0',
            onTap: () => setState(() {
              _selectedViewIndex = 1;
              _itemFilter = _InstallmentItemFilter.pending;
            }),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AdminWebStatCard(
            label: 'Payées',
            value: '$paidItemsCount',
            icon: Icons.check_circle_rounded,
            accentColor: AdminWebColors.accentEmerald,
            caption: 'Réglées',
            onTap: () => setState(() {
              _selectedViewIndex = 1;
              _itemFilter = _InstallmentItemFilter.paid;
            }),
          ),
        ),
      ],
    );

    final Widget toolbar = AdminWebToolbar(
      searchController: _searchController,
      searchHint: 'Rechercher par étudiant, frais ou échéance...',
      onSearchChanged: (_) => setState(() {}),
      filters: _selectedViewIndex == 0
          ? FilterPillBar<InstallmentPlanStatus?>(
              selectedValue: _planFilter,
              onSelected: (InstallmentPlanStatus? status) =>
                  setState(() => _planFilter = status),
              options: <FilterPillOption<InstallmentPlanStatus?>>[
                FilterPillOption<InstallmentPlanStatus?>(
                  value: null,
                  label: 'Tous',
                  count: allPlans.length,
                ),
                FilterPillOption<InstallmentPlanStatus?>(
                  value: InstallmentPlanStatus.active,
                  label: 'Actifs',
                  count: activePlansCount,
                ),
                FilterPillOption<InstallmentPlanStatus?>(
                  value: InstallmentPlanStatus.suspended,
                  label: 'Suspendus',
                  count: allPlans
                      .where((InstallmentPlan p) => p.isSuspended)
                      .length,
                ),
                FilterPillOption<InstallmentPlanStatus?>(
                  value: InstallmentPlanStatus.completed,
                  label: 'Soldés',
                  count: allPlans
                      .where((InstallmentPlan p) => p.isCompleted)
                      .length,
                ),
                FilterPillOption<InstallmentPlanStatus?>(
                  value: InstallmentPlanStatus.closed,
                  label: 'Clôturés',
                  count: allPlans
                      .where((InstallmentPlan p) => p.isClosed)
                      .length,
                ),
              ],
            )
          : FilterPillBar<_InstallmentItemFilter>(
              selectedValue: _itemFilter,
              onSelected: (_InstallmentItemFilter value) =>
                  setState(() => _itemFilter = value),
              options: <FilterPillOption<_InstallmentItemFilter>>[
                FilterPillOption<_InstallmentItemFilter>(
                  value: _InstallmentItemFilter.all,
                  label: 'Toutes',
                  count: nonSupersededItems.length,
                ),
                FilterPillOption<_InstallmentItemFilter>(
                  value: _InstallmentItemFilter.overdue,
                  label: 'En retard',
                  count: overdueItemsCount,
                ),
                FilterPillOption<_InstallmentItemFilter>(
                  value: _InstallmentItemFilter.pending,
                  label: 'En attente',
                  count: pendingItemsCount,
                ),
                FilterPillOption<_InstallmentItemFilter>(
                  value: _InstallmentItemFilter.paid,
                  label: 'Payées',
                  count: paidItemsCount,
                ),
              ],
            ),
      trailing: _SegmentedViewSwitcher(
        selectedIndex: _selectedViewIndex,
        plansCount: allPlans.length,
        itemsCount: nonSupersededItems.length,
        onChanged: (int index) => setState(() => _selectedViewIndex = index),
      ),
    );

    Widget buildMainView({required bool fixedFrame}) {
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: KeyedSubtree(
          key: ValueKey<int>(_selectedViewIndex),
          child: _selectedViewIndex == 0
              ? plansAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (Object err, StackTrace _) => ErrorStateView(
                    message: FirebaseErrorMapper.fromException(err).message,
                    onRetry: () => ref.invalidate(allInstallmentPlansProvider),
                  ),
                  data: (List<InstallmentPlan> plans) {
                    final String q = _searchController.text
                        .trim()
                        .toLowerCase();
                    final List<InstallmentPlan> filtered = plans
                        .where((InstallmentPlan p) {
                          if (_planFilter != null && p.status != _planFilter) {
                            return false;
                          }
                          if (q.isEmpty) {
                            return true;
                          }
                          final String studentName =
                              studentMap[p.studentId]?.fullName.toLowerCase() ??
                              '';
                          return studentName.contains(q) ||
                              p.feeLabel.toLowerCase().contains(q);
                        })
                        .toList(growable: false);

                    if (filtered.isEmpty) {
                      return const SurfaceCard(
                        padding: EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 36,
                        ),
                        child: EmptyStateView(
                          icon: Icons.calendar_month_outlined,
                          title: 'Aucun échéancier trouvé',
                          subtitle:
                              'Autorisez un étudiant depuis sa fiche, puis créez son échéancier sur le frais concerné.',
                        ),
                      );
                    }

                    if (!fixedFrame) {
                      return Column(
                        children: <Widget>[
                          for (int i = 0; i < filtered.length; i++) ...<Widget>[
                            if (i > 0) const SizedBox(height: 10),
                            Builder(
                              builder: (BuildContext context) {
                                final InstallmentPlan plan = filtered[i];
                                final Student? student =
                                    studentMap[plan.studentId];
                                final TuitionFee? fee =
                                    feeMap[plan.tuitionFeeId];
                                final List<InstallmentItem> planItems =
                                    (itemsByPlan[plan.id] ??
                                            const <InstallmentItem>[])
                                        .where(
                                          (InstallmentItem item) =>
                                              !item.isSuperseded,
                                        )
                                        .toList(growable: false)
                                      ..sort(
                                        (InstallmentItem a, InstallmentItem b) =>
                                            a.sequenceNumber.compareTo(
                                              b.sequenceNumber,
                                            ),
                                      );
                                final double progress =
                                    plan.plannedAmountCents > 0
                                    ? (plan.paidAmountCents /
                                              plan.plannedAmountCents)
                                          .clamp(0.0, 1.0)
                                    : 0.0;
                                return SurfaceCard(
                                  onTap: () => _openPlanDetails(
                                    plan: plan,
                                    student: student,
                                    fee: fee,
                                    planItems: planItems,
                                  ),
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: <Widget>[
                                                Text(
                                                  student?.fullName ??
                                                      plan.studentId,
                                                  style: theme
                                                      .textTheme
                                                      .titleMedium,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                Text(
                                                  '${plan.feeLabel} • ${plan.installmentsCount}×',
                                                  style:
                                                      theme.textTheme.bodySmall,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                          StatusBadge(
                                            label: plan.status.label,
                                            tone: plan.isActive
                                                ? StatusBadgeTone.info
                                                : plan.isCompleted
                                                ? StatusBadgeTone.success
                                                : plan.isSuspended
                                                ? StatusBadgeTone.warning
                                                : StatusBadgeTone.neutral,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        child: LinearProgressIndicator(
                                          value: progress,
                                          minHeight: 6,
                                          backgroundColor:
                                              AppColors.surfaceSubtle,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                semantic.paymentValidated,
                                              ),
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: <Widget>[
                                          Text(
                                            'Reste ${CurrencyFormatter.formatCents(plan.remainingAmountCents)}',
                                            style: AppTextStyles.amountSmall(
                                              context,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          TablePillActionButton(
                                            label: 'Voir détails',
                                            onPressed: () => _openPlanDetails(
                                              plan: plan,
                                              student: student,
                                              fee: fee,
                                              planItems: planItems,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      );
                    }

                    return AdminWebTableCard(
                      columns: _planColumns,
                      scrollableBody: true,
                      rows: filtered.map((InstallmentPlan plan) {
                        final Student? student = studentMap[plan.studentId];
                        final TuitionFee? fee = feeMap[plan.tuitionFeeId];
                        final List<InstallmentItem> planItems =
                            (itemsByPlan[plan.id] ?? const <InstallmentItem>[])
                                .where((InstallmentItem i) => !i.isSuperseded)
                                .toList(growable: false)
                              ..sort(
                                (InstallmentItem a, InstallmentItem b) => a
                                    .sequenceNumber
                                    .compareTo(b.sequenceNumber),
                              );
                        final int paidCount = planItems
                            .where((InstallmentItem i) => i.isPaid)
                            .length;
                        final InstallmentItem? nextDue = planItems
                            .cast<InstallmentItem?>()
                            .firstWhere(
                              (InstallmentItem? i) => i != null && !i.isPaid,
                              orElse: () => null,
                            );
                        final double progress = plan.plannedAmountCents > 0
                            ? (plan.paidAmountCents / plan.plannedAmountCents)
                                  .clamp(0.0, 1.0)
                            : 0.0;
                        final String initials = _initialsOf(
                          student?.fullName ?? 'ET',
                        );

                        return AdminWebTableRow(
                          columns: _planColumns,
                          onTap: () => _openPlanDetails(
                            plan: plan,
                            student: student,
                            fee: fee,
                            planItems: planItems,
                          ),
                          cells: <Widget>[
                            Row(
                              children: <Widget>[
                                Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    initials,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 11),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        student?.fullName ?? plan.studentId,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: AppColors.textPrimary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        student?.studentNumber ?? 'Étudiant',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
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
                                  plan.feeLabel,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: <Widget>[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.irisYellowSoft,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(
                                          color: AppColors.irisYellow
                                              .withValues(alpha: 0.7),
                                        ),
                                      ),
                                      child: Text(
                                        'Formule ${plan.installmentsCount}×',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'v${plan.version}',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 11,
                                            color: AppColors.textMuted,
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: <Widget>[
                                    Text(
                                      '$paidCount/${plan.installmentsCount} payées',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: semantic.paymentValidated,
                                          ),
                                    ),
                                    Text(
                                      '${(progress * 100).round()} %',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 11.5,
                                            color: AppColors.textMuted,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 6,
                                    backgroundColor: const Color(0xFFEDF1F7),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      semantic.paymentValidated,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: <Widget>[
                                Text(
                                  CurrencyFormatter.formatCents(
                                    plan.remainingAmountCents,
                                  ),
                                  style: AppTextStyles.amountSmall(
                                    context,
                                    color: plan.remainingAmountCents > 0
                                        ? AppColors.primary
                                        : semantic.paymentValidated,
                                  ),
                                ),
                                if (nextDue != null)
                                  Text(
                                    'Proch. ${InstallmentScheduleHelper.formatDateKeyFr(nextDue.dueDateKey)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 11,
                                      color: nextDue.isOverdueAt(now)
                                          ? AppColors.error
                                          : AppColors.textMuted,
                                    ),
                                  ),
                              ],
                            ),
                            StatusBadge(
                              label: plan.status.label,
                              tone: plan.isActive
                                  ? StatusBadgeTone.info
                                  : plan.isCompleted
                                  ? StatusBadgeTone.success
                                  : plan.isSuspended
                                  ? StatusBadgeTone.warning
                                  : StatusBadgeTone.neutral,
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              alignment: WrapAlignment.end,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: <Widget>[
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
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Échéancier modifié et historisé.',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                                  ),
                                if (plan.isActive || plan.isSuspended)
                                  TableCircleIconButton(
                                    icon: plan.isActive
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    tooltip: plan.isActive
                                        ? 'Suspendre'
                                        : 'Réactiver',
                                    color: const Color(0xFFB45309),
                                    onPressed: () => _changePlanStatus(
                                      plan,
                                      plan.isActive
                                          ? InstallmentPlanStatusAction.suspend
                                          : InstallmentPlanStatusAction.resume,
                                    ),
                                  ),
                                TableCircleIconButton(
                                  icon: Icons.history_rounded,
                                  tooltip: 'Journal d’audit',
                                  color: const Color(0xFF64748B),
                                  onPressed: () =>
                                      showInstallmentPlanHistorySheet(
                                        context,
                                        plan: plan,
                                      ),
                                ),
                                TablePillActionButton(
                                  label: 'Voir détails',
                                  onPressed: () => _openPlanDetails(
                                    plan: plan,
                                    student: student,
                                    fee: fee,
                                    planItems: planItems,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      }).toList(growable: false),
                    );
                  },
                )
              : installmentsAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (Object err, StackTrace _) => ErrorStateView(
                    message: FirebaseErrorMapper.fromException(err).message,
                    onRetry: () => ref.invalidate(allInstallmentsProvider),
                  ),
                  data: (_) {
                    final String q = _searchController.text
                        .trim()
                        .toLowerCase();
                    final List<InstallmentItem> filtered = nonSupersededItems
                        .where((InstallmentItem item) {
                          final bool matchesFilter = switch (_itemFilter) {
                            _InstallmentItemFilter.all => true,
                            _InstallmentItemFilter.overdue => item.isOverdueAt(
                              now,
                            ),
                            _InstallmentItemFilter.pending =>
                              (item.isPending || item.isPartial) &&
                                  !item.isOverdueAt(now),
                            _InstallmentItemFilter.paid => item.isPaid,
                          };
                          if (!matchesFilter) {
                            return false;
                          }
                          if (q.isEmpty) {
                            return true;
                          }
                          final String studentName =
                              studentMap[item.studentId]?.fullName
                                  .toLowerCase() ??
                              '';
                          return studentName.contains(q) ||
                              item.feeLabel.toLowerCase().contains(q) ||
                              item.label.toLowerCase().contains(q);
                        })
                        .toList(growable: false);

                    if (filtered.isEmpty) {
                      return const SurfaceCard(
                        padding: EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 36,
                        ),
                        child: EmptyStateView(
                          icon: Icons.event_available_outlined,
                          title: 'Aucune échéance dans cette catégorie',
                        ),
                      );
                    }

                    if (!fixedFrame) {
                      return Column(
                        children: <Widget>[
                          for (int i = 0; i < filtered.length; i++) ...<Widget>[
                            if (i > 0) const SizedBox(height: 10),
                            _CompactInstallmentItemCard(
                              item: filtered[i],
                              student: studentMap[filtered[i].studentId],
                              now: now,
                              onPay:
                                  filtered[i].isPayable &&
                                      studentMap[filtered[i].studentId] !=
                                          null &&
                                      feeMap[filtered[i].tuitionFeeId] != null
                                  ? () => _payInstallment(
                                      student:
                                          studentMap[filtered[i].studentId]!,
                                      fee: feeMap[filtered[i].tuitionFeeId]!,
                                      item: filtered[i],
                                    )
                                  : null,
                            ),
                          ],
                        ],
                      );
                    }

                    return AdminWebTableCard(
                      columns: _itemColumns,
                      scrollableBody: true,
                      footerLabel:
                          '${filtered.length} échéance(s) affichée(s) sur ${nonSupersededItems.length}',
                      rows: filtered.map((InstallmentItem item) {
                        final Student? student = studentMap[item.studentId];
                        final TuitionFee? fee = feeMap[item.tuitionFeeId];
                        final bool overdue = item.isOverdueAt(now);

                        return AdminWebTableRow(
                          columns: _itemColumns,
                          cells: <Widget>[
                            Text(
                              student?.fullName ?? 'Étudiant',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  item.label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  item.feeLabel,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                    color: AppColors.textMuted,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                            Text(
                              InstallmentScheduleHelper.formatDateKeyFr(
                                item.dueDateKey,
                              ),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: overdue
                                    ? AppColors.error
                                    : AppColors.textSecondary,
                                fontWeight: overdue
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${CurrencyFormatter.formatCents(item.paidAmountCents)} / ${CurrencyFormatter.formatCents(item.amountCents)}',
                              style: AppTextStyles.amountSmall(
                                context,
                                color: item.isPaid
                                    ? semantic.paymentValidated
                                    : AppColors.textPrimary,
                              ),
                            ),
                            _InstallmentStatusBadge(item: item, now: now),
                            if (item.isPayable &&
                                student != null &&
                                fee != null)
                              TablePillActionButton(
                                label: 'Encaisser',
                                onPressed: () => _payInstallment(
                                  student: student,
                                  fee: fee,
                                  item: item,
                                ),
                              )
                            else
                              Text(
                                item.isPaid ? 'Soldée' : '—',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: AppColors.textMuted,
                                ),
                              ),
                          ],
                        );
                      }).toList(growable: false),
                    );
                  },
                ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AdminWebColors.canvasBg,
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints viewport) {
          final bool fixedDesktopFrame =
              viewport.maxWidth >= 900 && viewport.maxHeight >= 520;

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
                  Expanded(child: buildMainView(fixedFrame: true)),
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
                    buildMainView(fixedFrame: false),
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

class _SegmentedViewSwitcher extends StatelessWidget {
  const _SegmentedViewSwitcher({
    required this.selectedIndex,
    required this.plansCount,
    required this.itemsCount,
    required this.onChanged,
  });

  final int selectedIndex;
  final int plansCount;
  final int itemsCount;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _SegmentBtn(
            label: 'Plans ($plansCount)',
            selected: selectedIndex == 0,
            onTap: () => onChanged(0),
            theme: theme,
          ),
          const SizedBox(width: 4),
          _SegmentBtn(
            label: 'Échéances ($itemsCount)',
            selected: selectedIndex == 1,
            onTap: () => onChanged(1),
            theme: theme,
          ),
        ],
      ),
    );
  }
}

class _SegmentBtn extends StatelessWidget {
  const _SegmentBtn({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.theme,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.surface : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      elevation: selected ? 1 : 0,
      shadowColor: AppColors.primary.withValues(alpha: 0.08),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: selected ? AppColors.primary : AppColors.textSecondary,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactInstallmentItemCard extends StatelessWidget {
  const _CompactInstallmentItemCard({
    required this.item,
    required this.student,
    required this.now,
    required this.onPay,
  });

  final InstallmentItem item;
  final Student? student;
  final DateTime now;
  final VoidCallback? onPay;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final bool overdue = item.isOverdueAt(now);

    return SurfaceCard(
      borderColor: overdue ? AppColors.error.withValues(alpha: 0.3) : null,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      student?.fullName ?? 'Étudiant',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      '${item.label} • ${item.feeLabel}',
                      style: theme.textTheme.bodySmall,
                    ),
                    Text(
                      'Date limite : ${InstallmentScheduleHelper.formatDateKeyFr(item.dueDateKey)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: overdue ? AppColors.error : AppColors.textMuted,
                        fontWeight: overdue ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              _InstallmentStatusBadge(item: item, now: now),
            ],
          ),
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
                  'Payé ${CurrencyFormatter.formatCents(item.paidAmountCents)} / ${CurrencyFormatter.formatCents(item.amountCents)}',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: item.isPaid
                        ? semantic.paymentValidated
                        : AppColors.textPrimary,
                  ),
                ),
                if (onPay != null)
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: semantic.paymentValidatedContainer,
                      foregroundColor: semantic.onPaymentValidatedContainer,
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: onPay,
                    icon: const Icon(Icons.add_card_rounded, size: 16),
                    label: const Text('Payer'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte réutilisable Admin d'un échéancier (utilisée dans la vue globale et la fiche étudiant).
class AdminInstallmentPlanCard extends StatelessWidget {
  const AdminInstallmentPlanCard({
    super.key,
    required this.plan,
    required this.installments,
    this.studentName,
    this.onEdit,
    this.onSuspendOrResume,
    this.onClose,
    this.onViewHistory,
    this.onPayInstallment,
  });

  final InstallmentPlan plan;
  final List<InstallmentItem> installments;
  final String? studentName;
  final VoidCallback? onEdit;
  final VoidCallback? onSuspendOrResume;
  final VoidCallback? onClose;
  final VoidCallback? onViewHistory;
  final ValueChanged<InstallmentItem>? onPayInstallment;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final DateTime now = DateTime.now();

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
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.calendar_month_rounded,
                  color: AppColors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      studentName ?? plan.feeLabel,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      studentName != null
                          ? '${plan.feeLabel} • ${plan.installmentsCount} échéances (v${plan.version})'
                          : '${plan.academicYear} • ${plan.installmentsCount} échéances (v${plan.version})',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label: plan.status.label, tone: planTone),
            ],
          ),
          const SizedBox(height: 14),
          TuitionProgressBar(progress: plan.progress, height: 6),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 4,
              children: <Widget>[
                Text(
                  'Payé ${CurrencyFormatter.formatCents(plan.paidAmountCents)} / ${CurrencyFormatter.formatCents(plan.plannedAmountCents)}',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: semantic.paymentValidated,
                  ),
                ),
                Text(
                  'Reste ${CurrencyFormatter.formatCents(plan.remainingAmountCents)}',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          if (plan.isSuspended && plan.suspensionReason != null) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.warningContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Suspendu : ${plan.suspensionReason}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.onWarningContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          if (installments.isNotEmpty) ...<Widget>[
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: AdminWebColors.tableHeaderBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(
                children: <Widget>[
                  for (int i = 0; i < installments.length; i++) ...<Widget>[
                    if (i > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  installments[i].label,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${InstallmentScheduleHelper.formatDateKeyFr(installments[i].dueDateKey)} • ${CurrencyFormatter.formatCents(installments[i].paidAmountCents)} / ${CurrencyFormatter.formatCents(installments[i].amountCents)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: 11.5,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _InstallmentStatusBadge(
                            item: installments[i],
                            now: now,
                          ),
                          if (installments[i].isPayable &&
                              onPayInstallment != null) ...<Widget>[
                            const SizedBox(width: 6),
                            IconButton(
                              tooltip: 'Enregistrer un paiement',
                              visualDensity: VisualDensity.compact,
                              onPressed: () =>
                                  onPayInstallment!(installments[i]),
                              icon: Icon(
                                Icons.add_card_rounded,
                                size: 18,
                                color: semantic.paymentValidated,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: <Widget>[
              if (onEdit != null)
                TextButton.icon(
                  onPressed: onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Modifier'),
                ),
              if (onSuspendOrResume != null)
                TextButton.icon(
                  onPressed: onSuspendOrResume,
                  icon: Icon(
                    plan.isActive
                        ? Icons.pause_circle_outline_rounded
                        : Icons.play_circle_outline_rounded,
                    size: 16,
                  ),
                  label: Text(plan.isActive ? 'Suspendre' : 'Réactiver'),
                ),
              if (onClose != null)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  onPressed: onClose,
                  icon: const Icon(Icons.lock_outline_rounded, size: 16),
                  label: const Text('Clôturer'),
                ),
              if (onViewHistory != null)
                TextButton.icon(
                  onPressed: onViewHistory,
                  icon: const Icon(Icons.history_rounded, size: 16),
                  label: const Text('Audit'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InstallmentStatusBadge extends StatelessWidget {
  const _InstallmentStatusBadge({required this.item, required this.now});

  final InstallmentItem item;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    if (item.isPaid) {
      return const StatusBadge(label: 'Payée', tone: StatusBadgeTone.success);
    }
    if (item.isOverdueAt(now)) {
      return const StatusBadge(label: 'En retard', tone: StatusBadgeTone.error);
    }
    if (item.isDueTodayAt(now)) {
      return const StatusBadge(
        label: 'Aujourd’hui',
        tone: StatusBadgeTone.warning,
      );
    }
    if (item.isPartial) {
      return const StatusBadge(
        label: 'Partiel',
        tone: StatusBadgeTone.warning,
      );
    }
    return StatusBadge(
      label: item.status.label,
      tone: StatusBadgeTone.neutral,
    );
  }
}
