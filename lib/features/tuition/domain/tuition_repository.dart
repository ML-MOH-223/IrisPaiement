import 'package:scolapay/features/tuition/domain/tuition_fee.dart';

class CreateTuitionFeeInput {
  const CreateTuitionFeeInput({
    required this.studentId,
    required this.studentUserId,
    required this.label,
    required this.academicYear,
    required this.totalAmountCents,
    required this.dueDate,
    required this.createdBy,
  });

  final String studentId;
  final String studentUserId;
  final String label;
  final String academicYear;
  final int totalAmountCents;
  final DateTime dueDate;
  final String createdBy;
}

class UpdateTuitionFeeMetadataInput {
  const UpdateTuitionFeeMetadataInput({
    required this.feeId,
    required this.label,
    required this.academicYear,
    this.totalAmountCents,
    this.dueDate,
  });

  final String feeId;
  final String label;
  final String academicYear;
  final int? totalAmountCents;
  final DateTime? dueDate;
}

abstract interface class TuitionRepository {
  Stream<List<TuitionFee>> watchAllFees();
  Stream<List<TuitionFee>> watchFeesByStudentId(String studentId);
  Stream<List<TuitionFee>> watchFeesByStudentUserId(String studentUserId);
  Stream<List<TuitionLifecycleLog>> watchLifecycleLogs(String feeId);

  Future<String> createFee(CreateTuitionFeeInput input);
  Future<void> updateFeeMetadata(UpdateTuitionFeeMetadataInput input);
  Future<void> setArchiveState({
    required String feeId,
    required bool archive,
    required String reason,
  });
}
