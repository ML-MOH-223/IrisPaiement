import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/app/theme/app_theme.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/constants/iris_programs.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/utils/validators.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/domain/installment_repository.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';

/// Modale rapide depuis l'onglet Échéanciers : permet de sélectionner directement
/// un étudiant, son frais éligible et sa formule (1×, 3×, 7×, 10×) sans quitter la page.
Future<bool> showQuickCreateInstallmentPlanDialog(
  BuildContext context, {
  required WidgetRef ref,
  required List<Student> students,
  required List<TuitionFee> allFees,
}) async {
  final List<TuitionFee> eligibleFees = allFees
      .where(
        (TuitionFee f) =>
            !f.isArchived &&
            !f.hasActiveInstallmentPlan &&
            f.remainingAmountCents > 0,
      )
      .toList(growable: false);

  if (eligibleFees.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Aucun frais actif sans échéancier n’est disponible. Créez d’abord un frais de scolarité pour un étudiant.',
        ),
      ),
    );
    return false;
  }

  final Map<String, Student> studentMap = <String, Student>{
    for (final Student s in students) s.id: s,
  };

  final ({Student student, TuitionFee fee})? picked =
      await showModernFormModal<({Student student, TuitionFee fee})>(
        context,
        title: 'Choisir les mensualités d’un étudiant',
        subtitle: 'Sélectionnez l’étudiant et le frais de scolarité concerné',
        icon: Icons.calendar_month_rounded,
        iconColor: AppColors.primary,
        maxWidth: 560,
        builder: (BuildContext modalContext) {
          return _QuickSelectStudentFeeBody(
            eligibleFees: eligibleFees,
            studentMap: studentMap,
          );
        },
      );

  if (picked == null || !context.mounted) {
    return false;
  }

  // Autorise automatiquement l'étudiant aux échéanciers si ce n'est pas encore le cas.
  if (!picked.student.isInstallmentAuthorized) {
    try {
      await ref
          .read(installmentRepositoryProvider)
          .setStudentInstallmentAuthorization(
            studentId: picked.student.id,
            status: InstallmentAuthorizationStatus.authorized,
            reason: 'Autorisation accordée pour définir la formule mensuelle.',
          );
    } on AppFailure catch (failure) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure.message)));
      }
      return false;
    }
  }

  if (!context.mounted) {
    return false;
  }

  return showCreateInstallmentPlanDialog(
    context,
    ref: ref,
    student: picked.student,
    fee: picked.fee,
  );
}

class _QuickSelectStudentFeeBody extends StatefulWidget {
  const _QuickSelectStudentFeeBody({
    required this.eligibleFees,
    required this.studentMap,
  });

  final List<TuitionFee> eligibleFees;
  final Map<String, Student> studentMap;

  @override
  State<_QuickSelectStudentFeeBody> createState() =>
      _QuickSelectStudentFeeBodyState();
}

class _QuickSelectStudentFeeBodyState
    extends State<_QuickSelectStudentFeeBody> {
  late String _selectedFeeId;

  @override
  void initState() {
    super.initState();
    _selectedFeeId = widget.eligibleFees.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final TuitionFee selectedFee = widget.eligibleFees.firstWhere(
      (TuitionFee f) => f.id == _selectedFeeId,
      orElse: () => widget.eligibleFees.first,
    );
    final Student? student = widget.studentMap[selectedFee.studentId];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        DropdownButtonFormField<String>(
          initialValue: _selectedFeeId,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Étudiant & frais de scolarité',
            prefixIcon: Icon(Icons.school_outlined, size: 20),
          ),
          items: widget.eligibleFees
              .map((TuitionFee fee) {
                final Student? s = widget.studentMap[fee.studentId];
                final String studentName = s?.fullName ?? fee.studentId;
                return DropdownMenuItem<String>(
                  value: fee.id,
                  child: Text(
                    '$studentName — ${fee.label} (${CurrencyFormatter.formatCents(fee.remainingAmountCents)})',
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              })
              .toList(growable: false),
          onChanged: (String? value) {
            if (value != null) {
              setState(() => _selectedFeeId = value);
            }
          },
        ),
        const SizedBox(height: 18),
        FormActionFooter(
          onCancel: () => Navigator.of(context).pop(),
          submitLabel: 'Choisir 1× / 3× / 7× / 10×',
          submitIcon: Icons.arrow_forward_rounded,
          onSubmit: student == null
              ? null
              : () => Navigator.of(
                  context,
                ).pop((student: student, fee: selectedFee)),
        ),
      ],
    );
  }
}

