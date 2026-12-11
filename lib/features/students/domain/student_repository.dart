import 'package:scolapay/features/students/domain/student.dart';

class CreateStudentInput {
  const CreateStudentInput({
    required this.email,
    required this.password,
    required this.studentNumber,
    required this.firstName,
    required this.lastName,
    required this.academicYear,
    this.phone,
    this.program,
  });

  final String email;
  final String password;
  final String studentNumber;
  final String firstName;
  final String lastName;
  final String academicYear;
  final String? phone;
  final String? program;
}

class UpdateStudentInput {
  const UpdateStudentInput({
    required this.studentId,
    required this.studentNumber,
    required this.firstName,
    required this.lastName,
    required this.academicYear,
    required this.isActive,
    this.phone,
    this.program,
  });

  final String studentId;
  final String studentNumber;
  final String firstName;
  final String lastName;
  final String academicYear;
  final bool isActive;
  final String? phone;
  final String? program;
}

abstract interface class StudentRepository {
  Stream<List<Student>> watchAllStudents();
  Stream<Student?> watchStudentById(String studentId);
  Stream<Student?> watchStudentByUserId(String userId);

  Future<({String uid, String studentId})> createStudentAccount(
    CreateStudentInput input,
  );

  Future<void> updateStudentProfile(UpdateStudentInput input);
}
