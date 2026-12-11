import 'package:scolapay/features/installments/domain/installment_plan.dart';

/// Campus / rythme tarifaire officiel de l'École IRIS (source : https://ecoleiris.fr/).
enum IrisTuitionVariant {
  paris('Campus Paris', 'Paris'),
  region('Campus Région', 'Région'),
  parisDelayed('Rentrée décalée (Paris)', 'Rentrée décalée');

  const IrisTuitionVariant(this.label, this.shortLabel);

  final String label;
  final String shortLabel;
}

/// Formation officielle dispensée par l'École IRIS avec ses tarifs annuels
/// en formation initiale (nets de taxes, stockés en centimes d'euro entiers).
class IrisProgram {
  const IrisProgram({
    required this.id,
    required this.level,
    required this.name,
    required this.parisAnnualCents,
    this.regionAnnualCents,
    this.delayedParisAnnualCents,
  });

  final String id;
  final String level;
  final String name;

  /// Tarif annuel en formation initiale sur le campus de Paris (en centimes EUR).
  final int parisAnnualCents;

  /// Tarif annuel en formation initiale sur les campus en région (en centimes EUR).
  final int? regionAnnualCents;

  /// Tarif de la rentrée décalée à Paris lorsque proposé (en centimes EUR).
  final int? delayedParisAnnualCents;

  List<IrisTuitionVariant> get availableVariants => <IrisTuitionVariant>[
    IrisTuitionVariant.paris,
    if (regionAnnualCents != null) IrisTuitionVariant.region,
    if (delayedParisAnnualCents != null) IrisTuitionVariant.parisDelayed,
  ];

  int amountCentsFor(IrisTuitionVariant variant) {
    switch (variant) {
      case IrisTuitionVariant.paris:
        return parisAnnualCents;
      case IrisTuitionVariant.region:
        return regionAnnualCents ?? parisAnnualCents;
      case IrisTuitionVariant.parisDelayed:
        return delayedParisAnnualCents ?? parisAnnualCents;
    }
  }
}

/// Formules officielles de règlement de la scolarité ScolaPay / École IRIS.
/// Le système calcule automatiquement le montant exact de chaque versement
/// au centime d'euro près, sans aucune saisie manuelle de mensualité.
enum IrisPaymentScheduleOption {
  oneTime(
    count: 1,
    shortLabel: '1× Comptant',
    label: 'Paiement en 1 fois (Comptant)',
    description: 'Règlement intégral de la scolarité en une seule fois.',
  ),
  three(
    count: 3,
    shortLabel: '3×',
    label: 'Paiement en 3 échéances',
    description: 'Scolarité divisée automatiquement en 3 versements.',
  ),
  seven(
    count: 7,
    shortLabel: '7×',
    label: 'Paiement en 7 échéances',
    description: 'Scolarité divisée automatiquement en 7 mensualités.',
  ),
  ten(
    count: 10,
    shortLabel: '10×',
    label: 'Paiement en 10 échéances',
    description: 'Scolarité divisée automatiquement en 10 mensualités.',
  );

  const IrisPaymentScheduleOption({
    required this.count,
    required this.shortLabel,
    required this.label,
    required this.description,
  });

  final int count;
  final String shortLabel;
  final String label;
  final String description;

  bool get isInstallmentPlan => count > 1;

  /// Calcule automatiquement la liste exacte des versements en centimes d'euro
  /// dont la somme est strictement égale à [totalAmountCents].
  List<int> computeAmountsCents(int totalAmountCents) {
    if (totalAmountCents <= 0) {
      return List<int>.filled(count, 0);
    }
    if (count <= 1) {
      return <int>[totalAmountCents];
    }
    return InstallmentScheduleHelper.splitAmountCents(totalAmountCents, count);
  }

  /// Mensualité indicative (première échéance calculée).
  int primaryInstallmentCents(int totalAmountCents) {
    final List<int> amounts = computeAmountsCents(totalAmountCents);
    return amounts.isEmpty ? 0 : amounts.first;
  }

  static const List<IrisPaymentScheduleOption> installmentOptions =
      <IrisPaymentScheduleOption>[three, seven, ten];

  static IrisPaymentScheduleOption closestForInstallmentCount(int count) {
    for (final IrisPaymentScheduleOption opt in values) {
      if (opt.count == count) {
        return opt;
      }
    }
    if (count <= 1) {
      return oneTime;
    }
    if (count <= 5) {
      return three;
    }
    if (count <= 8) {
      return seven;
    }
    return ten;
  }
}

/// Catalogue officiel des formations et tarifs de l'École IRIS (https://ecoleiris.fr/).
///
/// Tarifs en formation initiale (nets de taxes) :
/// - Frais d'inscription : 490,00 €
/// - Bac Pro CIEL : 4 900,00 € / an (Paris)
/// - BTS SIO (SLAM / SISR) : 5 300,00 € / an (Paris) | 5 590,00 € / an (Région) | 8 450,00 € (Rentrée décalée Paris)
/// - Bachelor 3 : 5 960,00 € / an (Paris) | 6 290,00 € / an (Région)
/// - Mastère 1 & 2 : 6 800,00 € / an (Paris) | 6 990,00 € / an (Région) | 10 410,00 € (Rentrée décalée Paris)
/// - Alternance : 0 € à la charge de l'étudiant (financé par l'entreprise / OPCO).
abstract final class IrisProgramCatalog {
  /// Frais d'inscription officiels en formation initiale : 490,00 € (49 000 centimes).
  static const int registrationFeeCents = 49000;