/// Modale Admin : création d'un échéancier à calcul 100 % automatique selon la formule
/// officielle École IRIS choisie : 1× Comptant, 3×, 7× ou 10× échéances.
Future<bool> showCreateInstallmentPlanDialog(
  BuildContext context, {
  required WidgetRef ref,
  required Student student,
  required TuitionFee fee,
}) async {
  final int targetCents = fee.remainingAmountCents;
  if (targetCents <= 0) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ce frais de scolarité est déjà soldé.')),
    );
    return false;
  }

  final bool? created = await showModernFormModal<bool>(
    context,
    title: 'Créer un échéancier',
    subtitle:
        '${student.fullName}${student.program != null && student.program!.trim().isNotEmpty ? ' • ${student.program!.trim()}' : ''} • ${fee.label}',
    icon: Icons.calendar_month_rounded,
    iconColor: AppColors.primary,
    maxWidth: 680,
    barrierDismissible: false,
    builder: (BuildContext modalContext) {
      return _CreateInstallmentPlanModalBody(
        ref: ref,
        fee: fee,
        targetCents: targetCents,
      );
    },
  );
  return created ?? false;
}

class _CreateInstallmentPlanModalBody extends StatefulWidget {
  const _CreateInstallmentPlanModalBody({
    required this.ref,
    required this.fee,
    required this.targetCents,
  });

  final WidgetRef ref;
  final TuitionFee fee;
  final int targetCents;

  @override
  State<_CreateInstallmentPlanModalBody> createState() =>
      _CreateInstallmentPlanModalBodyState();
}

