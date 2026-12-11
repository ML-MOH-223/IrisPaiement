import 'package:material_ui/material_ui.dart';

/// Palette centrale officielle de ScolaPay alignée sur la charte graphique
/// de l'École IRIS (`https://ecoleiris.fr/`) :
/// - Bleu nuit institutionnel (`--primary: #001434`)
/// - Jaune solaire signature (`--secondary: #FDC500`, `--accent: #FFE875`, `--secondary_lighter: #FFF5DE`)
/// - Vert validation financière (`--color-lightninggreen: #26A769`)
/// - Rouge erreur (`--color-error: #C81E1E`, `#FFF1F1`)
abstract final class AppColors {
  // Bleu nuit IRIS (confiance, autorité, en-têtes, barre latérale, cartes héro)
  static const Color primary = Color(0xFF001434);
  static const Color primaryDark = Color(0xFF000B1E);
  static const Color primaryLight = Color(0xFF0F2D5E);
  static const Color primaryContainer = Color(0xFFE6ECF6);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryContainer = Color(0xFF001434);

  // Bleu cobalt interactif issu du thème ecoleiris.fr (contraste AAA sur surfaces blanches)
  static const Color secondary = Color(0xFF002E9A);
  static const Color secondaryLight = Color(0xFF003ECC);
  static const Color secondaryContainer = Color(0xFFEEF3FF);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color onSecondaryContainer = Color(0xFF001F66);

  // Jaune solaire signature École IRIS (--secondary / --accent / --secondary_lighter)
  static const Color irisYellow = Color(0xFFFDC500);
  static const Color irisYellowLight = Color(0xFFFFE875);
  static const Color irisYellowSoft = Color(0xFFFFF5DE);
  static const Color irisYellowDark = Color(0xFF977405);
  static const Color onIrisYellow = Color(0xFF001434);

  // Surfaces claires stratifiées (palette neutre ecoleiris.fr : --color-gray-050 / blanc pur)
  static const Color background = Color(0xFFF3F4F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF7F8FC);
  static const Color surfaceInput = Color(0xFFFFFFFF);

  // Typographie charbon et bordures nettes (ecoleiris.fr : --color-gray / --color-gray-800)
  static const Color textPrimary = Color(0xFF001434);
  static const Color textSecondary = Color(0xFF55565B);
  static const Color textMuted = Color(0xFF75767B);
  static const Color border = Color(0xFFC9CDD8);
  static const Color borderCard = Color(0xFFD9DCE6);
  static const Color borderSubtle = Color(0xFFE5E7F0);

  // États financiers et métier (vert --color-lightninggreen pour les paiements validés)
  static const Color success = Color(0xFF26A769);
  static const Color successBright = Color(0xFF34D399);
  static const Color successContainer = Color(0xFFE7F7EF);
  static const Color onSuccess = Color(0xFFFFFFFF);
  static const Color onSuccessContainer = Color(0xFF0F5C38);

  static const Color warning = Color(0xFFD99400);
  static const Color warningContainer = Color(0xFFFFF5DE);
  static const Color onWarningContainer = Color(0xFF734C00);

  static const Color error = Color(0xFFC81E1E);
  static const Color errorContainer = Color(0xFFFFF1F1);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color onErrorContainer = Color(0xFF841515);
}

/// Rayons d'arrondi cohérents inspirés de ecoleiris.fr (--radius-r10 à --radius-r40).
abstract final class AppRadii {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 20;
  static const double xl = 30;
  static const double pill = 999;
}

/// Dégradés institutionnels École IRIS (Bleu Nuit #001434 & accents Or/Émeraude).
abstract final class AppGradients {
  static const LinearGradient heroNavy = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFF000B1E),
      Color(0xFF001434),
      Color(0xFF0D2B5C),
    ],
  );

  static const LinearGradient brandMark = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFF0B2552),
      Color(0xFF001434),
      Color(0xFF000B1E),
    ],
  );

  static const LinearGradient irisGold = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFFFDC500),
      Color(0xFFE5AE00),
    ],
  );

  static const LinearGradient progressSuccess = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: <Color>[
      Color(0xFF1F935B),
      Color(0xFF26A769),
      Color(0xFF34D399),
    ],
  );

  static const LinearGradient progressSuccessOnDark = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: <Color>[
      Color(0xFFFDC500),
      Color(0xFFFFE875),
    ],
  );
}

