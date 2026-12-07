import 'package:dio/dio.dart';
import '../../../../core/errors/error_handler.dart';

class OrganizationApi {
  OrganizationApi(this._dio);
  final Dio _dio;

  Future<List<Map<String, dynamic>>> fetchOrganizations() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/organizations');
      return (response.data?['data'] as List<dynamic>? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item)).toList();
    } on DioException catch (error) { throw ErrorHandler.from(error); }
  }

  Future<Map<String, dynamic>> fetchOrganization(String id) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/organizations/$id');
      return Map<String, dynamic>.from(response.data?['data'] as Map);
    } on DioException catch (error) { throw ErrorHandler.from(error); }
  }

  Future<void> createFarm({required String organizationId, required String name, String? location}) async {
    try {
      await _dio.post<void>('/organizations/$organizationId/farms', data: {
        'name': name.trim(),
        if (location?.trim().isNotEmpty ?? false) 'location': location!.trim(),
      });
    } on DioException catch (error) { throw ErrorHandler.from(error); }
  }

  Future<void> addMember({required String organizationId, required String email, required String role}) async {
    try {
      await _dio.post<void>('/organizations/$organizationId/members', data: {'email': email.trim(), 'role': role});
    } on DioException catch (error) { throw ErrorHandler.from(error); }
  }

  Future<void> updateMember({required String organizationId, required String userId, required String role}) async {
    try {
      await _dio.patch<void>('/organizations/$organizationId/members/$userId', data: {'role': role});
    } on DioException catch (error) { throw ErrorHandler.from(error); }
  }

  Future<void> removeMember({required String organizationId, required String userId}) async {
    try {
      await _dio.delete<void>('/organizations/$organizationId/members/$userId');
    } on DioException catch (error) { throw ErrorHandler.from(error); }
  }
}
