import 'package:intl/intl.dart';
import 'package:scolapay/core/constants/firestore_collections.dart';

/// Formatage et parsing exacts en centimes d'euros (aucun calcul flottant).
abstract final class CurrencyFormatter {
  /// Formate un entier en centimes d'euros vers "1 500,00 €".
  static String formatCents(int cents) {
    final bool isNegative = cents < 0;
    final int absCents = cents.abs();
    final int euros = absCents ~/ 100;
    final int remainingCents = absCents % 100;

    final String eurosStr = _groupThousands(euros.toString());
    final String centsStr = remainingCents.toString().padLeft(2, '0');
    final String sign = isNegative ? '-' : '';
    return '$sign$eurosStr,$centsStr ${AppConstants.currencySymbol}';
  }

  /// Convertit une saisie utilisateur en euros (ex. "1 500,50", "45.5", "120")
  /// en entier centimes d'euros, sans jamais utiliser `double`.
  static int? parseEurosToCents(String rawInput) {
    final String cleaned = rawInput
        .trim()
        .replaceAll('€', '')
        .replaceAll(RegExp(r'[\s\u00A0\u202F]'), '')
        .replaceAll(',', '.');

    if (cleaned.isEmpty) {
      return null;
    }

    final RegExp validPattern = RegExp(r'^\d+(\.\d{1,2})?$');
    if (!validPattern.hasMatch(cleaned)) {
      return null;
    }

    final List<String> parts = cleaned.split('.');
    final int? euros = int.tryParse(parts[0]);
    if (euros == null) {
      return null;
    }

    int centsPart = 0;
    if (parts.length == 2) {
      final String decimals = parts[1].padRight(2, '0');
      final int? parsedDecimals = int.tryParse(decimals);
      if (parsedDecimals == null) {
        return null;
      }
      centsPart = parsedDecimals;
    }

    final int totalCents = euros * 100 + centsPart;
    if (totalCents <= 0 || totalCents > AppConstants.maxAmountCents) {
      return null;
    }
    return totalCents;
  }

  /// Convertit des centimes en chaîne modifiable (ex. "1500,00").
  static String centsToEditableString(int cents) {
    final int absCents = cents.abs();
    final int euros = absCents ~/ 100;
    final int rem = absCents % 100;
    return '$euros,${rem.toString().padLeft(2, '0')}';
  }

  static String _groupThousands(String digits) {
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write('\u00A0');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }
}

abstract final class AppDateFormatter {
  static final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');
  static final DateFormat _dateTimeFormat = DateFormat('dd/MM/yyyy à HH:mm');

  static String formatDate(DateTime date) => _dateFormat.format(date.toLocal());

  static String formatDateTime(DateTime date) =>
      _dateTimeFormat.format(date.toLocal());
}