class _CreateInstallmentPlanModalBodyState
    extends State<_CreateInstallmentPlanModalBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _notesCtrl;
  IrisPaymentScheduleOption _selectedOption = IrisPaymentScheduleOption.three;
  DateTime _firstDate = DateTime.now().add(const Duration(days: 15));
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _notesCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<int> computedAmounts = _selectedOption.computeAmountsCents(
      widget.targetCents,
    );
    final int primaryMonthlyCents = computedAmounts.isNotEmpty
        ? computedAmounts.first
        : widget.targetCents;
    final bool isOneTime = !_selectedOption.isInstallmentPlan;
    final bool canSubmit = !_submitting && !isOneTime && widget.targetCents > 0;

    final List<({String label, DateTime dueDate, int amountCents})>
    previewSchedule = List.generate(_selectedOption.count, (int i) {
      return (
        label: isOneTime
            ? 'Règlement comptant'
            : 'Échéance ${i + 1} / ${_selectedOption.count}',
        dueDate: InstallmentScheduleHelper.addMonths(_firstDate, i),
        amountCents: computedAmounts[i],
      );
    });

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_errorMessage != null) ...<Widget>[
            FormErrorBanner(message: _errorMessage!),
            const SizedBox(height: 14),
          ],

          // Récapitulatif dynamique IRIS (calculé 100 % automatiquement par le système)
          _InstallmentMonthlyHeroBanner(
            monthsCount: _selectedOption.count,
            monthlyCents: primaryMonthlyCents,
            totalPlanCents: widget.targetCents,
            referenceFeeRemainingCents: widget.targetCents,
          ),
          const SizedBox(height: 16),

          // Sélecteur des 4 formules officielles : 1× Comptant, 3×, 7×, 10×
          const Text(
            'FORMULE DE RÈGLEMENT (CALCUL AUTOMATIQUE PAR LE SYSTÈME)',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: IrisPaymentScheduleOption.values.map((
              IrisPaymentScheduleOption option,
            ) {
              final bool selected = _selectedOption == option;
              final int perInstallment = option.primaryInstallmentCents(
                widget.targetCents,
              );
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: option == IrisPaymentScheduleOption.ten ? 0 : 8,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: _submitting
                        ? null
                        : () => setState(() => _selectedOption = option),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primary
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selected
                              ? AppColors.irisYellow
                              : AppColors.borderSubtle,
                          width: selected ? 1.8 : 1,
                        ),
                      ),
                      child: Column(
                        children: <Widget>[
                          Text(
                            option.shortLabel,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: selected
                                  ? AppColors.irisYellow
                                  : AppColors.primary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            option.count == 1
                                ? CurrencyFormatter.formatCents(perInstallment)
                                : '${CurrencyFormatter.formatCents(perInstallment)}/m',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? Colors.white
                                  : AppColors.textSecondary,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(growable: false),
          ),
          const SizedBox(height: 14),

          if (isOneTime) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.irisYellowSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.irisYellow.withValues(alpha: 0.7),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 20,
                    color: AppColors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Paiement comptant (1 fois) : aucun échéancier mensuel n’est nécessaire. '
                      'Encaissez directement le montant intégral de ${CurrencyFormatter.formatCents(widget.targetCents)} depuis « Enregistrer un paiement ».',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ] else ...<Widget>[
            // Date de 1re échéance + Notes optionnelles
            FormTwoColumnRow(
              left: FormDatePickerField(
                label: 'Date de la 1re échéance',
                formattedDate: AppDateFormatter.formatDate(_firstDate),
                enabled: !_submitting,
                onTap: () async {
                  final DateTime? picked = await showDatePicker(
                    context: context,
                    initialDate: _firstDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2035),
                  );
                  if (picked != null && mounted) {
                    setState(() => _firstDate = picked);
                  }
                },
              ),
              right: TextFormField(
                controller: _notesCtrl,
                enabled: !_submitting,
                maxLines: 1,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Notes d’accord (optionnel)',
                  hintText: 'Ex. Formule choisie à l’inscription...',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Aperçu en lecture seule du calendrier mensuel calculé automatiquement
            _GeneratedSchedulePreviewList(
              title:
                  'Calendrier calculé automatiquement (${_selectedOption.count} échéances • total exact ${CurrencyFormatter.formatCents(widget.targetCents)})',
              items: previewSchedule,
            ),
            const SizedBox(height: 18),
          ],

          FormActionFooter(
            onCancel: () => Navigator.of(context).pop(false),
            submitLabel: isOneTime
                ? 'Sélectionnez 3×, 7× ou 10×'
                : 'Valider l’échéancier ${_selectedOption.shortLabel}',
            submitIcon: Icons.check_rounded,
            submitting: _submitting,
            onSubmit: !canSubmit
                ? null
                : () async {
                    if (!(_formKey.currentState?.validate() ?? false)) {
                      return;
                    }
                    final int count = _selectedOption.count;
                    final List<int> exactAmounts = _selectedOption
                        .computeAmountsCents(widget.targetCents);
                    final List<InstallmentDraft> drafts =
                        List<InstallmentDraft>.generate(count, (int i) {
                          final DateTime due =
                              InstallmentScheduleHelper.addMonths(
                                _firstDate,
                                i,
                              );
                          return InstallmentDraft(
                            label: 'Échéance ${i + 1} / $count',
                            amountCents: exactAmounts[i],
                            dueDateKey: InstallmentScheduleHelper.toDateKey(
                              due,
                            ),
                          );
                        });

                    setState(() {
                      _submitting = true;
                      _errorMessage = null;
                    });
                    try {
                      await widget.ref
                          .read(installmentRepositoryProvider)
                          .createInstallmentPlan(
                            tuitionFeeId: widget.fee.id,
                            installments: drafts,
                            notes: _notesCtrl.text.trim(),
                          );
                      if (context.mounted) {
                        Navigator.of(context).pop(true);
                      }
                    } on AppFailure catch (failure) {
                      if (mounted) {
                        setState(() {
                          _submitting = false;
                          _errorMessage = failure.message;
                        });
                      }
                    }
                  },
          ),
        ],
      ),
    );
  }
}

