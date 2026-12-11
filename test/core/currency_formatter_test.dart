import 'package:flutter_test/flutter_test.dart';
import 'package:scolapay/core/utils/currency_formatter.dart';

void main() {
  group('CurrencyFormatter', () {
    test('formate les centimes d’euros avec précision', () {
      expect(CurrencyFormatter.formatCents(0), '0,00 €');
      expect(CurrencyFormatter.formatCents(50), '0,50 €');
      expect(CurrencyFormatter.formatCents(150000), '1\u00A0500,00 €');
      expect(CurrencyFormatter.formatCents(1234567), '12\u00A0345,67 €');
      expect(CurrencyFormatter.formatCents(-2505), '-25,05 €');
    });

    test('convertit exactement une saisie utilisateur en centimes sans flottant', () {
      expect(CurrencyFormatter.parseEurosToCents('1500'), 150000);
      expect(CurrencyFormatter.parseEurosToCents('1500,50'), 150050);
      expect(CurrencyFormatter.parseEurosToCents('1 500.5'), 150050);
      expect(CurrencyFormatter.parseEurosToCents('19,99 €'), 1999);
      expect(CurrencyFormatter.parseEurosToCents('0,01'), 1);

      expect(CurrencyFormatter.parseEurosToCents('0'), isNull);
      expect(CurrencyFormatter.parseEurosToCents('-10'), isNull);
      expect(CurrencyFormatter.parseEurosToCents('12,345'), isNull);
      expect(CurrencyFormatter.parseEurosToCents('abc'), isNull);
      expect(CurrencyFormatter.parseEurosToCents(''), isNull);
    });
  });
}
