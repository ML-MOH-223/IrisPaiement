import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/constants/iris_programs.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/utils/validators.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/domain/installment_repository.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';
import 'package:scolapay/features/tuition/domain/tuition_repository.dart';
import 'package:scolapay/features/tuition/presentation/tuition_providers.dart';

/// Modale moderne Admin : création d'un nouveau frais de scolarité (`paidAmountCents == 0`).
Future<bool> showCreateTuitionFeeDialog(
  BuildContext context, {
  required WidgetRef ref,
  required Student student,
  required String adminUid,
}) async {
  final bool? created = await showModernFormModal<bool>(
    context,
    title: 'Nouveau frais de scolarité',
    subtitle: '${student.fullName} (${student.studentNumber})',
    icon: Icons.account_balance_wallet_outlined,
    iconColor: AppColors.primary,
    maxWidth: 640,
    builder: (BuildContext modalContext) {
      return _CreateTuitionFeeModalBody(
        ref: ref,
        student: student,
        adminUid: adminUid,
      );
    },
  );
  return created ?? false;
}

class _CreateTuitionFeeModalBody extends StatefulWidget {
  const _CreateTuitionFeeModalBody({
    required this.ref,
    required this.student,
    required this.adminUid,
  });

  final WidgetRef ref;
  final Student student;
  final String adminUid;

  @override
  State<_CreateTuitionFeeModalBody> createState() =>
      _CreateTuitionFeeModalBodyState();
}