/// Modale Admin : modification d'un échéancier existant en fixant uniquement
/// le nombre de mois restants et le nouveau montant mensuel fixe identique.
/// Les mensualités déjà encaissées (payées ou partiellement réglées) restent intactes.
Future<bool> showEditInstallmentPlanDialog(
  BuildContext context, {
  required WidgetRef ref,
  required InstallmentPlan plan,
  required List<InstallmentItem> existingInstallments,
}) async {
  final List<InstallmentItem> activeItems =
      existingInstallments
          .where((InstallmentItem i) => !i.isSuperseded)
          .toList(growable: false)
        ..sort(
          (InstallmentItem a, InstallmentItem b) =>
              a.sequenceNumber.compareTo(b.sequenceNumber),
        );

  // Sépare les mensualités déjà encaissées (verrouillées) des mensualités en attente.
  final List<InstallmentItem> lockedItems = activeItems
      .where((InstallmentItem i) => i.isPaid || i.paidAmountCents > 0)
      .toList(growable: false);
  final List<InstallmentItem> pendingItems = activeItems
      .where((InstallmentItem i) => !i.isPaid && i.paidAmountCents == 0)
      .toList(growable: false);

  final int maxRemainingMonths =
      (AppConstants.maxInstallmentsPerPlan - lockedItems.length).clamp(
        0,
        AppConstants.maxInstallmentsPerPlan,
      );

  if (maxRemainingMonths <= 0) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Toutes les mensualités de cet échéancier comportent déjà des paiements et sont verrouillées.',
        ),
      ),
    );
    return false;
  }

  final bool? updated = await showModernFormModal<bool>(
    context,
    title: 'Modifier l’échéancier',
    subtitle: '${plan.feeLabel} • Version v${plan.version}',
    icon: Icons.edit_calendar_rounded,
    iconColor: AppColors.primary,
    maxWidth: 680,
    barrierDismissible: false,
    builder: (BuildContext modalContext) {
      return _EditInstallmentPlanModalBody(
        ref: ref,
        plan: plan,
        lockedItems: lockedItems,
        pendingItems: pendingItems,
        maxRemainingMonths: maxRemainingMonths,
      );
    },
  );
  return updated ?? false;
}

class _EditInstallmentPlanModalBody extends StatefulWidget {
  const _EditInstallmentPlanModalBody({
    required this.ref,
    required this.plan,
    required this.lockedItems,
    required this.pendingItems,
    required this.maxRemainingMonths,
  });

  final WidgetRef ref;
  final InstallmentPlan plan;
  final List<InstallmentItem> lockedItems;
  final List<InstallmentItem> pendingItems;
  final int maxRemainingMonths;

  @override
  State<_EditInstallmentPlanModalBody> createState() =>
      _EditInstallmentPlanModalBodyState();
}

