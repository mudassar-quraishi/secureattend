import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../core/api/api_client.dart';

class AuthState {
  final bool isLoggedIn;
  final String? userId;
  final String? email;
  final String? fullName;
  final String? role;
  final String? branch;
  final int? profilePhotoVersion;
  final bool isLoading;
  final bool isInitialized;
  final String? error;

  const AuthState({
    this.isLoggedIn = false,
    this.userId,
    this.email,
    this.fullName,
    this.role,
    this.branch,
    this.profilePhotoVersion,
    this.isLoading = false,
    this.isInitialized = false,
    this.error,
  });

  AuthState copyWith({
    bool? isLoggedIn,
    String? userId,
    String? email,
    String? fullName,
    String? role,
    String? branch,
    int? profilePhotoVersion,
    bool clearProfilePhoto = false,
    bool? isLoading,
    bool? isInitialized,
    String? error,
  }) {
    return AuthState(
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userId: userId ?? this.userId,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      role: role ?? this.role,
      branch: branch ?? this.branch,
      profilePhotoVersion:
          clearProfilePhoto ? null : (profilePhotoVersion ?? this.profilePhotoVersion),
      isLoading: isLoading ?? this.isLoading,
      isInitialized: isInitialized ?? this.isInitialized,
      error: error,
    );
  }
}

int? _parsePhotoVer(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw.toString());
}

class AuthNotifier extends StateNotifier<AuthState> {
  final ApiClient _apiClient;
  final FlutterSecureStorage _storage;

  AuthNotifier(this._apiClient, this._storage) : super(const AuthState()) {
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    try {
      final token = await _storage.read(key: 'access_token');
      final role = await _storage.read(key: 'user_role');
      final userId = await _storage.read(key: 'user_id');
      final email = await _storage.read(key: 'user_email');
      final fullName = await _storage.read(key: 'user_name');
      final branch = await _storage.read(key: 'user_branch');
      final photoVerStr = await _storage.read(key: 'user_photo_version');
      final photoVersion = _parsePhotoVer(photoVerStr);

      if (token != null && role != null) {
        state = state.copyWith(
          isLoggedIn: true,
          isInitialized: true,
          userId: userId,
          email: email,
          fullName: fullName,
          role: role,
          branch: branch,
          profilePhotoVersion: photoVersion,
        );

        // Refresh profile in background
        try {
          final me = await _apiClient.getMe();
          final currentBranch = me['branch'] as String?;
          final currentRole = me['role'] as String?;
          final currentPhotoVer = _parsePhotoVer(me['profilePhotoVersion']);
          if (currentBranch != null) {
            await _storage.write(key: 'user_branch', value: currentBranch);
          }
          if (currentRole != null && currentRole != role) {
            await _storage.write(key: 'user_role', value: currentRole);
          }
          if (currentPhotoVer != null) {
            await _storage.write(key: 'user_photo_version', value: '$currentPhotoVer');
          } else {
            await _storage.delete(key: 'user_photo_version');
          }
          state = state.copyWith(
            fullName: me['fullName'] as String?,
            role: currentRole ?? me['role'] as String?,
            branch: currentBranch,
            profilePhotoVersion: currentPhotoVer,
            clearProfilePhoto: currentPhotoVer == null,
          );
        } on DioException catch (e) {
          if (e.response?.statusCode == 401 || e.response?.statusCode == 403) {
            await logout();
          }
        } catch (_) {}
      }
    } catch (_) {
      // Ignore storage plugin failures in non-browser unit tests.
    } finally {
      if (!state.isInitialized) {
        state = state.copyWith(isInitialized: true);
      }
    }
  }

  Future<bool> login(String email, String password) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final data = await _apiClient.login(email: email, password: password);
      final user = data['user'];

      await _storage.write(key: 'user_id', value: user['id']);
      await _storage.write(key: 'user_email', value: user['email']);
      await _storage.write(key: 'user_name', value: user['fullName']);
      await _storage.write(key: 'user_role', value: user['role']);
      if (user['branch'] != null) {
        await _storage.write(key: 'user_branch', value: user['branch']);
      }
      final loginPhotoVer = _parsePhotoVer(user['profilePhotoVersion']);
      if (loginPhotoVer != null) {
        await _storage.write(key: 'user_photo_version', value: '$loginPhotoVer');
      } else {
        await _storage.delete(key: 'user_photo_version');
      }

      state = state.copyWith(
        isLoggedIn: true,
        userId: user['id'],
        email: user['email'],
        fullName: user['fullName'],
        role: user['role'],
        branch: user['branch'],
        profilePhotoVersion: loginPhotoVer,
        clearProfilePhoto: loginPhotoVer == null,
        isLoading: false,
      );
      return true;
    } catch (e) {
      // Check if the error is an account-pending 403
      String errorMessage = 'Login failed. Please check your credentials.';
      if (e is DioException && e.response?.statusCode == 403) {
        final errorCode = e.response?.data?['error'] as String?;
        if (errorCode == 'ACCOUNT_PENDING') {
          errorMessage = 'Your account is pending admin approval. Please check back later.';
        }
      }
      state = state.copyWith(
        isLoading: false,
        error: errorMessage,
      );
      return false;
    }
  }

  Future<bool> register({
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
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _apiClient.register(
        email: email,
        username: username,
        password: password,
        fullName: fullName,
        role: role,
        branch: branch,
        section: section,
        rollNo: rollNo,
        fatherName: fatherName,
        employeeId: employeeId,
        year: year,
        semester: semester,
      );
      state = state.copyWith(isLoading: false);
      return true;
    } catch (e) {
      String errorMsg = 'Registration failed. Email or username may already be registered.';
      if (e is DioException && e.response?.data != null) {
        final data = e.response?.data;
        if (data is Map && data['message'] != null) {
          errorMsg = data['message'].toString();
        }
      }
      state = state.copyWith(
        isLoading: false,
        error: errorMsg,
      );
      return false;
    }
  }

  Future<void> applyUserProfile(Map<String, dynamic> user) async {
    final nextName = user['fullName'] as String?;
    final nextRole = user['role'] as String?;
    final nextBranch = user['branch'] as String?;
    final hasPhotoField = user.containsKey('profilePhotoVersion');
    final nextPhotoVer = _parsePhotoVer(user['profilePhotoVersion']);
    if (nextName != null) {
      await _storage.write(key: 'user_name', value: nextName);
    }
    if (nextRole != null) {
      await _storage.write(key: 'user_role', value: nextRole);
    }
    if (nextBranch != null) {
      await _storage.write(key: 'user_branch', value: nextBranch);
    }
    if (hasPhotoField) {
      if (nextPhotoVer != null) {
        await _storage.write(key: 'user_photo_version', value: '$nextPhotoVer');
      } else {
        await _storage.delete(key: 'user_photo_version');
      }
    }
    state = state.copyWith(
      fullName: nextName ?? state.fullName,
      role: nextRole ?? state.role,
      branch: nextBranch ?? state.branch,
      profilePhotoVersion: hasPhotoField ? nextPhotoVer : state.profilePhotoVersion,
      clearProfilePhoto: hasPhotoField && nextPhotoVer == null,
    );
  }

  Future<void> logout() async {
    state = const AuthState(isInitialized: true);
    await _apiClient.logout();
    await _storage.deleteAll();
  }
}

final authStateProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  const storage = FlutterSecureStorage();
  return AuthNotifier(apiClient, storage);
});
