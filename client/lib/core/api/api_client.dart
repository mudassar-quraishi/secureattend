import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const String allowedEmailDomain = String.fromEnvironment(
  'ALLOWED_EMAIL_DOMAIN',
  defaultValue: '@kiet.edu',
);

String get defaultBaseUrl {
  const envUrl = String.fromEnvironment('API_BASE_URL');
  if (envUrl.isNotEmpty) return envUrl;
  if (kIsWeb) {
    final host = Uri.base.host.isNotEmpty ? Uri.base.host : 'localhost';
    if (host == 'localhost' || host == '127.0.0.1') {
      return 'http://$host:8080/api';
    }
    return '${Uri.base.origin}/api';
  }
  return 'http://localhost:8080/api';
}

String get defaultWsUrl {
  const envWs = String.fromEnvironment('WS_URL');
  if (envWs.isNotEmpty) return envWs;
  if (kIsWeb) {
    final host = Uri.base.host.isNotEmpty ? Uri.base.host : 'localhost';
    if (host == 'localhost' || host == '127.0.0.1') {
      return 'ws://$host:8080/ws';
    }
    final wsScheme = Uri.base.scheme == 'https' ? 'wss' : 'ws';
    final portSuffix = Uri.base.hasPort ? ':${Uri.base.port}' : '';
    return '$wsScheme://$host$portSuffix/ws';
  }
  return 'ws://localhost:8080/ws';
}

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient();
});

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) {
  return const FlutterSecureStorage();
});

class ApiClient {
  late final Dio _dio;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  Future<bool>? _refreshInFlight;

  ApiClient() {
    _dio = Dio(BaseOptions(
      baseUrl: defaultBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 45),
      headers: {'Content-Type': 'application/json'},
    ));

    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(key: 'access_token');
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final statusCode = error.response?.statusCode;
        final opts = error.requestOptions;
        final isAuthEndpoint = opts.path.startsWith('/auth/login') ||
            opts.path.startsWith('/auth/register') ||
            opts.path.startsWith('/auth/refresh');
        final alreadyRetried = opts.extra['_retried'] == true;

