import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/providers/firebase_providers.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/utils/validators.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/installments/domain/installment_plan.dart';
import 'package:scolapay/features/installments/presentation/installment_providers.dart';
import 'package:scolapay/features/payments/domain/payment.dart';
import 'package:scolapay/features/payments/domain/payment_repository.dart';
import 'package:scolapay/features/payments/presentation/payment_providers.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/tuition/domain/tuition_fee.dart';

const String _allProgramsKey = '__ALL_PROGRAMS__';
const String _noProgramKey = '__NO_PROGRAM__';

/// Modale moderne Admin : enregistrement atomique d'un paiement via Cloud Function `recordPayment`.
/// - Sélection par filière ET recherche rapide d'étudiant (nom, matricule, e-mail, filière).
/// - Montant de paiement libre (aucun plafond bloquant) : les mensualités d'échéancier
///   servent de repère convenu entre l'administration et l'étudiant.
/// - Disposition 2 colonnes sans scroll sur desktop avec aperçu en direct du reçu et du solde.
/// - Pied de page collant (« Annuler » / « Valider le paiement ») toujours visible sans défilement.
/// - Clé d'idempotence (`clientRequestId`) générée une seule fois par tentative de formulaire.
Future<RecordPaymentResult?> showRecordPaymentDialog(
  BuildContext context, {
  required WidgetRef ref,
  required List<Student> students,
  required List<TuitionFee> allFees,
  Student? preselectedStudent,
  TuitionFee? preselectedFee,
  InstallmentItem? preselectedInstallment,
}) async {
  if (students.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Créez d’abord un étudiant avant d’enregistrer un paiement.',
        ),
      ),
    );
    return null;
  }

  // Charge les plans et échéances connus pour relier immédiatement tout frais sous échéancier.
  final List<InstallmentPlan> allPlans =
      ref.read(allInstallmentPlansProvider).value ??
      (preselectedStudent != null
          ? (ref
                    .read(
                      studentInstallmentPlansByIdProvider(
                        preselectedStudent.id,
                      ),
                    )
                    .value ??
                const <InstallmentPlan>[])
          : const <InstallmentPlan>[]);
  final List<InstallmentItem> allInstallments =
      ref.read(allInstallmentsProvider).value ??
      (preselectedStudent != null
          ? (ref
                    .read(
                      studentInstallmentsByIdProvider(preselectedStudent.id),
                    )
                    .value ??
                const <InstallmentItem>[])
          : const <InstallmentItem>[]);

  // Clé d'idempotence générée une seule fois par tentative de formulaire.
  final String clientRequestId = ref.read(uuidProvider).v4();

  return showModernFormModal<RecordPaymentResult>(
    context,
    title: 'Enregistrer un paiement',
    subtitle: preselectedStudent != null
        ? '${preselectedStudent.fullName} · ${preselectedStudent.program ?? preselectedStudent.studentNumber}'
        : 'Filtrage par filière ou recherche étudiant · Montant libre et reçu PDF',
    icon: Icons.add_card_rounded,
    iconColor: AdminWebColors.accentIndigo,
    maxWidth: 940,
    wrapInScrollView: false,
    contentPadding: EdgeInsets.zero,
    barrierDismissible: false,
    builder: (BuildContext modalContext) {
      return _RecordPaymentModalBody(
        modalContext: modalContext,
        onRecordPayment: (RecordPaymentInput input) =>
            ref.read(paymentRepositoryProvider).recordPayment(input),
        clientRequestId: clientRequestId,
        eligibleStudents: students,
        allFees: allFees,
        allPlans: allPlans,
        allInstallments: allInstallments,
        preselectedStudent: preselectedStudent,
        preselectedFee: preselectedFee,
        preselectedInstallment: preselectedInstallment,
      );
    },
  );
}

class _RecordPaymentModalBody extends StatefulWidget {
  const _RecordPaymentModalBody({
    required this.modalContext,
    required this.onRecordPayment,
    required this.clientRequestId,
    required this.eligibleStudents,
    required this.allFees,
    required this.allPlans,
    required this.allInstallments,
    required this.preselectedStudent,
    required this.preselectedFee,
    required this.preselectedInstallment,
  });

  final BuildContext modalContext;
  final Future<RecordPaymentResult> Function(RecordPaymentInput input)
  onRecordPayment;
  final String clientRequestId;
  final List<Student> eligibleStudents;
  final List<TuitionFee> allFees;
  final List<InstallmentPlan> allPlans;
  final List<InstallmentItem> allInstallments;
  final Student? preselectedStudent;
  final TuitionFee? preselectedFee;
  final InstallmentItem? preselectedInstallment;

  @override
  State<_RecordPaymentModalBody> createState() =>
      _RecordPaymentModalBodyState();
}