class _EditInstallmentPlanModalBodyState
    extends State<_EditInstallmentPlanModalBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _reasonCtrl;
  late final TextEditingController _notesCtrl;
  late final int _lockedAmountSum;
  late int _remainingMonths;
  late DateTime _nextStartDate;
  bool _submitting = false;
  String? _errorMessage;

  List<int> get _allowedRemainingOptions {
    final List<int> presets = <int>[1, 3, 7, 10]
        .where((int n) => n <= widget.maxRemainingMonths)
        .toList(growable: true);
    if (presets.isEmpty) {
      presets.add(widget.maxRemainingMonths);
    }
    return presets;
  }

  @override
  void initState() {
    super.initState();
    _lockedAmountSum = widget.lockedItems.fold<int>(
      0,
      (int sum, InstallmentItem i) => sum + i.amountCents,
    );
    final List<int> options = _allowedRemainingOptions;
    final int currentPending = widget.pendingItems.length;
    if (options.contains(currentPending)) {
      _remainingMonths = currentPending;
    } else {
      _remainingMonths = options.first;
    }
    _nextStartDate = widget.pendingItems.isNotEmpty
        ? InstallmentScheduleHelper.fromDateKey(
            widget.pendingItems.first.dueDateKey,
          )
        : (widget.lockedItems.isNotEmpty
              ? InstallmentScheduleHelper.addMonths(
                  InstallmentScheduleHelper.fromDateKey(
                    widget.lockedItems.last.dueDateKey,
                  ),
                  1,
                )
              : DateTime.now().add(const Duration(days: 15)));
    _reasonCtrl = TextEditingController();
    _notesCtrl = TextEditingController(text: widget.plan.notes ?? '');
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int remainingToDistribute =
        (widget.plan.plannedAmountCents - _lockedAmountSum).clamp(
          0,
          AppConstants.maxAmountCents,
        );
    final int effectiveRemaining = remainingToDistribute > 0
        ? remainingToDistribute
        : widget.plan.remainingAmountCents;
    final List<int> computedRemaining = effectiveRemaining > 0
        ? InstallmentScheduleHelper.splitAmountCents(
            effectiveRemaining,
            _remainingMonths,
          )
        : List<int>.filled(_remainingMonths, 0);
    final int primaryMonthlyCents = computedRemaining.isNotEmpty
        ? computedRemaining.first
        : 0;
    final int newGrandTotal = _lockedAmountSum + effectiveRemaining;
    final bool canSubmit = !_submitting && effectiveRemaining > 0;

    final List<({String label, DateTime dueDate, int amountCents})>
    previewRemaining = List.generate(_remainingMonths, (int i) {
      final int totalCount = widget.lockedItems.length + _remainingMonths;
      return (
        label: 'Échéance ${widget.lockedItems.length + i + 1} / $totalCount',
        dueDate: InstallmentScheduleHelper.addMonths(_nextStartDate, i),
        amountCents: computedRemaining[i],
      );
    });

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_errorMessage != null) ...<Widget>[
            FormErrorBanner(message: _errorMessage!),
            const SizedBox(height: 14),
          ],

          _InstallmentMonthlyHeroBanner(
            monthsCount: _remainingMonths,
            monthlyCents: primaryMonthlyCents,
            totalPlanCents: newGrandTotal,
            referenceFeeRemainingCents: effectiveRemaining,
            lockedPaidCount: widget.lockedItems.length,
            lockedPaidTotalCents: _lockedAmountSum,
          ),
          const SizedBox(height: 16),

          FormTwoColumnRow(
            left: DropdownButtonFormField<int>(
              initialValue: _remainingMonths,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Formule restante (calcul automatique)',
                prefixIcon: Icon(Icons.date_range_rounded, size: 19),
              ),
              items: _allowedRemainingOptions
                  .map(
                    (int n) => DropdownMenuItem<int>(
                      value: n,
                      child: Text(
                        n == 1
                            ? '1× (solde en 1 fois)'
                            : '$n× ($n échéances automatiques)',
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: _submitting
                  ? null
                  : (int? value) {
                      if (value != null && value != _remainingMonths) {
                        setState(() => _remainingMonths = value);
                      }
                    },
            ),
            right: FormDatePickerField(
              label: 'Date de la prochaine échéance',
              formattedDate: AppDateFormatter.formatDate(_nextStartDate),
              enabled: !_submitting,
              onTap: () async {
                final DateTime? picked = await showDatePicker(
                  context: context,
                  initialDate: _nextStartDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2035),
                );
                if (picked != null && mounted) {
                  setState(() => _nextStartDate = picked);
                }
              },
            ),
          ),
          const SizedBox(height: 12),

          _GeneratedSchedulePreviewList(
            title: widget.lockedItems.isEmpty
                ? 'Nouvelles échéances calculées automatiquement ($_remainingMonths×)'
                : 'Échéances restantes calculées automatiquement ($_remainingMonths× · ${widget.lockedItems.length} déjà encaissée(s) conservée(s))',
            items: previewRemaining,
          ),
          const SizedBox(height: 12),

          TextFormField(
            controller: _reasonCtrl,
            enabled: !_submitting,
            maxLines: 2,
            maxLength: 300,
            validator: (String? v) => AppValidators.requiredText(
              v,
              fieldName: 'Le motif de modification',
              maxLength: 300,
            ),
            decoration: const InputDecoration(
              labelText: 'Motif de la modification (obligatoire)',
              hintText: 'Ex. Changement de formule (3× -> 7× ou 10×)...',
              alignLabelWithHint: true,
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          TextFormField(
            controller: _notesCtrl,
            enabled: !_submitting,
            maxLines: 1,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Notes internes (optionnel)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 18),
          FormActionFooter(
            onCancel: () => Navigator.of(context).pop(false),
            submitLabel: 'Enregistrer',
            submitIcon: Icons.check_rounded,
            submitting: _submitting,
            onSubmit: !canSubmit
                ? null
                : () async {
                    if (!(_formKey.currentState?.validate() ?? false)) {
                      return;
                    }
                    final int totalCount =
                        widget.lockedItems.length + _remainingMonths;
                    final List<InstallmentDraft> drafts = <InstallmentDraft>[
                      // 1. Conserve intactes toutes les mensualités déjà payées / partielles
                      for (final InstallmentItem locked in widget.lockedItems)
                        InstallmentDraft(
                          id: locked.id,
                          label: locked.label,
                          amountCents: locked.amountCents,
                          dueDateKey: locked.dueDateKey,
                        ),
                      // 2. Génère les échéances restantes calculées automatiquement au centime près
                      for (int i = 0; i < _remainingMonths; i++)
                        InstallmentDraft(
                          id: i < widget.pendingItems.length
                              ? widget.pendingItems[i].id
                              : null,
                          label:
                              'Échéance ${widget.lockedItems.length + i + 1} / $totalCount',
                          amountCents: computedRemaining[i],
                          dueDateKey: InstallmentScheduleHelper.toDateKey(
                            InstallmentScheduleHelper.addMonths(
                              _nextStartDate,
                              i,
                            ),
                          ),
                        ),
                    ];

                    setState(() {
                      _submitting = true;
                      _errorMessage = null;
                    });
                    try {
                      await widget.ref
                          .read(installmentRepositoryProvider)
                          .updateInstallmentPlan(
                            planId: widget.plan.id,
                            expectedVersion: widget.plan.version,
                            reason: _reasonCtrl.text.trim(),
                            installments: drafts,
                            notes: _notesCtrl.text.trim(),
                          );
                      if (context.mounted) {
                        Navigator.of(context).pop(true);
                      }
                    } on AppFailure catch (failure) {
                      if (mounted) {
                        setState(() {
                          _submitting = false;
                          _errorMessage = failure.message;
                        });
                      }
                    }
                  },
          ),
        ],
      ),
    );
  }
}

