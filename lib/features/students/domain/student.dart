import 'package:equatable/equatable.dart';

/// Statut d'autorisation au paiement en plusieurs échéances (décidé exclusivement par l'administration).
enum InstallmentAuthorizationStatus {
  notAuthorized('not_authorized', 'Non autorisé'),
  authorized('authorized', 'Autorisé'),
  refused('refused', 'Refusé');

  const InstallmentAuthorizationStatus(this.value, this.label);
  final String value;
  final String label;

  static InstallmentAuthorizationStatus fromValue(String? raw) {
    return switch (raw) {
      'authorized' => InstallmentAuthorizationStatus.authorized,
      'refused' => InstallmentAuthorizationStatus.refused,
      _ => InstallmentAuthorizationStatus.notAuthorized,
    };
  }
}

/// Entité métier d'une fiche étudiant (`students/{studentId}`).
class Student extends Equatable {
  const Student({
    required this.id,
    required this.userId,
    required this.studentNumber,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.program,
    required this.academicYear,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    this.installmentAuthorizationStatus =
        InstallmentAuthorizationStatus.notAuthorized,
    this.installmentAuthUpdatedAt,
    this.installmentAuthUpdatedBy,
    this.installmentAuthReason,
  });

  final String id;
  final String userId;
  final String studentNumber;
  final String firstName;
  final String lastName;
  final String email;
  final String? phone;
  final String? program;
  final String academicYear;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;
  final InstallmentAuthorizationStatus installmentAuthorizationStatus;
  final DateTime? installmentAuthUpdatedAt;
  final String? installmentAuthUpdatedBy;
  final String? installmentAuthReason;

  bool get isInstallmentAuthorized =>
      installmentAuthorizationStatus ==
      InstallmentAuthorizationStatus.authorized;

  String get fullName => '$firstName $lastName'.trim();

  String get initials {
    final String first = firstName.trim().isNotEmpty ? firstName.trim()[0] : '';
    final String last = lastName.trim().isNotEmpty ? lastName.trim()[0] : '';
    return '$first$last'.toUpperCase();
  }

  @override
  List<Object?> get props => <Object?>[
    id,
    userId,
    studentNumber,
    firstName,
    lastName,
    email,
    phone,
    program,
    academicYear,
    isActive,
    createdAt,
    updatedAt,
    installmentAuthorizationStatus,
    installmentAuthUpdatedAt,
    installmentAuthUpdatedBy,
    installmentAuthReason,
  ];
}
