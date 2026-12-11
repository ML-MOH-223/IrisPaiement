import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';
import 'package:scolapay/core/constants/iris_programs.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';
import 'package:scolapay/core/utils/validators.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:scolapay/features/dashboard/presentation/admin/admin_web_widgets.dart';
import 'package:scolapay/features/students/domain/student.dart';
import 'package:scolapay/features/students/domain/student_repository.dart';
import 'package:scolapay/features/students/presentation/student_providers.dart';

/// Modale moderne Admin (2 colonnes, sans scroll sur desktop) :
/// création d'un compte étudiant via Cloud Function `createUserAccount`.
Future<bool> showCreateStudentDialog(
  BuildContext context, {
  required WidgetRef ref,
}) async {
  final bool? created = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Fermer',
    barrierColor: const Color(0x8A001434),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (BuildContext dialogContext, _, _) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Material(
            color: Colors.transparent,
            child: _CreateStudentModalBody(ref: ref),
          ),
        ),
      );
    },
    transitionBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondaryAnimation,
          Widget child,
        ) {
          final CurvedAnimation curve = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curve,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1.0).animate(curve),
              child: child,
            ),
          );
        },
  );
  return created ?? false;
}

class _CreateStudentModalBody extends StatefulWidget {
  const _CreateStudentModalBody({required this.ref});

  final WidgetRef ref;

  @override
  State<_CreateStudentModalBody> createState() =>
      _CreateStudentModalBodyState();
}