class _InstallmentMonthlyHeroBanner extends StatelessWidget {
  const _InstallmentMonthlyHeroBanner({
    required this.monthsCount,
    required this.monthlyCents,
    required this.totalPlanCents,
    required this.referenceFeeRemainingCents,
    this.lockedPaidCount = 0,
    this.lockedPaidTotalCents = 0,
  });

  final int monthsCount;
  final int? monthlyCents;
  final int totalPlanCents;
  final int referenceFeeRemainingCents;
  final int lockedPaidCount;
  final int lockedPaidTotalCents;

  @override
  Widget build(BuildContext context) {
    final int safeMonthly = monthlyCents ?? 0;

    return Container(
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
        borderRadius: BorderRadius.circular(16),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AdminWebColors.sidebarBgBottom.withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.irisYellow,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    monthsCount <= 1
                        ? '1× COMPTANT • RÈGLEMENT INTÉGRAL'
                        : '$monthsCount ÉCHÉANCES • CALCUL AUTOMATIQUE',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: AppColors.onIrisYellow,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  monthsCount <= 1
                      ? CurrencyFormatter.formatCents(safeMonthly)
                      : '${CurrencyFormatter.formatCents(safeMonthly)} / mois',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.4,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  lockedPaidCount > 0
                      ? '$lockedPaidCount mensualité(s) déjà encaissée(s) (${CurrencyFormatter.formatCents(lockedPaidTotalCents)}) conservée(s)'
                      : 'Solde actuel du frais (indicatif) : ${CurrencyFormatter.formatCents(referenceFeeRemainingCents)}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AdminWebColors.sidebarMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                const Text(
                  'TOTAL ÉCHÉANCIER',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: AdminWebColors.sidebarMuted,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  CurrencyFormatter.formatCents(totalPlanCents),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.irisYellow,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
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

class _GeneratedSchedulePreviewList extends StatelessWidget {
  const _GeneratedSchedulePreviewList({
    required this.title,
    required this.items,
  });

  final String title;
  final List<({String label, DateTime dueDate, int amountCents})> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(
                Icons.event_repeat_rounded,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items
                .map(
                  (({String label, DateTime dueDate, int amountCents}) e) =>
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              e.label,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              AppDateFormatter.formatDate(e.dueDate),
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              CurrencyFormatter.formatCents(e.amountCents),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppColors.success,
                                fontFeatures: <FontFeature>[
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                )
                .toList(growable: false),
          ),
        ],
      ),
    );
  }
}

