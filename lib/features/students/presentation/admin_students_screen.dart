import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/notifications/domain/notification_repository.dart';
import 'package:scolapay/features/notifications/presentation/notification_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/presentation/student_dialogs.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';
import 'package:scolapay/features/tuition/domain/tuition_calculator.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

enum _StudentFilter { all, overdue, notUpToDate, upToDate }

enum _FiliereFilter { all, withOverdue, withNotUpToDate, allUpToDate }

enum _GroupTargetMode { overdueOnly, allNotUpToDate }

class _StudentStanding {
  const _StudentStanding({
    required this.summary,
    required this.overdueInstallmentsCount,
    required this.primaryUnpaidFeeId,
    required this.isActive,
  });

  final TuitionBalanceSummary summary;
  final int overdueInstallmentsCount;
  final String? primaryUnpaidFeeId;
  final bool isActive;

  bool get isOverdue =>
      isActive &&
      (summary.overdueFeesCount > 0 || overdueInstallmentsCount > 0);

  /// Étudiant actif n'ayant encore effectué aucun paiement (0 € payé).
  bool get hasNoPaymentYet =>
      isActive && !isOverdue && summary.paidAmountCents == 0;

  /// Un étudiant n'est « À jour » que s'il est actif, sans retard,
  /// possède au moins un frais facturé (> 0 €) et un solde restant à 0 €.
  bool get isUpToDate =>
      isActive &&
      !isOverdue &&
      summary.totalAmountCents > 0 &&
      summary.remainingAmountCents == 0;

  /// Non à jour : en retard, aucun paiement effectué, ou solde restant > 0 €.
  bool get isNotUpToDate => isActive && !isUpToDate;
}

class _FiliereGroup {
  const _FiliereGroup({
    required this.key,
    required this.label,
    required this.students,
    required this.overdueStudents,
    required this.notUpToDateStudents,
    required this.upToDateCount,
    required this.totalBilledCents,
    required this.totalPaidCents,
    required this.totalRemainingCents,
  });

  final String key;
  final String label;
  final List<Student> students;
  final List<Student> overdueStudents;
  final List<Student> notUpToDateStudents;
  final int upToDateCount;
  final int totalBilledCents;
  final int totalPaidCents;
  final int totalRemainingCents;

  double get completionRate => totalBilledCents <= 0
      ? 0.0
      : (totalPaidCents / totalBilledCents).clamp(0.0, 1.0);
}

/// Espace Administration Web :
/// - Vue 1 : Cartes modernes alignées par filière (résumé retard / non à jour / à jour + notification groupée).
/// - Vue 2 : Clic sur une carte → ouverture du tableau détaillé de cette filière.
class AdminStudentsScreen extends ConsumerStatefulWidget {
  const AdminStudentsScreen({super.key});

  @override
  ConsumerState<AdminStudentsScreen> createState() =>
      _AdminStudentsScreenState();
}

class _AdminStudentsScreenState extends ConsumerState<AdminStudentsScreen> {
  static const String _noProgramKey = '__no_program__';

  final TextEditingController _searchController = TextEditingController();
  _FiliereFilter _filiereFilter = _FiliereFilter.all;
  _StudentFilter _studentFilter = _StudentFilter.all;
  String? _openedProgramKey;
  int _filierePage = 1;
  static const int _filieresPerPage = 6;