class _CreateStudentModalBodyState extends State<_CreateStudentModalBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _firstNameCtrl = TextEditingController();
  final TextEditingController _lastNameCtrl = TextEditingController();
  final TextEditingController _numberCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _yearCtrl = TextEditingController(
    text: AppConstants.defaultAcademicYear,
  );
  IrisProgram? _selectedProgram;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _numberCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _phoneCtrl.dispose();
    _yearCtrl.dispose();
    super.dispose();
  }

  void _generateStudentNumber() {
    final Random rnd = Random();
    final int num = 1000 + rnd.nextInt(9000);
    final String yearPrefix = _yearCtrl.text.trim().length >= 4
        ? _yearCtrl.text.trim().substring(0, 4)
        : '2026';
    setState(() {
      _numberCtrl.text = 'ETU-$yearPrefix-$num';
    });
  }

  void _generateSecurePassword() {
    const String chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789@#';
    final Random rnd = Random.secure();
    final String pwd = List<String>.generate(
      10,
      (_) => chars[rnd.nextInt(chars.length)],
    ).join();
    setState(() {
      _passwordCtrl.text = pwd;
      _obscurePassword = false;
    });
  }

  String get _liveFullName {
    final String fn = _firstNameCtrl.text.trim();
    final String ln = _lastNameCtrl.text.trim();
    final String joined = '$fn $ln'.trim();
    return joined.isEmpty ? 'Nouvel étudiant' : joined;
  }

  String get _liveInitials {
    final String fn = _firstNameCtrl.text.trim();
    final String ln = _lastNameCtrl.text.trim();
    if (fn.isEmpty && ln.isEmpty) {
      return 'ET';
    }
    final String a = fn.isNotEmpty ? fn[0] : '';
    final String b = ln.isNotEmpty ? ln[0] : (fn.length > 1 ? fn[1] : '');
    return '$a$b'.toUpperCase();
  }

  InputDecoration _cleanInputDecoration({
    required String hintText,
    IconData? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: Color(0xFF94A3B8),
        fontSize: 13.5,
        fontWeight: FontWeight.w400,
      ),
      prefixIcon: prefixIcon != null
          ? Icon(prefixIcon, size: 18, color: const Color(0xFF475569))
          : null,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.25),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1), width: 1.25),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.error, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppColors.error, width: 1.8),
      ),
    );
  }

  Widget _labeledField({required String label, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
            letterSpacing: 0.1,
          ),
        ),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x16001434),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
              BoxShadow(
                color: Color(0x0A001434),
                blurRadius: 3,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: child,
        ),
      ],
    );
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    try {
      await widget.ref
          .read(studentRepositoryProvider)
          .createStudentAccount(
            CreateStudentInput(
              email: _emailCtrl.text.trim(),
              password: _passwordCtrl.text,
              studentNumber: _numberCtrl.text.trim(),
              firstName: _firstNameCtrl.text.trim(),
              lastName: _lastNameCtrl.text.trim(),
              academicYear: _yearCtrl.text.trim(),
              phone: _phoneCtrl.text.trim(),
              program: _selectedProgram?.name ?? '',
            ),
          );
      if (mounted) {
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
  }

  @override
  Widget build(BuildContext context) {
    final Size viewport = MediaQuery.sizeOf(context);
    final bool isWide = viewport.width >= 820;

    final Widget formFields = Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_errorMessage != null) ...<Widget>[
            FormErrorBanner(message: _errorMessage!),
            const SizedBox(height: 12),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: _labeledField(
                  label: 'Prénom *',
                  child: TextFormField(
                    controller: _firstNameCtrl,
                    enabled: !_submitting,
                    onChanged: (_) => setState(() {}),
                    validator: (String? v) => AppValidators.requiredText(
                      v,
                      fieldName: 'Le prénom',
                      maxLength: 80,
                    ),
                    decoration: _cleanInputDecoration(hintText: 'Ex. Mamadou'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _labeledField(
                  label: 'Nom *',
                  child: TextFormField(
                    controller: _lastNameCtrl,
                    enabled: !_submitting,
                    onChanged: (_) => setState(() {}),
                    validator: (String? v) => AppValidators.requiredText(
                      v,
                      fieldName: 'Le nom',
                      maxLength: 80,
                    ),
                    decoration: _cleanInputDecoration(hintText: 'Ex. TRAORE'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 3,
                child: _labeledField(
                  label: 'Numéro étudiant *',
                  child: TextFormField(
                    controller: _numberCtrl,
                    enabled: !_submitting,
                    onChanged: (_) => setState(() {}),
                    validator: (String? v) => AppValidators.requiredText(
                      v,
                      fieldName: 'Le numéro étudiant',
                      maxLength: 50,
                    ),
                    decoration: _cleanInputDecoration(
                      hintText: 'ETU-2026-0042',
                      prefixIcon: Icons.badge_outlined,
                      suffixIcon: Tooltip(
                        message: 'Générer un matricule',
                        child: IconButton(
                          icon: const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 17,
                            color: AppColors.primary,
                          ),
                          onPressed: _submitting
                              ? null
                              : _generateStudentNumber,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _labeledField(
                  label: 'Année scolaire *',
                  child: TextFormField(
                    controller: _yearCtrl,
                    enabled: !_submitting,
                    onChanged: (_) => setState(() {}),
                    validator: (String? v) => AppValidators.requiredText(
                      v,
                      fieldName: 'L’année scolaire',
                      maxLength: 20,
                    ),
                    decoration: _cleanInputDecoration(
                      hintText: '2026-2027',
                      prefixIcon: Icons.event_outlined,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _labeledField(
            label: 'Formation École IRIS (tarif officiel ecoleiris.fr)',
            child: DropdownButtonFormField<IrisProgram>(
              initialValue: _selectedProgram,
              isExpanded: true,
              decoration: _cleanInputDecoration(
                hintText: 'Sélectionner une formation École IRIS...',
                prefixIcon: Icons.school_outlined,
              ),
              items: IrisProgramCatalog.programs
                  .map(
                    (IrisProgram p) => DropdownMenuItem<IrisProgram>(
                      value: p,
                      child: Text(
                        '${p.name} — ${CurrencyFormatter.formatCents(p.parisAnnualCents)}/an',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: _submitting
                  ? null
                  : (IrisProgram? value) =>
                        setState(() => _selectedProgram = value),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 3,
                child: _labeledField(
                  label: 'Adresse e-mail *',
                  child: TextFormField(
                    controller: _emailCtrl,
                    enabled: !_submitting,
                    onChanged: (_) => setState(() {}),
                    keyboardType: TextInputType.emailAddress,
                    validator: AppValidators.email,
                    decoration: _cleanInputDecoration(
                      hintText: 'etudiant@ecoleiris.fr',
                      prefixIcon: Icons.mail_outline_rounded,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: _labeledField(
                  label: 'Téléphone (opt.)',
                  child: TextFormField(
                    controller: _phoneCtrl,
                    enabled: !_submitting,
                    keyboardType: TextInputType.phone,
                    decoration: _cleanInputDecoration(
                      hintText: '06 12 34 56 78',
                      prefixIcon: Icons.phone_outlined,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _labeledField(
            label: 'Mot de passe de connexion * (8 caractères min.)',
            child: TextFormField(
              controller: _passwordCtrl,
              enabled: !_submitting,
              obscureText: _obscurePassword,
              validator: AppValidators.newPassword,
              decoration: _cleanInputDecoration(
                hintText: '••••••••',
                prefixIcon: Icons.lock_outline_rounded,
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Tooltip(
                      message: 'Générer un mot de passe sécurisé',
                      child: IconButton(
                        icon: const Icon(
                          Icons.key_rounded,
                          size: 17,
                          color: AppColors.primary,
                        ),
                        onPressed: _submitting ? null : _generateSecurePassword,
                      ),
                    ),
                    IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final Widget livePreviewCard = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFD),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5ECF5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.irisYellow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'APERÇU DOSSIER IRIS',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: AppColors.onIrisYellow,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _yearCtrl.text.trim().isEmpty
                    ? AppConstants.defaultAcademicYear
                    : _yearCtrl.text.trim(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Carte identité étudiant en direct
          Container(
            padding: const EdgeInsets.all(14),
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
            child: Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.irisYellow,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    _liveInitials,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.onIrisYellow,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _liveFullName,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _numberCtrl.text.trim().isEmpty
                            ? 'Matricule en attente'
                            : _numberCtrl.text.trim(),
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.irisYellow,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (_emailCtrl.text.trim().isNotEmpty)
                        Text(
                          _emailCtrl.text.trim(),
                          style: const TextStyle(
                            fontSize: 11,
                            color: AdminWebColors.sidebarMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Tarif officiel & mensualités automatiques si formation choisie
          if (_selectedProgram != null) ...<Widget>[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _selectedProgram!.level.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _selectedProgram!.name,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      const Text(
                        'Tarif Paris / an',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF64748B),
                        ),
                      ),
                      Text(
                        CurrencyFormatter.formatCents(
                          _selectedProgram!.parisAnnualCents,
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: IrisPaymentScheduleOption.installmentOptions
                        .map((IrisPaymentScheduleOption opt) {
                          final int m = opt.primaryInstallmentCents(
                            _selectedProgram!.parisAnnualCents,
                          );
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.irisYellowSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${opt.count}× : ${CurrencyFormatter.formatCents(m)}/m',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primary,
                              ),
                            ),
                          );
                        })
                        .toList(growable: false),
                  ),
                ],
              ),
            ),
          ] else ...<Widget>[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                children: <Widget>[
                  Icon(
                    Icons.school_outlined,
                    size: 18,
                    color: AppColors.primary,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sélectionnez une formation École IRIS pour afficher le tarif annuel et les mensualités 3×, 7× et 10×.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Row(
            children: <Widget>[
              Icon(
                Icons.verified_user_outlined,
                size: 15,
                color: AppColors.success,
              ),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Création atomique Firebase Auth + fiche étudiant Firestore',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: isWide ? 880 : 540,
        maxHeight: viewport.height * 0.92,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x33001434),
              blurRadius: 36,
              offset: Offset(0, 18),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // En-tête institutionnel bleu nuit IRIS
            Container(
              padding: const EdgeInsets.fromLTRB(24, 18, 18, 18),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    AdminWebColors.sidebarBgTop,
                    AdminWebColors.sidebarBgMid,
                    AdminWebColors.sidebarBgBottom,
                  ],
                ),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.irisYellow,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.person_add_alt_1_rounded,
                      color: AppColors.onIrisYellow,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Nouveau compte étudiant',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Identité, formation École IRIS et accès sécurisé à l’espace étudiant',
                          style: TextStyle(
                            fontSize: 12,
                            color: AdminWebColors.sidebarMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),

            // Corps 2 colonnes (desktop) ou empilé (mobile)
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 18),
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Expanded(flex: 6, child: formFields),
                          const SizedBox(width: 22),
                          Expanded(flex: 4, child: livePreviewCard),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          formFields,
                          const SizedBox(height: 16),
                          livePreviewCard,
                        ],
                      ),
              ),
            ),

            // Pied de modale fixe
            Container(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
              decoration: const BoxDecoration(
                color: Color(0xFFFAFBFD),
                border: Border(top: BorderSide(color: Color(0xFFEDF1F7))),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(116, 44),
                      shape: const StadiumBorder(),
                      side: const BorderSide(color: Color(0xFFD5DCE8)),
                    ),
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(false),
                    child: const Text('Annuler'),
                  ),
                  const SizedBox(width: 12),
                  ScolaPayPillButton(
                    label: 'Créer le compte',
                    icon: Icons.person_add_alt_1_rounded,
                    variant: ScolaPayPillVariant.primary,
                    loading: _submitting,
                    height: 44,
                    onPressed: _submitting ? null : _submit,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modale moderne Admin : édition des informations administratives d'un étudiant.
Future<bool> showEditStudentDialog(
  BuildContext context, {
  required WidgetRef ref,
  required Student student,
}) async {
  final bool? updated = await showModernFormModal<bool>(
    context,
    title: 'Modifier la fiche étudiant',
    subtitle: student.email,
    icon: Icons.edit_outlined,
    iconColor: AppColors.secondary,
    builder: (BuildContext modalContext) {
      return _EditStudentModalBody(ref: ref, student: student);
    },
  );
  return updated ?? false;
}

class _EditStudentModalBody extends StatefulWidget {
  const _EditStudentModalBody({
    required this.ref,
    required this.student,
  });

  final WidgetRef ref;
  final Student student;

  @override
  State<_EditStudentModalBody> createState() => _EditStudentModalBodyState();
}

class _EditStudentModalBodyState extends State<_EditStudentModalBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstNameCtrl;
  late final TextEditingController _lastNameCtrl;
  late final TextEditingController _numberCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _programCtrl;
  late final TextEditingController _yearCtrl;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _firstNameCtrl = TextEditingController(text: widget.student.firstName);
    _lastNameCtrl = TextEditingController(text: widget.student.lastName);
    _numberCtrl = TextEditingController(text: widget.student.studentNumber);
    _phoneCtrl = TextEditingController(text: widget.student.phone ?? '');
    _programCtrl = TextEditingController(text: widget.student.program ?? '');
    _yearCtrl = TextEditingController(text: widget.student.academicYear);
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _numberCtrl.dispose();
    _phoneCtrl.dispose();
    _programCtrl.dispose();
    _yearCtrl.dispose();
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
          if (_errorMessage != null) ...<Widget>[
            FormErrorBanner(message: _errorMessage!),
            const SizedBox(height: 14),
          ],
          Row(
            children: <Widget>[
              Expanded(
                child: TextFormField(
                  controller: _firstNameCtrl,
                  enabled: !_submitting,
                  validator: (String? v) => AppValidators.requiredText(
                    v,
                    fieldName: 'Le prénom',
                    maxLength: 80,
                  ),
                  decoration: const InputDecoration(labelText: 'Prénom'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _lastNameCtrl,
                  enabled: !_submitting,
                  validator: (String? v) => AppValidators.requiredText(
                    v,
                    fieldName: 'Le nom',
                    maxLength: 80,
                  ),
                  decoration: const InputDecoration(labelText: 'Nom'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _numberCtrl,
            enabled: !_submitting,
            validator: (String? v) => AppValidators.requiredText(
              v,
              fieldName: 'Le numéro étudiant',
              maxLength: 50,
            ),
            decoration: const InputDecoration(
              labelText: 'Numéro étudiant',
              prefixIcon: Icon(Icons.badge_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _programCtrl,
            enabled: !_submitting,
            decoration: const InputDecoration(
              labelText: 'Filière / Classe',
              prefixIcon: Icon(Icons.school_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: TextFormField(
                  controller: _phoneCtrl,
                  enabled: !_submitting,
                  decoration: const InputDecoration(labelText: 'Téléphone'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _yearCtrl,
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.surfaceSubtle.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  widget.student.isActive
                      ? Icons.verified_user_outlined
                      : Icons.block_rounded,
                  size: 18,
                  color: widget.student.isActive
                      ? AppColors.success
                      : AppColors.error,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.student.isActive
                        ? 'Compte actif — pour suspendre ou réactiver l’accès de cet étudiant, utilisez l’onglet Comptes & Accès.'
                        : 'Compte suspendu — réactivez l’accès depuis l’onglet Comptes & Accès.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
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
              setState(() {
                _submitting = true;
                _errorMessage = null;
              });
              try {
                await widget.ref
                    .read(studentRepositoryProvider)
                    .updateStudentProfile(
                      UpdateStudentInput(
                        studentId: widget.student.id,
                        studentNumber: _numberCtrl.text.trim(),
                        firstName: _firstNameCtrl.text.trim(),
                        lastName: _lastNameCtrl.text.trim(),
                        academicYear: _yearCtrl.text.trim(),
                        isActive: widget.student.isActive,
                        phone: _phoneCtrl.text.trim(),
                        program: _programCtrl.text.trim(),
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

/// Modale moderne Admin : création d'un nouveau compte administrateur via `createUserAccount`.
Future<bool> showCreateAdminDialog(
  BuildContext context, {
  required WidgetRef ref,
}) async {
  final bool? created = await showModernFormModal<bool>(
    context,
    title: 'Nouvel administrateur',
    subtitle: 'Accès complet à la gestion scolaire et financière',
    icon: Icons.admin_panel_settings_outlined,
    iconColor: AppColors.primary,
    barrierDismissible: false,
    builder: (BuildContext modalContext) {
      return _CreateAdminModalBody(ref: ref);
    },
  );
  return created ?? false;
}

class _CreateAdminModalBody extends StatefulWidget {
  const _CreateAdminModalBody({required this.ref});

  final WidgetRef ref;

  @override
  State<_CreateAdminModalBody> createState() => _CreateAdminModalBodyState();
}

class _CreateAdminModalBodyState extends State<_CreateAdminModalBody> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _fullNameCtrl = TextEditingController();
  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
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
          if (_errorMessage != null) ...<Widget>[
            FormErrorBanner(message: _errorMessage!),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _fullNameCtrl,
            enabled: !_submitting,
            validator: (String? v) => AppValidators.requiredText(
              v,
              fieldName: 'Le nom complet',
              maxLength: 120,
            ),
            decoration: const InputDecoration(
              labelText: 'Nom complet',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _emailCtrl,
            enabled: !_submitting,
            keyboardType: TextInputType.emailAddress,
            validator: AppValidators.email,
            decoration: const InputDecoration(
              labelText: 'Adresse e-mail professionnelle',
              prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _passwordCtrl,
            enabled: !_submitting,
            obscureText: _obscurePassword,
            validator: AppValidators.newPassword,
            decoration: InputDecoration(
              labelText: 'Mot de passe initial (8 car. min)',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          FormActionFooter(
            onCancel: () => Navigator.of(context).pop(false),
            submitLabel: 'Créer l’administrateur',
            submitIcon: Icons.admin_panel_settings_outlined,
            submitting: _submitting,
            onSubmit: () async {
              if (!(_formKey.currentState?.validate() ?? false)) {
                return;
              }
              setState(() {
                _submitting = true;
                _errorMessage = null;
              });
              try {
                await widget.ref
                    .read(authRepositoryProvider)
                    .createAdminAccount(
                      email: _emailCtrl.text.trim(),
                      password: _passwordCtrl.text,
                      fullName: _fullNameCtrl.text.trim(),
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