  static const List<IrisProgram> programs = <IrisProgram>[
    IrisProgram(
      id: 'bac-pro-ciel',
      level: 'Bac Pro',
      name: 'Bac Pro CIEL (Cybersécurité, Informatique et réseaux)',
      parisAnnualCents: 490000,
    ),
    IrisProgram(
      id: 'bts-sio-slam',
      level: 'BTS (Bac+2)',
      name: 'BTS SIO — Option SLAM (Développement)',
      parisAnnualCents: 530000,
      regionAnnualCents: 559000,
      delayedParisAnnualCents: 845000,
    ),
    IrisProgram(
      id: 'bts-sio-sisr',
      level: 'BTS (Bac+2)',
      name: 'BTS SIO — Option SISR (Réseaux & Systèmes)',
      parisAnnualCents: 530000,
      regionAnnualCents: 559000,
      delayedParisAnnualCents: 845000,
    ),
    IrisProgram(
      id: 'bachelor-dev-web',
      level: 'Bachelor (Bac+3)',
      name: 'Bachelor 3 — Développement Web',
      parisAnnualCents: 596000,
      regionAnnualCents: 629000,
    ),
    IrisProgram(
      id: 'bachelor-ais',
      level: 'Bachelor (Bac+3)',
      name: 'Bachelor 3 — Administrateur d’infrastructures sécurisées',
      parisAnnualCents: 596000,
      regionAnnualCents: 629000,
    ),
    IrisProgram(
      id: 'bachelor-devops',
      level: 'Bachelor (Bac+3)',
      name: 'Bachelor 3 — Administrateur système DevOps et sécurité',
      parisAnnualCents: 596000,
      regionAnnualCents: 629000,
    ),
    IrisProgram(
      id: 'bachelor-cyber',
      level: 'Bachelor (Bac+3)',
      name: 'Bachelor 3 — Cybersécurité et gestion des réseaux',
      parisAnnualCents: 596000,
      regionAnnualCents: 629000,
    ),
    IrisProgram(
      id: 'bachelor-nocode',
      level: 'Bachelor (Bac+3)',
      name: 'Bachelor 3 — Product Builder No-code / Low-code',
      parisAnnualCents: 596000,
      regionAnnualCents: 629000,
    ),
    IrisProgram(
      id: 'mastere-dev-bdd',
      level: 'Mastère (Bac+5)',
      name: 'Mastère — Expert IT, développement et base de données',
      parisAnnualCents: 680000,
      regionAnnualCents: 699000,
      delayedParisAnnualCents: 1041000,
    ),
    IrisProgram(
      id: 'mastere-cyber',
      level: 'Mastère (Bac+5)',
      name: 'Mastère — Expert IT, cybersécurité réseau et système',
      parisAnnualCents: 680000,
      regionAnnualCents: 699000,
      delayedParisAnnualCents: 1041000,
    ),
    IrisProgram(
      id: 'mastere-num-resp',
      level: 'Mastère (Bac+5)',
      name: 'Mastère — Manager du numérique responsable',
      parisAnnualCents: 680000,
      regionAnnualCents: 699000,
      delayedParisAnnualCents: 1041000,
    ),
  ];

  /// Retrouve la formation IRIS correspondant au nom de filière d'un étudiant.
  static IrisProgram? findByProgramName(String? rawProgram) {
    final String normalized = (rawProgram ?? '').trim().toLowerCase();
    if (normalized.isEmpty) {
      return null;
    }
    for (final IrisProgram p in programs) {
      if (p.name.toLowerCase() == normalized) {
        return p;
      }
    }
    if (normalized.contains('bac pro') || normalized.contains('ciel')) {
      return programs.firstWhere((IrisProgram p) => p.id == 'bac-pro-ciel');
    }
    if (normalized.contains('sisr')) {
      return programs.firstWhere((IrisProgram p) => p.id == 'bts-sio-sisr');
    }
    if (normalized.contains('bts') || normalized.contains('sio') || normalized.contains('slam')) {
      return programs.firstWhere((IrisProgram p) => p.id == 'bts-sio-slam');
    }
    if (normalized.contains('mast') || normalized.contains('m1') || normalized.contains('m2')) {
      if (normalized.contains('cyber')) {
        return programs.firstWhere((IrisProgram p) => p.id == 'mastere-cyber');
      }
      if (normalized.contains('responsable')) {
        return programs.firstWhere((IrisProgram p) => p.id == 'mastere-num-resp');
      }
      return programs.firstWhere((IrisProgram p) => p.id == 'mastere-dev-bdd');
    }
    if (normalized.contains('bachelor') || normalized.contains('licence') || normalized.contains('l3')) {
      if (normalized.contains('cyber')) {
        return programs.firstWhere((IrisProgram p) => p.id == 'bachelor-cyber');
      }
      if (normalized.contains('devops')) {
        return programs.firstWhere((IrisProgram p) => p.id == 'bachelor-devops');
      }
      if (normalized.contains('infra')) {
        return programs.firstWhere((IrisProgram p) => p.id == 'bachelor-ais');
      }
      if (normalized.contains('no-code') || normalized.contains('product')) {
        return programs.firstWhere((IrisProgram p) => p.id == 'bachelor-nocode');
      }
      return programs.firstWhere((IrisProgram p) => p.id == 'bachelor-dev-web');
    }
    return null;
  }
}