/// Feuille modale Admin : journal d'audit complet d'un échéancier (`history`).
Future<void> showInstallmentPlanHistorySheet(
  BuildContext context, {
  required InstallmentPlan plan,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext context) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.58,
        maxChildSize: 0.88,
        builder: (BuildContext context, ScrollController scrollController) {
          return _InstallmentHistorySheetBody(
            plan: plan,
            scrollController: scrollController,
          );
        },
      );
    },
  );
}

class _InstallmentHistorySheetBody extends ConsumerWidget {
  const _InstallmentHistorySheetBody({
    required this.plan,
    required this.scrollController,
  });

  final InstallmentPlan plan;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<InstallmentPlanHistoryEntry>> historyAsync = ref.watch(
      installmentPlanHistoryProvider(plan.id),
    );
    final ThemeData theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Center(
          child: Container(
            width: 40,
            height: 4,
            margin: const EdgeInsets.only(top: 12, bottom: 10),
            decoration: BoxDecoration(
              color: AppColors.border,
              borderRadius: BorderRadius.circular(AppRadii.pill),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 14),
          child: Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.history_rounded,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Historique de l’échéancier',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${plan.feeLabel} • Version actuelle v${plan.version}',
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: historyAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (Object err, StackTrace _) => ErrorStateView(
              message: FirebaseErrorMapper.fromException(err).message,
            ),
            data: (List<InstallmentPlanHistoryEntry> entries) {
              if (entries.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.history_rounded,
                  title: 'Aucun événement enregistré',
                );
              }
              return ListView.separated(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                itemCount: entries.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (BuildContext context, int index) {
                  final InstallmentPlanHistoryEntry entry = entries[index];
                  final StatusBadgeTone tone = switch (entry.action) {
                    'created' => StatusBadgeTone.success,
                    'updated' => StatusBadgeTone.info,
                    'suspend' => StatusBadgeTone.warning,
                    'resume' => StatusBadgeTone.success,
                    'close' => StatusBadgeTone.neutral,
                    _ => StatusBadgeTone.neutral,
                  };
                  return SurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            StatusBadge(
                              label: '${entry.actionLabel} (v${entry.version})',
                              tone: tone,
                            ),
                            const Spacer(),
                            Text(
                              AppDateFormatter.formatDateTime(
                                entry.performedAt,
                              ),
                              style: AppTextStyles.amountSmall(
                                context,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(entry.reason, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