class _CreateTuitionFeeModalBodyState
    extends State<_CreateTuitionFeeModalBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late final TextEditingController _yearController;
  late final TextEditingController _amountController;
  IrisProgram? _selectedProgram;
  IrisTuitionVariant _selectedVariant = IrisTuitionVariant.paris;
  IrisPaymentScheduleOption _selectedSchedule =
      IrisPaymentScheduleOption.oneTime;
  bool _includeRegistrationFee = false;
  DateTime _selectedDueDate = DateTime.now().add(const Duration(days: 30));
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedProgram = IrisProgramCatalog.findByProgramName(
      widget.student.program,
    );
    _yearController = TextEditingController(
      text: widget.student.academicYear.isNotEmpty
          ? widget.student.academicYear
          : AppConstants.defaultAcademicYear,
    );
    if (_selectedProgram != null) {
      final int cents = _selectedProgram!.amountCentsFor(_selectedVariant);
      _labelController = TextEditingController(
        text:
            'Scolarité ${_selectedProgram!.name} (${_selectedVariant.shortLabel})',
      );
      _amountController = TextEditingController(
        text: CurrencyFormatter.centsToEditableString(cents),
      );
    } else {
      _labelController = TextEditingController();
      _amountController = TextEditingController();
    }
  }

  void _applySelectedProgramTariff() {
    final IrisProgram? prog = _selectedProgram;
    if (prog == null) {
      return;
    }
    if (!prog.availableVariants.contains(_selectedVariant)) {
      _selectedVariant = IrisTuitionVariant.paris;
    }
    final int baseCents = prog.amountCentsFor(_selectedVariant);
    final int totalCents =
        baseCents +
        (_includeRegistrationFee ? IrisProgramCatalog.registrationFeeCents : 0);
    _amountController.text = CurrencyFormatter.centsToEditableString(
      totalCents,
    );
    final String regSuffix = _includeRegistrationFee ? ' + Inscription' : '';
    _labelController.text =
        'Scolarité ${prog.name} (${_selectedVariant.shortLabel}$regSuffix)';
  }

  @override
  void dispose() {
    _labelController.dispose();
    _yearController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int? parsedTotalCents = CurrencyFormatter.parseEurosToCents(
      _amountController.text,
    );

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
          // Catalogue officiel École IRIS (tarifs issus de ecoleiris.fr)
          DropdownButtonFormField<String?>(
            initialValue: _selectedProgram?.id,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Formation École IRIS (tarif officiel ecoleiris.fr)',
              prefixIcon: Icon(Icons.school_outlined, size: 20),
            ),
            items: <DropdownMenuItem<String?>>[
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('Tarif personnalisé / autre frais'),
              ),
              ...IrisProgramCatalog.programs.map(
                (IrisProgram p) => DropdownMenuItem<String?>(
                  value: p.id,
                  child: Text(
                    '${p.name} — ${CurrencyFormatter.formatCents(p.parisAnnualCents)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: _submitting
                ? null
                : (String? id) {
                    setState(() {
                      _selectedProgram = id == null
                          ? null
                          : IrisProgramCatalog.programs.firstWhere(
                              (IrisProgram p) => p.id == id,
                            );
                      _applySelectedProgramTariff();
                    });
                  },
          ),
          if (_selectedProgram != null) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                ..._selectedProgram!.availableVariants.map(
                  (IrisTuitionVariant variant) => ChoiceChip(
                    label: Text(
                      '${variant.shortLabel} (${CurrencyFormatter.formatCents(_selectedProgram!.amountCentsFor(variant))})',
                    ),
                    selected: _selectedVariant == variant,
                    onSelected: _submitting
                        ? null
                        : (bool selected) {
                            if (selected) {
                              setState(() {
                                _selectedVariant = variant;
                                _applySelectedProgramTariff();
                              });
                            }
                          },
                  ),
                ),
                FilterChip(
                  label: const Text('+ Inscription (490 €)'),
                  selected: _includeRegistrationFee,
                  onSelected: _submitting
                      ? null
                      : (bool selected) {
                          setState(() {
                            _includeRegistrationFee = selected;
                            _applySelectedProgramTariff();
                          });
                        },
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          TextFormField(
            controller: _labelController,
            enabled: !_submitting,
            validator: (String? v) => AppValidators.requiredText(
              v,
              fieldName: 'Le libellé',
              maxLength: 150,
            ),
            decoration: const InputDecoration(
              labelText: 'Libellé du frais',
              hintText: 'Ex. Scolarité BTS SIO — Option SLAM (Paris)',
              prefixIcon: Icon(Icons.description_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: TextFormField(
                  controller: _amountController,
                  enabled: !_submitting,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: AppValidators.positiveEuroAmount,
                  decoration: const InputDecoration(
                    labelText: 'Montant total (€)',
                    hintText: 'Ex. 5300,00',
                    suffixText: '€',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _yearController,
                  enabled: !_submitting,
                  validator: (String? v) => AppValidators.requiredText(
                    v,
                    fieldName: 'L’année scolaire',
                    maxLength: 20,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Année scolaire',
                    hintText: '2026-2027',
                  ),
                ),
              ),
            ],
          ),
          if (parsedTotalCents != null && parsedTotalCents > 0) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'CHOIX DES MENSUALITÉS (CALCUL AUTOMATIQUE)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: IrisPaymentScheduleOption.values.map((
                      IrisPaymentScheduleOption opt,
                    ) {
                      final bool selected = _selectedSchedule == opt;
                      final int monthly = opt.primaryInstallmentCents(
                        parsedTotalCents,
                      );
                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: opt == IrisPaymentScheduleOption.ten ? 0 : 6,
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: _submitting
                                ? null
                                : () => setState(() => _selectedSchedule = opt),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 150),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.primary
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(10),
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
                                    opt.shortLabel,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: selected
                                          ? AppColors.irisYellow
                                          : AppColors.primary,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    opt.count == 1
                                        ? CurrencyFormatter.formatCents(monthly)
                                        : '${CurrencyFormatter.formatCents(monthly)}/m',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? Colors.white
                                          : AppColors.textSecondary,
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
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          FormDatePickerField(
            label: 'Date d’échéance',
            formattedDate: AppDateFormatter.formatDate(_selectedDueDate),
            enabled: !_submitting,
            onTap: () async {
              final DateTime? picked = await showDatePicker(
                context: context,
                initialDate: _selectedDueDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null && mounted) {
                setState(() => _selectedDueDate = picked);
              }
            },
          ),
          const SizedBox(height: 20),
          FormActionFooter(
            onCancel: () => Navigator.of(context).pop(false),
            submitLabel: _selectedSchedule.isInstallmentPlan
                ? 'Créer le frais + échéancier ${_selectedSchedule.shortLabel}'
                : 'Créer le frais (1× Comptant)',
            submitIcon: Icons.add_rounded,
            submitting: _submitting,
            onSubmit: () async {
              if (!(_formKey.currentState?.validate() ?? false)) {
                return;
              }
              final int? totalCents = CurrencyFormatter.parseEurosToCents(
                _amountController.text,
              );
              if (totalCents == null) {
                return;
              }
              setState(() {
                _submitting = true;
                _errorMessage = null;
              });
              try {
                final String createdFeeId = await widget.ref
                    .read(tuitionRepositoryProvider)
                    .createFee(
                      CreateTuitionFeeInput(
                        studentId: widget.student.id,
                        studentUserId: widget.student.userId,
                        label: _labelController.text.trim(),
                        academicYear: _yearController.text.trim(),
                        totalAmountCents: totalCents,
                        dueDate: _selectedDueDate,
                        createdBy: widget.adminUid,
                      ),
                    );

                // Si une formule multi-échéances (3×, 7× ou 10×) est choisie,
                // autorise l'étudiant si besoin puis génère automatiquement l'échéancier.
                if (_selectedSchedule.isInstallmentPlan) {
                  final InstallmentRepository instRepo = widget.ref.read(
                    installmentRepositoryProvider,
                  );
                  if (!widget.student.isInstallmentAuthorized) {
                    await instRepo.setStudentInstallmentAuthorization(
                      studentId: widget.student.id,
                      status: InstallmentAuthorizationStatus.authorized,
                      reason:
                          'Formule ${_selectedSchedule.shortLabel} définie à la création du frais.',
                    );
                  }
                  final List<int> amounts = _selectedSchedule
                      .computeAmountsCents(totalCents);
                  final int count = _selectedSchedule.count;
                  final List<InstallmentDraft> drafts =
                      List<InstallmentDraft>.generate(count, (int i) {
                        final DateTime due =
                            InstallmentScheduleHelper.addMonths(
                              _selectedDueDate,
                              i,
                            );
                        return InstallmentDraft(
                          label: 'Échéance ${i + 1} / $count',
                          amountCents: amounts[i],
                          dueDateKey: InstallmentScheduleHelper.toDateKey(due),
                        );
                      });
                  await instRepo.createInstallmentPlan(
                    tuitionFeeId: createdFeeId,
                    installments: drafts,
                    notes:
                        'Calcul automatique (${_selectedSchedule.shortLabel})',
                  );
                }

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

/// Modale moderne Admin : édition des métadonnées d'un frais actif (`paidAmountCents` immuable).
Future<bool> showEditTuitionFeeDialog(
  BuildContext context, {
  required WidgetRef ref,
  required TuitionFee fee,
}) async {
  final bool? updated = await showModernFormModal<bool>(
    context,
    title: 'Modifier le frais',
    subtitle:
        'Déjà payé : ${CurrencyFormatter.formatCents(fee.paidAmountCents)} (synchronisé automatiquement)',
    icon: Icons.edit_outlined,
    iconColor: AppColors.secondary,
    builder: (BuildContext modalContext) {
      return _EditTuitionFeeModalBody(ref: ref, fee: fee);
    },
  );
  return updated ?? false;
}

class _EditTuitionFeeModalBody extends StatefulWidget {
  const _EditTuitionFeeModalBody({
    required this.ref,
    required this.fee,
  });

  final WidgetRef ref;
  final TuitionFee fee;

  @override
  State<_EditTuitionFeeModalBody> createState() =>
      _EditTuitionFeeModalBodyState();
}

class _EditTuitionFeeModalBodyState extends State<_EditTuitionFeeModalBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late final TextEditingController _yearController;
  late final TextEditingController _amountController;
  late DateTime _selectedDueDate;
  bool _submitting = false;
  String? _errorMessage;

  bool get _lockedByPlan => widget.fee.hasActiveInstallmentPlan;

  @override
  void initState() {
    super.initState();
    _labelController = TextEditingController(text: widget.fee.label);
    _yearController = TextEditingController(text: widget.fee.academicYear);
    _amountController = TextEditingController(
      text: CurrencyFormatter.centsToEditableString(
        widget.fee.totalAmountCents,
      ),
    );
    _selectedDueDate = widget.fee.dueDate;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _yearController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_lockedByPlan) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.secondaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Ce frais dispose d’un échéancier actif : seuls le libellé et l’année scolaire peuvent être modifiés ici. Modifiez l’échéancier pour ajuster les montants ou dates limites.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (_errorMessage != null) ...<Widget>[
            FormErrorBanner(message: _errorMessage!),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _labelController,
            enabled: !_submitting,
            validator: (String? v) => AppValidators.requiredText(
              v,
              fieldName: 'Le libellé',
              maxLength: 150,
            ),
            decoration: const InputDecoration(
              labelText: 'Libellé',
              prefixIcon: Icon(Icons.description_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: TextFormField(
                  controller: _amountController,
                  enabled: !_submitting && !_lockedByPlan,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: _lockedByPlan
                      ? null
                      : AppValidators.positiveEuroAmount,
                  decoration: const InputDecoration(
                    labelText: 'Montant total (€)',
                    suffixText: '€',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _yearController,
                  enabled: !_submitting,
                  validator: (String? v) => AppValidators.requiredText(
                    v,
                    fieldName: 'L’année scolaire',
                    maxLength: 20,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Année scolaire',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FormDatePickerField(
            label: 'Date d’échéance',
            formattedDate: AppDateFormatter.formatDate(_selectedDueDate),
            enabled: !_submitting && !_lockedByPlan,
            onTap: () async {
              final DateTime? picked = await showDatePicker(
                context: context,
                initialDate: _selectedDueDate,
                firstDate: DateTime(2020),
                lastDate: DateTime(2035),
              );
              if (picked != null && mounted) {
                setState(() => _selectedDueDate = picked);
              }
            },
          ),
          const SizedBox(height: 20),
          FormActionFooter(
            onCancel: () => Navigator.of(context).pop(false),
            submitLabel: 'Enregistrer',
            submitIcon: Icons.check_rounded,
            submitting: _submitting,
            onSubmit: () async {
              if (!(_formKey.currentState?.validate() ?? false)) {
                return;
              }
              final int? totalCents = _lockedByPlan
                  ? null
                  : CurrencyFormatter.parseEurosToCents(_amountController.text);
              setState(() {
                _submitting = true;
                _errorMessage = null;
              });
              try {
                await widget.ref
                    .read(tuitionRepositoryProvider)
                    .updateFeeMetadata(
                      UpdateTuitionFeeMetadataInput(
                        feeId: widget.fee.id,
                        label: _labelController.text.trim(),
                        academicYear: _yearController.text.trim(),
                        totalAmountCents: totalCents,
                        dueDate: _lockedByPlan ? null : _selectedDueDate,
                      ),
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

/// Feuille modale moderne Admin : historique immuable des archivages & réactivations (`lifecycle_logs`).
Future<void> showTuitionLifecycleLogsSheet(
  BuildContext context, {
  required TuitionFee fee,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (BuildContext context) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.58,
        maxChildSize: 0.86,
        builder: (BuildContext context, ScrollController scrollController) {
          return _LifecycleLogsSheetContent(
            fee: fee,
            scrollController: scrollController,
          );
        },
      );
    },
  );
}

class _LifecycleLogsSheetContent extends ConsumerWidget {
  const _LifecycleLogsSheetContent({
    required this.fee,
    required this.scrollController,
  });

  final TuitionFee fee;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<TuitionLifecycleLog>> logsAsync = ref.watch(
      tuitionLifecycleLogsProvider(fee.id),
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
                      'Journal d’audit',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${fee.label} • ${fee.reactivationCount} réactivation(s)',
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
          child: logsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (Object err, StackTrace _) => ErrorStateView(
              message: FirebaseErrorMapper.fromException(err).message,
            ),
            data: (List<TuitionLifecycleLog> logs) {
              if (logs.isEmpty) {
                return const EmptyStateView(
                  icon: Icons.history_rounded,
                  title: 'Aucun événement d’archivage',
                  subtitle:
                      'Ce frais n’a pas encore été archivé ni réactivé.',
                );
              }
              return ListView.separated(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                itemCount: logs.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (BuildContext context, int index) {
                  final TuitionLifecycleLog log = logs[index];
                  final bool isReactivated =
                      log.action == LifecycleAction.reactivated;
                  return SurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isReactivated
                                ? AppColors.secondaryContainer
                                : AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            isReactivated
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                            size: 18,
                            color: isReactivated
                                ? AppColors.secondary
                                : AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  StatusBadge(
                                    label: log.action.label,
                                    tone: isReactivated
                                        ? StatusBadgeTone.info
                                        : StatusBadgeTone.neutral,
                                  ),
                                  const Spacer(),
                                  Text(
                                    AppDateFormatter.formatDateTime(
                                      log.performedAt,
                                    ),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(log.reason, style: theme.textTheme.bodyMedium),
                            ],
                          ),
                        ),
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
