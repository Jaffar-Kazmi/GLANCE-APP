import 'package:dio/dio.dart';
import 'package:glance_app/core/network/api_exception.dart';
import 'package:glance_app/core/network/dio_client.dart';
import 'package:glance_app/features/patient/data/models/patient_model.dart';

/// Patient endpoints (Phase 2 guide, Step 2).
class PatientRemoteDataSource {
  PatientRemoteDataSource({Dio? dio}) : _dio = dio ?? DioClient.I.dio;
  final Dio _dio;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on DioException catch (e) {
      throw toApiException(e);
    }
  }

  /// POST /patients. sex must be 'Male', 'Female' or 'Other'.
  Future<PatientModel> create({
    required String fullName,
    required int age,
    required String sex,
  }) =>
      _guard(() async {
        final res = await _dio.post<dynamic>('/patients', data: {
          'full_name': fullName,
          'age': age,
          'sex': sex,
        });
        return PatientModel.fromJson(Map<String, dynamic>.from(res.data as Map));
      });

  /// GET /patients?query=  (only this clinician's patients).
  Future<List<PatientModel>> search([String? query]) => _guard(() async {
        final q = query?.trim() ?? '';
        final res = await _dio.get<dynamic>(
          '/patients',
          queryParameters: q.isEmpty ? null : {'query': q},
        );
        final list = res.data as List<dynamic>;
        return [
          for (final e in list) PatientModel.fromJson(Map<String, dynamic>.from(e as Map)),
        ];
      });

  /// PATCH /patients/{id}. Only the fields that are not null are sent.
  Future<PatientModel> update(
    String patientId, {
    String? fullName,
    int? age,
    String? sex,
  }) =>
      _guard(() async {
        final res = await _dio.patch<dynamic>('/patients/$patientId', data: {
          if (fullName != null) 'full_name': fullName,
          if (age != null) 'age': age,
          if (sex != null) 'sex': sex,
        });
        return PatientModel.fromJson(Map<String, dynamic>.from(res.data as Map));
      });
}
