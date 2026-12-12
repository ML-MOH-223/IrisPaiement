import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scolapay/app/theme/app_colors.dart';
import 'package:scolapay/core/widgets/scolapay_widgets.dart';
import 'package:scolapay/features/auth/presentation/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _WelcomeSlide {
  const _WelcomeSlide({
    required this.title,
    required this.subtitle,
  });

  final String title;
  final String subtitle;
}

/// Écran de lancement & d'accueil mobile ScolaPay (Étudiant) inspiré du template
/// Blanc / Jaune Solaire École IRIS (`#FDC500`) / Bleu Nuit (`#001434`) :
/// - 1re ouverture : Splash Screen (1 s) → Onboarding « Bienvenue » → Connexion.
/// - 2e ouverture et suivantes : Splash Screen (1 s) → Connexion directement.
class MobileOnboardingScreen extends ConsumerStatefulWidget {
  const MobileOnboardingScreen({super.key});

  @override
  ConsumerState<MobileOnboardingScreen> createState() =>
      _MobileOnboardingScreenState();
}

class _MobileOnboardingScreenState
    extends ConsumerState<MobileOnboardingScreen> {
  static const String _onboardingSeenKey = 'scolapay_mobile_onboarding_seen';

  static const List<_WelcomeSlide> _slides = <_WelcomeSlide>[
    _WelcomeSlide(
      title: 'Bienvenue',
      subtitle:
          'Suivez en temps réel vos frais de scolarité École IRIS, vos paiements validés et votre solde restant.',
    ),
    _WelcomeSlide(
      title: 'Échéancier clair',
      subtitle:
          'Consultez chaque mensualité, vos dates limites et recevez des rappels automatiques avant chaque échéance.',
    ),
    _WelcomeSlide(
      title: 'Reçus PDF officiels',
      subtitle:
          'Téléchargez et imprimez vos justificatifs de paiement officiels à tout moment depuis votre téléphone.',
    ),
  ];

  final PageController _pageController = PageController();
  Timer? _splashTimer;
  bool _showSplash = true;
  bool _logoVisible = false;
  bool _alreadySeenOnboarding = false;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() => _logoVisible = true);
      }
    });
    unawaited(_loadOnboardingPreference());
    _splashTimer = Timer(const Duration(milliseconds: 2200), () {
      if (!mounted) {
        return;
      }
      if (_alreadySeenOnboarding) {
        // 2e ouverture et suivantes : Splash Screen puis Connexion directement.
        ref.read(mobileOnboardingCompletedProvider.notifier).complete();
      } else {
        // 1re ouverture uniquement : affiche l'accueil Onboarding.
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
      // Ignore si le stockage local est indisponible.
    }
    if (mounted) {
      ref.read(mobileOnboardingCompletedProvider.notifier).complete();
    }
  }

  void _nextSlide() {
    if (_currentPage < _slides.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      unawaited(_completeOnboarding());
    }
  }

  Widget _buildCenteredBrand(BuildContext context, {double logoSize = 72}) {
    final ThemeData theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ScolaPayBrandMark(
          size: logoSize,
          badgeBorderColor: Colors.white,
        ),
        const SizedBox(height: 18),
        RichText(
          text: TextSpan(
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              fontSize: 30,
            ),
            children: const <InlineSpan>[
              TextSpan(
                text: 'Scola',
                style: TextStyle(color: AppColors.primary),
              ),
              TextSpan(
                text: 'Pay',
                style: TextStyle(color: AppColors.secondary),
              ),
              TextSpan(
                text: '.',
                style: TextStyle(color: AppColors.irisYellow),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'É C O L E   I R I S',
          style: theme.textTheme.labelSmall?.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
            letterSpacing: 3.2,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _showSplash
            ? _buildSplashView(context)
            : _buildWelcomeOnboardingView(context),
      ),
    );
  }

  /// Écran 1 : Splash Screen blanc épuré + 2 arcs Bleu Nuit IRIS proportionnels.
  Widget _buildSplashView(BuildContext context) {
    final Size screen = MediaQuery.sizeOf(context);
    final double topArc = (screen.width * 0.36).clamp(110.0, 160.0);
    final double bottomArc = (screen.width * 0.62).clamp(185.0, 270.0);
    final double logoSize = screen.height < 640 ? 64 : 78;

    return Container(
      key: const ValueKey<String>('iris_white_splash'),
      width: double.infinity,
      height: double.infinity,
      color: Colors.white,
      child: Stack(
        children: <Widget>[
          // Arc Bleu Nuit IRIS + liseré Jaune Solaire en haut à droite
          Positioned(
            top: -(topArc * 0.36),
            right: -(topArc * 0.36),
            child: Container(
              width: topArc,
              height: topArc,
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.irisYellow,
                  width: 3,
                ),
              ),
            ),
          ),
          // Grand arc Bleu Nuit IRIS + liseré Jaune Solaire en bas à gauche
          Positioned(
            bottom: -(bottomArc * 0.36),
            left: -(bottomArc * 0.36),
            child: Container(
              width: bottomArc,
              height: bottomArc,
              decoration: BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.irisYellow,
                  width: 4,
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: AnimatedOpacity(
                opacity: _logoVisible ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeOutCubic,
                child: AnimatedScale(
                  scale: _logoVisible ? 1.0 : 0.86,
                  duration: const Duration(milliseconds: 520),
                  curve: Curves.easeOutBack,
                  child: _buildCenteredBrand(context, logoSize: logoSize),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Écran 2 : Haut blanc avec logo centré + panneau inférieur arrondi Bleu Nuit IRIS.
  Widget _buildWelcomeOnboardingView(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Size screen = MediaQuery.sizeOf(context);
    final bool isShort = screen.height < 660;
    final bool isNarrow = screen.width < 360;
    final bool isLast = _currentPage == _slides.length - 1;

    return Container(
      key: const ValueKey<String>('iris_yellow_welcome'),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Moitié supérieure blanche épurée avec logo centré
          Expanded(
            flex: isShort ? 44 : 50,
            child: SafeArea(
              bottom: false,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: _buildCenteredBrand(
                      context,
                      logoSize: isShort ? 58 : 72,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Moitié inférieure : panneau Bleu Nuit École IRIS aux coins supérieurs arrondis
          Expanded(
            flex: isShort ? 56 : 50,
            child: Container(
              decoration: const BoxDecoration(
                gradient: AppGradients.heroNavy,
                borderRadius: BorderRadius.vertical(top: Radius.circular(36)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    isNarrow ? 18 : 26,
                    isShort ? 20 : 28,
                    isNarrow ? 18 : 26,
                    isShort ? 16 : 24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          itemCount: _slides.length,
                          onPageChanged: (int idx) =>
                              setState(() => _currentPage = idx),
                          itemBuilder: (BuildContext context, int index) {
                            final _WelcomeSlide slide = _slides[index];
                            return Center(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Text(
                                      slide.title,
                                      style: theme.textTheme.headlineMedium
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontSize: isNarrow ? 22 : 26,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.4,
                                          ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      slide.subtitle,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: Colors.white.withValues(
                                              alpha: 0.82,
                                            ),
                                            fontSize: isNarrow ? 13 : 14,
                                            height: 1.45,
                                            fontWeight: FontWeight.w400,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      // Indicateurs de slide (Jaune Solaire IRIS actif)
                      Row(
                        children: <Widget>[
                          for (int i = 0; i < _slides.length; i++) ...<Widget>[
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              width: i == _currentPage ? 24 : 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: i == _currentPage
                                    ? AppColors.irisYellow
                                    : Colors.white.withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            if (i < _slides.length - 1)
                              const SizedBox(width: 6),
                          ],
                        ],
                      ),

                      const SizedBox(height: 22),

                      // Deux boutons pilules côte à côte (Jaune Solaire IRIS + Blanc)
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: SizedBox(
                              height: 50,
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.irisYellow,
                                  foregroundColor: AppColors.primary,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  elevation: 0,
                                ),
                                onPressed: _nextSlide,
                                child: Text(
                                  isLast ? 'Se connecter' : 'Suivant',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (!isLast) ...<Widget>[
                            const SizedBox(width: 12),
                            Expanded(
                              child: SizedBox(
                                height: 50,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: AppColors.primary,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    elevation: 0,
                                  ),
                                  onPressed: _completeOnboarding,
                                  child: Text(
                                    'Passer',
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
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
}