        if (statusCode == 401 && !isAuthEndpoint && !alreadyRetried) {
          final refreshed = await _refreshToken();
          if (refreshed) {
            opts.extra['_retried'] = true;
            final token = await _storage.read(key: 'access_token');
            opts.headers['Authorization'] = 'Bearer $token';
            try {
              final response = await _dio.fetch(opts);
              handler.resolve(response);
              return;
            } catch (retryError) {
              if (retryError is DioException) {
                handler.next(retryError);
                return;
              }
            }
          }
        }
        handler.next(error);
      },
    ));
  }

  Dio get dio => _dio;

  Future<bool> _refreshToken() {
    if (_refreshInFlight != null) {
      return _refreshInFlight!;
    }
    _refreshInFlight = _performTokenRefresh().whenComplete(() {
      _refreshInFlight = null;
    });
    return _refreshInFlight!;
  }

  Future<bool> _performTokenRefresh() async {
    try {
      final refreshToken = await _storage.read(key: 'refresh_token');
      if (refreshToken == null) return false;

      final response = await Dio(BaseOptions(baseUrl: defaultBaseUrl)).post(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );

      final newAccessToken = response.data['accessToken'];
      await _storage.write(key: 'access_token', value: newAccessToken);
      return true;
    } catch (_) {
      await logout();
      return false;
    }
  }

  // ---- Auth ----

  Future<Map<String, dynamic>> register({
    required String email,
    required String username,
    required String password,
    required String fullName,
    required String role,
    String? branch,
    String? section,
    String? rollNo,
    String? fatherName,
    String? employeeId,
    int? year,
    int? semester,
  }) async {
    final response = await _dio.post('/auth/register', data: {
      'email': email,
      'username': username,
      'password': password,
      'fullName': fullName,
      'role': role,
      if (branch != null) 'branch': branch,
      if (section != null) 'section': section,
      if (rollNo != null) 'rollNo': rollNo,
      if (fatherName != null) 'fatherName': fatherName,
      if (employeeId != null && employeeId.isNotEmpty) 'employeeId': employeeId,
      if (year != null) 'year': year,
      if (semester != null) 'semester': semester,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final response = await _dio.post('/auth/login', data: {
      'email': email,
      'password': password,
    });

    // Store tokens
    await _storage.write(key: 'access_token', value: response.data['accessToken']);
    await _storage.write(key: 'refresh_token', value: response.data['refreshToken']);

    return response.data;
  }

  final Map<String, Uint8List?> _photoBytesCache = {};

  Future<void> logout() async {
    _photoBytesCache.clear();
    await _storage.delete(key: 'access_token');
    await _storage.delete(key: 'refresh_token');
  }

  Future<Map<String, dynamic>> getMe() async {
    final response = await _dio.get('/auth/me');
    return response.data;
  }

  Future<Map<String, dynamic>> forgotPassword(String email) async {
    final response = await _dio.post('/auth/forgot-password', data: {
      'email': email,
    });
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> resetPasswordWithToken({
    required String token,
    required String newPassword,
  }) async {
    final response = await _dio.post('/auth/reset-password', data: {
      'token': token,
      'newPassword': newPassword,
    });
    return Map<String, dynamic>.from(response.data ?? {});
  }

  // ---- Enrollment ----

  Future<Map<String, dynamic>> enrollFace(List<int> imageBytes, String filename) async {
    final formData = FormData.fromMap({
      'faceImage': MultipartFile.fromBytes(imageBytes, filename: filename),
    });
    final response = await _dio.post('/enrollment/face', data: formData);
    return response.data;
  }

  Future<Map<String, dynamic>> registerDevice({
    required String fingerprintHash,
    Map<String, String>? deviceInfo,
  }) async {
    final response = await _dio.post('/enrollment/device', data: {
      'fingerprintHash': fingerprintHash,
      'deviceInfo': deviceInfo,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> replaceDevice({
    required String fingerprintHash,
    Map<String, String>? deviceInfo,
  }) async {
    final response = await _dio.put('/enrollment/device', data: {
      'fingerprintHash': fingerprintHash,
      'deviceInfo': deviceInfo,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> getEnrollmentStatus() async {
    final response = await _dio.get('/enrollment/status');
    return response.data;
  }

  // ---- Sessions ----

  Future<Map<String, dynamic>> createSession({
    required String courseId,
    required double geofenceLat,
    required double geofenceLon,
    required int geofenceRadiusMeters,
    int qrRotationSeconds = 10,
  }) async {
    final response = await _dio.post('/sessions', data: {
      'courseId': courseId,
      'geofenceLat': geofenceLat,
      'geofenceLon': geofenceLon,
      'geofenceRadiusMeters': geofenceRadiusMeters,
      'qrRotationSeconds': qrRotationSeconds,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> closeSession(String sessionId) async {
    final response = await _dio.patch('/sessions/$sessionId/close');
    return response.data;
  }

  Future<Map<String, dynamic>> updateSessionSettings(
    String sessionId, {
    double? geofenceLat,
    double? geofenceLon,
    int? geofenceRadiusMeters,
    int? qrRotationSeconds,
  }) async {
    final response = await _dio.patch('/sessions/$sessionId/settings', data: {
      if (geofenceLat != null) 'geofenceLat': geofenceLat,
      if (geofenceLon != null) 'geofenceLon': geofenceLon,
      if (geofenceRadiusMeters != null) 'geofenceRadiusMeters': geofenceRadiusMeters,
      if (qrRotationSeconds != null) 'qrRotationSeconds': qrRotationSeconds,
    });
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> getSession(String sessionId) async {
    final response = await _dio.get('/sessions/$sessionId');
    return response.data;
  }

  Future<Map<String, dynamic>> listSessions({String? status, int page = 0}) async {
    final params = <String, dynamic>{'page': page, 'size': 20};
    if (status != null) params['status'] = status;
    final response = await _dio.get('/sessions', queryParameters: params);
    return response.data;
  }

  Future<Map<String, dynamic>> getAttendance(String sessionId, {String? status, int page = 0}) async {
    final params = <String, dynamic>{'page': page, 'size': 50};
    if (status != null) params['status'] = status;
    final response = await _dio.get('/sessions/$sessionId/attendance', queryParameters: params);
    return response.data;
  }

  Future<Map<String, dynamic>> getCurrentQrToken(String sessionId) async {
    final response = await _dio.get('/sessions/$sessionId/qr-token');
    return response.data;
  }

  // ---- Scan ----

  Future<Map<String, dynamic>> verifyScan({
    required String qrToken,
    required String deviceFingerprint,
    required double latitude,
    required double longitude,
    required List<int> faceFrameBytes,
  }) async {
    final formData = FormData.fromMap({
      'qrToken': qrToken,
      'deviceFingerprint': deviceFingerprint,
      'latitude': latitude.toString(),
      'longitude': longitude.toString(),
      'faceFrame': MultipartFile.fromBytes(faceFrameBytes, filename: 'face.jpg'),
    });
    final response = await _dio.post('/scan/verify', data: formData);
    return response.data;
  }

  Future<List<Map<String, dynamic>>> getMyAttendanceHistory() async {
    final response = await _dio.get('/scan/my-history');
    return List<Map<String, dynamic>>.from(response.data ?? []);
  }

  Future<Uint8List?> getEnrolledFaceImage(String studentId) async {
    try {
      final response = await _dio.get<List<int>>(
        '/enrollment/student/$studentId/face-image',
        options: Options(responseType: ResponseType.bytes),
      );
      if (response.data != null) {
        return Uint8List.fromList(response.data!);
      }
    } catch (_) {}
    return null;
  }

  Future<Uint8List?> getScanFaceImage(String scanId) async {
    try {
      final response = await _dio.get<List<int>>(
        '/scan/$scanId/face-image',
        options: Options(responseType: ResponseType.bytes),
      );
      if (response.data != null) {
        return Uint8List.fromList(response.data!);
      }
    } catch (_) {}
    return null;
  }

  // ---- Review ----

  Future<Map<String, dynamic>> getReviewQueue({String? sessionId, int page = 0}) async {
    final params = <String, dynamic>{'page': page, 'size': 20};
    if (sessionId != null) params['sessionId'] = sessionId;
    final response = await _dio.get('/review/queue', queryParameters: params);
    return response.data;
  }

  Future<Map<String, dynamic>> reviewScan(String scanId, {
    required String decision,
    String? notes,
  }) async {
    final response = await _dio.patch('/review/$scanId', data: {
      'decision': decision,
      if (notes != null) 'notes': notes,
    });
    return response.data;
  }

  // ---- Admin ----

  Future<Map<String, dynamic>> createCourse({
    required String code,
    required String name,
    String? branch,
    int? year,
    int? semester,
    String? section,
    String? facultyId,
    String? academicSession,
    String? courseType,
    int? credits,
    bool isActive = true,
  }) async {
    final response = await _dio.post('/admin/courses', data: {
      'code': code,
      'name': name,
      if (branch != null && branch.isNotEmpty) 'branch': branch,
      if (year != null) 'year': year,
      if (semester != null) 'semester': semester,
      if (section != null && section.isNotEmpty) 'section': section,
      if (facultyId != null && facultyId.isNotEmpty) 'facultyId': facultyId,
      if (academicSession != null && academicSession.isNotEmpty) 'academicSession': academicSession,
      if (courseType != null && courseType.isNotEmpty) 'courseType': courseType,
      if (credits != null) 'credits': credits,
      'isActive': isActive,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> updateCourse(
    String courseId, {
    String? code,
    String? name,
    String? branch,
    int? year,
    int? semester,
    String? section,
    String? facultyId,
    bool clearFaculty = false,
    String? academicSession,
    String? courseType,
    int? credits,
    bool? isActive,
  }) async {
    final response = await _dio.put('/admin/courses/$courseId', data: {
      if (code != null && code.isNotEmpty) 'code': code,
      if (name != null && name.isNotEmpty) 'name': name,
      if (branch != null) 'branch': branch,
      if (year != null) 'year': year,
      if (semester != null) 'semester': semester,
      if (section != null && section.isNotEmpty) 'section': section,
      if (clearFaculty) 'clearFaculty': true else if (facultyId != null) 'facultyId': facultyId,
      if (academicSession != null) 'academicSession': academicSession,
      if (courseType != null) 'courseType': courseType,
      if (credits != null) 'credits': credits,
      if (isActive != null) 'isActive': isActive,
    });
    return response.data;
  }

  Future<void> deleteCourse(String courseId) async {
    await _dio.delete('/admin/courses/$courseId');
  }

  Future<Map<String, dynamic>> listCourses({
    String? search,
    String? branch,
    String? facultyId,
    int? semester,
    String? section,
    String? academicSession,
    bool? isActive,
    int page = 0,
    int size = 50,
  }) async {
    final params = <String, dynamic>{'page': page, 'size': size};
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (branch != null && branch.isNotEmpty) params['branch'] = branch;
    if (facultyId != null && facultyId.isNotEmpty) params['facultyId'] = facultyId;
    if (semester != null) params['semester'] = semester;
    if (section != null && section.isNotEmpty) params['section'] = section;
    if (academicSession != null && academicSession.isNotEmpty) params['academicSession'] = academicSession;
    if (isActive != null) params['isActive'] = isActive;
    final response = await _dio.get('/admin/courses', queryParameters: params);
    return response.data;
  }

  Future<Map<String, dynamic>> listUsers({
    String? role,
    String? status,
    String? branch,
    int? year,
    int? semester,
    String? search,
    int page = 0,
    int size = 100,
  }) async {
    final params = <String, dynamic>{'page': page, 'size': size};
    if (role != null && role.isNotEmpty) params['role'] = role;
    if (status != null && status.isNotEmpty) params['status'] = status;
    if (branch != null && branch.isNotEmpty) params['branch'] = branch;
    if (year != null) params['year'] = year;
    if (semester != null) params['semester'] = semester;
    if (search != null && search.isNotEmpty) params['search'] = search;
    final response = await _dio.get('/admin/users', queryParameters: params);
    return response.data;
  }

  Future<Map<String, dynamic>> enrollStudents(String courseId, List<String> studentIds) async {
    final response = await _dio.post('/admin/courses/$courseId/enroll', data: {
      'studentIds': studentIds,
    });
    return response.data;
  }

  Future<List<Map<String, dynamic>>> listCourseStudents(String courseId) async {
    final response = await _dio.get('/admin/courses/$courseId/students');
    return List<Map<String, dynamic>>.from(response.data ?? []);
  }

  Future<void> unenrollStudent(String courseId, String studentId) async {
    await _dio.delete('/admin/courses/$courseId/enroll/$studentId');
  }

  Future<Map<String, dynamic>> getBulkEnrollPreview(String courseId) async {
    final response = await _dio.get('/admin/courses/$courseId/enroll-preview');
    return response.data;
  }

  Future<Map<String, dynamic>> bulkEnrollBranch(String courseId) async {
    final response = await _dio.post('/admin/courses/$courseId/enroll-branch');
    return response.data;
  }

  Future<Map<String, dynamic>> createUser({
    required String email,
    String? username,
    required String password,
    required String fullName,
    required String role,
    String? branch,
    String? section,
    String? rollNo,
    String? fatherName,
    String? employeeId,
    int? year,
    int? semester,
  }) async {
    final response = await _dio.post('/admin/users', data: {
      'email': email,
      if (username != null && username.isNotEmpty) 'username': username,
      'password': password,
      'fullName': fullName,
      'role': role,
      if (branch != null && branch.isNotEmpty) 'branch': branch,
      if (section != null && section.isNotEmpty) 'section': section,
      if (rollNo != null && rollNo.isNotEmpty) 'rollNo': rollNo,
      if (fatherName != null && fatherName.isNotEmpty) 'fatherName': fatherName,
      if (employeeId != null && employeeId.isNotEmpty) 'employeeId': employeeId,
      if (year != null) 'year': year,
      if (semester != null) 'semester': semester,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> updateUser(
    String userId, {
    String? fullName,
    String? username,
    String? email,
    String? branch,
    String? section,
    String? rollNo,
    String? fatherName,
    String? employeeId,
    int? year,
    int? semester,
  }) async {
    final response = await _dio.put('/admin/users/$userId', data: {
      if (fullName != null) 'fullName': fullName,
      if (username != null) 'username': username,
      if (email != null) 'email': email,
      if (branch != null) 'branch': branch,
      if (section != null) 'section': section,
      if (rollNo != null) 'rollNo': rollNo,
      if (fatherName != null) 'fatherName': fatherName,
      if (employeeId != null) 'employeeId': employeeId,
      if (year != null) 'year': year,
      if (semester != null) 'semester': semester,
    });
    return response.data;
  }

  Future<Map<String, dynamic>> setUserStatus(String userId, String status) async {
    final response = await _dio.patch('/admin/users/$userId/status', data: {'status': status});
    return response.data;
  }

  Future<void> deleteUser(String userId) async {
    await _dio.delete('/admin/users/$userId');
  }

  Future<Map<String, dynamic>> listPendingUsers({int page = 0}) async {
    final params = <String, dynamic>{'page': page, 'size': 50, 'status': 'PENDING'};
    final response = await _dio.get('/admin/users', queryParameters: params);
    return response.data;
  }

  Future<Map<String, dynamic>> approveUser(String userId) async {
    final response = await _dio.patch('/admin/users/$userId/approve');
    return response.data;
  }

  Future<void> rejectUser(String userId) async {
    await _dio.delete('/admin/users/$userId/reject');
  }

  Future<void> resetUserDevice(String userId) async {
    await _dio.delete('/admin/users/$userId/device');
  }

  Future<void> resetUserFace(String userId) async {
    await _dio.delete('/admin/users/$userId/face');
  }

  Future<void> resetUserPassword(String userId, String newPassword) async {
    await _dio.patch('/admin/users/$userId/password', data: {
      'newPassword': newPassword,
    });
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _dio.post('/auth/change-password', data: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
  }

  Future<Uint8List> downloadImportTemplate(String role) async {
    final response = await _dio.get<List<int>>(
      '/admin/users/import-template',
      queryParameters: {'role': role},
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  }

  Future<Map<String, dynamic>> importUsersExcel({
    required List<int> bytes,
    required String filename,
    required String role,
    String? defaultPassword,
  }) async {
    final formData = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: filename),
    });
    final params = <String, dynamic>{'role': role};
    if (defaultPassword != null && defaultPassword.trim().isNotEmpty) {
      params['defaultPassword'] = defaultPassword.trim();
    }
    final response = await _dio.post(
      '/admin/users/import',
      queryParameters: params,
      data: formData,
    );
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> getAdminStats() async {
    final response = await _dio.get('/admin/stats');
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> getCourseAttendanceMatrix(String courseId) async {
    final response = await _dio.get('/admin/courses/$courseId/attendance-matrix');
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Uint8List> downloadCourseAttendanceExcel(String courseId) async {
    final response = await _dio.get<List<int>>(
      '/admin/courses/$courseId/attendance-export',
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  }

  Future<List<Map<String, dynamic>>> getShortagesReport({
    double threshold = 75.0,
    String? branch,
  }) async {
    final params = <String, dynamic>{'threshold': threshold};
    if (branch != null && branch.isNotEmpty) params['branch'] = branch;
    final response = await _dio.get('/admin/reports/shortages', queryParameters: params);
    return List<Map<String, dynamic>>.from(response.data ?? []);
  }

  Future<Uint8List> downloadShortagesExcel({
    double threshold = 75.0,
    String? branch,
  }) async {
    final params = <String, dynamic>{'threshold': threshold};
    if (branch != null && branch.isNotEmpty) params['branch'] = branch;
    final response = await _dio.get<List<int>>(
      '/admin/reports/shortages/export',
      queryParameters: params,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  }

  Future<Map<String, dynamic>> getStudentDashboard() async {
    final response = await _dio.get('/scan/my-dashboard');
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> checkStudentLocation({
    required String sessionId,
    required double latitude,
    required double longitude,
  }) async {
    final response = await _dio.post('/scan/check-location', data: {
      'sessionId': sessionId,
      'latitude': latitude,
      'longitude': longitude,
    });
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> manualMarkAttendance({
    required String sessionId,
    required String studentId,
    required String status,
    String? notes,
  }) async {
    final response = await _dio.post('/review/manual-mark', data: {
      'sessionId': sessionId,
      'studentId': studentId,
      'status': status,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<List<Map<String, dynamic>>> getFacultyStudents({String? courseId}) async {
    final params = <String, dynamic>{};
    if (courseId != null && courseId.isNotEmpty) params['courseId'] = courseId;
    final response = await _dio.get('/faculty/students', queryParameters: params);
    return List<Map<String, dynamic>>.from(response.data ?? []);
  }

  Future<Map<String, dynamic>> getFacultyStudentDetail(String studentId) async {
    final response = await _dio.get('/faculty/students/$studentId');
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<void> unbindFacultyStudentDevice(String studentId, {String? deviceId}) async {
    final params = <String, dynamic>{};
    if (deviceId != null && deviceId.isNotEmpty) params['deviceId'] = deviceId;
    await _dio.delete('/faculty/students/$studentId/device', queryParameters: params);
  }

  Future<void> removeFacultyStudentFace(String studentId) async {
    await _dio.delete('/faculty/students/$studentId/face');
  }

  // ---- Profile & Profile Change Approvals ----

  Future<Map<String, dynamic>> getMyProfile() async {
    final response = await _dio.get('/profile/me');
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> updateMyProfile({
    String? fullName,
    String? username,
    String? fatherName,
    String? branch,
    String? section,
    String? rollNo,
    String? employeeId,
    int? year,
    int? semester,
    String? profilePhotoBase64,
    String? profilePhotoContentType,
    bool removeProfilePhoto = false,
  }) async {
    final response = await _dio.put('/profile/me', data: {
      if (fullName != null) 'fullName': fullName,
      if (username != null) 'username': username,
      if (fatherName != null) 'fatherName': fatherName,
      if (branch != null) 'branch': branch,
      if (section != null) 'section': section,
      if (rollNo != null) 'rollNo': rollNo,
      if (employeeId != null) 'employeeId': employeeId,
      if (year != null) 'year': year,
      if (semester != null) 'semester': semester,
      if (profilePhotoBase64 != null) 'profilePhotoBase64': profilePhotoBase64,
      if (profilePhotoContentType != null) 'profilePhotoContentType': profilePhotoContentType,
      if (removeProfilePhoto) 'removeProfilePhoto': true,
    });
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Uint8List?> _fetchPhotoBytes(
    String cacheKey,
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    if (_photoBytesCache.containsKey(cacheKey)) {
      return _photoBytesCache[cacheKey];
    }
    try {
      final response = await _dio.get<List<int>>(
        path,
        queryParameters: queryParameters,
        options: Options(responseType: ResponseType.bytes),
      );
      final data = response.data;
      final bytes = (data != null && data.isNotEmpty) ? Uint8List.fromList(data) : null;
      _photoBytesCache[cacheKey] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> getProfilePhotoBytes(String userId, {int? version}) =>
      _fetchPhotoBytes(
        'profile_${userId}_${version ?? 0}',
        '/profile/photo/$userId',
        queryParameters: version != null ? {'v': version} : null,
      );

  Future<Uint8List?> getPendingProfilePhotoBytes(String requestId) =>
      _fetchPhotoBytes(
        'pending_$requestId',
        '/profile/pending-photo/$requestId',
      );

  Future<Map<String, dynamic>> cancelMyProfileChange() async {
    final response = await _dio.delete('/profile/pending');
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<List<Map<String, dynamic>>> listAdminProfileChanges() async {
    final response = await _dio.get('/admin/profile-changes');
    return List<Map<String, dynamic>>.from(response.data ?? []);
  }

  Future<Map<String, dynamic>> approveAdminProfileChange(String requestId, {String? reviewNote}) async {
    final response = await _dio.post(
      '/admin/profile-changes/$requestId/approve',
      data: reviewNote != null ? {'reviewNote': reviewNote} : null,
    );
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> rejectAdminProfileChange(String requestId, {String? reviewNote}) async {
    final response = await _dio.post(
      '/admin/profile-changes/$requestId/reject',
      data: reviewNote != null ? {'reviewNote': reviewNote} : null,
    );
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<List<Map<String, dynamic>>> listFacultyProfileChanges() async {
    final response = await _dio.get('/faculty/profile-changes');
    return List<Map<String, dynamic>>.from(response.data ?? []);
  }

  Future<Map<String, dynamic>> approveFacultyProfileChange(String requestId, {String? reviewNote}) async {
    final response = await _dio.post(
      '/faculty/profile-changes/$requestId/approve',
      data: reviewNote != null ? {'reviewNote': reviewNote} : null,
    );
    return Map<String, dynamic>.from(response.data ?? {});
  }

  Future<Map<String, dynamic>> rejectFacultyProfileChange(String requestId, {String? reviewNote}) async {
    final response = await _dio.post(
      '/faculty/profile-changes/$requestId/reject',
      data: reviewNote != null ? {'reviewNote': reviewNote} : null,
    );
    return Map<String, dynamic>.from(response.data ?? {});
  }
}
