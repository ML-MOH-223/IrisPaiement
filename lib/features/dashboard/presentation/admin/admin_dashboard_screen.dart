import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/domain/app_user.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/domain/payment_repository.dart';
import 'package:scolapay/features/payments/presentation/payment_providers.dart';
import 'package:scolapay/features/payments/presentation/record_payment_dialog.dart';
import 'package:scolapay/features/receipts/domain/receipt.dart';
import 'package:scolapay/features/receipts/presentation/receipt_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_dialogs.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

/// Tableau de bord scolaire Web Administration ScolaPay :
/// - Sur écran bureau (`>= 900×520`) : mise en page 100 % plein-viewport SANS scroll global,
///   chaque bloc s'adaptant proportionnellement à la hauteur disponible.
/// - Sur fenêtre étroite/compacte : bascule responsive fluide sans aucun débordement.
class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  late int _selectedYear;
  late int _selectedMonth;

  @override
  void initState() {
    super.initState();
    final DateTime now = DateTime.now();
    _selectedYear = now.year;
    _selectedMonth = now.month;
  }

  @override
  Widget build(BuildContext context) {
    final List<Student> students =
        ref.watch(allStudentsProvider).value ?? const <Student>[];
    final List<TuitionFee> fees =
        ref.watch(allTuitionFeesProvider).value ?? const <TuitionFee>[];
    final List<Payment> payments =
        ref.watch(allPaymentsProvider).value ?? const <Payment>[];
    final List<Receipt> receipts =
        ref.watch(allReceiptsProvider).value ?? const <Receipt>[];
    final List<AppUser> users =
        ref.watch(allUsersProvider).value ?? const <AppUser>[];
    final List<InstallmentPlan> plans =
        ref.watch(allInstallmentPlansProvider).value ??
        const <InstallmentPlan>[];
    final List<InstallmentItem> installments =
        ref.watch(allInstallmentsProvider).value ?? const <InstallmentItem>[];

    final TuitionBalanceSummary summary = TuitionCalculator.compute(fees: fees);
    final int activeStudentsCount = students
        .where((Student s) => s.isActive)
        .length;
    final int activePlansCount = plans
        .where((InstallmentPlan p) => p.isActive)
        .length;
    final int failedReceiptsCount = receipts
        .where((Receipt r) => r.isFailed)
        .length;
    final int failedAuthSyncCount = users
        .where((AppUser u) => u.authSyncStatus == AuthSyncStatus.failed)
        .length;

    final Map<String, List<TuitionFee>> feesByStudent =
        <String, List<TuitionFee>>{};
    for (final TuitionFee f in fees) {
      feesByStudent.putIfAbsent(f.studentId, () => <TuitionFee>[]).add(f);
    }

    final DateTime now = DateTime.now();
    final Set<String> overdueInstallmentStudentIds = <String>{};
    for (final InstallmentItem item in installments) {
      if (!item.isSuperseded && item.isOverdueAt(now)) {
        overdueInstallmentStudentIds.add(item.studentId);
      }
    }

    int upToDateStudentsCount = 0;
    int notUpToDateStudentsCount = 0;
    int overdueStudentsCount = 0;
    final Map<String, _ProgramAgg> programAggs = <String, _ProgramAgg>{};

    for (final Student s in students) {
      if (!s.isActive) {
        continue;
      }
      final String rawProg = (s.program ?? '').trim();
      final String progLabel = rawProg.isEmpty ? 'Sans filière' : rawProg;
      final TuitionBalanceSummary stSummary = TuitionCalculator.compute(
        fees: feesByStudent[s.id] ?? const <TuitionFee>[],
      );
      final bool isOverdue =
          stSummary.overdueFeesCount > 0 ||
          overdueInstallmentStudentIds.contains(s.id);
      final bool isUpToDate =
          !isOverdue &&
          stSummary.totalAmountCents > 0 &&
          stSummary.remainingAmountCents == 0;
      if (isOverdue) {
        overdueStudentsCount++;
      }
      if (isUpToDate) {
        upToDateStudentsCount++;
      } else {
        notUpToDateStudentsCount++;
      }

      final _ProgramAgg agg = programAggs.putIfAbsent(
        progLabel,
        () => _ProgramAgg(label: progLabel),
      );
      agg.studentsCount++;
      agg.totalBilledCents += stSummary.totalAmountCents;
      agg.totalPaidCents += stSummary.paidAmountCents;
      if (isOverdue) {
        agg.overdueCount++;
      }
    }

    final List<_ProgramRecoveryStat> programStats = programAggs.values
        .map(
          (_ProgramAgg a) => _ProgramRecoveryStat(
            label: a.label,
            studentsCount: a.studentsCount,
            overdueCount: a.overdueCount,
            totalBilledCents: a.totalBilledCents,
            totalPaidCents: a.totalPaidCents,
          ),
        )
        .toList(growable: true)
      ..sort((_ProgramRecoveryStat a, _ProgramRecoveryStat b) {
        final int billedCmp = b.totalBilledCents.compareTo(a.totalBilledCents);
        if (billedCmp != 0) {
          return billedCmp;
        }
        return b.studentsCount.compareTo(a.studentsCount);
      });

    Future<void> openNewPayment() async {
      final RecordPaymentResult? res = await showRecordPaymentDialog(
        context,
        ref: ref,
        students: students,
        allFees: fees,
      );
      if (res != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Paiement enregistré avec succès.')),
        );
      }
    }

    Future<void> openNewStudent() async {
      final bool created = await showCreateStudentDialog(context, ref: ref);
      if (created && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Compte étudiant créé avec succès.')),
        );
      }
    }

    Widget buildHeaderRow({required bool compact}) {
      final ThemeData theme = Theme.of(context);
      return Padding(
        padding: EdgeInsets.only(top: compact ? 10 : 12, bottom: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: <Widget>[
            Text(
              'Administration ScolaPay',
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: compact ? 19 : 21,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: AppColors.textPrimary,
              ),
            ),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: openNewStudent,
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                  label: const Text('Nouvel étudiant'),
                ),
                ScolaPayPillButton(
                  label: 'Nouveau paiement',
                  icon: Icons.arrow_forward_rounded,
                  variant: ScolaPayPillVariant.primary,
                  compact: true,
                  height: 40,
                  onPressed: openNewPayment,
                ),
              ],
            ),
          ],
        ),
      );
    }

    List<Widget> buildKpiCards() => <Widget>[
      AdminWebStatCard(
        label: 'Total facturé',
        value: CurrencyFormatter.formatCents(summary.totalAmountCents),
        icon: Icons.account_balance_rounded,
        accentColor: AdminWebColors.accentCoral,
        caption: '${summary.activeFeesCount} frais actif(s)',
        onTap: () => context.go('/admin/students'),
      ),
      AdminWebStatCard(
        label: 'Reste à percevoir',
        value: CurrencyFormatter.formatCents(summary.remainingAmountCents),
        icon: Icons.pending_actions_rounded,
        accentColor: AdminWebColors.accentIndigo,
        caption: summary.overdueFeesCount > 0
            ? '${summary.overdueFeesCount} en retard'
            : '$activePlansCount échéancier(s)',
        onTap: () => context.go('/admin/installments'),
      ),
      AdminWebStatCard(
        label: 'Étudiants actifs',
        value: '$activeStudentsCount',
        icon: Icons.school_rounded,
        accentColor: AdminWebColors.accentGold,
        caption: '${students.length} dossier(s)',
        onTap: () => context.go('/admin/students'),
      ),
      AdminWebStatCard(
        label: 'Total encaissé',
        value: CurrencyFormatter.formatCents(summary.paidAmountCents),
        icon: Icons.verified_rounded,
        accentColor: AdminWebColors.accentEmerald,
        caption: '${(summary.completionRate * 100).round()} % recouvré',
        onTap: () => context.go('/admin/payments'),
      ),
    ];

    return Scaffold(
      backgroundColor: AdminWebColors.canvasBg,
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints viewport) {
          // Mode bureau plein-viewport SANS scroll global dès que l'écran offre assez d'espace
          final bool zeroScrollDesktop =
              viewport.maxWidth >= 900 && viewport.maxHeight >= 520;

          if (zeroScrollDesktop) {
            final List<Widget> kpis = buildKpiCards();
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1400),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      buildHeaderRow(compact: false),

                      if (failedReceiptsCount > 0 ||
                          failedAuthSyncCount > 0) ...<Widget>[
                        _TechnicalAlertsBanner(
                          failedReceiptsCount: failedReceiptsCount,
                          failedAuthSyncCount: failedAuthSyncCount,
                          onOpenPayments: () => context.go('/admin/payments'),
                          onOpenUsers: () => context.go('/admin/users'),
                        ),
                        const SizedBox(height: 10),
                      ],

                      // 1. 4 KPI à bande colorée sur 1 ligne fixe
                      FadeSlideIn(
                        duration: const Duration(milliseconds: 220),
                        offsetY: 6,
                        child: Row(
                          children: <Widget>[
                            for (int i = 0; i < kpis.length; i++) ...<Widget>[
                              if (i > 0) const SizedBox(width: 14),
                              Expanded(child: kpis[i]),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      // 2. Rangée centrale proportionnelle (Calendrier 12 mois + Graphique 3D)
                      Expanded(
                        flex: 53,
                        child: FadeSlideIn(
                          duration: const Duration(milliseconds: 280),
                          offsetY: 8,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Expanded(
                                flex: 11,
                                child: _InteractiveCalendarCard(
                                  selectedYear: _selectedYear,
                                  selectedMonth: _selectedMonth,
                                  payments: payments,
                                  installments: installments,
                                  fitViewport: true,
                                  onSelectYear: (int y) =>
                                      setState(() => _selectedYear = y),
                                  onSelectMonth: (int m) =>
                                      setState(() => _selectedMonth = m),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                flex: 10,
                                child: _FinancialBarChart3DCard(
                                  summary: summary,
                                  activePlansCount: activePlansCount,
                                  fitViewport: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 14),

                      // 3. Rangée inférieure proportionnelle (Derniers paiements + Podium 3 cartes)
                      Expanded(
                        flex: 47,
                        child: FadeSlideIn(
                          duration: const Duration(milliseconds: 340),
                          offsetY: 10,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Expanded(
                                flex: 11,
                                child: _ProgramRecoveryOverviewCard(
                                  stats: programStats,
                                  fitViewport: true,
                                  onViewAll: () =>
                                      context.go('/admin/students'),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                flex: 10,
                                child: _FinancialStatusSummaryCard(
                                  activeStudentsCount: activeStudentsCount,
                                  upToDateCount: upToDateStudentsCount,
                                  notUpToDateCount: notUpToDateStudentsCount,
                                  overdueCount: overdueStudentsCount,
                                  programsCount: programStats.length,
                                  remainingAmountCents:
                                      summary.remainingAmountCents,
                                  fitViewport: true,
                                  onOpenStudents: () =>
                                      context.go('/admin/students'),
                                  onOpenInstallments: () =>
                                      context.go('/admin/installments'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          // Repli responsive fluide sur fenêtre très étroite ou courte
          final List<Widget> kpis = buildKpiCards();
          return ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: <Widget>[
              AdminWebContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    buildHeaderRow(compact: true),
                    if (failedReceiptsCount > 0 ||
                        failedAuthSyncCount > 0) ...<Widget>[
                      _TechnicalAlertsBanner(
                        failedReceiptsCount: failedReceiptsCount,
                        failedAuthSyncCount: failedAuthSyncCount,
                        onOpenPayments: () => context.go('/admin/payments'),
                        onOpenUsers: () => context.go('/admin/users'),
                      ),
                      const SizedBox(height: 12),
                    ],
                    LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints c) {
                        final int cols = c.maxWidth >= 560 ? 2 : 1;
                        final double w = (c.maxWidth - (cols - 1) * 12) / cols;
                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: kpis
                              .map((Widget card) => SizedBox(width: w, child: card))
                              .toList(growable: false),
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    _InteractiveCalendarCard(
                      selectedYear: _selectedYear,
                      selectedMonth: _selectedMonth,
                      payments: payments,
                      installments: installments,
                      fitViewport: false,
                      onSelectYear: (int y) =>
                          setState(() => _selectedYear = y),
                      onSelectMonth: (int m) =>
                          setState(() => _selectedMonth = m),
                    ),
                    const SizedBox(height: 14),
                    _FinancialBarChart3DCard(
                      summary: summary,
                      activePlansCount: activePlansCount,
                      fitViewport: false,
                    ),
                    const SizedBox(height: 14),
                    _ProgramRecoveryOverviewCard(
                      stats: programStats,
                      fitViewport: false,
                      onViewAll: () => context.go('/admin/students'),
                    ),
                    const SizedBox(height: 14),
                    _FinancialStatusSummaryCard(
                      activeStudentsCount: activeStudentsCount,
                      upToDateCount: upToDateStudentsCount,
                      notUpToDateCount: notUpToDateStudentsCount,
                      overdueCount: overdueStudentsCount,
                      programsCount: programStats.length,
                      remainingAmountCents: summary.remainingAmountCents,
                      fitViewport: false,
                      onOpenStudents: () => context.go('/admin/students'),
                      onOpenInstallments: () =>
                          context.go('/admin/installments'),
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

/// Carte Calendrier 12 mois adaptative (sans scroll en mode plein-viewport).
class _InteractiveCalendarCard extends StatelessWidget {
  const _InteractiveCalendarCard({
    required this.selectedYear,
    required this.selectedMonth,
    required this.payments,
    required this.installments,
    required this.fitViewport,
    required this.onSelectYear,
    required this.onSelectMonth,
  });

  final int selectedYear;
  final int selectedMonth;
  final List<Payment> payments;
  final List<InstallmentItem> installments;
  final bool fitViewport;
  final ValueChanged<int> onSelectYear;
  final ValueChanged<int> onSelectMonth;

  static const List<String> _monthsFr = <String>[
    'Janvier',
    'Février',
    'Mars',
    'Avril',
    'Mai',
    'Juin',
    'Juillet',
    'Août',
    'Septembre',
    'Octobre',
    'Novembre',
    'Décembre',
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int currentYear = DateTime.now().year;
    final List<int> years = List<int>.generate(
      6,
      (int i) => currentYear - 2 + i,
    );

    final Map<int, int> paidCentsByMonth = <int, int>{};
    final Map<int, int> paidCountByMonth = <int, int>{};
    for (final Payment p in payments) {
      if (p.isValidated && p.paidAt.year == selectedYear) {
        final int m = p.paidAt.month;
        paidCentsByMonth[m] = (paidCentsByMonth[m] ?? 0) + p.amountCents;
        paidCountByMonth[m] = (paidCountByMonth[m] ?? 0) + 1;
      }
    }

    final Map<int, int> dueInstallmentsByMonth = <int, int>{};
    for (final InstallmentItem item in installments) {
      if (!item.isSuperseded &&
          item.planStatus == InstallmentPlanStatus.active &&
          item.dueDate.year == selectedYear) {
        final int m = item.dueDate.month;
        dueInstallmentsByMonth[m] = (dueInstallmentsByMonth[m] ?? 0) + 1;
      }
    }

    final int monthPaidCents = paidCentsByMonth[selectedMonth] ?? 0;
    final int monthPaidCount = paidCountByMonth[selectedMonth] ?? 0;
    final int monthDueCount = dueInstallmentsByMonth[selectedMonth] ?? 0;

    Widget buildMonthRow(int row) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int col = 0; col < 3; col++) ...<Widget>[
            if (col > 0) const SizedBox(width: 6),
            Expanded(
              child: _CalendarMonthCell(
                monthLabel: _monthsFr[row * 3 + col],
                selected: (row * 3 + col + 1) == selectedMonth,
                hasPayments: (paidCountByMonth[row * 3 + col + 1] ?? 0) > 0,
                hasInstallments:
                    (dueInstallmentsByMonth[row * 3 + col + 1] ?? 0) > 0,
                onTap: () => onSelectMonth(row * 3 + col + 1),
              ),
            ),
          ],
        ],
      );
    }

    return AdminWebSectionCard(
      title: 'Calendrier des encaissements',
      expandChild: fitViewport,
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Barre d'années interactive
          Row(
            children: <Widget>[
              for (int i = 0; i < years.length; i++) ...<Widget>[
                Expanded(
                  child: InkWell(
                    onTap: () => onSelectYear(years[i]),
                    borderRadius: BorderRadius.circular(5),
                    child: Column(
                      children: <Widget>[
                        Text(
                          '${years[i]}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11.5,
                            fontWeight: years[i] == selectedYear
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: years[i] == selectedYear
                                ? AdminWebColors.sidebarBgTop
                                : AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 3),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                            color: years[i] == selectedYear
                                ? AdminWebColors.accentIndigo
                                : const Color(0xFFDDE3EF),
                            borderRadius: BorderRadius.horizontal(
                              left: i == 0
                                  ? const Radius.circular(6)
                                  : Radius.zero,
                              right: i == years.length - 1
                                  ? const Radius.circular(6)
                                  : Radius.zero,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),

          // Grille 4×3 adaptative à la hauteur de l'écran
          if (fitViewport)
            Expanded(
              child: Column(
                children: <Widget>[
                  for (int row = 0; row < 4; row++) ...<Widget>[
                    if (row > 0) const SizedBox(height: 5),
                    Expanded(child: buildMonthRow(row)),
                  ],
                ],
              ),
            )
          else
            Column(
              children: <Widget>[
                for (int row = 0; row < 4; row++) ...<Widget>[
                  if (row > 0) const SizedBox(height: 6),
                  SizedBox(height: 36, child: buildMonthRow(row)),
                ],
              ],
            ),

          const SizedBox(height: 8),
          // Résumé en direct du mois sélectionné
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: AdminWebColors.canvasBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '${_monthsFr[selectedMonth - 1]} $selectedYear : $monthPaidCount paiement(s) • $monthDueCount échéance(s)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 11.5,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  CurrencyFormatter.formatCents(monthPaidCents),
                  style: AppTextStyles.amountSmall(
                    context,
                    color: monthPaidCents > 0
                        ? AdminWebColors.accentEmerald
                        : AppColors.textMuted,
                  ).copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CalendarMonthCell extends StatelessWidget {
  const _CalendarMonthCell({
    required this.monthLabel,
    required this.selected,
    required this.hasPayments,
    required this.hasInstallments,
    required this.onTap,
  });

  final String monthLabel;
  final bool selected;
  final bool hasPayments;
  final bool hasInstallments;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Material(
      color: selected ? AppColors.irisYellow : AppColors.surfaceSubtle,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  monthLabel,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: selected
                        ? AppColors.onIrisYellow
                        : AppColors.primary,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (hasPayments || hasInstallments)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (hasPayments)
                      Container(
                        width: 5.5,
                        height: 5.5,
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.onIrisYellow
                              : AdminWebColors.accentEmerald,
                          shape: BoxShape.circle,
                        ),
                      ),
                    if (hasPayments && hasInstallments)
                      const SizedBox(width: 3),
                    if (hasInstallments)
                      Container(
                        width: 5.5,
                        height: 5.5,
                        decoration: BoxDecoration(
                          color: selected
                              ? Colors.white
                              : AdminWebColors.accentIndigo,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Carte Graphique 3D en barres verticales s'adaptant exactement à la hauteur du viewport.
class _FinancialBarChart3DCard extends StatelessWidget {
  const _FinancialBarChart3DCard({
    required this.summary,
    required this.activePlansCount,
    required this.fitViewport,
  });

  final TuitionBalanceSummary summary;
  final int activePlansCount;
  final bool fitViewport;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final int maxCents = math.max(
      100,
      math.max(
        summary.totalAmountCents,
        math.max(summary.paidAmountCents, summary.remainingAmountCents),
      ),
    );

    final List<_Bar3DItem> bars = <_Bar3DItem>[
      _Bar3DItem(
        label: 'Facturé',
        valueCents: summary.totalAmountCents,
        frontColor: AdminWebColors.accentIndigo,
        topColor: const Color(0xFF1E3A6E),
        sideColor: const Color(0xFF000B1E),
      ),
      _Bar3DItem(
        label: 'Reste dû',
        valueCents: summary.remainingAmountCents,
        frontColor: AdminWebColors.accentGold,
        topColor: AppColors.irisYellowLight,
        sideColor: const Color(0xFFCFA100),
      ),
      _Bar3DItem(
        label: 'Encaissé',
        valueCents: summary.paidAmountCents,
        frontColor: AdminWebColors.accentEmerald,
        topColor: const Color(0xFF4CD68A),
        sideColor: const Color(0xFF1A7D48),
      ),
    ];

    final Widget legend = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _LegendMetricRow(
          dotColor: AdminWebColors.accentIndigo,
          label: 'Total facturé',
          value: CurrencyFormatter.formatCents(summary.totalAmountCents),
        ),
        const SizedBox(height: 10),
        _LegendMetricRow(
          dotColor: AdminWebColors.accentEmerald,
          label: 'Total encaissé',
          value: CurrencyFormatter.formatCents(summary.paidAmountCents),
        ),
        const SizedBox(height: 10),
        _LegendMetricRow(
          dotColor: AdminWebColors.accentGold,
          label: 'Reste à percevoir',
          value: CurrencyFormatter.formatCents(summary.remainingAmountCents),
        ),
        const SizedBox(height: 8),
        Text(
          '$activePlansCount échéancier(s) actif(s)',
          style: theme.textTheme.bodySmall?.copyWith(
            color: AppColors.textMuted,
            fontSize: 11,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    Widget buildChart({required bool expand}) {
      return TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: 1),
        duration: const Duration(milliseconds: 520),
        curve: Curves.easeOutCubic,
        builder: (BuildContext context, double progress, _) {
          final CustomPaint paint = CustomPaint(
            painter: _BarChart3DPainter(
              bars: bars,
              maxCents: maxCents,
              progress: progress,
              labelStyle: theme.textTheme.bodySmall!.copyWith(
                fontSize: 10.5,
                color: AppColors.textMuted,
              ),
            ),
            child: const SizedBox.expand(),
          );
          return expand ? paint : SizedBox(height: 180, child: paint);
        },
      );
    }

    return AdminWebSectionCard(
      title: 'Répartition financière',
      expandChild: fitViewport,
      trailing: Text(
        'EUR • ${AppConstants.defaultAcademicYear}',
        style: theme.textTheme.bodySmall?.copyWith(
          color: AppColors.textMuted,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
      child: fitViewport
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  flex: 5,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SizedBox(width: 170, child: legend),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(flex: 7, child: buildChart(expand: true)),
              ],
            )
          : LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                if (c.maxWidth >= 380) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: <Widget>[
                      Expanded(flex: 5, child: legend),
                      const SizedBox(width: 12),
                      Expanded(flex: 7, child: buildChart(expand: false)),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    legend,
                    const SizedBox(height: 14),
                    buildChart(expand: false),
                  ],
                );
              },
            ),
    );
  }
}

class _LegendMetricRow extends StatelessWidget {
  const _LegendMetricRow({
    required this.dotColor,
    required this.label,
    required this.value,
  });

  final Color dotColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                value,
                style: AppTextStyles.amountSmall(
                  context,
                  color: AppColors.textPrimary,
                ).copyWith(fontSize: 13.5, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bar3DItem {
  const _Bar3DItem({
    required this.label,
    required this.valueCents,
    required this.frontColor,
    required this.topColor,
    required this.sideColor,
  });

  final String label;
  final int valueCents;
  final Color frontColor;
  final Color topColor;
  final Color sideColor;
}

class _BarChart3DPainter extends CustomPainter {
  const _BarChart3DPainter({
    required this.bars,
    required this.maxCents,
    required this.progress,
    required this.labelStyle,
  });

  final List<_Bar3DItem> bars;
  final int maxCents;
  final double progress;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    const double leftGutter = 46;
    const double topPad = 10;
    const double bottomPad = 22;
    final double chartWidth = math.max(40, size.width - leftGutter - 8);
    final double chartHeight = math.max(36, size.height - topPad - bottomPad);
    final double baseY = topPad + chartHeight;

    final Paint gridPaint = Paint()
      ..color = const Color(0xFFE5EAF4)
      ..strokeWidth = 1;

    for (int i = 0; i <= 4; i++) {
      final double y = baseY - (chartHeight * i / 4);
      canvas.drawLine(
        Offset(leftGutter, y),
        Offset(leftGutter + chartWidth, y),
        gridPaint,
      );

      final int euros = ((maxCents / 100.0) * i / 4).round();
      final TextPainter tp = TextPainter(
        text: TextSpan(text: '$euros€', style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftGutter - 6);
      tp.paint(canvas, Offset(leftGutter - tp.width - 8, y - tp.height / 2));
    }

    final double slotWidth = chartWidth / bars.length;
    final double barW = math.min(28.0, slotWidth * 0.42);
    const double depthX = 8;
    const double depthY = 6;

    for (int i = 0; i < bars.length; i++) {
      final _Bar3DItem item = bars[i];
      final double ratio = (item.valueCents / maxCents).clamp(0.0, 1.0);
      final double rawH = chartHeight * ratio * progress;
      final double barH = item.valueCents > 0 ? math.max(10.0, rawH) : 3.0;
      final double x = leftGutter + slotWidth * i + (slotWidth - barW) / 2;
      final double topY = baseY - barH;

      canvas.drawRect(
        Rect.fromLTWH(x, topY, barW, barH),
        Paint()..color = item.frontColor,
      );

      final Path topFace = Path()
        ..moveTo(x, topY)
        ..lineTo(x + depthX, topY - depthY)
        ..lineTo(x + barW + depthX, topY - depthY)
        ..lineTo(x + barW, topY)
        ..close();
      canvas.drawPath(topFace, Paint()..color = item.topColor);

      final Path sideFace = Path()
        ..moveTo(x + barW, topY)
        ..lineTo(x + barW + depthX, topY - depthY)
        ..lineTo(x + barW + depthX, baseY - depthY)
        ..lineTo(x + barW, baseY)
        ..close();
      canvas.drawPath(sideFace, Paint()..color = item.sideColor);

      final TextPainter labelTp = TextPainter(
        text: TextSpan(
          text: item.label,
          style: labelStyle.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: slotWidth + 6);
      labelTp.paint(
        canvas,
        Offset(x + (barW - labelTp.width) / 2 + 2, baseY + 5),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarChart3DPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.maxCents != maxCents ||
        oldDelegate.bars != bars;
  }
}

class _ProgramAgg {
  _ProgramAgg({required this.label});

  final String label;
  int studentsCount = 0;
  int overdueCount = 0;
  int totalBilledCents = 0;
  int totalPaidCents = 0;
}

class _ProgramRecoveryStat {
  const _ProgramRecoveryStat({
    required this.label,
    required this.studentsCount,
    required this.overdueCount,
    required this.totalBilledCents,
    required this.totalPaidCents,
  });

  final String label;
  final int studentsCount;
  final int overdueCount;
  final int totalBilledCents;
  final int totalPaidCents;

  double get completionRate => totalBilledCents <= 0
      ? 0.0
      : (totalPaidCents / totalBilledCents).clamp(0.0, 1.0);
}

/// Carte analytique exécutive : avancement du recouvrement par filière.
/// Remplace la liste individuelle de paiements pour rester lisible à grande échelle.
class _ProgramRecoveryOverviewCard extends StatelessWidget {
  const _ProgramRecoveryOverviewCard({
    required this.stats,
    required this.fitViewport,
    required this.onViewAll,
  });

  final List<_ProgramRecoveryStat> stats;
  final bool fitViewport;
  final VoidCallback onViewAll;

  Widget _buildRow(BuildContext context, _ProgramRecoveryStat stat) {
    final ThemeData theme = Theme.of(context);
    final int pct = (stat.completionRate * 100).round();
    final Color barColor = stat.overdueCount > 0
        ? AppColors.error
        : pct >= 100
        ? AdminWebColors.accentEmerald
        : AppColors.secondary;

    return InkWell(
      onTap: onViewAll,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: barColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    stat.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${stat.studentsCount} étud.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$pct %',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: barColor,
                  ).copyWith(fontSize: 12.5),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                const SizedBox(width: 17),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: stat.completionRate,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFEDF1F7),
                      valueColor: AlwaysStoppedAnimation<Color>(barColor),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  stat.totalBilledCents > 0
                      ? '${CurrencyFormatter.formatCents(stat.totalPaidCents)} / ${CurrencyFormatter.formatCents(stat.totalBilledCents)}'
                      : 'Non facturé',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return AdminWebSectionCard(
      title: 'Recouvrement par filière',
      expandChild: fitViewport,
      trailing: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.border, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        ),
        onPressed: onViewAll,
        child: const Text(
          'Voir filières',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
      child: stats.isEmpty
          ? Center(
              child: Text(
                'Aucune filière enregistrée pour le moment.',
                style: theme.textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
            )
          : fitViewport
          ? ListView.separated(
              itemCount: stats.length,
              separatorBuilder: (_, _) =>
                  const Divider(height: 1, color: Color(0xFFF1F4F9)),
              itemBuilder: (BuildContext context, int i) =>
                  _buildRow(context, stats[i]),
            )
          : Column(
              children: <Widget>[
                for (int i = 0; i < stats.length; i++) ...<Widget>[
                  if (i > 0)
                    const Divider(height: 1, color: Color(0xFFF1F4F9)),
                  _buildRow(context, stats[i]),
                ],
              ],
            ),
    );
  }
}

/// Carte inférieure droite : synthèse globale (À jour / Non à jour / En retard)
/// adaptée à tout volume d'étudiants, sans lister d'étudiants individuels.
class _FinancialStatusSummaryCard extends StatelessWidget {
  const _FinancialStatusSummaryCard({
    required this.activeStudentsCount,
    required this.upToDateCount,
    required this.notUpToDateCount,
    required this.overdueCount,
    required this.programsCount,
    required this.remainingAmountCents,
    required this.fitViewport,
    required this.onOpenStudents,
    required this.onOpenInstallments,
  });

  final int activeStudentsCount;
  final int upToDateCount;
  final int notUpToDateCount;
  final int overdueCount;
  final int programsCount;
  final int remainingAmountCents;
  final bool fitViewport;
  final VoidCallback onOpenStudents;
  final VoidCallback onOpenInstallments;

  static const List<List<Color>> _cardGradients = <List<Color>>[
    <Color>[Color(0xFF26A769), Color(0xFF1B8752)],
    <Color>[Color(0xFF0D2C61), Color(0xFF001434)],
    <Color>[Color(0xFFFDC500), Color(0xFFE5AE00)],
  ];

  @override
  Widget build(BuildContext context) {
    final int upToDatePct = activeStudentsCount == 0
        ? 0
        : ((upToDateCount / activeStudentsCount) * 100).round();

    final List<Widget> tiles = <Widget>[
      _VibrantPodiumTile(
        gradientColors: _cardGradients[0],
        icon: Icons.verified_rounded,
        title: 'Étudiants à jour',
        bigMetric: '$upToDateCount',
        badgeLabel: '$upToDatePct % des actifs',
        onTap: onOpenStudents,
      ),
      _VibrantPodiumTile(
        gradientColors: _cardGradients[1],
        icon: Icons.pending_actions_rounded,
        title: 'Non à jour',
        bigMetric: '$notUpToDateCount',
        badgeLabel: remainingAmountCents > 0
            ? CurrencyFormatter.formatCents(remainingAmountCents)
            : 'Par filière',
        onTap: onOpenStudents,
      ),
      _VibrantPodiumTile(
        gradientColors: _cardGradients[2],
        darkForeground: true,
        icon: overdueCount > 0
            ? Icons.warning_amber_rounded
            : Icons.school_rounded,
        title: overdueCount > 0 ? 'En retard' : 'Filières actives',
        bigMetric: overdueCount > 0 ? '$overdueCount' : '$programsCount',
        badgeLabel: overdueCount > 0 ? 'Relancer' : 'Voir filières',
        onTap: overdueCount > 0 ? onOpenInstallments : onOpenStudents,
      ),
    ];

    final Widget rowOfTiles = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < tiles.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: tiles[i]),
        ],
      ],
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderCard, width: 1.1),
        boxShadow: AppShadows.cardSoft,
      ),
      child: fitViewport
          ? rowOfTiles
          : LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                if (c.maxWidth < 380) {
                  return Column(
                    children: <Widget>[
                      for (int i = 0; i < tiles.length; i++) ...<Widget>[
                        if (i > 0) const SizedBox(height: 10),
                        SizedBox(height: 184, child: tiles[i]),
                      ],
                    ],
                  );
                }
                return SizedBox(height: 204, child: rowOfTiles);
              },
            ),
    );
  }
}

class _VibrantPodiumTile extends StatefulWidget {
  const _VibrantPodiumTile({
    required this.gradientColors,
    required this.title,
    required this.bigMetric,
    required this.badgeLabel,
    required this.onTap,
    this.darkForeground = false,
    required this.icon,
  });

  final List<Color> gradientColors;
  final bool darkForeground;
  final IconData icon;
  final String title;
  final String bigMetric;
  final String badgeLabel;
  final VoidCallback onTap;

  @override
  State<_VibrantPodiumTile> createState() => _VibrantPodiumTileState();
}

class _VibrantPodiumTileState extends State<_VibrantPodiumTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color fgColor =
        widget.darkForeground ? AppColors.onIrisYellow : Colors.white;
    final Color avatarBg =
        widget.darkForeground ? AppColors.primary : Colors.white;
    final Color avatarFg = widget.darkForeground
        ? AppColors.irisYellow
        : widget.gradientColors.last;
    final Color pillBg = widget.darkForeground
        ? AppColors.primary.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.22);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _hovered ? -3.5 : 0, 0),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: widget.gradientColors,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: widget.gradientColors.last.withValues(
                alpha: _hovered ? 0.42 : 0.24,
              ),
              blurRadius: _hovered ? 20 : 12,
              offset: Offset(0, _hovered ? 10 : 5),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final bool tight = c.maxHeight < 190;
                final double avatarSize = tight ? 38 : 48;

                return Stack(
                  children: <Widget>[
                    Positioned(
                      top: -18,
                      left: -18,
                      child: Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.16),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: -12,
                      right: -18,
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: tight ? 10 : 14,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          Container(
                            width: avatarSize,
                            height: avatarSize,
                            decoration: BoxDecoration(
                              color: avatarBg,
                              shape: BoxShape.circle,
                              boxShadow: <BoxShadow>[
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.12),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              widget.icon,
                              size: tight ? 20 : 23,
                              color: avatarFg,
                            ),
                          ),
                          Flexible(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  widget.title,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: fgColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: tight ? 11.5 : 12.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    widget.bigMetric,
                                    style: AppTextStyles.amountLarge(
                                      context,
                                      color: fgColor,
                                    ).copyWith(fontSize: tight ? 18 : 21),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            padding: EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: tight ? 5 : 7,
                            ),
                            decoration: BoxDecoration(
                              color: pillBg,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              widget.badgeLabel,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: fgColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TechnicalAlertsBanner extends StatelessWidget {
  const _TechnicalAlertsBanner({
    required this.failedReceiptsCount,
    required this.failedAuthSyncCount,
    required this.onOpenPayments,
    required this.onOpenUsers,
  });

  final int failedReceiptsCount;
  final int failedAuthSyncCount;
  final VoidCallback onOpenPayments;
  final VoidCallback onOpenUsers;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.errorContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.28)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 6,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.error,
                size: 18,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  <String>[
                    if (failedReceiptsCount > 0)
                      '$failedReceiptsCount reçu(s) PDF en échec',
                    if (failedAuthSyncCount > 0)
                      '$failedAuthSyncCount compte(s) Auth à resynchroniser',
                  ].join('  •  '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.onErrorContainer,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: <Widget>[
              if (failedReceiptsCount > 0)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.onErrorContainer,
                    minimumSize: const Size(0, 30),
                  ),
                  onPressed: onOpenPayments,
                  child: const Text('Paiements →'),
                ),
              if (failedAuthSyncCount > 0)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.onErrorContainer,
                    minimumSize: const Size(0, 30),
                  ),
                  onPressed: onOpenUsers,
                  child: const Text('Comptes →'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