class _RecordPaymentModalBodyState extends State<_RecordPaymentModalBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _studentSearchController =
      TextEditingController();
  late final TextEditingController _amountController;
  final TextEditingController _referenceController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  late final Map<String, InstallmentPlan> _planById;
  late final List<String> _availablePrograms;
  late final bool _hasStudentsWithoutProgram;

  String _selectedProgramFilter = _allProgramsKey;
  late List<Student> _filteredStudents;
  Student? _selectedStudent;
  late List<TuitionFee> _availableFees;
  TuitionFee? _selectedFee;
  late List<InstallmentItem> _availableInstallments;
  InstallmentItem? _selectedInstallment;
  PaymentMethod _selectedMethod = PaymentMethod.bankTransfer;
  DateTime _selectedPaidAt = DateTime.now();
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _planById = <String, InstallmentPlan>{
      for (final InstallmentPlan p in widget.allPlans) p.id: p,
    };

    final Set<String> programSet = <String>{};
    bool hasWithout = false;
    for (final Student s in widget.eligibleStudents) {
      final String? p = s.program?.trim();
      if (p != null && p.isNotEmpty) {
        programSet.add(p);
      } else {
        hasWithout = true;
      }
    }
    _availablePrograms = programSet.toList()..sort();
    _hasStudentsWithoutProgram = hasWithout;

    _filteredStudents = widget.eligibleStudents;
    _selectedStudent = widget.preselectedStudent ?? _filteredStudents.first;
    _availableFees = _feesFor(_selectedStudent);
    _selectedFee =
        (widget.preselectedFee != null && !widget.preselectedFee!.isArchived)
        ? widget.preselectedFee
        : (_availableFees.isNotEmpty ? _availableFees.first : null);
    _availableInstallments = _payableInstallmentsFor(_selectedFee);
    _selectedInstallment =
        (widget.preselectedInstallment != null &&
            _availableInstallments.any(
              (InstallmentItem i) => i.id == widget.preselectedInstallment!.id,
            ))
        ? widget.preselectedInstallment
        : _availableInstallments.firstOrNull;

    final int? initialSuggested = _referenceBalanceCents();
    _amountController = TextEditingController(
      text: (initialSuggested != null && initialSuggested > 0)
          ? CurrencyFormatter.centsToEditableString(initialSuggested)
          : '',
    );
  }

  @override
  void dispose() {
    _studentSearchController.dispose();
    _amountController.dispose();
    _referenceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  List<Student> _filterStudents(String programKey, String rawQuery) {
    final String q = rawQuery.trim().toLowerCase();
    return widget.eligibleStudents
        .where((Student s) {
          final String prog = s.program?.trim() ?? '';
          if (programKey == _noProgramKey && prog.isNotEmpty) {
            return false;
          }
          if (programKey != _allProgramsKey &&
              programKey != _noProgramKey &&
              prog != programKey) {
            return false;
          }
          if (q.isEmpty) {
            return true;
          }
          return s.fullName.toLowerCase().contains(q) ||
              s.studentNumber.toLowerCase().contains(q) ||
              s.email.toLowerCase().contains(q) ||
              prog.toLowerCase().contains(q);
        })
        .toList(growable: false);
  }

  List<TuitionFee> _feesFor(Student? student) {
    if (student == null) {
      return const <TuitionFee>[];
    }
    final List<TuitionFee> list = widget.allFees
        .where((TuitionFee f) => f.studentId == student.id && !f.isArchived)
        .toList(growable: true);
    list.sort((TuitionFee a, TuitionFee b) {
      final int aHasRem = a.remainingAmountCents > 0 ? 0 : 1;
      final int bHasRem = b.remainingAmountCents > 0 ? 0 : 1;
      if (aHasRem != bHasRem) {
        return aHasRem.compareTo(bHasRem);
      }
      return b.createdAt.compareTo(a.createdAt);
    });
    return List<TuitionFee>.unmodifiable(list);
  }

  List<InstallmentItem> _payableInstallmentsFor(TuitionFee? fee) {
    if (fee == null || !fee.hasActiveInstallmentPlan) {
      return const <InstallmentItem>[];
    }
    final List<InstallmentItem> items = widget.allInstallments
        .where(
          (InstallmentItem i) =>
              i.planId == fee.activeInstallmentPlanId && i.isPayable,
        )
        .toList(growable: true);
    final InstallmentItem? preInst = widget.preselectedInstallment;
    if (preInst != null &&
        preInst.planId == fee.activeInstallmentPlanId &&
        preInst.isPayable &&
        items.every((InstallmentItem i) => i.id != preInst.id)) {
      items.add(preInst);
    }
    items.sort(
      (InstallmentItem a, InstallmentItem b) =>
          a.sequenceNumber.compareTo(b.sequenceNumber),
    );
    return List<InstallmentItem>.unmodifiable(items);
  }

  int? _referenceBalanceCents() {
    if (_selectedFee == null) {
      return null;
    }
    if (_selectedFee!.hasActiveInstallmentPlan) {
      return _selectedInstallment?.remainingAmountCents;
    }
    return _selectedFee!.remainingAmountCents;
  }

  void _selectStudentInternal(Student? nextStudent) {
    final List<TuitionFee> nextFees = _feesFor(nextStudent);
    final TuitionFee? nextFee = nextFees.firstOrNull;
    final List<InstallmentItem> nextInsts = _payableInstallmentsFor(nextFee);
    final InstallmentItem? nextInst = nextInsts.firstOrNull;
    _selectedStudent = nextStudent;
    _availableFees = nextFees;
    _selectedFee = nextFee;
    _availableInstallments = nextInsts;
    _selectedInstallment = nextInst;
    final int? nextCents = nextFee == null
        ? null
        : (nextFee.hasActiveInstallmentPlan
              ? nextInst?.remainingAmountCents
              : nextFee.remainingAmountCents);
    _amountController.text = (nextCents != null && nextCents > 0)
        ? CurrencyFormatter.centsToEditableString(nextCents)
        : '';
  }

  void _refreshStudentFilter(String nextProgram, String nextQuery) {
    final List<Student> matches = _filterStudents(nextProgram, nextQuery);
    setState(() {
      _selectedProgramFilter = nextProgram;
      _filteredStudents = matches;
      final bool stillPresent =
          _selectedStudent != null &&
          matches.any((Student s) => s.id == _selectedStudent!.id);
      if (!stillPresent) {
        _selectStudentInternal(matches.firstOrNull);
      }
    });
  }

  Future<void> _handleSubmit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final int amountCents = CurrencyFormatter.parseEurosToCents(
      _amountController.text,
    )!;
    final bool requiresInstallment =
        _selectedFee?.hasActiveInstallmentPlan ?? false;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      final RecordPaymentResult res = await widget.onRecordPayment(
        RecordPaymentInput(
              clientRequestId: widget.clientRequestId,
              tuitionFeeId: _selectedFee!.id,
              installmentId: requiresInstallment
                  ? _selectedInstallment?.id
                  : null,
              amountCents: amountCents,
              paidAt: _selectedPaidAt,
              method: _selectedMethod,
              reference: _referenceController.text.trim(),
              notes: _notesController.text.trim(),
            ),
          );
      if (widget.modalContext.mounted) {
        Navigator.of(widget.modalContext).pop(res);
      }
    } on AppFailure catch (failure) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = failure.message;
        });
      }
    }
  }

  Widget _buildStudentFinderRow({required bool isTwoColumn}) {
    final Widget programField = _PaymentLabeledField(
      label: 'Filière',
      child: DropdownButtonFormField<String>(
        key: ValueKey<String>('prog_$_selectedProgramFilter'),
        initialValue: _selectedProgramFilter,
        isExpanded: true,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        icon: const Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 19,
          color: AppColors.textSecondary,
        ),
        decoration: _paymentInputDecoration(
          prefixIcon: Icons.workspace_premium_outlined,
          hintText: 'Toutes les filières',
        ),
        items: <DropdownMenuItem<String>>[
          const DropdownMenuItem<String>(
            value: _allProgramsKey,
            child: Text(
              'Toutes les filières',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          ..._availablePrograms.map(
            (String program) => DropdownMenuItem<String>(
              value: program,
              child: Text(program, overflow: TextOverflow.ellipsis),
            ),
          ),
          if (_hasStudentsWithoutProgram)
            const DropdownMenuItem<String>(
              value: _noProgramKey,
              child: Text(
                'Sans filière renseignée',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: _submitting
            ? null
            : (String? value) {
                if (value != null) {
                  _refreshStudentFilter(value, _studentSearchController.text);
                }
              },
      ),
    );

    final Widget searchField = _PaymentLabeledField(
      label: 'Rechercher un étudiant',
      child: TextField(
        controller: _studentSearchController,
        enabled: !_submitting,
        onChanged: (String query) =>
            _refreshStudentFilter(_selectedProgramFilter, query),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        decoration: _paymentInputDecoration(
          prefixIcon: Icons.search_rounded,
          hintText: 'Nom, matricule, e-mail ou filière...',
          suffixIcon: _studentSearchController.text.isNotEmpty
              ? IconButton(
                  tooltip: 'Effacer',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: const Icon(Icons.close_rounded, size: 16),
                  onPressed: () {
                    _studentSearchController.clear();
                    _refreshStudentFilter(_selectedProgramFilter, '');
                  },
                )
              : null,
        ),
      ),
    );

    if (isTwoColumn) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(flex: 5, child: programField),
          const SizedBox(width: 10),
          Expanded(flex: 6, child: searchField),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        programField,
        const SizedBox(height: 10),
        searchField,
      ],
    );
  }

  Widget _buildStudentDropdown() {
    return _PaymentLabeledField(
      label: 'Étudiant',
      requiredMark: true,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.irisYellowSoft,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          '${_filteredStudents.length} trouvé(s)',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
      ),
      child: _filteredStudents.isEmpty
          ? Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.warningContainer,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.4),
                ),
              ),
              alignment: Alignment.centerLeft,
              child: const Text(
                'Aucun étudiant pour ce filtre',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.onWarningContainer,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          : DropdownButtonFormField<String>(
              key: ValueKey<String?>(
                'stu_${_selectedProgramFilter}_${_studentSearchController.text}_${_selectedStudent?.id}',
              ),
              initialValue: _selectedStudent?.id,
              isExpanded: true,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
              icon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 19,
                color: AppColors.textSecondary,
              ),
              decoration: _paymentInputDecoration(
                prefixIcon: Icons.school_outlined,
                hintText: 'Sélectionner un étudiant',
              ),
              items: _filteredStudents
                  .map(
                    (Student s) => DropdownMenuItem<String>(
                      value: s.id,
                      child: Text(
                        '${s.fullName} (${s.studentNumber})${s.program != null && s.program!.isNotEmpty ? ' • ${s.program}' : ''}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: _submitting
                  ? null
                  : (String? id) {
                      final Student? nextStudent = _filteredStudents
                          .where((Student s) => s.id == id)
                          .firstOrNull;
                      setState(() {
                        _selectStudentInternal(nextStudent);
                      });
                    },
            ),
    );
  }

  Widget _buildFeeDropdown() {
    return _PaymentLabeledField(
      label: 'Frais concerné',
      requiredMark: true,
      child: DropdownButtonFormField<String>(
        key: ValueKey<String?>(
          'fee_${_selectedStudent?.id}_${_selectedFee?.id}',
        ),
        initialValue: _selectedFee?.id,
        isExpanded: true,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        icon: const Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 19,
          color: AppColors.textSecondary,
        ),
        decoration: _paymentInputDecoration(
          prefixIcon: Icons.account_balance_wallet_outlined,
          hintText: 'Sélectionner un frais',
        ),
        items: _availableFees
            .map(
              (TuitionFee f) => DropdownMenuItem<String>(
                value: f.id,
                child: Text(
                  '${f.label}${f.hasActiveInstallmentPlan ? ' [Échéancier]' : ''} — ${f.remainingAmountCents > 0 ? 'Reste ${CurrencyFormatter.formatCents(f.remainingAmountCents)}' : 'Soldé'}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(growable: false),
        onChanged: _submitting
            ? null
            : (String? feeId) {
                final TuitionFee? next = _availableFees
                    .where((TuitionFee f) => f.id == feeId)
                    .firstOrNull;
                final List<InstallmentItem> nextInsts = _payableInstallmentsFor(
                  next,
                );
                final InstallmentItem? nextInst = nextInsts.firstOrNull;
                setState(() {
                  _selectedFee = next;
                  _availableInstallments = nextInsts;
                  _selectedInstallment = nextInst;
                  final int? nextCents = next == null
                      ? null
                      : (next.hasActiveInstallmentPlan
                            ? nextInst?.remainingAmountCents
                            : next.remainingAmountCents);
                  _amountController.text = (nextCents != null && nextCents > 0)
                      ? CurrencyFormatter.centsToEditableString(nextCents)
                      : '';
                });
              },
      ),
    );
  }

  Widget _buildFormFields({
    required bool isTwoColumn,
    required bool isPlanSuspended,
    required bool requiresInstallment,
    required int? refBalanceCents,
    required int? enteredCents,
  }) {
    final bool showQuickFills =
        refBalanceCents != null &&
        refBalanceCents > 0 &&
        !_submitting &&
        !isPlanSuspended;
    final int? halfCents = refBalanceCents != null && refBalanceCents >= 200
        ? refBalanceCents ~/ 2
        : null;

    final Widget amountField = _PaymentLabeledField(
      label: 'Montant payé (€)',
      requiredMark: true,
      trailing: showQuickFills
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (halfCents != null) ...<Widget>[
                  _QuickAmountChip(
                    label: '50 %',
                    active: enteredCents == halfCents,
                    onTap: () => setState(() {
                      _amountController.text =
                          CurrencyFormatter.centsToEditableString(halfCents);
                    }),
                  ),
                  const SizedBox(width: 5),
                ],
                _QuickAmountChip(
                  label: requiresInstallment ? 'Mensualité' : 'Soldé',
                  active: enteredCents == refBalanceCents,
                  accentColor: AdminWebColors.accentEmerald,
                  onTap: () => setState(() {
                    _amountController.text =
                        CurrencyFormatter.centsToEditableString(
                          refBalanceCents,
                        );
                  }),
                ),
              ],
            )
          : const Text(
              'Montant libre',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted,
              ),
            ),
      child: TextFormField(
        controller: _amountController,
        enabled: !_submitting && !isPlanSuspended,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (_) => setState(() {}),
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
          fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
        ),
        // Aucun plafond bloquant : l'administration peut valider librement tout montant positif.
        validator: (String? v) => AppValidators.positiveEuroAmount(v),
        decoration: _paymentInputDecoration(
          prefixIcon: Icons.euro_rounded,
          hintText: 'Saisir un montant libre',
          suffixText: '€',
        ),
      ),
    );

    final Widget referenceField = _PaymentLabeledField(
      label: 'Référence de paiement',
      requiredMark: true,
      child: TextFormField(
        controller: _referenceController,
        enabled: !_submitting,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
        validator: (String? v) => AppValidators.requiredText(
          v,
          fieldName: 'La référence',
          maxLength: 100,
        ),
        decoration: _paymentInputDecoration(
          prefixIcon: Icons.tag_rounded,
          hintText: 'Ex. VIR-2026-0042',
        ),
      ),
    );

    final Widget dateField = _PaymentLabeledField(
      label: 'Date du paiement',
      requiredMark: true,
      child: _CompactDatePickerBox(
        formattedDate: AppDateFormatter.formatDate(_selectedPaidAt),
        enabled: !_submitting,
        onTap: () async {
          final DateTime? picked = await showDatePicker(
            context: context,
            initialDate: _selectedPaidAt,
            firstDate: DateTime(2020),
            lastDate: DateTime.now().add(const Duration(days: 1)),
          );
          if (picked != null && mounted) {
            setState(() => _selectedPaidAt = picked);
          }
        },
      ),
    );

    final Widget notesField = _PaymentLabeledField(
      label: 'Notes internes',
      trailing: const Text(
        'Optionnel',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: AppColors.textMuted,
        ),
      ),
      child: TextFormField(
        controller: _notesController,
        enabled: !_submitting,
        maxLines: 1,
        maxLength: 500,
        style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
        decoration: _paymentInputDecoration(
          prefixIcon: Icons.notes_rounded,
          hintText: 'Commentaire comptable...',
          counterText: '',
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_errorMessage != null) ...<Widget>[
          FormErrorBanner(message: _errorMessage!),
          const SizedBox(height: 10),
        ],

        // Ligne 0 : Filtre Filière + Recherche rapide d'étudiant
        if (widget.preselectedStudent == null) ...<Widget>[
          _buildStudentFinderRow(isTwoColumn: isTwoColumn),
          const SizedBox(height: 10),
        ],

        // Ligne 1 : Étudiant & Frais concerné
        if (widget.preselectedStudent == null && _availableFees.isNotEmpty)
          isTwoColumn
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: _buildStudentDropdown()),
                    const SizedBox(width: 10),
                    Expanded(child: _buildFeeDropdown()),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _buildStudentDropdown(),
                    const SizedBox(height: 10),
                    _buildFeeDropdown(),
                  ],
                )
        else ...<Widget>[
          if (widget.preselectedStudent == null) ...<Widget>[
            _buildStudentDropdown(),
            const SizedBox(height: 10),
          ],
          if (_selectedStudent != null && _availableFees.isEmpty)
            const FormErrorBanner(
              message:
                  'Aucun frais de scolarité actif trouvé pour cet étudiant. Créez d’abord un frais sur sa fiche.',
            )
          else if (_availableFees.isNotEmpty)
            _buildFeeDropdown(),
        ],

        if (_availableFees.isNotEmpty) ...<Widget>[
          // Ligne 2 : Échéance concernée (animée si échéancier actif)
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (isPlanSuspended) ...<Widget>[
                  const SizedBox(height: 10),
                  const FormErrorBanner(
                    message:
                        'L’échéancier de ce frais est suspendu. Réactivez-le ou clôturez-le avant d’enregistrer un paiement.',
                  ),
                ] else if (requiresInstallment) ...<Widget>[
                  const SizedBox(height: 10),
                  if (_availableInstallments.isEmpty)
                    const FormErrorBanner(
                      message:
                          'Aucune échéance impayée disponible pour cet échéancier.',
                    )
                  else
                    _PaymentLabeledField(
                      label: 'Échéance concernée',
                      requiredMark: true,
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AdminWebColors.accentIndigo.withValues(
                            alpha: 0.1,
                          ),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Échéancier actif',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AdminWebColors.accentIndigo,
                          ),
                        ),
                      ),
                      child: DropdownButtonFormField<String>(
                        key: ValueKey<String?>(
                          'inst_${_selectedFee?.id}_${_selectedInstallment?.id}',
                        ),
                        initialValue: _selectedInstallment?.id,
                        isExpanded: true,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                        icon: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 19,
                          color: AppColors.textSecondary,
                        ),
                        decoration: _paymentInputDecoration(
                          prefixIcon: Icons.calendar_month_rounded,
                          hintText: 'Sélectionner une échéance',
                        ),
                        items: _availableInstallments
                            .map(
                              (InstallmentItem inst) =>
                                  DropdownMenuItem<String>(
                                    value: inst.id,
                                    child: Text(
                                      '${inst.label} (${InstallmentScheduleHelper.formatDateKeyFr(inst.dueDateKey)}) — Mensualité ${CurrencyFormatter.formatCents(inst.amountCents)}',
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                            )
                            .toList(growable: false),
                        onChanged: _submitting
                            ? null
                            : (String? instId) {
                                final InstallmentItem? nextInst =
                                    _availableInstallments
                                        .where(
                                          (InstallmentItem i) => i.id == instId,
                                        )
                                        .firstOrNull;
                                setState(() {
                                  _selectedInstallment = nextInst;
                                  if (nextInst != null &&
                                      nextInst.remainingAmountCents > 0) {
                                    _amountController.text =
                                        CurrencyFormatter.centsToEditableString(
                                          nextInst.remainingAmountCents,
                                        );
                                  }
                                });
                              },
                      ),
                    ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 10),

          // Ligne 3 : Mode de paiement en pastilles interactives 1-clic
          _PaymentLabeledField(
            label: 'Mode de paiement',
            requiredMark: true,
            child: _PaymentMethodPillSelector(
              selected: _selectedMethod,
              enabled: !_submitting,
              onSelected: (PaymentMethod method) {
                setState(() => _selectedMethod = method);
              },
            ),
          ),

          const SizedBox(height: 10),

          // Ligne 4 : Montant payé (libre) & Référence
          if (isTwoColumn)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: amountField),
                const SizedBox(width: 10),
                Expanded(child: referenceField),
              ],
            )
          else ...<Widget>[
            amountField,
            const SizedBox(height: 10),
            referenceField,
          ],

          const SizedBox(height: 10),

          // Ligne 5 : Date du paiement & Notes internes (hauteurs alignées)
          if (isTwoColumn)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(child: dateField),
                const SizedBox(width: 10),
                Expanded(child: notesField),
              ],
            )
          else ...<Widget>[
            dateField,
            const SizedBox(height: 10),
            notesField,
          ],
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final InstallmentPlan? activePlan =
        _selectedFee?.activeInstallmentPlanId != null
        ? _planById[_selectedFee!.activeInstallmentPlanId!]
        : null;
    final bool isPlanSuspended = activePlan?.isSuspended ?? false;
    final bool requiresInstallment =
        _selectedFee?.hasActiveInstallmentPlan ?? false;
    final int? refBalanceCents = _referenceBalanceCents();
    final int? enteredCents = CurrencyFormatter.parseEurosToCents(
      _amountController.text,
    );
    final bool canSubmit =
        !_submitting &&
        _selectedStudent != null &&
        _selectedFee != null &&
        !isPlanSuspended &&
        (!requiresInstallment || _selectedInstallment != null);

    final int targetTotalCents = requiresInstallment
        ? (_selectedInstallment?.amountCents ?? 0)
        : (_selectedFee?.totalAmountCents ?? 0);
    final int targetAlreadyPaidCents = requiresInstallment
        ? (_selectedInstallment?.paidAmountCents ?? 0)
        : (_selectedFee?.paidAmountCents ?? 0);

    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Flexible(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool isSplitLayout = constraints.maxWidth >= 700;
                if (isSplitLayout) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          flex: 11,
                          child: _buildFormFields(
                            isTwoColumn: true,
                            isPlanSuspended: isPlanSuspended,
                            requiresInstallment: requiresInstallment,
                            refBalanceCents: refBalanceCents,
                            enteredCents: enteredCents,
                          ),
                        ),
                        const SizedBox(width: 18),
                        Expanded(
                          flex: 7,
                          child: _LivePaymentReceiptPreview(
                            student: _selectedStudent,
                            fee: _selectedFee,
                            installment: requiresInstallment
                                ? _selectedInstallment
                                : null,
                            method: _selectedMethod,
                            paidAt: _selectedPaidAt,
                            reference: _referenceController.text.trim(),
                            enteredCents: enteredCents,
                            referenceBalanceCents: refBalanceCents,
                            targetTotalCents: targetTotalCents,
                            targetAlreadyPaidCents: targetAlreadyPaidCents,
                            isPlanSuspended: isPlanSuspended,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (refBalanceCents != null &&
                          !isPlanSuspended) ...<Widget>[
                        _CompactMobileBalanceStrip(
                          requiresInstallment: requiresInstallment,
                          referenceBalanceCents: refBalanceCents,
                          enteredCents: enteredCents,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _buildFormFields(
                        isTwoColumn: constraints.maxWidth >= 520,
                        isPlanSuspended: isPlanSuspended,
                        requiresInstallment: requiresInstallment,
                        refBalanceCents: refBalanceCents,
                        enteredCents: enteredCents,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),

          // Pied de page collant : toujours visible sans scroller
          _StickyPaymentFooter(
            submitting: _submitting,
            canSubmit: canSubmit,
            onCancel: () => Navigator.of(widget.modalContext).pop(),
            onSubmit: _handleSubmit,
          ),
        ],
      ),
    );
  }
}

