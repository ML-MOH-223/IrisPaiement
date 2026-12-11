import 'package:flutter_test/flutter_test.dart';
import 'package:scolapay/core/constants/iris_programs.dart';

void main() {
  group('IrisProgramCatalog & IrisPaymentScheduleOption', () {
    test('contient les tarifs officiels École IRIS (ecoleiris.fr) en centimes EUR', () {
      expect(IrisProgramCatalog.registrationFeeCents, 49000);

      final IrisProgram bacPro = IrisProgramCatalog.programs.firstWhere(
        (IrisProgram p) => p.id == 'bac-pro-ciel',
      );
      expect(bacPro.parisAnnualCents, 490000);

      final IrisProgram btsSlam = IrisProgramCatalog.programs.firstWhere(
        (IrisProgram p) => p.id == 'bts-sio-slam',
      );
      expect(btsSlam.parisAnnualCents, 530000);
      expect(btsSlam.regionAnnualCents, 559000);
      expect(btsSlam.delayedParisAnnualCents, 845000);

      final IrisProgram bachelor = IrisProgramCatalog.programs.firstWhere(
        (IrisProgram p) => p.id == 'bachelor-dev-web',
      );
      expect(bachelor.parisAnnualCents, 596000);
      expect(bachelor.regionAnnualCents, 629000);

      final IrisProgram mastere = IrisProgramCatalog.programs.firstWhere(
        (IrisProgram p) => p.id == 'mastere-cyber',
      );
      expect(mastere.parisAnnualCents, 680000);
      expect(mastere.regionAnnualCents, 699000);
      expect(mastere.delayedParisAnnualCents, 1041000);
    });

    test('calcule exactement 1×, 3×, 7× et 10× sans perte de centime sur chaque formation', () {
      for (final IrisProgram program in IrisProgramCatalog.programs) {
        for (final IrisTuitionVariant variant in program.availableVariants) {
          final int total = program.amountCentsFor(variant);
          for (final IrisPaymentScheduleOption opt
              in IrisPaymentScheduleOption.values) {
            final List<int> amounts = opt.computeAmountsCents(total);
            expect(amounts.length, opt.count);
            expect(
              amounts.fold<int>(0, (int sum, int a) => sum + a),
              total,
              reason:
                  'La somme des échéances (${opt.shortLabel}) doit égaler le tarif exact de ${program.name} (${variant.shortLabel})',
            );
          }
        }
      }

      // Exemple BTS SIO Paris (5 300,00 €)
      expect(
        IrisPaymentScheduleOption.oneTime.computeAmountsCents(530000),
        <int>[530000],
      );
      expect(
        IrisPaymentScheduleOption.three.computeAmountsCents(530000),
        <int>[176666, 176666, 176668],
      );
      expect(
        IrisPaymentScheduleOption.seven.computeAmountsCents(530000),
        <int>[75714, 75714, 75714, 75714, 75714, 75714, 75716],
      );
      expect(
        IrisPaymentScheduleOption.ten.computeAmountsCents(530000),
        List<int>.filled(10, 53000),
      );
    });

    test('associe automatiquement une filière étudiante à la formation IRIS correspondante', () {
      expect(
        IrisProgramCatalog.findByProgramName('BTS SIO - Option SISR')?.id,
        'bts-sio-sisr',
      );
      expect(
        IrisProgramCatalog.findByProgramName('Mastère Cybersécurité')?.id,
        'mastere-cyber',
      );
      expect(
        IrisProgramCatalog.findByProgramName('Bachelor Développement Web')?.id,
        'bachelor-dev-web',
      );
    });
  });
}
