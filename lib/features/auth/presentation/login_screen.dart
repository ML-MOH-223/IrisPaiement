import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/errors/app_failure.dart';
import 'package:scolapay/core/utils/validators.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';

/// Écran de connexion de ScolaPay connecté à Firebase Authentication :
/// - Sur navigateur Web (`isAdminAllowed == true`) : carte scindée diagonale bleu royal
///   à facettes géométriques + panneau blanc épuré pour l'Administration.
/// - Sur mobile Android/iOS (`isAdminAllowed == false`) : expérience mobile dédiée aux étudiants.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocusNode = FocusNode();

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  void _togglePasswordVisibility() {
    setState(() {
      _obscurePassword = !_obscurePassword;
    });
  }

  void _dismissKeyboard() {
    FocusScope.of(context).unfocus();
  }

  Future<void> _submitLogin() async {
    _dismissKeyboard();
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    ref.read(authNoticeProvider.notifier).clear();

    try {
      await ref
          .read(authRepositoryProvider)
          .signInWithEmailAndPassword(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );
    } on AppFailure catch (failure) {
      if (mounted) {
        setState(() {
          _errorMessage = failure.message;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _errorMessage = FirebaseErrorMapper.fromException(error).message;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  Future<void> _openResetPasswordDialog() async {
    _dismissKeyboard();
    final TextEditingController resetEmailController = TextEditingController(
      text: _emailController.text.trim(),
    );
    final GlobalKey<FormState> dialogFormKey = GlobalKey<FormState>();

    final String? emailToReset = await showModernFormModal<String>(
      context,
      title: 'Réinitialiser le mot de passe',
      subtitle: 'Recevez un lien sécurisé par e-mail',
      icon: Icons.lock_reset_rounded,
      iconColor: AppColors.secondary,
      maxWidth: 480,
      builder: (BuildContext modalContext) {
        return Form(
          key: dialogFormKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Saisissez votre adresse e-mail ScolaPay pour recevoir un lien de réinitialisation.',
                style: Theme.of(modalContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: resetEmailController,
                keyboardType: TextInputType.emailAddress,
                validator: AppValidators.email,
                decoration: const InputDecoration(
                  labelText: 'Adresse e-mail',
                  hintText: 'nom.prenom@ecole.fr',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
              ),
              const SizedBox(height: 20),
              FormActionFooter(
                onCancel: () => Navigator.of(modalContext).pop(),
                submitLabel: 'Envoyer le lien',
                submitIcon: Icons.send_rounded,
                onSubmit: () {
                  if (dialogFormKey.currentState?.validate() ?? false) {
                    Navigator.of(modalContext).pop(
                      resetEmailController.text.trim(),
                    );
                  }
                },
              ),
            ],
          ),
        );
      },
    );

    resetEmailController.dispose();
    if (emailToReset == null || !mounted) {
      return;
    }

    try {
      await ref
          .read(authRepositoryProvider)
          .sendPasswordResetEmail(email: emailToReset);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Si un compte existe pour $emailToReset, un e-mail de réinitialisation a été envoyé.',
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

  @override
  Widget build(BuildContext context) {
    final bool isAdminAllowed = ref.watch(isAdminPlatformAllowedProvider);
    final String? authNotice = ref.watch(authNoticeProvider);
    final String? displayedError = _errorMessage ?? authNotice;

    // Sur navigateur Web : authentification Administration inspirée du design diagonal bleu royal.
    if (isAdminAllowed) {
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _dismissKeyboard,
          child: _WebAdminDiagonalLoginView(
            formKey: _formKey,
            emailController: _emailController,
            passwordController: _passwordController,
            passwordFocusNode: _passwordFocusNode,
            obscurePassword: _obscurePassword,
            isSubmitting: _isSubmitting,
            errorMessage: displayedError,
            onTogglePasswordVisibility: _togglePasswordVisibility,
            onSubmit: _submitLogin,
            onForgotPassword: _openResetPasswordDialog,
          ),
        ),
      );
    }

    // Sur mobile Android/iOS : authentification Étudiant inspirée du modèle
    // organique (en-tête coloré illustré + feuille blanche arrondie + champs pilules).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _dismissKeyboard,
        child: _MobileStudentOrganicLoginView(
          formKey: _formKey,
          emailController: _emailController,
          passwordController: _passwordController,
          passwordFocusNode: _passwordFocusNode,
          obscurePassword: _obscurePassword,
          isSubmitting: _isSubmitting,
          errorMessage: displayedError,
          onTogglePasswordVisibility: _togglePasswordVisibility,
          onSubmit: _submitLogin,
          onForgotPassword: _openResetPasswordDialog,
        ),
      ),
    );
  }
}

/// Vue d'authentification Web Administration à découpe diagonale bleu royal et facettes géométriques.
class _WebAdminDiagonalLoginView extends StatelessWidget {
  const _WebAdminDiagonalLoginView({
    required this.formKey,
    required this.emailController,
    required this.passwordController,
    required this.passwordFocusNode,
    required this.obscurePassword,
    required this.isSubmitting,
    required this.errorMessage,
    required this.onTogglePasswordVisibility,
    required this.onSubmit,
    required this.onForgotPassword,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final FocusNode passwordFocusNode;
  final bool obscurePassword;
  final bool isSubmitting;
  final String? errorMessage;
  final VoidCallback onTogglePasswordVisibility;
  final VoidCallback onSubmit;
  final VoidCallback onForgotPassword;

  static const Color _backdropDark = Color(0xFF001434);
  static const Color _backdropDeep = Color(0xFF000B1E);
  static const Color _royalTitle = Color(0xFF001434);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backdropDeep,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              _backdropDark,
              _backdropDeep,
              Color(0xFF001A44),
            ],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool isSplit = constraints.maxWidth >= 760;

              return SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: isSplit ? 32 : 16,
                  vertical: isSplit ? 28 : 18,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - (isSplit ? 56 : 36))
                        .clamp(0.0, double.infinity),
                  ),
                  child: Center(
                    child: FadeSlideIn(
                      duration: const Duration(milliseconds: 380),
                      offsetY: 16,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: isSplit ? 1040 : 480,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: <BoxShadow>[
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.42),
                                blurRadius: 54,
                                spreadRadius: -8,
                                offset: const Offset(0, 26),
                              ),
                              BoxShadow(
                                color: AppColors.irisYellow.withValues(
                                  alpha: 0.14,
                                ),
                                blurRadius: 28,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: isSplit
                              ? _buildSplitCard(context)
                              : _buildStackedWebCard(context),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildSplitCard(BuildContext context) {
    final bool isWideDesktop = MediaQuery.sizeOf(context).width >= 980;
    final double minHeight = isWideDesktop ? 570 : 500;

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: IntrinsicHeight(
        child: Stack(
          children: <Widget>[
            // Fond blanc intégral + panneau droit du formulaire (strictement à droite de la diagonale)
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Expanded(flex: 55, child: SizedBox.shrink()),
                Expanded(
                  flex: 45,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isWideDesktop ? 28 : 20,
                        isWideDesktop ? 40 : 28,
                        isWideDesktop ? 44 : 24,
                        isWideDesktop ? 40 : 28,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 380),
                        child: _buildFormPanel(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            // Couche diagonale bleu royal + facettes low-poly à gauche
            const Positioned.fill(
              child: IgnorePointer(
                child: ClipPath(
                  clipper: _DiagonalSplitClipper(),
                  child: _RoyalFacetBackground(),
                ),
              ),
            ),

            // Contenu éditorial calé dans le trapèze bleu gauche
            Positioned.fill(
              child: IgnorePointer(
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: 42,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          isWideDesktop ? 48 : 28,
                          isWideDesktop ? 42 : 28,
                          isWideDesktop ? 20 : 12,
                          isWideDesktop ? 36 : 26,
                        ),
                        child: _buildHeroCopy(
                          context,
                          compact: !isWideDesktop,
                        ),
                      ),
                    ),
                    const Expanded(flex: 58, child: SizedBox.shrink()),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStackedWebCard(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ClipPath(
          clipper: const _TopDiagonalBannerClipper(),
          child: SizedBox(
            height: 220,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                const _RoyalFacetBackground(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(26, 24, 26, 36),
                  child: _buildHeroCopy(context, compact: true),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(26, 8, 26, 28),
          child: _buildFormPanel(context),
        ),
      ],
    );
  }

  Widget _buildHeroCopy(BuildContext context, {required bool compact}) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        // Logo officiel École IRIS + ScolaPay en haut à gauche
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              IrisLogo.horizontal(height: compact ? 25 : 32),
              Container(
                width: 1,
                height: compact ? 18 : 24,
                margin: EdgeInsets.symmetric(horizontal: compact ? 8 : 11),
                color: Colors.white.withValues(alpha: 0.25),
              ),
              Text(
                'ScolaPay',
                style: textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 15.5 : 17,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: AppColors.irisYellow.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: AppColors.irisYellow.withValues(alpha: 0.5),
                  ),
                ),
                child: Text(
                  'ADMIN',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.irisYellow,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Bloc éditorial principal « Bon retour. »
        Padding(
          padding: EdgeInsets.symmetric(vertical: compact ? 10 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Bon retour.',
                style: textTheme.displaySmall?.copyWith(
                  color: Colors.white,
                  fontSize: compact ? 30 : 42,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1.1,
                  height: 1.08,
                ),
              ),
              SizedBox(height: compact ? 10 : 16),
              Text(
                'Pilotez en toute confiance les frais de scolarité, les encaissements, les échéanciers et les reçus officiels de votre établissement.',
                style: textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: compact ? 13 : 14.5,
                  height: 1.55,
                ),
              ),
            ],
          ),
        ),

        // Pied discret d'assurance institutionnelle (confiné dans la pointe inférieure bleue)
        if (!compact)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _HeroTrustPill(
                  icon: Icons.verified_user_outlined,
                  label: 'Transactions sécurisées',
                  textTheme: textTheme,
                ),
                const SizedBox(height: 8),
                _HeroTrustPill(
                  icon: Icons.euro_rounded,
                  label: 'Devise officielle EUR (€)',
                  textTheme: textTheme,
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFormPanel(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;

    return Form(
      key: formKey,
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Connexion',
              style: textTheme.headlineMedium?.copyWith(
                color: _royalTitle,
                fontSize: 27,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'Accédez à votre espace Administration ou Étudiant.',
              style: textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 18),

            // Bandeau d'accès institutionnel (rythme visuel inspiré du modèle)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: AppColors.borderCard),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: _royalTitle.withValues(alpha: 0.08),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: AppColors.successContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(
                      Icons.shield_outlined,
                      size: 14,
                      color: AppColors.success,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      'Portail sécurisé ScolaPay • Firebase Auth',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                const Expanded(child: Divider(height: 1)),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'Identifiants',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textMuted,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Expanded(child: Divider(height: 1)),
              ],
            ),

            if (errorMessage != null) ...<Widget>[
              const SizedBox(height: 14),
              FormErrorBanner(message: errorMessage!),
            ],

            const SizedBox(height: 16),
            Text(
              'Adresse e-mail',
              style: textTheme.bodySmall?.copyWith(
                color: _royalTitle,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: emailController,
              enabled: !isSubmitting,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const <String>[AutofillHints.email],
              validator: AppValidators.email,
              onFieldSubmitted: (_) => passwordFocusNode.requestFocus(),
              decoration: const InputDecoration(
                hintText: 'admin@scolapay.fr',
                prefixIcon: Icon(Icons.mail_outline_rounded, size: 19),
              ),
            ),

            const SizedBox(height: 14),
            Text(
              'Mot de passe',
              style: textTheme.bodySmall?.copyWith(
                color: _royalTitle,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: passwordController,
              focusNode: passwordFocusNode,
              enabled: !isSubmitting,
              obscureText: obscurePassword,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const <String>[AutofillHints.password],
              validator: AppValidators.loginPassword,
              onFieldSubmitted: (_) => onSubmit(),
              decoration: InputDecoration(
                hintText: '••••••••',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                suffixIcon: IconButton(
                  onPressed: onTogglePasswordVisibility,
                  tooltip: obscurePassword
                      ? 'Afficher le mot de passe'
                      : 'Masquer le mot de passe',
                  icon: Icon(
                    obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 19,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Bouton pilule tactile brillant avec pastille circulaire blanche flottante
            ScolaPayPillButton(
              label: 'Se connecter',
              icon: Icons.arrow_forward_rounded,
              variant: ScolaPayPillVariant.primary,
              loading: isSubmitting,
              expand: true,
              height: 52,
              onPressed: isSubmitting ? null : onSubmit,
            ),

            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: <Widget>[
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    minimumSize: const Size(0, 32),
                    foregroundColor: AppColors.textSecondary,
                  ),
                  onPressed: isSubmitting ? null : onForgotPassword,
                  child: const Text(
                    'Mot de passe oublié ?',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
                Text(
                  'Comptes gérés par l’école',
                  style: textTheme.bodySmall?.copyWith(
                    color: AppColors.textMuted,
                    fontSize: 11.5,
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

/// Découpe diagonale nette de la moitié gauche (55 % en haut → 32 % en bas).
class _DiagonalSplitClipper extends CustomClipper<Path> {
  const _DiagonalSplitClipper();

  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * 0.55, 0)
      ..lineTo(size.width * 0.32, size.height)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Découpe diagonale douce pour la bannière supérieure sur fenêtre Web étroite.
class _TopDiagonalBannerClipper extends CustomClipper<Path> {
  const _TopDiagonalBannerClipper();

  @override
  Path getClip(Size size) {
    return Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.78)
      ..lineTo(0, size.height)
      ..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Fond dégradé bleu nuit IRIS (#001434) enrichi de facettes géométriques & reflets dorés (#FDC500).
class _RoyalFacetBackground extends StatelessWidget {
  const _RoyalFacetBackground();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0xFF0B2758),
            Color(0xFF001434),
            Color(0xFF000B1E),
          ],
        ),
      ),
      child: CustomPaint(
        painter: _LowPolyFacetsPainter(),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _LowPolyFacetsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    void drawPoly(List<Offset> points, Color color) {
      final Path path = Path()..moveTo(points.first.dx, points.first.dy);
      for (int i = 1; i < points.length; i++) {
        path.lineTo(points[i].dx, points[i].dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..color = color);
    }

    // Facettes bleu nuit profondes dans l'angle inférieur gauche
    drawPoly(
      <Offset>[
        Offset(0, h * 0.28),
        Offset(w * 0.14, h * 0.62),
        Offset(0, h * 0.74),
      ],
      const Color(0xFF002057).withValues(alpha: 0.55),
    );
    drawPoly(
      <Offset>[
        Offset(0, h * 0.48),
        Offset(w * 0.24, h * 0.74),
        Offset(w * 0.08, h),
        Offset(0, h),
      ],
      const Color(0xFF000D24).withValues(alpha: 0.65),
    );
    drawPoly(
      <Offset>[
        Offset(w * 0.14, h * 0.62),
        Offset(w * 0.34, h * 0.84),
        Offset(w * 0.19, h),
        Offset(w * 0.05, h),
      ],
      const Color(0xFF0E2F66).withValues(alpha: 0.48),
    );
    drawPoly(
      <Offset>[
        Offset(0, h * 0.74),
        Offset(w * 0.16, h * 0.82),
        Offset(w * 0.11, h),
        Offset(0, h),
      ],
      const Color(0xFF000716).withValues(alpha: 0.7),
    );
    drawPoly(
      <Offset>[
        Offset(w * 0.22, h * 0.78),
        Offset(w * 0.36, h * 0.92),
        Offset(w * 0.28, h),
        Offset(w * 0.15, h),
      ],
      AppColors.irisYellow.withValues(alpha: 0.14),
    );

    // Reflets géométriques dorés IRIS en partie haute et le long de la diagonale
    drawPoly(
      <Offset>[
        Offset(0, 0),
        Offset(w * 0.34, 0),
        Offset(w * 0.16, h * 0.28),
      ],
      Colors.white.withValues(alpha: 0.06),
    );
    drawPoly(
      <Offset>[
        Offset(w * 0.34, 0),
        Offset(w * 0.62, 0),
        Offset(w * 0.45, h * 0.36),
      ],
      AppColors.irisYellow.withValues(alpha: 0.12),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HeroTrustPill extends StatelessWidget {
  const _HeroTrustPill({
    required this.icon,
    required this.label,
    required this.textTheme,
  });

  final IconData icon;
  final String label;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: AppColors.irisYellow),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.92),
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Vue d'authentification mobile Étudiant inspirée du modèle organique :
/// - En-tête illustré bleu marine / bleu ciel / vert émeraude à formes courbes organiques
/// - Feuille blanche arrondie (`34 px`) qui chevauche l'en-tête
/// - Champs pilules doux (`#F1F4F8`), champ mot de passe scindé avec bouton œil séparé
/// - Bouton principal plein-arrondi bleu nuit profond + lien de réinitialisation souligné.
class _MobileStudentOrganicLoginView extends StatelessWidget {
  const _MobileStudentOrganicLoginView({
    required this.formKey,
    required this.emailController,
    required this.passwordController,
    required this.passwordFocusNode,
    required this.obscurePassword,
    required this.isSubmitting,
    required this.errorMessage,
    required this.onTogglePasswordVisibility,
    required this.onSubmit,
    required this.onForgotPassword,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final FocusNode passwordFocusNode;
  final bool obscurePassword;
  final bool isSubmitting;
  final String? errorMessage;
  final VoidCallback onTogglePasswordVisibility;
  final VoidCallback onSubmit;
  final VoidCallback onForgotPassword;

  InputDecoration _cleanInputDecoration({
    required String hintText,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: const Color(0xFFF2F3F7),
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
      hintStyle: const TextStyle(
        color: Color(0xFF94A0B2),
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: AppColors.error, width: 1.3),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: const BorderSide(color: AppColors.error, width: 1.6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TextTheme textTheme = theme.textTheme;

    return Scaffold(
      backgroundColor: AppColors.primary,
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool framedCard = constraints.maxWidth >= 520;
          final bool isNarrow = constraints.maxWidth < 360;
          final double hPad = isNarrow ? 18 : 26;

          final Widget sheetBody = Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: framedCard
                  ? BorderRadius.circular(34)
                  : const BorderRadius.vertical(top: Radius.circular(34)),
            ),
            padding: EdgeInsets.fromLTRB(hPad, 30, hPad, 24),
            child: Form(
              key: formKey,
              child: AutofillGroup(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (errorMessage != null) ...<Widget>[
                      FormErrorBanner(message: errorMessage!),
                      const SizedBox(height: 18),
                    ],

                    // Champ Adresse e-mail pilule douce (style template)
                    TextFormField(
                      controller: emailController,
                      enabled: !isSubmitting,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const <String>[AutofillHints.email],
                      validator: AppValidators.email,
                      onFieldSubmitted: (_) =>
                          passwordFocusNode.requestFocus(),
                      decoration: _cleanInputDecoration(
                        hintText: 'Adresse e-mail',
                      ),
                    ),

                    const SizedBox(height: 14),

                    // Champ Mot de passe pilule douce + œil discret intégré
                    TextFormField(
                      controller: passwordController,
                      focusNode: passwordFocusNode,
                      enabled: !isSubmitting,
                      obscureText: obscurePassword,
                      textInputAction: TextInputAction.done,
                      autocorrect: false,
                      enableSuggestions: false,
                      autofillHints: const <String>[AutofillHints.password],
                      validator: AppValidators.loginPassword,
                      onFieldSubmitted: (_) => onSubmit(),
                      decoration: _cleanInputDecoration(
                        hintText: 'Mot de passe',
                        suffixIcon: Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: IconButton(
                            tooltip: obscurePassword
                                ? 'Afficher le mot de passe'
                                : 'Masquer le mot de passe',
                            onPressed: isSubmitting
                                ? null
                                : onTogglePasswordVisibility,
                            icon: Icon(
                              obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 19,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 10),

                    // Lien discret « Mot de passe oublié ? » aligné à droite
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: isSubmitting ? null : onForgotPassword,
                        child: Text(
                          'Mot de passe oublié ?',
                          style: textTheme.labelMedium?.copyWith(
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Bouton principal pilule Bleu Nuit profond
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(999),
                          ),
                          elevation: 0,
                        ),
                        onPressed: isSubmitting ? null : onSubmit,
                        child: isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Se connecter',
                                style: textTheme.titleSmall?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                      ),
                    ),

                    if (!framedCard) ...<Widget>[
                      const Spacer(),
                      const SizedBox(height: 24),
                      Center(
                        child: Text(
                          'ScolaPay • École IRIS',
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.textMuted.withValues(alpha: 0.7),
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );

          final double phoneHeaderHeight =
              (constraints.maxHeight * 0.34).clamp(196.0, 280.0);

          final Widget headerHero = SizedBox(
            height: framedCard ? 244 : phoneHeaderHeight,
            child: DecoratedBox(
              decoration: const BoxDecoration(gradient: AppGradients.heroNavy),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    16,
                    hPad,
                    framedCard ? 62 : 28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Container(
                            width: 16,
                            height: 3,
                            decoration: BoxDecoration(
                              color: AppColors.irisYellow,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'ÉCOLE IRIS',
                            style: textTheme.labelSmall?.copyWith(
                              color: AppColors.irisYellow,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                              fontSize: 11,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 16,
                            height: 3,
                            decoration: BoxDecoration(
                              color: AppColors.irisYellow,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Connexion',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Accédez à votre espace étudiant ScolaPay\npour suivre vos frais et reçus.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontWeight: FontWeight.w500,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );

          // Sur tablette/grand écran non-Web : carte mobile flottante encadrée façon maquette
          if (framedCard) {
            return Stack(
              fit: StackFit.expand,
              children: <Widget>[
                const _OuterSoftBackdropBlobs(),
                SafeArea(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 28,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - 56).clamp(
                          0.0,
                          double.infinity,
                        ),
                      ),
                      child: Center(
                        child: FadeSlideIn(
                          duration: const Duration(milliseconds: 360),
                          offsetY: 14,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(34),
                                boxShadow: AppShadows.modalDialog,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                children: <Widget>[
                                  headerHero,
                                  Padding(
                                    padding: const EdgeInsets.only(top: 204),
                                    child: sheetBody,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }

          // Sur téléphone (Android / iOS) : proportions équilibrées sans vide blanc en bas
          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: AppGradients.heroNavy,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      headerHero,
                      Expanded(
                        child: FadeSlideIn(
                          duration: const Duration(milliseconds: 280),
                          offsetY: 10,
                          child: sheetBody,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Formes ambiantes douces autour de la carte mobile sur grand écran non-Web.
class _OuterSoftBackdropBlobs extends StatelessWidget {
  const _OuterSoftBackdropBlobs();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned(
          top: -80,
          right: -60,
          child: Container(
            width: 300,
            height: 300,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.35),
              shape: BoxShape.circle,
            ),
          ),
        ),
        Positioned(
          bottom: -100,
          left: -70,
          child: Container(
            width: 340,
            height: 340,
            decoration: BoxDecoration(
              color: AppColors.secondaryLight.withValues(alpha: 0.16),
              shape: BoxShape.circle,
            ),
          ),
        ),
      ],
    );
  }
}