InputDecoration _paymentInputDecoration({
  required IconData prefixIcon,
  String? hintText,
  String? suffixText,
  String? counterText,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    isDense: true,
    filled: true,
    fillColor: const Color(0xFFF8FAFE),
    hoverColor: Colors.white,
    hintText: hintText,
    suffixText: suffixText,
    counterText: counterText,
    suffixIcon: suffixIcon,
    hintStyle: const TextStyle(
      fontSize: 13,
      color: AppColors.textMuted,
      fontWeight: FontWeight.w400,
    ),
    suffixStyle: const TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: AppColors.textSecondary,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
    prefixIcon: Icon(prefixIcon, size: 17),
    prefixIconConstraints: const BoxConstraints(minWidth: 36, minHeight: 40),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: AppColors.border, width: 1.15),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: AppColors.border, width: 1.15),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: AppColors.borderSubtle, width: 1),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(
        color: AdminWebColors.accentIndigo,
        width: 1.8,
      ),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: AppColors.error, width: 1.3),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: AppColors.error, width: 1.8),
    ),
  );
}

/// Champ avec étiquette externe nette (évite tout chevauchement de label flottant sur les bordures).
class _PaymentLabeledField extends StatelessWidget {
  const _PaymentLabeledField({
    required this.label,
    required this.child,
    this.requiredMark = false,
    this.trailing,
  });

