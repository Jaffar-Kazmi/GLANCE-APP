/// A patient as returned by /v1/patients (name is decrypted by the server).
class PatientModel {
  const PatientModel({
    required this.patientId,
    required this.patientCode,
    required this.fullName,
    required this.age,
    required this.sex,
  });

  final String patientId;
  final String patientCode;
  final String fullName;
  final int age;
  final String sex;

  factory PatientModel.fromJson(Map<String, dynamic> json) => PatientModel(
        patientId: json['patient_id'].toString(),
        patientCode: json['patient_code']?.toString() ?? '',
        fullName: json['full_name']?.toString() ?? '',
        age: (json['age'] as num?)?.toInt() ?? 0,
        sex: json['sex']?.toString() ?? 'Other',
      );
}
