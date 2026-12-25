import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/erp_shell.dart';
import '../../auth/providers/auth_provider.dart';
import 'widgets/start_session_dialog.dart';

/// Direct route fallback (/faculty/sessions/create) wrapped cleanly inside the Faculty ERP shell.
class CreateSessionScreen extends ConsumerStatefulWidget {
  const CreateSessionScreen({super.key});

  @override
  ConsumerState<CreateSessionScreen> createState() => _CreateSessionScreenState();
}

class _CreateSessionScreenState extends ConsumerState<CreateSessionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _latController = TextEditingController(text: '28.6139');
  final _lonController = TextEditingController(text: '77.2090');
  final _radiusController = TextEditingController(text: '100');
  final _rotationController = TextEditingController(text: '10');

  String? _selectedCourseId;
  String? _resolvedBranch;
  String? _submitError;
  String? _courseError;
  bool _isLoading = false;
  bool _isLoadingCourses = false;
  bool _capturingLocation = false;
  List<Map<String, dynamic>> _courses = [];

  @override
  void initState() {
    super.initState();
    _resolvedBranch = ref.read(authStateProvider).branch;
    _loadCourses();
  }

  @override
  void dispose() {
    _latController.dispose();
    _lonController.dispose();
    _radiusController.dispose();
    _rotationController.dispose();
    super.dispose();
  }

  Future<void> _loadCourses() async {
    setState(() {
      _isLoadingCourses = true;
      _courseError = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final authState = ref.read(authStateProvider);
      final currentUserId = authState.userId;
      final isFaculty = authState.role == 'FACULTY';

      String? facultyBranch = authState.branch;
      if (isFaculty) {
        try {
          final me = await api.getMe();
          facultyBranch = me['branch'] as String? ?? facultyBranch;
        } catch (_) {}
      }

      final data = await api.listCourses(
        facultyId: isFaculty ? currentUserId : null,
        isActive: true,
        size: 100,
      );
      var list = List<Map<String, dynamic>>.from(data['content'] ?? [])
          .where((c) => c['isActive'] != false)
          .toList();

      if (isFaculty && currentUserId != null) {
        final targetBranch = facultyBranch?.trim().toUpperCase();
        list = list.where((c) {
          final isAssigned = c['facultyId'] == currentUserId;
          final courseBranch = (c['branch'] as String?)?.trim().toUpperCase();
          final isSameBranch = targetBranch != null &&
              targetBranch.isNotEmpty &&
              courseBranch == targetBranch;
          return isAssigned && isSameBranch;
        }).toList();
      }

      if (!mounted) return;
      setState(() {
        _resolvedBranch = facultyBranch;
        _courses = list;
        if (list.length == 1) {
          _selectedCourseId = list.first['id'] as String?;
        } else if (_selectedCourseId != null && !list.any((c) => c['id'] == _selectedCourseId)) {
          _selectedCourseId = null;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _courseError = 'Failed to load courses: $e');
    } finally {
      if (mounted) setState(() => _isLoadingCourses = false);
    }
  }

  Future<void> _useMyLocation() async {
    setState(() => _capturingLocation = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _submitError = 'Location permission denied.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (!mounted) return;
      setState(() {
        _latController.text = pos.latitude.toStringAsFixed(6);
        _lonController.text = pos.longitude.toStringAsFixed(6);
        _submitError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _submitError = 'Could not get location: $e');
    } finally {
      if (mounted) setState(() => _capturingLocation = false);
    }
  }

  Future<void> _createSession() async {
    if (!_formKey.currentState!.validate() || _selectedCourseId == null) return;
    setState(() {
      _isLoading = true;
      _submitError = null;
    });
    try {
      await ref.read(apiClientProvider).createSession(
        courseId: _selectedCourseId!,
        geofenceLat: double.parse(_latController.text.trim()),
        geofenceLon: double.parse(_lonController.text.trim()),
        geofenceRadiusMeters: int.parse(_radiusController.text.trim()),
        qrRotationSeconds: int.parse(_rotationController.text.trim()),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Live attendance session started!'), backgroundColor: AppTheme.successColor),
        );
        context.go('/faculty/sessions');
      }
    } catch (e) {
      var msg = 'Failed: $e';
      if (e is DioException && e.response?.data is Map) {
        final m = (e.response!.data as Map)['message'];
        if (m != null) msg = m.toString();
      }
      if (mounted) setState(() => _submitError = msg);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const navItems = [
      ErpNavItem(id: 'sessions', label: 'Lecture Sessions', icon: Icons.sensors_rounded),
      ErpNavItem(id: 'courses', label: 'My Courses & Matrix', icon: Icons.grid_on_rounded),
      ErpNavItem(id: 'review', label: 'Biometric Review', icon: Icons.rate_review_outlined),
    ];

    final compact = isMobileViewport(context);
    return ErpShell(
      portalTitle: 'Faculty Portal',
      breadcrumb: 'KIET SecureAttend Faculty / Start Attendance Session',
      pageTitle: compact ? 'Start Session' : 'Start Attendance Session',
      navItems: navItems,
      selectedNavId: 'sessions',
      onNavSelected: (_) => context.go('/faculty/sessions'),
      mobileHeaderActions: [
        IconButton(
          onPressed: () => context.go('/faculty/sessions'),
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.kietNavy, size: 21),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Back to Sessions',
        ),
      ],
      headerActions: [
        OutlinedButton.icon(
          onPressed: () => context.go('/faculty/sessions'),
          icon: const Icon(Icons.arrow_back_rounded, size: 16),
          label: const Text('Back to Sessions'),
        ),
      ],
      child: Center(
        child: SingleChildScrollView(
          padding: erpContentPadding(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Container(
              padding: EdgeInsets.all(compact ? 14 : 26),
              decoration: AppTheme.glassDecoration(radius: compact ? 14 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StartSessionFormBody(
                    formKey: _formKey,
                    courses: _courses,
                    selectedCourseId: _selectedCourseId,
                    resolvedBranch: _resolvedBranch,
                    isFaculty: ref.watch(authStateProvider).role == 'FACULTY',
                    isLoadingCourses: _isLoadingCourses,
                    capturingLocation: _capturingLocation,
                    courseError: _courseError,
                    submitError: _submitError,
                    latController: _latController,
                    lonController: _lonController,
                    radiusController: _radiusController,
                    rotationController: _rotationController,
                    onCourseChanged: (v) => setState(() => _selectedCourseId = v),
                    onRefreshCourses: _loadCourses,
                    onCaptureGps: _useMyLocation,
                    onPresetRadius: (r) => setState(() => _radiusController.text = r),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: () => context.go('/faculty/sessions'),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        onPressed: (_isLoading || _courses.isEmpty) ? null : _createSession,
                        style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(_isLoading ? 'Starting...' : 'Launch Live Session'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