  final String label;
  final Widget child;
  final bool requiredMark;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: label,
                  children: requiredMark
                      ? const <InlineSpan>[
                          TextSpan(
                            text: ' *',
                            style: TextStyle(
                              color: AdminWebColors.accentCoral,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ]
                      : null,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF334155),
                  letterSpacing: 0.1,
                ),
              ),
            ),
            if (trailing != null) ...<Widget>[
              const SizedBox(width: 6),
              trailing!,
            ],
          ],
        ),
        const SizedBox(height: 5),
        child,
      ],
    );
  }
}

/// Pastille de remplissage rapide (« 50 % », « Soldé », « Mensualité »).
class _QuickAmountChip extends StatefulWidget {
  const _QuickAmountChip({
    required this.label,
    required this.active,
    required this.onTap,
    this.accentColor = AdminWebColors.accentIndigo,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;
  final Color accentColor;

  @override
  State<_QuickAmountChip> createState() => _QuickAmountChipState();
}

class _QuickAmountChipState extends State<_QuickAmountChip> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final Color accent = widget.accentColor;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: widget.active
                ? accent
                : _hovered
                ? accent.withValues(alpha: 0.14)
                : accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: widget.active ? accent : accent.withValues(alpha: 0.25),
            ),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: widget.active ? Colors.white : accent,
            ),
          ),
        ),
      ),
    );
  }
}

