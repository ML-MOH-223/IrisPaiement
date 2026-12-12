import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OnboardingSlideData {
  const _OnboardingSlideData({
    required this.icon,
    required this.accentColor,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color accentColor;
  final String eyebrow;
  final String title;
  final String subtitle;
}

/// Écran de lancement mobile ScolaPay (Étudiant) :
/// 1. Animation de démarrage avec l'icône officielle de l'application (`IrisLogo.badge`)
///    pendant ~1,6 s.
/// 2. Transition fluide vers 3 écrans d'onboarding modernes avant la connexion.
class MobileOnboardingScreen extends ConsumerStatefulWidget {
  const MobileOnboardingScreen({super.key});

  @override
  ConsumerState<MobileOnboardingScreen> createState() =>
      _MobileOnboardingScreenState();
}

class _MobileOnboardingScreenState
    extends ConsumerState<MobileOnboardingScreen> {
  static const List<_OnboardingSlideData> _slides = <_OnboardingSlideData>[
    _OnboardingSlideData(
      icon: Icons.account_balance_wallet_rounded,
      accentColor: AppColors.secondary,
      eyebrow: 'SUIVI EN TEMPS RÉEL',
      title: 'Votre scolarité en un coup d’œil',
      subtitle:
          'Consultez à tout moment le montant total de vos frais École IRIS, ce qui est déjà payé et votre solde restant.',
    ),
    _OnboardingSlideData(
      icon: Icons.calendar_month_rounded,
      accentColor: AppColors.irisYellow,
      eyebrow: 'ÉCHÉANCIER & RAPPELS',
      title: 'Ne manquez plus aucune échéance',
      subtitle:
          'Visualisez vos mensualités, leurs dates limites et recevez des alertes automatiques jusqu’au règlement.',
    ),
    _OnboardingSlideData(
      icon: Icons.verified_rounded,
      accentColor: AppColors.success,
      eyebrow: 'JUSTIFICATIFS OFFICIELS',
      title: 'Vos reçus PDF toujours disponibles',
      subtitle:
          'Téléchargez, imprimez ou partagez vos reçus officiels de paiement dès leur validation par l’administration.',
    ),
  ];

  static const String _onboardingSeenKey = 'scolapay_mobile_onboarding_seen';

  final PageController _pageController = PageController();
  Timer? _splashTimer;
  bool _showSplash = true;
  bool _logoVisible = false;
  bool _alreadySeenOnboarding = false;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    // Lance l'animation d'apparition de l'icône dès la première frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _logoVisible = true);
      }
    });
    unawaited(_loadOnboardingPreference());
    _splashTimer = Timer(const Duration(milliseconds: 1000), () {
      if (!mounted) {
        return;
      }
      if (_alreadySeenOnboarding) {
        // 2e ouverture et suivantes : Splash Screen puis Connexion directement.
        ref.read(mobileOnboardingCompletedProvider.notifier).complete();
      } else {
        // 1re ouverture uniquement : affiche les 3 écrans d'onboarding.
        setState(() => _showSplash = false);
      }
    });
  }

  Future<void> _loadOnboardingPreference() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      _alreadySeenOnboarding = prefs.getBool(_onboardingSeenKey) ?? false;
    } catch (_) {
      _alreadySeenOnboarding = false;
    }
  }

  @override
  void dispose() {
    _splashTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _completeOnboarding() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_onboardingSeenKey, true);
    } catch (_) {
      // Ne bloque jamais l'accès à la connexion si le stockage local est indisponible.
    }
    if (mounted) {
      ref.read(mobileOnboardingCompletedProvider.notifier).complete();
    }
  }

  void _nextSlide() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      _completeOnboarding();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _showSplash
            ? _buildSplashView(context)
            : _buildOnboardingView(context),
      ),
    );
  }

  /// Phase 1 : Splash animé avec l'icône officielle de l'application ScolaPay.
  Widget _buildSplashView(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Container(
      key: const ValueKey<String>('mobile_splash'),
      width: double.infinity,
      height: double.infinity,
      decoration: const BoxDecoration(gradient: AppGradients.heroNavy),
      child: Stack(
        children: <Widget>[
          // Halos lumineux subtils aux couleurs École IRIS
          Positioned(
            top: -80,
            right: -60,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    AppColors.irisYellow.withValues(alpha: 0.16),
                    AppColors.irisYellow.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -90,
            left: -70,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    AppColors.secondaryLight.withValues(alpha: 0.22),
                    AppColors.secondaryLight.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: AnimatedOpacity(
                opacity: _logoVisible ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                child: AnimatedScale(
                  scale: _logoVisible ? 1.0 : 0.78,
                  duration: const Duration(milliseconds: 650),
                  curve: Curves.easeOutBack,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      // Halo lumineux autour de l'icône de l'application
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.06),
                          border: Border.all(
                            color: AppColors.irisYellow.withValues(alpha: 0.35),
                            width: 1.5,
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: AppColors.irisYellow.withValues(
                                alpha: 0.16,
                              ),
                              blurRadius: 36,
                              spreadRadius: 2,
                            ),
                          ],
                        ),
                        child: const ScolaPayBrandMark(
                          size: 86,
                          badgeBorderColor: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'ScolaPay',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'École IRIS • Espace Étudiant',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withValues(alpha: 0.74),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 36),
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            AppColors.irisYellow,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Phase 2 : Onboarding mobile en 3 cartes fluides avant la connexion.
  Widget _buildOnboardingView(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isLast = _currentPage == _slides.length - 1;

    return Container(
      key: const ValueKey<String>('mobile_onboarding'),
      color: AppColors.background,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // En-tête : logo compact + bouton Passer
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: <Widget>[
                  const IrisLogo.badge(size: 34),
                  const SizedBox(width: 10),
                  Text(
                    'ScolaPay',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _completeOnboarding,
                    child: Text(
                      'Passer',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.textMuted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Carrousel des 3 slides
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (int idx) => setState(() => _currentPage = idx),
                itemBuilder: (BuildContext context, int index) {
                  final _OnboardingSlideData slide = _slides[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        // Illustration géométrique moderne dans les couleurs IRIS
                        Container(
                          width: 168,
                          height: 168,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: slide.accentColor.withValues(alpha: 0.08),
                          ),
                          alignment: Alignment.center,
                          child: Container(
                            width: 122,
                            height: 122,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: slide.accentColor.withValues(alpha: 0.14),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: 82,
                              height: 82,
                              decoration: BoxDecoration(
                                gradient: AppGradients.heroNavy,
                                borderRadius: BorderRadius.circular(24),
                                boxShadow: AppShadows.cardElevated,
                              ),
                              child: Icon(
                                slide.icon,
                                size: 38,
                                color: slide.accentColor == AppColors.secondary
                                    ? AppColors.irisYellow
                                    : slide.accentColor,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 32),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer,
                            borderRadius: BorderRadius.circular(AppRadii.pill),
                          ),
                          child: Text(
                            slide.eyebrow,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          slide.title,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          slide.subtitle,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Indicateurs de page + bouton Suivant / Commencer
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      for (int i = 0; i < _slides.length; i++) ...<Widget>[
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          width: i == _currentPage ? 28 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _currentPage
                                ? AppColors.primary
                                : AppColors.border,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        if (i < _slides.length - 1) const SizedBox(width: 6),
                      ],
                    ],
                  ),
                  const SizedBox(height: 24),
                  ScolaPayPillButton(
                    label: isLast ? 'Se connecter' : 'Suivant',
                    icon: Icons.arrow_forward_rounded,
                    variant: isLast
                        ? ScolaPayPillVariant.irisGold
                        : ScolaPayPillVariant.primary,
                    height: 52,
                    onPressed: _nextSlide,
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
