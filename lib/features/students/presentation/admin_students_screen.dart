import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_dialogs.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

enum _StudentFilter { active, all, overdue, installmentsAuthorized }

/// Espace Administration Web : répertoire tabulaire des étudiants avec suivi du recouvrement.
class AdminStudentsScreen extends ConsumerStatefulWidget {
  const AdminStudentsScreen({super.key});

  @override
  ConsumerState<AdminStudentsScreen> createState() =>
      _AdminStudentsScreenState();
}

class _AdminStudentsScreenState extends ConsumerState<AdminStudentsScreen> {
  final TextEditingController _searchController = TextEditingController();
  _StudentFilter _filter = _StudentFilter.active;

  static const List<AdminWebTableColumn> _tableColumns = <AdminWebTableColumn>[
    AdminWebTableColumn(label: 'Étudiant', flex: 3),
    AdminWebTableColumn(label: 'Matricule & Filière', flex: 3),
    AdminWebTableColumn(label: 'Échéances', flex: 2),
    AdminWebTableColumn(label: 'Recouvrement', flex: 2),
    AdminWebTableColumn(
      label: 'Payé',
      flex: 2,
      alignment: Alignment.centerRight,
    ),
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
      label: '',
      flex: 2,
      alignment: Alignment.centerRight,
    ),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _createStudent() async {
    final bool created = await showCreateStudentDialog(context, ref: ref);
    if (created && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Compte étudiant créé avec succès.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Student>> studentsAsync = ref.watch(
      allStudentsProvider,
    );
    final List<TuitionFee> allFees =
        ref.watch(allTuitionFeesProvider).value ?? const <TuitionFee>[];
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    final Map<String, List<TuitionFee>> feesByStudent =
        <String, List<TuitionFee>>{};
    for (final TuitionFee fee in allFees) {
      feesByStudent.putIfAbsent(fee.studentId, () => <TuitionFee>[]).add(fee);
    }

    final List<Student> allStudents =
        studentsAsync.value ?? const <Student>[];
    final Map<String, TuitionBalanceSummary> summaryByStudent =
        <String, TuitionBalanceSummary>{
          for (final Student s in allStudents)
            s.id: TuitionCalculator.compute(
              fees: feesByStudent[s.id] ?? const <TuitionFee>[],
            ),
        };

    final int activeCount = allStudents.where((Student s) => s.isActive).length;
    final int overdueStudentsCount = allStudents
        .where(
          (Student s) =>
              s.isActive && (summaryByStudent[s.id]?.overdueFeesCount ?? 0) > 0,
        )
        .length;
    final int authorizedCount = allStudents
        .where((Student s) => s.isInstallmentAuthorized)
        .length;

    return Scaffold(
      backgroundColor: AdminWebColors.canvasBg,
      body: studentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(error).message,
          onRetry: () => ref.invalidate(allStudentsProvider),
        ),
        data: (List<Student> students) {
          final String q = _searchController.text.trim().toLowerCase();
          final List<Student> filtered = students
              .where((Student s) {
                final bool matchesFilter = switch (_filter) {
                  _StudentFilter.active => s.isActive,
                  _StudentFilter.all => true,
                  _StudentFilter.overdue =>
                    s.isActive &&
                        (summaryByStudent[s.id]?.overdueFeesCount ?? 0) > 0,
                  _StudentFilter.installmentsAuthorized =>
                    s.isInstallmentAuthorized,
                };
                if (!matchesFilter) {
                  return false;
                }
                if (q.isEmpty) {
                  return true;
                }
                return s.fullName.toLowerCase().contains(q) ||
                    s.studentNumber.toLowerCase().contains(q) ||
                    (s.program?.toLowerCase().contains(q) ?? false) ||
                    s.email.toLowerCase().contains(q);
              })
              .toList(growable: false);

          final Widget header = AdminWebPageHeader(
            breadcrumb: 'GESTION FINANCIÈRE • RÉPERTOIRE',
            title: 'Étudiants',
            countBadge: '${allStudents.length}',
            actions: <Widget>[
              ScolaPayPillButton(
                label: 'Nouvel étudiant',
                icon: Icons.arrow_forward_rounded,
                variant: ScolaPayPillVariant.primary,
                compact: true,
                height: 42,
                onPressed: _createStudent,
              ),
            ],
          );

          final Widget toolbar = AdminWebToolbar(
            searchController: _searchController,
            searchHint:
                'Rechercher par nom, matricule, filière ou e-mail...',
            onSearchChanged: (_) => setState(() {}),
            filters: FilterPillBar<_StudentFilter>(
              selectedValue: _filter,
              onSelected: (_StudentFilter value) =>
                  setState(() => _filter = value),
              options: <FilterPillOption<_StudentFilter>>[
                FilterPillOption<_StudentFilter>(
                  value: _StudentFilter.active,
                  label: 'Actifs',
                  count: activeCount,
                ),
                FilterPillOption<_StudentFilter>(
                  value: _StudentFilter.all,
                  label: 'Tous',
                  count: allStudents.length,
                ),
                FilterPillOption<_StudentFilter>(
                  value: _StudentFilter.overdue,
                  label: 'En retard',
                  count: overdueStudentsCount,
                ),
                FilterPillOption<_StudentFilter>(
                  value: _StudentFilter.installmentsAuthorized,
                  label: 'Échéances autorisées',
                  count: authorizedCount,
                ),
              ],
            ),
          );

          List<Widget> buildTableRows() {
            return filtered.map((Student student) {
              final TuitionBalanceSummary summary =
                  summaryByStudent[student.id] ??
                  TuitionCalculator.compute(fees: const <TuitionFee>[]);
              final StatusBadgeTone authTone =
                  switch (student.installmentAuthorizationStatus) {
                    InstallmentAuthorizationStatus.authorized =>
                      StatusBadgeTone.success,
                    InstallmentAuthorizationStatus.refused =>
                      StatusBadgeTone.error,
                    InstallmentAuthorizationStatus.notAuthorized =>
                      StatusBadgeTone.neutral,
                  };

              return AdminWebTableRow(
                columns: _tableColumns,
                onTap: () => context.push('/admin/students/${student.id}'),
                cells: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          gradient: student.isActive
                              ? AppGradients.brandMark
                              : null,
                          color: student.isActive
                              ? null
                              : AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          student.initials,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: student.isActive
                                ? Colors.white
                                : AppColors.textMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              student.fullName,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              student.email,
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
                        student.studentNumber,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        student.program != null && student.program!.isNotEmpty
                            ? '${student.program} • ${student.academicYear}'
                            : student.academicYear,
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
                    label: student.installmentAuthorizationStatus.label,
                    tone: authTone,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        '${(summary.completionRate * 100).round()} %',
                        style: AppTextStyles.amountSmall(
                          context,
                          color: AppColors.textSecondary,
                        ).copyWith(fontSize: 12),
                      ),
                      const SizedBox(height: 5),
                      TuitionProgressBar(
                        progress: summary.completionRate,
                        height: 5,
                      ),
                    ],
                  ),
                  Text(
                    CurrencyFormatter.formatCents(summary.paidAmountCents),
                    style: AppTextStyles.amountSmall(
                      context,
                      color: semantic.paymentValidated,
                    ),
                  ),
                  Text(
                    CurrencyFormatter.formatCents(summary.remainingAmountCents),
                    style: AppTextStyles.amountSmall(
                      context,
                      color: summary.remainingAmountCents > 0
                          ? AppColors.primary
                          : semantic.paymentValidated,
                    ),
                  ),
                  StatusBadge(
                    label: !student.isActive
                        ? 'Archivé'
                        : summary.overdueFeesCount > 0
                        ? 'En retard'
                        : 'Actif',
                    tone: !student.isActive
                        ? StatusBadgeTone.neutral
                        : summary.overdueFeesCount > 0
                        ? StatusBadgeTone.error
                        : StatusBadgeTone.success,
                  ),
                  TablePillActionButton(
                    label: 'Voir détails',
                    onPressed: () =>
                        context.push('/admin/students/${student.id}'),
                  ),
                ],
              );
            }).toList(growable: false);
          }

          return LayoutBuilder(
            builder: (BuildContext context, BoxConstraints viewport) {
              final bool fixedDesktopFrame =
                  viewport.maxWidth >= 880 && viewport.maxHeight >= 460;

              if (fixedDesktopFrame) {
                return AdminWebContainer(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      header,
                      toolbar,
                      const SizedBox(height: 14),
                      Expanded(
                        child: filtered.isEmpty
                            ? SurfaceCard(
                                child: EmptyStateView(
                                  icon: Icons.school_outlined,
                                  title: 'Aucun étudiant trouvé',
                                  subtitle: q.isNotEmpty
                                      ? 'Aucun résultat ne correspond à « ${_searchController.text.trim()} ».'
                                      : 'Ajoutez un premier compte étudiant pour suivre ses frais de scolarité.',
                                  action: q.isEmpty
                                      ? FilledButton.icon(
                                          onPressed: _createStudent,
                                          icon: const Icon(
                                            Icons.person_add_alt_1_rounded,
                                          ),
                                          label: const Text(
                                            'Créer un étudiant',
                                          ),
                                        )
                                      : null,
                                ),
                              )
                            : AdminWebTableCard(
                                columns: _tableColumns,
                                scrollableBody: true,
                                footerLabel:
                                    '${filtered.length} étudiant(s) affiché(s) sur ${allStudents.length}',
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
                          SurfaceCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 36,
                            ),
                            child: EmptyStateView(
                              icon: Icons.school_outlined,
                              title: 'Aucun étudiant trouvé',
                              subtitle: q.isNotEmpty
                                  ? 'Aucun résultat ne correspond à « ${_searchController.text.trim()} ».'
                                  : 'Ajoutez un premier compte étudiant.',
                            ),
                          )
                        else
                          for (
                            int i = 0;
                            i < filtered.length;
                            i++
                          ) ...<Widget>[
                            if (i > 0) const SizedBox(height: 10),
                            _CompactStudentCard(
                              student: filtered[i],
                              summary:
                                  summaryByStudent[filtered[i].id] ??
                                  TuitionCalculator.compute(
                                    fees: const <TuitionFee>[],
                                  ),
                              onTap: () => context.push(
                                '/admin/students/${filtered[i].id}',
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

class _CompactStudentCard extends StatelessWidget {
  const _CompactStudentCard({
    required this.student,
    required this.summary,
    required this.onTap,
  });

  final Student student;
  final TuitionBalanceSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);

    return SurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: student.isActive ? AppGradients.brandMark : null,
                  color: student.isActive ? null : AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  student.initials,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: student.isActive ? Colors.white : AppColors.textMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      student.fullName,
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${student.studentNumber}${student.program != null && student.program!.isNotEmpty ? ' • ${student.program}' : ''}',
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
              ),
            ],
          ),
          const SizedBox(height: 12),
          TuitionProgressBar(progress: summary.completionRate, height: 6),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: <Widget>[
                Text(
                  'Payé ${CurrencyFormatter.formatCents(summary.paidAmountCents)}',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: semantic.paymentValidated,
                  ),
                ),
                Text(
                  'Reste ${CurrencyFormatter.formatCents(summary.remainingAmountCents)}',
                  style: AppTextStyles.amountSmall(
                    context,
                    color: AppColors.primary,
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