  static const List<AdminWebTableColumn> _tableColumns = <AdminWebTableColumn>[
    AdminWebTableColumn(label: 'Étudiant', flex: 3),
    AdminWebTableColumn(label: 'Matricule', flex: 2),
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

  void _openFiliere(String key) {
    setState(() {
      _openedProgramKey = key;
      _studentFilter = _StudentFilter.all;
      _searchController.clear();
    });
  }

  void _closeFiliere() {
    setState(() {
      _openedProgramKey = null;
      _searchController.clear();
    });
  }

  Future<void> _openGroupReminderDialog({
    required String scopeLabel,
    required List<BulkNotificationRecipient> overdueRecipients,
    required List<BulkNotificationRecipient> notUpToDateRecipients,
  }) async {
    if (notUpToDateRecipients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tous les étudiants de cette sélection sont déjà à jour.',
          ),
        ),
      );
      return;
    }

    final int? sentCount = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) => _GroupReminderDialog(
        ref: ref,
        scopeLabel: scopeLabel,
        overdueRecipients: overdueRecipients,
        notUpToDateRecipients: notUpToDateRecipients,
      ),
    );

    if (sentCount != null && sentCount > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Notification groupée envoyée à $sentCount étudiant${sentCount > 1 ? 's' : ''}.',
          ),
        ),
      );
    }
  }

  String _programKeyOf(Student student) {
    final String trimmed = (student.program ?? '').trim();
    return trimmed.isEmpty ? _noProgramKey : trimmed;
  }

  String _programLabelOf(String key) {
    if (key == _noProgramKey) {
      return 'Sans filière renseignée';
    }
    return key;
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Student>> studentsAsync = ref.watch(
      allStudentsProvider,
    );
    final List<TuitionFee> allFees =
        ref.watch(allTuitionFeesProvider).value ?? const <TuitionFee>[];
    final List<InstallmentItem> allInstallments =
        ref.watch(allInstallmentsProvider).value ?? const <InstallmentItem>[];
    final DateTime now = DateTime.now();

    final Map<String, List<TuitionFee>> feesByStudent =
        <String, List<TuitionFee>>{};
    for (final TuitionFee fee in allFees) {
      feesByStudent.putIfAbsent(fee.studentId, () => <TuitionFee>[]).add(fee);
    }

    final Map<String, int> overdueInstallmentsByStudent = <String, int>{};
    for (final InstallmentItem item in allInstallments) {
      if (!item.isSuperseded && item.isOverdueAt(now)) {
        overdueInstallmentsByStudent[item.studentId] =
            (overdueInstallmentsByStudent[item.studentId] ?? 0) + 1;
      }
    }

    return Scaffold(
      backgroundColor: AdminWebColors.canvasBg,
      body: studentsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => ErrorStateView(
          message: FirebaseErrorMapper.fromException(error).message,
          onRetry: () => ref.invalidate(allStudentsProvider),
        ),
        data: (List<Student> allStudents) {
          final Map<String, _StudentStanding> standingByStudent =
              <String, _StudentStanding>{};
          for (final Student s in allStudents) {
            final List<TuitionFee> studentFees =
                feesByStudent[s.id] ?? const <TuitionFee>[];
            final TuitionBalanceSummary summary = TuitionCalculator.compute(
              fees: studentFees,
            );
            String? primaryUnpaidFeeId;
            for (final TuitionFee fee in studentFees) {
              if (!fee.isArchived && fee.remainingAmountCents > 0) {
                primaryUnpaidFeeId = fee.id;
                break;
              }
            }
            standingByStudent[s.id] = _StudentStanding(
              summary: summary,
              overdueInstallmentsCount: overdueInstallmentsByStudent[s.id] ?? 0,
              primaryUnpaidFeeId: primaryUnpaidFeeId,
              isActive: s.isActive,
            );
          }

          BulkNotificationRecipient toRecipient(Student s) {
            final _StudentStanding st = standingByStudent[s.id]!;
            return BulkNotificationRecipient(
              studentUserId: s.userId,
              studentName: s.fullName,
              remainingAmountCents: st.summary.remainingAmountCents,
              isOverdue: st.isOverdue,
              relatedTuitionFeeId: st.primaryUnpaidFeeId,
            );
          }

          // Construction des groupes par filière.
          final Map<String, List<Student>> rawGroups =
              <String, List<Student>>{};
          for (final Student s in allStudents) {
            rawGroups
                .putIfAbsent(_programKeyOf(s), () => <Student>[])
                .add(s);
          }
          final List<String> sortedKeys = rawGroups.keys.toList(growable: true)
            ..sort((String a, String b) {
              if (a == _noProgramKey) return 1;
              if (b == _noProgramKey) return -1;
              return a.toLowerCase().compareTo(b.toLowerCase());
            });

          final List<_FiliereGroup> groups = sortedKeys
              .map((String key) {
                final List<Student> list = rawGroups[key]!
                  ..sort(
                    (Student a, Student b) => a.fullName
                        .toLowerCase()
                        .compareTo(b.fullName.toLowerCase()),
                  );
                final List<Student> overdue = list
                    .where((Student s) => standingByStudent[s.id]!.isOverdue)
                    .toList(growable: false);
                final List<Student> notUpToDate = list
                    .where(
                      (Student s) => standingByStudent[s.id]!.isNotUpToDate,
                    )
                    .toList(growable: false);
                final int upToDateCount = list
                    .where((Student s) => standingByStudent[s.id]!.isUpToDate)
                    .length;
                int billed = 0;
                int paid = 0;
                int remaining = 0;
                for (final Student s in list) {
                  final TuitionBalanceSummary sm =
                      standingByStudent[s.id]!.summary;
                  billed += sm.totalAmountCents;
                  paid += sm.paidAmountCents;
                  remaining += sm.remainingAmountCents;
                }
                return _FiliereGroup(
                  key: key,
                  label: _programLabelOf(key),
                  students: list,
                  overdueStudents: overdue,
                  notUpToDateStudents: notUpToDate,
                  upToDateCount: upToDateCount,
                  totalBilledCents: billed,
                  totalPaidCents: paid,
                  totalRemainingCents: remaining,
                );
              })
              .toList(growable: false);

          // Vérifie si une filière est actuellement ouverte en mode tableau.
          _FiliereGroup? openedGroup;
          if (_openedProgramKey != null) {
            for (final _FiliereGroup g in groups) {
              if (g.key == _openedProgramKey) {
                openedGroup = g;
                break;
              }
            }
          }

          if (openedGroup != null) {
            return _buildFiliereTableView(
              context: context,
              group: openedGroup,
              standingByStudent: standingByStudent,
              toRecipient: toRecipient,
            );
          }

          return _buildFiliereCardsView(
            context: context,
            allStudents: allStudents,
            groups: groups,
            standingByStudent: standingByStudent,
            toRecipient: toRecipient,
          );
        },
      ),
    );
  }

  /// VUE 1 : Grille de cartes modernes alignées par filière.
  Widget _buildFiliereCardsView({
    required BuildContext context,
    required List<Student> allStudents,
    required List<_FiliereGroup> groups,
    required Map<String, _StudentStanding> standingByStudent,
    required BulkNotificationRecipient Function(Student) toRecipient,
  }) {
    final String q = _searchController.text.trim().toLowerCase();

    final List<BulkNotificationRecipient> allOverdueRecipients = allStudents
        .where((Student s) => standingByStudent[s.id]!.isOverdue)
        .map(toRecipient)
        .toList(growable: false);
    final List<BulkNotificationRecipient> allNotUpToDateRecipients = allStudents
        .where((Student s) => standingByStudent[s.id]!.isNotUpToDate)
        .map(toRecipient)
        .toList(growable: false);

    final int withOverdueCount = groups
        .where((_FiliereGroup g) => g.overdueStudents.isNotEmpty)
        .length;
    final int withNotUpToDateCount = groups
        .where((_FiliereGroup g) => g.notUpToDateStudents.isNotEmpty)
        .length;
    final int allUpToDateCount = groups
        .where(
          (_FiliereGroup g) =>
              g.students.isNotEmpty && g.notUpToDateStudents.isEmpty,
        )
        .length;

    final List<_FiliereGroup> filteredGroups = groups
        .where((_FiliereGroup g) {
          final bool matchesFilter = switch (_filiereFilter) {
            _FiliereFilter.all => true,
            _FiliereFilter.withOverdue => g.overdueStudents.isNotEmpty,
            _FiliereFilter.withNotUpToDate => g.notUpToDateStudents.isNotEmpty,
            _FiliereFilter.allUpToDate =>
              g.students.isNotEmpty && g.notUpToDateStudents.isEmpty,
          };
          if (!matchesFilter) {
            return false;
          }
          if (q.isEmpty) {
            return true;
          }
          if (g.label.toLowerCase().contains(q)) {
            return true;
          }
          return g.students.any(
            (Student s) =>
                s.fullName.toLowerCase().contains(q) ||
                s.studentNumber.toLowerCase().contains(q) ||
                s.email.toLowerCase().contains(q),
          );
        })
        .toList(growable: false);

    final Widget header = AdminWebPageHeader(
      breadcrumb: 'GESTION FINANCIÈRE • FILIÈRES',
      title: 'Étudiants par filière',
      countBadge: '${groups.length} filière${groups.length > 1 ? 's' : ''}',
      actions: <Widget>[
        ScolaPayPillButton(
          label:
              'Notifier tous les non à jour (${allNotUpToDateRecipients.length})',
          icon: Icons.notifications_active_rounded,
          variant: ScolaPayPillVariant.irisGold,
          compact: true,
          height: 42,
          onPressed: allNotUpToDateRecipients.isEmpty
              ? null
              : () => _openGroupReminderDialog(
                  scopeLabel: 'Toutes les filières',
                  overdueRecipients: allOverdueRecipients,
                  notUpToDateRecipients: allNotUpToDateRecipients,
                ),
        ),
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
      searchHint: 'Rechercher une filière ou un étudiant...',
      onSearchChanged: (_) => setState(() => _filierePage = 1),
      filters: FilterPillBar<_FiliereFilter>(
        selectedValue: _filiereFilter,
        onSelected: (_FiliereFilter value) => setState(() {
          _filiereFilter = value;
          _filierePage = 1;
        }),
        options: <FilterPillOption<_FiliereFilter>>[
          FilterPillOption<_FiliereFilter>(
            value: _FiliereFilter.all,
            label: 'Toutes',
            count: groups.length,
          ),
          FilterPillOption<_FiliereFilter>(
            value: _FiliereFilter.withOverdue,
            label: 'Avec retard',
            count: withOverdueCount,
          ),
          FilterPillOption<_FiliereFilter>(
            value: _FiliereFilter.withNotUpToDate,
            label: 'Non à jour',
            count: withNotUpToDateCount,
          ),
          FilterPillOption<_FiliereFilter>(
            value: _FiliereFilter.allUpToDate,
            label: '100 % à jour',
            count: allUpToDateCount,
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints viewport) {
        final double width = viewport.maxWidth;
        final int crossAxisCount = width >= 1160
            ? 3
            : width >= 740
            ? 2
            : 1;
        final int totalGroups = filteredGroups.length;
        final int totalPages = totalGroups == 0
            ? 1
            : (totalGroups + _filieresPerPage - 1) ~/ _filieresPerPage;
        final int effectivePage = _filierePage.clamp(1, totalPages);
        final int startIdx = (effectivePage - 1) * _filieresPerPage;
        final int endIdx = (startIdx + _filieresPerPage).clamp(0, totalGroups);
        final List<_FiliereGroup> pageGroups = totalGroups == 0
            ? const <_FiliereGroup>[]
            : filteredGroups.sublist(startIdx, endIdx);

        return AdminWebContainer(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              header,
              toolbar,
              const SizedBox(height: 16),
              Expanded(
                child: filteredGroups.isEmpty
                    ? SurfaceCard(
                        child: EmptyStateView(
                          icon: Icons.school_outlined,
                          title: groups.isEmpty
                              ? 'Aucune filière enregistrée'
                              : 'Aucune filière trouvée',
                          subtitle: groups.isEmpty
                              ? 'Créez un premier compte étudiant pour voir apparaître les filières.'
                              : 'Essayez un autre filtre ou une autre recherche.',
                          action: groups.isEmpty
                              ? FilledButton.icon(
                                  onPressed: _createStudent,
                                  icon: const Icon(
                                    Icons.person_add_alt_1_rounded,
                                  ),
                                  label: const Text('Créer un étudiant'),
                                )
                              : null,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(
                            child: GridView.builder(
                              padding: const EdgeInsets.only(bottom: 10),
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: crossAxisCount,
                                    crossAxisSpacing: 18,
                                    mainAxisSpacing: 18,
                                    mainAxisExtent: 158,
                                  ),
                              itemCount: pageGroups.length,
                              itemBuilder: (BuildContext context, int index) {
                                final _FiliereGroup group = pageGroups[index];
                                return _FiliereCard(
                                  group: group,
                                  colorIndex: startIdx + index,
                                  onOpenTable: () => _openFiliere(group.key),
                                  onNotifyGroup:
                                      group.notUpToDateStudents.isEmpty
                                      ? null
                                      : () => _openGroupReminderDialog(
                                          scopeLabel: group.label,
                                          overdueRecipients: group
                                              .overdueStudents
                                              .map(toRecipient)
                                              .toList(growable: false),
                                          notUpToDateRecipients: group
                                              .notUpToDateStudents
                                              .map(toRecipient)
                                              .toList(growable: false),
                                        ),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 10),
                          _CardsPaginationFooter(
                            startIndex: startIdx + 1,
                            endIndex: endIdx,
                            totalItems: totalGroups,
                            currentPage: effectivePage,
                            totalPages: totalPages,
                            onPageChanged: (int p) =>
                                setState(() => _filierePage = p),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// VUE 2 : Tableau détaillé des étudiants de la filière cliquée.
  Widget _buildFiliereTableView({
    required BuildContext context,
    required _FiliereGroup group,
    required Map<String, _StudentStanding> standingByStudent,
    required BulkNotificationRecipient Function(Student) toRecipient,
  }) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final String q = _searchController.text.trim().toLowerCase();

    final List<BulkNotificationRecipient> overdueRecipients = group
        .overdueStudents
        .map(toRecipient)
        .toList(growable: false);
    final List<BulkNotificationRecipient> notUpToDateRecipients = group
        .notUpToDateStudents
        .map(toRecipient)
        .toList(growable: false);

    final List<Student> filtered = group.students
        .where((Student s) {
          final _StudentStanding st = standingByStudent[s.id]!;
          final bool matchesFilter = switch (_studentFilter) {
            _StudentFilter.all => true,
            _StudentFilter.overdue => st.isOverdue,
            _StudentFilter.notUpToDate => st.isNotUpToDate,
            _StudentFilter.upToDate => st.isUpToDate,
          };
          if (!matchesFilter) {
            return false;
          }
          if (q.isEmpty) {
            return true;
          }
          return s.fullName.toLowerCase().contains(q) ||
              s.studentNumber.toLowerCase().contains(q) ||
              s.email.toLowerCase().contains(q);
        })
        .toList(growable: false);

    final Widget header = Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: _closeFiliere,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderCard),
                  boxShadow: AppShadows.cardSoft,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.arrow_back_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Filières',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'FILIÈRE • TABLEAU DES ÉTUDIANTS',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: AppColors.textMuted,
                    letterSpacing: 0.9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        group.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${group.students.length}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              ScolaPayPillButton(
                label:
                    'Notifier les non à jour (${notUpToDateRecipients.length})',
                icon: Icons.notifications_active_rounded,
                variant: ScolaPayPillVariant.irisGold,
                compact: true,
                height: 42,
                onPressed: notUpToDateRecipients.isEmpty
                    ? null
                    : () => _openGroupReminderDialog(
                        scopeLabel: group.label,
                        overdueRecipients: overdueRecipients,
                        notUpToDateRecipients: notUpToDateRecipients,
                      ),
              ),
              ScolaPayPillButton(
                label: 'Nouvel étudiant',
                icon: Icons.arrow_forward_rounded,
                variant: ScolaPayPillVariant.primary,
                compact: true,
                height: 42,
                onPressed: _createStudent,
              ),
            ],
          ),
        ],
      ),
    );

    final Widget toolbar = AdminWebToolbar(
      searchController: _searchController,
      searchHint: 'Rechercher un étudiant dans cette filière...',
      onSearchChanged: (_) => setState(() {}),
      filters: FilterPillBar<_StudentFilter>(
        selectedValue: _studentFilter,
        onSelected: (_StudentFilter value) =>
            setState(() => _studentFilter = value),
        options: <FilterPillOption<_StudentFilter>>[
          FilterPillOption<_StudentFilter>(
            value: _StudentFilter.all,
            label: 'Tous',
            count: group.students.length,
          ),
          FilterPillOption<_StudentFilter>(
            value: _StudentFilter.overdue,
            label: 'En retard',
            count: group.overdueStudents.length,
          ),
          FilterPillOption<_StudentFilter>(
            value: _StudentFilter.notUpToDate,
            label: 'Non à jour',
            count: group.notUpToDateStudents.length,
          ),
          FilterPillOption<_StudentFilter>(
            value: _StudentFilter.upToDate,
            label: 'À jour',
            count: group.upToDateCount,
          ),
        ],
      ),
    );

    List<Widget> buildTableRows() {
      return filtered.map((Student student) {
        final _StudentStanding standing = standingByStudent[student.id]!;
        final TuitionBalanceSummary summary = standing.summary;
        final StatusBadgeTone authTone =
            switch (student.installmentAuthorizationStatus) {
              InstallmentAuthorizationStatus.authorized =>
                StatusBadgeTone.success,
              InstallmentAuthorizationStatus.refused => StatusBadgeTone.error,
              InstallmentAuthorizationStatus.notAuthorized =>
                StatusBadgeTone.neutral,
            };

        final (String statusLabel, StatusBadgeTone statusTone) =
            !student.isActive
            ? ('Archivé', StatusBadgeTone.neutral)
            : standing.isOverdue
            ? ('En retard', StatusBadgeTone.error)
            : standing.hasNoPaymentYet
            ? ('Non payé', StatusBadgeTone.error)
            : standing.isNotUpToDate
            ? ('Reste à payer', StatusBadgeTone.warning)
            : ('À jour', StatusBadgeTone.success);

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
                    gradient: student.isActive ? AppGradients.brandMark : null,
                    color: student.isActive ? null : AppColors.surfaceSubtle,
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
                  student.academicYear,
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
                color: summary.paidAmountCents > 0
                    ? semantic.paymentValidated
                    : AppColors.textMuted,
              ),
            ),
            Text(
              CurrencyFormatter.formatCents(summary.remainingAmountCents),
              style: AppTextStyles.amountSmall(
                context,
                color: summary.remainingAmountCents > 0
                    ? AppColors.primary
                    : standing.isUpToDate
                    ? semantic.paymentValidated
                    : AppColors.textMuted,
              ),
            ),
            StatusBadge(label: statusLabel, tone: statusTone),
            TablePillActionButton(
              label: 'Voir détails',
              onPressed: () => context.push('/admin/students/${student.id}'),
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
                            title: 'Aucun étudiant dans ce filtre',
                            subtitle: q.isNotEmpty
                                ? 'Aucun résultat pour « ${_searchController.text.trim()} ».'
                                : 'Aucun étudiant ne correspond à ce statut dans « ${group.label} ».',
                          ),
                        )
                      : AdminWebTableCard(
                          columns: _tableColumns,
                          scrollableBody: true,
                          footerLabel:
                              '${filtered.length} étudiant(s) affiché(s) • ${group.label} (${group.overdueStudents.length} en retard, ${group.notUpToDateStudents.length} non à jour, ${group.upToDateCount} à jour)',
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
                      padding: EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 36,
                      ),
                      child: EmptyStateView(
                        icon: Icons.school_outlined,
                        title: 'Aucun étudiant trouvé',
                        subtitle: 'Essayez un autre filtre.',
                      ),
                    )
                  else
                    for (int i = 0; i < filtered.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(height: 10),
                      _CompactStudentCard(
                        student: filtered[i],
                        standing: standingByStudent[filtered[i].id]!,
                        onTap: () =>
                            context.push('/admin/students/${filtered[i].id}'),
                      ),
                    ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Carte filière minimaliste à dégradé soyeux et grande icône en filigrane à droite
/// (inspirée du modèle fourni, harmonisée avec la charte École IRIS).
/// Cliquer sur la carte ouvre directement le tableau des étudiants de cette filière.
class _FiliereCard extends StatefulWidget {
  const _FiliereCard({
    required this.group,
    required this.colorIndex,
    required this.onOpenTable,
    required this.onNotifyGroup,
  });

  final _FiliereGroup group;
  final int colorIndex;
  final VoidCallback onOpenTable;
  final VoidCallback? onNotifyGroup;

  @override
  State<_FiliereCard> createState() => _FiliereCardState();
}

class _FiliereCardState extends State<_FiliereCard> {
  bool _hovered = false;

  static const List<List<Color>> _cardGradients = <List<Color>>[
    <Color>[Color(0xFF002E9A), Color(0xFF1E88E5)], // Bleu Cobalt IRIS
    <Color>[Color(0xFF001434), Color(0xFF193C78)], // Bleu Nuit IRIS
    <Color>[Color(0xFF4338CA), Color(0xFF7C3AED)], // Indigo moderne
    <Color>[Color(0xFFB4690E), Color(0xFFE5A400)], // Or ambré IRIS
    <Color>[Color(0xFF0F766E), Color(0xFF14B8A6)], // Turquoise sobre
    <Color>[Color(0xFF1E3A8A), Color(0xFF3B82F6)], // Bleu institutionnel
  ];

  static IconData _iconForProgram(String label) {
    final String lower = label.toLowerCase();
    if (lower.contains('cyber') || lower.contains('sécur')) {
      return Icons.shield_rounded;
    }
    if (lower.contains('slam') ||
        lower.contains('dévelop') ||
        lower.contains('code') ||
        lower.contains('web')) {
      return Icons.code_rounded;
    }
    if (lower.contains('sisr') || lower.contains('réseau')) {
      return Icons.hub_rounded;
    }
    if (lower.contains('ia') || lower.contains('data')) {
      return Icons.auto_awesome_rounded;
    }
    if (lower.contains('mastère') || lower.contains('expert')) {
      return Icons.workspace_premium_rounded;
    }
    return Icons.school_rounded;
  }

  static (String cycle, String specialty) _splitProgramTitle(String raw) {
    final List<String> separators = <String>[' — ', ' - ', ' – '];
    for (final String sep in separators) {
      final int idx = raw.indexOf(sep);
      if (idx > 0 && idx < raw.length - sep.length) {
        return (
          raw.substring(0, idx).trim(),
          raw.substring(idx + sep.length).trim(),
        );
      }
    }
    return ('Filière IRIS', raw.trim());
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final _FiliereGroup g = widget.group;
    final bool hasOverdue = g.overdueStudents.isNotEmpty;
    final bool allUpToDate =
        g.students.isNotEmpty && g.notUpToDateStudents.isEmpty;

    final List<Color> gradientColors = hasOverdue
        ? const <Color>[Color(0xFFB91C1C), Color(0xFFEF4444)]
        : allUpToDate
        ? const <Color>[Color(0xFF15803D), Color(0xFF26A769)]
        : _cardGradients[widget.colorIndex % _cardGradients.length];

    final Color glowColor = gradientColors.first;
    final int percent = (g.completionRate * 100).round();
    final IconData watermarkIcon = _iconForProgram(g.label);
    final (String cycleLabel, String specialtyTitle) = _splitProgramTitle(
      g.label,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onOpenTable,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _hovered ? -3 : 0, 0),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: gradientColors,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: glowColor.withValues(alpha: _hovered ? 0.36 : 0.22),
                blurRadius: _hovered ? 22 : 14,
                spreadRadius: -3,
                offset: Offset(0, _hovered ? 10 : 6),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: <Widget>[
              // Grande icône monochrome en filigrane à droite (signature du modèle)
              Positioned(
                right: -14,
                bottom: -18,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 220),
                  scale: _hovered ? 1.08 : 1.0,
                  child: Transform.rotate(
                    angle: -0.08,
                    child: Icon(
                      watermarkIcon,
                      size: 122,
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                ),
              ),

              // Contenu minimaliste et aligné à gauche
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // Ligne supérieure : Cycle + badge effectif discret
                    Row(
                      children: <Widget>[
                        Text(
                          cycleLabel.toUpperCase(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.9,
                            fontSize: 10.5,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${g.students.length} étud. • $percent %',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 6),

                    // Titre principal audacieux (1–2 lignes)
                    Padding(
                      padding: const EdgeInsets.only(right: 68),
                      child: Text(
                        specialtyTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          height: 1.18,
                          fontSize: 16.5,
                        ),
                      ),
                    ),

                    const SizedBox(height: 8),

                    // Petit trait d'accent blanc minimaliste (détail signature du modèle)
                    Container(
                      width: 24,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),

                    const Spacer(),

                    // Ligne inférieure sobre : résumé statut + action Notifier translucide
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            hasOverdue
                                ? '${g.overdueStudents.length} en retard • ${g.upToDateCount} à jour'
                                : '${g.notUpToDateStudents.length} non à jour • ${g.upToDateCount} à jour',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontWeight: FontWeight.w600,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                        if (widget.onNotifyGroup != null) ...<Widget>[
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: widget.onNotifyGroup,
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Icon(
                                    Icons.notifications_active_rounded,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    'Notifier (${g.notUpToDateStudents.length})',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barre de pagination moderne pour la grille de cartes par filière.
class _CardsPaginationFooter extends StatelessWidget {
  const _CardsPaginationFooter({
    required this.startIndex,
    required this.endIndex,
    required this.totalItems,
    required this.currentPage,
    required this.totalPages,
    required this.onPageChanged,
  });

  final int startIndex;
  final int endIndex;
  final int totalItems;
  final int currentPage;
  final int totalPages;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderCard),
        boxShadow: AppShadows.cardSoft,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'Affichage $startIndex–$endIndex sur $totalItems filière${totalItems > 1 ? 's' : ''}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _PageCircleButton(
            icon: Icons.chevron_left_rounded,
            enabled: currentPage > 1,
            onTap: () => onPageChanged(currentPage - 1),
          ),
          const SizedBox(width: 6),
          for (int p = 1; p <= totalPages; p++) ...<Widget>[
            _PageNumberChip(
              page: p,
              selected: p == currentPage,
              onTap: () => onPageChanged(p),
            ),
            if (p < totalPages) const SizedBox(width: 4),
          ],
          const SizedBox(width: 6),
          _PageCircleButton(
            icon: Icons.chevron_right_rounded,
            enabled: currentPage < totalPages,
            onTap: () => onPageChanged(currentPage + 1),
          ),
        ],
      ),
    );
  }
}

class _PageCircleButton extends StatelessWidget {
  const _PageCircleButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: enabled ? AppColors.surfaceSubtle : Colors.transparent,
          shape: BoxShape.circle,
          border: Border.all(
            color: enabled ? AppColors.border : AppColors.borderSubtle,
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: enabled ? AppColors.primary : AppColors.border,
        ),
      ),
    );
  }
}

class _PageNumberChip extends StatelessWidget {
  const _PageNumberChip({
    required this.page,
    required this.selected,
    required this.onTap,
  });

  final int page;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '$page',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: selected ? Colors.white : AppColors.textSecondary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _GroupReminderDialog extends StatefulWidget {
  const _GroupReminderDialog({
    required this.ref,
    required this.scopeLabel,
    required this.overdueRecipients,
    required this.notUpToDateRecipients,
  });

  final WidgetRef ref;
  final String scopeLabel;
  final List<BulkNotificationRecipient> overdueRecipients;
  final List<BulkNotificationRecipient> notUpToDateRecipients;

  @override
  State<_GroupReminderDialog> createState() => _GroupReminderDialogState();
}

class _GroupReminderDialogState extends State<_GroupReminderDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _messageController;
  late _GroupTargetMode _mode;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _mode = widget.overdueRecipients.isNotEmpty
        ? _GroupTargetMode.overdueOnly
        : _GroupTargetMode.allNotUpToDate;
    _titleController = TextEditingController(
      text: _defaultTitleFor(_mode),
    );
    _messageController = TextEditingController(
      text: _defaultMessageFor(_mode),
    );
  }

  @override
  void dispose() {
    _titleController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  String _defaultTitleFor(_GroupTargetMode mode) {
    return mode == _GroupTargetMode.overdueOnly
        ? 'Rappel urgent — Paiement de scolarité en retard'
        : 'Rappel de règlement — Frais de scolarité';
  }

  String _defaultMessageFor(_GroupTargetMode mode) {
    return mode == _GroupTargetMode.overdueOnly
        ? 'Votre règlement de scolarité présente un retard. Merci de régulariser votre situation auprès de l’administration École IRIS dans les plus brefs délais.'
        : 'Nous vous rappelons qu’un solde reste à régler pour vos frais de scolarité École IRIS. Merci de procéder au paiement selon votre échéancier.';
  }

  List<BulkNotificationRecipient> get _activeRecipients =>
      _mode == _GroupTargetMode.overdueOnly
      ? widget.overdueRecipients
      : widget.notUpToDateRecipients;

  void _switchMode(_GroupTargetMode next) {
    if (_mode == next) {
      return;
    }
    final bool wasDefaultTitle =
        _titleController.text.trim() == _defaultTitleFor(_mode);
    final bool wasDefaultMsg =
        _messageController.text.trim() == _defaultMessageFor(_mode);
    setState(() {
      _mode = next;
      if (wasDefaultTitle) {
        _titleController.text = _defaultTitleFor(next);
      }
      if (wasDefaultMsg) {
        _messageController.text = _defaultMessageFor(next);
      }
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    final List<BulkNotificationRecipient> targets = _activeRecipients;
    if (targets.isEmpty) {
      setState(() {
        _errorMessage = 'Aucun étudiant ciblé pour ce mode.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final int sent = await widget.ref
          .read(notificationRepositoryProvider)
          .sendGroupPaymentReminder(
            recipients: targets,
            title: _titleController.text.trim(),
            message: _messageController.text.trim(),
          );
      if (mounted) {
        Navigator.of(context).pop(sent);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = FirebaseErrorMapper.fromException(error).message;
        });
      }
    }
  }

  InputDecoration _fieldDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon, size: 18, color: AppColors.textMuted),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border, width: 1.2),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.border, width: 1.2),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
      ),
    );
  }

  Widget _elevatedField(Widget child) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x0D071739),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<BulkNotificationRecipient> targets = _activeRecipients;
    final List<BulkNotificationRecipient> preview = targets.take(5).toList();
    final int remainingPreview = targets.length - preview.length;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(22),
            boxShadow: AppShadows.cardElevated,
          ),
          clipBehavior: Clip.antiAlias,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.fromLTRB(22, 18, 16, 18),
                  color: AppColors.primary,
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.irisYellow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.notifications_active_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Notification groupée',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Filière : ${widget.scopeLabel}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _TargetModeChip(
                              label:
                                  'En retard (${widget.overdueRecipients.length})',
                              selected: _mode == _GroupTargetMode.overdueOnly,
                              enabled: widget.overdueRecipients.isNotEmpty,
                              accentColor: AppColors.error,
                              onTap: () =>
                                  _switchMode(_GroupTargetMode.overdueOnly),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _TargetModeChip(
                              label:
                                  'Tous non à jour (${widget.notUpToDateRecipients.length})',
                              selected:
                                  _mode == _GroupTargetMode.allNotUpToDate,
                              enabled: widget.notUpToDateRecipients.isNotEmpty,
                              accentColor: AppColors.primary,
                              onTap: () =>
                                  _switchMode(_GroupTargetMode.allNotUpToDate),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),

                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Destinataires (${targets.length})',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: <Widget>[
                                for (final BulkNotificationRecipient r
                                    in preview)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: r.isOverdue
                                            ? AppColors.error.withValues(
                                                alpha: 0.35,
                                              )
                                            : AppColors.border,
                                      ),
                                    ),
                                    child: Text(
                                      '${r.studentName} • ${CurrencyFormatter.formatCents(r.remainingAmountCents)}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                if (remainingPreview > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '+$remainingPreview autre${remainingPreview > 1 ? 's' : ''}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 14),

                      Text(
                        'Titre de la notification *',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _elevatedField(
                        TextFormField(
                          controller: _titleController,
                          maxLength: 150,
                          decoration: _fieldDecoration(
                            hint: 'Ex. Rappel de règlement de scolarité',
                            icon: Icons.title_rounded,
                          ).copyWith(counterText: ''),
                          validator: (String? v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Le titre est obligatoire.';
                            }
                            return null;
                          },
                        ),
                      ),

                      const SizedBox(height: 12),

                      Text(
                        'Message envoyé à chaque étudiant *',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _elevatedField(
                        TextFormField(
                          controller: _messageController,
                          maxLines: 3,
                          maxLength: 420,
                          decoration: _fieldDecoration(
                            hint: 'Message personnalisé...',
                            icon: Icons.message_outlined,
                          ),
                          validator: (String? v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Le message est obligatoire.';
                            }
                            return null;
                          },
                        ),
                      ),

                      if (_errorMessage != null) ...<Widget>[
                        const SizedBox(height: 8),
                        Text(
                          _errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                Container(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
                  decoration: const BoxDecoration(
                    color: AppColors.surfaceSubtle,
                    border: Border(
                      top: BorderSide(color: AppColors.borderSubtle),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      OutlinedButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const Text('Annuler'),
                      ),
                      const SizedBox(width: 12),
                      ScolaPayPillButton(
                        label: _submitting
                            ? 'Envoi en cours...'
                            : 'Envoyer à ${targets.length} étudiant${targets.length > 1 ? 's' : ''}',
                        icon: Icons.send_rounded,
                        variant: ScolaPayPillVariant.primary,
                        compact: true,
                        height: 42,
                        onPressed: _submitting || targets.isEmpty
                            ? null
                            : _submit,
                      ),
                    ],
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

class _TargetModeChip extends StatelessWidget {
  const _TargetModeChip({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? accentColor.withValues(alpha: 0.1)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? accentColor
                : enabled
                ? AppColors.border
                : AppColors.borderSubtle,
            width: selected ? 1.6 : 1.1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 16,
              color: selected
                  ? accentColor
                  : enabled
                  ? AppColors.textMuted
                  : AppColors.border,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: !enabled
                      ? AppColors.textMuted
                      : selected
                      ? accentColor
                      : AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactStudentCard extends StatelessWidget {
  const _CompactStudentCard({
    required this.student,
    required this.standing,
    required this.onTap,
  });

  final Student student;
  final _StudentStanding standing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppSemanticColors semantic = AppSemanticColors.of(context);
    final TuitionBalanceSummary summary = standing.summary;
    final (String statusLabel, StatusBadgeTone statusTone) = !student.isActive
        ? ('Archivé', StatusBadgeTone.neutral)
        : standing.isOverdue
        ? ('En retard', StatusBadgeTone.error)
        : standing.hasNoPaymentYet
        ? ('Non payé', StatusBadgeTone.error)
        : standing.isNotUpToDate
        ? ('Reste à payer', StatusBadgeTone.warning)
        : ('À jour', StatusBadgeTone.success);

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
                      '${student.studentNumber} • ${student.academicYear}',
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              StatusBadge(label: statusLabel, tone: statusTone),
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
                    color: summary.paidAmountCents > 0
                        ? semantic.paymentValidated
                        : AppColors.textMuted,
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
