import 'package:scolapay/core/utils/currency_formatter.dart';

/// Validateurs réutilisables pour les formulaires ScolaPay.
abstract final class AppValidators {
  static final RegExp _emailRegex =
      RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');

  static String? requiredText(
    String? value, {
    String fieldName = 'Ce champ',
    int maxLength = 150,
  }) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return '$fieldName est obligatoire.';
    }
    if (trimmed.length > maxLength) {
      return '$fieldName ne doit pas dépasser $maxLength caractères.';
    }
    return null;
  }

  static String? email(String? value) {
    final String trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'L’adresse e-mail est obligatoire.';
    }
    if (!_emailRegex.hasMatch(trimmed)) {
      return 'Veuillez saisir une adresse e-mail valide.';
    }
    return null;
  }

  static String? loginPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Le mot de passe est obligatoire.';
    }
    return null;
  }

  static String? newPassword(String? value) {
    final String raw = value ?? '';
    if (raw.length < 8) {
      return 'Le mot de passe doit contenir au moins 8 caractères.';
    }
    return null;
  }

  static String? positiveEuroAmount(
    String? value, {
    int? maxCents,
  }) {
    final int? cents = CurrencyFormatter.parseEurosToCents(value ?? '');
    if (cents == null) {
      return 'Saisissez un montant valide en euros (ex. 250,00).';
    }
    if (maxCents != null && cents > maxCents) {
      return 'Le montant ne peut pas dépasser ${CurrencyFormatter.formatCents(maxCents)}.';
    }
    return null;
  }
}