/// Ombres multi-couches calibrées pour détacher cartes, boutons et modales.
abstract final class AppShadows {
  static final List<BoxShadow> cardSoft = <BoxShadow>[
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.08),
      blurRadius: 16,
      spreadRadius: -2,
      offset: const Offset(0, 6),
    ),
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.04),
      blurRadius: 4,
      offset: const Offset(0, 1.5),
    ),
  ];

  static final List<BoxShadow> cardHover = <BoxShadow>[
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.14),
      blurRadius: 24,
      spreadRadius: -3,
      offset: const Offset(0, 11),
    ),
    BoxShadow(
      color: AppColors.irisYellow.withValues(alpha: 0.14),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  static final List<BoxShadow> cardElevated = <BoxShadow>[
    BoxShadow(
      color: AppColors.primaryDark.withValues(alpha: 0.26),
      blurRadius: 30,
      spreadRadius: -4,
      offset: const Offset(0, 14),
    ),
    BoxShadow(
      color: AppColors.irisYellow.withValues(alpha: 0.12),
      blurRadius: 14,
      offset: const Offset(0, 4),
    ),
  ];

  static final List<BoxShadow> modalDialog = <BoxShadow>[
    BoxShadow(
      color: AppColors.primaryDark.withValues(alpha: 0.30),
      blurRadius: 46,
      spreadRadius: -8,
      offset: const Offset(0, 22),
    ),
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.10),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ];

  static final List<BoxShadow> inputFocus = <BoxShadow>[
    BoxShadow(
      color: AppColors.irisYellow.withValues(alpha: 0.22),
      blurRadius: 10,
      offset: const Offset(0, 2),
    ),
  ];

  static final List<BoxShadow> navBar = <BoxShadow>[
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.10),
      blurRadius: 22,
      offset: const Offset(0, -4),
    ),
  ];
}

/// Extension de thème pour exposer les couleurs métier (ex. paiements validés).
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.paymentValidated,
    required this.paymentValidatedContainer,
    required this.onPaymentValidated,
    required this.onPaymentValidatedContainer,
    required this.paymentPending,
    required this.paymentPendingContainer,
    required this.onPaymentPendingContainer,
  });

  final Color paymentValidated;
  final Color paymentValidatedContainer;
  final Color onPaymentValidated;
  final Color onPaymentValidatedContainer;
  final Color paymentPending;
  final Color paymentPendingContainer;
  final Color onPaymentPendingContainer;

  static const AppSemanticColors light = AppSemanticColors(
    paymentValidated: AppColors.success,
    paymentValidatedContainer: AppColors.successContainer,
    onPaymentValidated: AppColors.onSuccess,
    onPaymentValidatedContainer: AppColors.onSuccessContainer,
    paymentPending: AppColors.warning,
    paymentPendingContainer: AppColors.warningContainer,
    onPaymentPendingContainer: AppColors.onWarningContainer,
  );

  static AppSemanticColors of(BuildContext context) {
    return Theme.of(context).extension<AppSemanticColors>() ?? light;
  }

  @override
  AppSemanticColors copyWith({
    Color? paymentValidated,
    Color? paymentValidatedContainer,
    Color? onPaymentValidated,
    Color? onPaymentValidatedContainer,
    Color? paymentPending,
    Color? paymentPendingContainer,
    Color? onPaymentPendingContainer,
  }) {
    return AppSemanticColors(
      paymentValidated: paymentValidated ?? this.paymentValidated,
      paymentValidatedContainer:
          paymentValidatedContainer ?? this.paymentValidatedContainer,
      onPaymentValidated: onPaymentValidated ?? this.onPaymentValidated,
      onPaymentValidatedContainer:
          onPaymentValidatedContainer ?? this.onPaymentValidatedContainer,
      paymentPending: paymentPending ?? this.paymentPending,
      paymentPendingContainer:
          paymentPendingContainer ?? this.paymentPendingContainer,
      onPaymentPendingContainer:
          onPaymentPendingContainer ?? this.onPaymentPendingContainer,
    );
  }

  @override
  AppSemanticColors lerp(covariant AppSemanticColors? other, double t) {
    if (other == null) {
      return this;
    }
    return AppSemanticColors(
      paymentValidated: Color.lerp(
        paymentValidated,
        other.paymentValidated,
        t,
      )!,
      paymentValidatedContainer: Color.lerp(
        paymentValidatedContainer,
        other.paymentValidatedContainer,
        t,
      )!,
      onPaymentValidated: Color.lerp(
        onPaymentValidated,
        other.onPaymentValidated,
        t,
      )!,
      onPaymentValidatedContainer: Color.lerp(
        onPaymentValidatedContainer,
        other.onPaymentValidatedContainer,
        t,
      )!,
      paymentPending: Color.lerp(paymentPending, other.paymentPending, t)!,
      paymentPendingContainer: Color.lerp(
        paymentPendingContainer,
        other.paymentPendingContainer,
        t,
      )!,
      onPaymentPendingContainer: Color.lerp(
        onPaymentPendingContainer,
        other.onPaymentPendingContainer,
        t,
      )!,
    );
  }
}