/// Sélecteur interactif 1-clic des modes de paiement.
class _PaymentMethodPillSelector extends StatelessWidget {
  const _PaymentMethodPillSelector({
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  final PaymentMethod selected;
  final bool enabled;
  final ValueChanged<PaymentMethod> onSelected;

  static IconData _iconFor(PaymentMethod method) {
    return switch (method) {
      PaymentMethod.bankTransfer => Icons.account_balance_rounded,
      PaymentMethod.card => Icons.credit_card_rounded,
      PaymentMethod.cash => Icons.payments_outlined,
      PaymentMethod.check => Icons.receipt_long_outlined,
      PaymentMethod.other => Icons.more_horiz_rounded,
    };
  }

  static String _shortLabelFor(PaymentMethod method) {
    return switch (method) {
      PaymentMethod.bankTransfer => 'Virement',
      PaymentMethod.card => 'Carte',
      PaymentMethod.cash => 'Espèces',
      PaymentMethod.check => 'Chèque',
      PaymentMethod.other => 'Autre',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 7,
      runSpacing: 7,
      children: PaymentMethod.values
          .map(
            (PaymentMethod method) => _PaymentMethodPill(
              icon: _iconFor(method),
              label: _shortLabelFor(method),
              selected: selected == method,
              enabled: enabled,
              onTap: () => onSelected(method),
            ),
          )
          .toList(growable: false),
    );
  }
}

class _PaymentMethodPill extends StatefulWidget {
  const _PaymentMethodPill({
    required this.icon,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_PaymentMethodPill> createState() => _PaymentMethodPillState();
}

class _PaymentMethodPillState extends State<_PaymentMethodPill> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: widget.selected
                ? AdminWebColors.sidebarBgTop
                : _hovered
                ? const Color(0xFFF0F4FF)
                : const Color(0xFFF8FAFE),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.selected
                  ? AdminWebColors.sidebarBgTop
                  : _hovered
                  ? AdminWebColors.accentIndigo.withValues(alpha: 0.45)
                  : AppColors.border,
              width: widget.selected ? 1.4 : 1.1,
            ),
            boxShadow: widget.selected
                ? <BoxShadow>[
                    BoxShadow(
                      color: AdminWebColors.sidebarBgTop.withValues(
                        alpha: 0.24,
                      ),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                widget.icon,
                size: 14,
                color: widget.selected
                    ? AppColors.irisYellow
                    : AdminWebColors.accentIndigo,
              ),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: widget.selected ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Champ sélecteur de date aligné exactement à la hauteur des champs texte (40px).
class _CompactDatePickerBox extends StatefulWidget {
  const _CompactDatePickerBox({
    required this.formattedDate,
    required this.enabled,
    required this.onTap,
  });

  final String formattedDate;
  final bool enabled;
  final VoidCallback onTap;

  @override
  State<_CompactDatePickerBox> createState() => _CompactDatePickerBoxState();
}

class _CompactDatePickerBoxState extends State<_CompactDatePickerBox> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: widget.enabled ? widget.onTap : null,
          borderRadius: BorderRadius.circular(11),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: !widget.enabled
                  ? AppColors.surfaceSubtle
                  : _hovered
                  ? Colors.white
                  : const Color(0xFFF8FAFE),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: !widget.enabled
                    ? AppColors.borderSubtle
                    : _hovered
                    ? AdminWebColors.accentIndigo
                    : AppColors.border,
                width: _hovered && widget.enabled ? 1.5 : 1.15,
              ),
            ),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.calendar_today_rounded,
                  size: 15,
                  color: AdminWebColors.accentIndigo,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    widget.formattedDate,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      fontFeatures: <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
                const Icon(
                  Icons.edit_calendar_outlined,
                  size: 15,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Carte latérale droite : aperçu temps réel du paiement (sans plafond bloquant).
class _LivePaymentReceiptPreview extends StatelessWidget {
  const _LivePaymentReceiptPreview({
    required this.student,
    required this.fee,
    required this.installment,
    required this.method,
    required this.paidAt,
    required this.reference,
    required this.enteredCents,
    required this.referenceBalanceCents,
    required this.targetTotalCents,
    required this.targetAlreadyPaidCents,
    required this.isPlanSuspended,
  });

  final Student? student;
  final TuitionFee? fee;
  final InstallmentItem? installment;
  final PaymentMethod method;
  final DateTime paidAt;
  final String reference;
  final int? enteredCents;
  final int? referenceBalanceCents;
  final int targetTotalCents;
  final int targetAlreadyPaidCents;
  final bool isPlanSuspended;

  @override
  Widget build(BuildContext context) {
    final int safeEntered = enteredCents ?? 0;
    final int? refBal = referenceBalanceCents;
    final int advanceCents = (refBal != null && safeEntered > refBal)
        ? (safeEntered - refBal)
        : 0;
    final int? remainingAfter = refBal != null
        ? (refBal - safeEntered).clamp(0, refBal)
        : null;

    final (String badgeText, Color badgeBg, Color badgeFg) = isPlanSuspended
        ? (
            'Échéancier suspendu',
            AdminWebColors.accentCoral.withValues(alpha: 0.24),
            const Color(0xFFFFB4AB),
          )
        : safeEntered <= 0
        ? (
            'Saisissez un montant',
            Colors.white.withValues(alpha: 0.12),
            AdminWebColors.sidebarMuted,
          )
        : (refBal != null && refBal == 0)
        ? (
            'Paiement libre',
            AdminWebColors.accentEmerald.withValues(alpha: 0.26),
            const Color(0xFF6EE7B7),
          )
        : advanceCents > 0
        ? (
            'Règlement + avance',
            AdminWebColors.accentEmerald.withValues(alpha: 0.28),
            const Color(0xFF6EE7B7),
          )
        : (refBal != null && safeEntered == refBal)
        ? (
            'Règlement intégral',
            AdminWebColors.accentEmerald.withValues(alpha: 0.26),
            const Color(0xFF6EE7B7),
          )
        : (
            'Paiement partiel',
            AdminWebColors.accentGold.withValues(alpha: 0.24),
            const Color(0xFFFDE68A),
          );

    final double projectedProgress = targetTotalCents > 0
        ? ((targetAlreadyPaidCents + safeEntered) / targetTotalCents).clamp(
            0.0,
            1.0,
          )
        : (safeEntered > 0 ? 1.0 : 0.0);

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            AdminWebColors.sidebarBgTop,
            AdminWebColors.sidebarBgMid,
            AdminWebColors.sidebarBgBottom,
          ],
          stops: <double>[0.0, 0.55, 1.0],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AdminWebColors.sidebarBgBottom.withValues(alpha: 0.26),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // En-tête du ticket
            Row(
              children: <Widget>[
                const Expanded(
                  child: Text(
                    'RÉCAPITULATIF EN DIRECT',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.9,
                      color: AdminWebColors.sidebarMuted,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.irisYellow,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'EUR (€)',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.onIrisYellow,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Montant principal en direct
            Text(
              CurrencyFormatter.formatCents(safeEntered),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                color: Colors.white,
                fontFeatures: <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // Pastille de statut dynamique
            Align(
              alignment: Alignment.centerLeft,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Container(
                  key: ValueKey<String>(badgeText),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                    ),
                  ),
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Divider(
                height: 1,
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),

            // Détails clés du reçu
            _PreviewKeyValueRow(
              label: 'Étudiant',
              value: student?.fullName ?? '—',
            ),
            if (student?.program != null &&
                student!.program!.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 5),
              _PreviewKeyValueRow(
                label: 'Filière',
                value: student!.program!.trim(),
              ),
            ],
            const SizedBox(height: 5),
            _PreviewKeyValueRow(label: 'Frais', value: fee?.label ?? '—'),
            if (installment != null) ...<Widget>[
              const SizedBox(height: 5),
              _PreviewKeyValueRow(
                label: 'Échéance',
                value:
                    '${installment!.label} · ${InstallmentScheduleHelper.formatDateKeyFr(installment!.dueDateKey)}',
              ),
            ],
            const SizedBox(height: 5),
            _PreviewKeyValueRow(label: 'Mode', value: method.label),
            const SizedBox(height: 5),
            _PreviewKeyValueRow(
              label: 'Date',
              value: AppDateFormatter.formatDate(paidAt),
            ),
            if (reference.isNotEmpty) ...<Widget>[
              const SizedBox(height: 5),
              _PreviewKeyValueRow(label: 'Référence', value: reference),
            ],

            const SizedBox(height: 10),

            // Encadré indicatif de suivi du solde (jamais bloquant)
            Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.1),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          installment != null
                              ? 'Mensualité fixée'
                              : 'Solde actuel',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AdminWebColors.sidebarMuted,
                          ),
                        ),
                      ),
                      Text(
                        refBal != null
                            ? CurrencyFormatter.formatCents(refBal)
                            : '—',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          fontFeatures: <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: <Widget>[
                      const Expanded(
                        child: Text(
                          'Reste après paiement',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AdminWebColors.sidebarMuted,
                          ),
                        ),
                      ),
                      Text(
                        remainingAfter == null
                            ? '—'
                            : remainingAfter == 0 && safeEntered > 0
                            ? (advanceCents > 0
                                  ? '0,00 € (+${CurrencyFormatter.formatCents(advanceCents)})'
                                  : '0,00 € · Soldé')
                            : CurrencyFormatter.formatCents(remainingAfter),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: (remainingAfter == 0 && safeEntered > 0)
                              ? const Color(0xFF6EE7B7)
                              : Colors.white,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      height: 5,
                      color: Colors.white.withValues(alpha: 0.14),
                      alignment: Alignment.centerLeft,
                      child: AnimatedFractionallySizedBox(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        widthFactor: projectedProgress,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF34D399),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 9),
            const Row(
              children: <Widget>[
                Icon(
                  Icons.picture_as_pdf_rounded,
                  size: 14,
                  color: Color(0xFF6EE7B7),
                ),
                SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Reçu PDF officiel généré automatiquement',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AdminWebColors.sidebarMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewKeyValueRow extends StatelessWidget {
  const _PreviewKeyValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            color: AdminWebColors.sidebarMuted,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}

/// Bandeau compact pour petits écrans / mobiles (remplace le volet latéral droit).
class _CompactMobileBalanceStrip extends StatelessWidget {
  const _CompactMobileBalanceStrip({
    required this.requiresInstallment,
    required this.referenceBalanceCents,
    required this.enteredCents,
  });

  final bool requiresInstallment;
  final int referenceBalanceCents;
  final int? enteredCents;

  @override
  Widget build(BuildContext context) {
    final int safeEntered = enteredCents ?? 0;
    final int remainingAfter = (referenceBalanceCents - safeEntered).clamp(
      0,
      referenceBalanceCents,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[
            AdminWebColors.sidebarBgTop,
            AdminWebColors.sidebarBgBottom,
          ],
        ),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  requiresInstallment
                      ? 'MENSUALITÉ FIXÉE'
                      : 'SOLDE RESTANT DU FRAIS',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: AdminWebColors.sidebarMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  CurrencyFormatter.formatCents(referenceBalanceCents),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              const Text(
                'APRÈS PAIEMENT',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: AdminWebColors.sidebarMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                remainingAfter == 0 && safeEntered > 0
                    ? '0,00 € · Soldé'
                    : CurrencyFormatter.formatCents(remainingAfter),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: remainingAfter == 0 && safeEntered > 0
                      ? const Color(0xFF6EE7B7)
                      : Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Barre d'action collante en bas de la modale : toujours visible sans scroller.
class _StickyPaymentFooter extends StatelessWidget {
  const _StickyPaymentFooter({
    required this.submitting,
    required this.canSubmit,
    required this.onCancel,
    required this.onSubmit,
  });

  final bool submitting;
  final bool canSubmit;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final bool isWide = MediaQuery.sizeOf(context).width >= 680;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 22 : 18,
        vertical: 12,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF6F8FC),
        border: Border(
          top: BorderSide(color: AppColors.borderSubtle),
        ),
      ),
      child: Row(
        children: <Widget>[
          if (isWide)
            const Expanded(
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.verified_user_outlined,
                    size: 15,
                    color: AdminWebColors.accentEmerald,
                  ),
                  SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      'Validation libre • Transaction atomique et reçu PDF auto',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (!isWide) const Spacer(),
          OutlinedButton(
            onPressed: submitting ? null : onCancel,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              shape: const StadiumBorder(),
            ),
            child: const Text('Annuler'),
          ),
          const SizedBox(width: 10),
          ScolaPayPillButton(
            label: 'Valider le paiement',
            icon: Icons.check_rounded,
            variant: ScolaPayPillVariant.success,
            loading: submitting,
            compact: true,
            height: 44,
            onPressed: canSubmit ? onSubmit : null,
          ),
        ],
      ),
    );
  }
}
