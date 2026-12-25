import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/file_download_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/erp_shell.dart';
import '../../auth/providers/auth_provider.dart';
import '../../session/presentation/widgets/faculty_students_view.dart';
import '../../shared/attendance_matrix_dialog.dart';
import 'widgets/admin_erp_views.dart';
import 'widgets/admin_form_dialogs.dart';
import 'widgets/excel_import_dialog.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() =>
      _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _pendingUsers = [];
  List<Map<String, dynamic>> _pendingProfileChanges = [];
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _shortages = [];
  Map<String, dynamic>? _stats;
  bool _isLoadingCourses = true;
  bool _isLoadingUsers = true;
  String _selectedNav = 'overview';

  // Filter states
  String _courseSearch = '';
  String? _courseBranchFilter;

  final _studentSearchController = TextEditingController();
  String _studentSearchQuery = '';
  String _studentStatusFilter = 'ALL';
  String? _studentBranchFilter;
  int? _studentYearFilter;
  int? _studentSemesterFilter;

  final _facultySearchController = TextEditingController();
  String _facultySearchQuery = '';
  String _facultyStatusFilter = 'ALL';
  String? _facultyBranchFilter;

  double _shortageThreshold = 75.0;
  String? _shortageBranchFilter;

  static const List<String> _branches = [
    'CSE',
    'CS',
    'CSE-AI',
    'CSE-AIML',
    'IT',
    'ECE',
    'EN',
    'ME',
    'CE',
    'MCA',
    'MTech',
  ];

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  @override
  void dispose() {
    _studentSearchController.dispose();
    _facultySearchController.dispose();
    super.dispose();
  }

  Future<void> _refreshAll() async {
    await Future.wait([
      _loadCourses(),
      _loadUsers(),
      _loadPendingUsers(),
      _loadStatsAndExtras(),
    ]);
  }

  void _showLoadError(String label, Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Failed to load $label: $error'),
        backgroundColor: AppTheme.errorColor,
      ),
    );
  }

  Future<void> _loadCourses() async {
    setState(() => _isLoadingCourses = true);
    try {
      final data = await ref.read(apiClientProvider).listCourses(size: 500);
      setState(() {
        _courses = List<Map<String, dynamic>>.from(data['content'] ?? []);
        _isLoadingCourses = false;
      });
    } catch (e) {
      setState(() => _isLoadingCourses = false);
      _showLoadError('courses', e);
    }
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoadingUsers = true);
    try {
      final data = await ref.read(apiClientProvider).listUsers(size: 500);
      setState(() {
        _users = List<Map<String, dynamic>>.from(data['content'] ?? []);
        _isLoadingUsers = false;
      });
    } catch (e) {
      setState(() => _isLoadingUsers = false);
      _showLoadError('users', e);
    }
  }

  Future<void> _loadPendingUsers() async {
    try {
      final api = ref.read(apiClientProvider);
      final results = await Future.wait([
        api.listPendingUsers(),
        api.listAdminProfileChanges(),
      ]);
      if (!mounted) return;
      final data = results[0] as Map<String, dynamic>;
      final changes = results[1] as List<Map<String, dynamic>>;
      setState(() {
        _pendingUsers = List<Map<String, dynamic>>.from(data['content'] ?? []);
        _pendingProfileChanges = changes;
      });
    } catch (e) {
      _showLoadError('pending approvals', e);
    }
  }

  Future<void> _loadStatsAndExtras() async {
    try {
      final api = ref.read(apiClientProvider);
      final results = await Future.wait([
        api.getAdminStats(),
        api.listSessions(),
        api.getShortagesReport(
            threshold: _shortageThreshold, branch: _shortageBranchFilter),
      ]);
      if (mounted) {
        setState(() {
          _stats = results[0] as Map<String, dynamic>;
          _sessions = List<Map<String, dynamic>>.from(
              (results[1] as Map<String, dynamic>)['content'] ?? []);
          _shortages = results[2] as List<Map<String, dynamic>>;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadShortagesOnly() async {
    try {
      final items = await ref.read(apiClientProvider).getShortagesReport(
            threshold: _shortageThreshold,
            branch: _shortageBranchFilter,
          );
      if (mounted) setState(() => _shortages = items);
    } catch (e) {
      _showLoadError('shortage report', e);
    }
  }

  Future<void> _downloadSampleTemplate(String role) async {
    try {
      final bytes =
          await ref.read(apiClientProvider).downloadImportTemplate(role);
      final filename = role == 'STUDENT'
          ? 'student_import_template.xlsx'
          : 'faculty_import_template.xlsx';
      final msg = await saveFileBytes(
        bytes,
        filename,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.successColor),
        );
      }
    } catch (e) {
      _showLoadError('sample Excel', e);
    }
  }

  void _openExcelImport(String role) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => ExcelImportDialog(
        role: role,
        onImported: () {
          _loadUsers();
          _loadStatsAndExtras();
        },
      ),
    );
  }

  Future<void> _exportShortagesExcel() async {
    try {
      final bytes = await ref.read(apiClientProvider).downloadShortagesExcel(
            threshold: _shortageThreshold,
            branch: _shortageBranchFilter,
          );
      final msg = await saveFileBytes(
        bytes,
        'attendance_shortages_below_${_shortageThreshold.toInt()}pct.xlsx',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.successColor),
        );
      }
    } catch (e) {
      _showLoadError('shortages export', e);
    }
  }

  Future<void> _resetUserDevice(Map<String, dynamic> user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Bound Hardware Device'),
        content: Text(
          'Unbind the currently registered phone for ${user['fullName']}? They will be able to bind a new phone during their next setup.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset Device'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).resetUserDevice(user['id'] as String);
      await _loadUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Device binding reset for ${user['fullName']}.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      _showLoadError('device reset', e);
    }
  }

  Future<void> _resetUserFace(Map<String, dynamic> user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Face Embedding'),
        content: Text(
          'Remove the stored face embedding and enrolled reference photo for ${user['fullName']}?\n\nThey will be required to enroll their face again before marking attendance.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove Face'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).resetUserFace(user['id'] as String);
      await _loadUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Face embedding removed for ${user['fullName']}.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(friendlyAdminErrorMessage(e)),
              backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _resetUserPassword(Map<String, dynamic> user) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset Password — ${user['fullName']}'),
        content: Form(
          key: formKey,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: TextFormField(
              controller: ctrl,
              obscureText: true,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) {
                if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
              },
              decoration: const InputDecoration(
                  labelText: 'New Password (min 8 chars)'),
              validator: (v) =>
                  (v == null || v.length < 8) ? 'At least 8 characters' : null,
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: const Text('Update Password'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ref
            .read(apiClientProvider)
            .resetUserPassword(user['id'] as String, ctrl.text);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Password updated for ${user['fullName']}.'),
              backgroundColor: AppTheme.successColor,
            ),
          );
        }
      } catch (e) {
        _showLoadError('password reset', e);
      }
    }
    ctrl.dispose();
  }

  void _showCourseMatrix(Map<String, dynamic> course) {
    showDialog(
      context: context,
      builder: (_) => AttendanceMatrixDialog(
        courseId: course['id'] as String,
        courseCode: course['code'] as String? ?? '',
        courseName: course['name'] as String? ?? '',
      ),
    );
  }

  Future<void> _approveUser(Map<String, dynamic> user) async {
    try {
      await ref.read(apiClientProvider).approveUser(user['id'] as String);
      await Future.wait([_loadPendingUsers(), _loadUsers()]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${user['fullName']} approved successfully!'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _approveProfileChange(Map<String, dynamic> req) async {
    try {
      await ref.read(apiClientProvider).approveAdminProfileChange(req['id'] as String);
      await Future.wait([_loadPendingUsers(), _loadUsers()]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Approved profile update for ${req['userFullName']}.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      _showLoadError('profile approval', e);
    }
  }

  Future<void> _rejectProfileChange(Map<String, dynamic> req) async {
    try {
      await ref.read(apiClientProvider).rejectAdminProfileChange(req['id'] as String);
      await _loadPendingUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Rejected profile update for ${req['userFullName']}.'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      _showLoadError('profile rejection', e);
    }
  }

  Future<void> _rejectUser(Map<String, dynamic> user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Registration'),
        content: Text(
          'Reject and delete the account for "${user['fullName']}" (${user['email']})? This cannot be undone.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.errorColor,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reject & Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(apiClientProvider).rejectUser(user['id'] as String);
      await _loadPendingUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('${user['fullName']} registration has been rejected.'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  // ── Stats ──────────────────────────────────────────────────────────────────
  int get _studentCount => _users
      .where((u) => u['role'] == 'STUDENT' && u['status'] == 'ACTIVE')
      .length;
  int get _facultyCount => _users
      .where((u) => u['role'] == 'FACULTY' && u['status'] == 'ACTIVE')
      .length;

  // ── Create Course Dialog ───────────────────────────────────────────────────
  void _showCreateCourseDialog() {
    final facultyList = _users
        .where((u) => u['role'] == 'FACULTY' && u['status'] == 'ACTIVE')
        .toList();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AdminCourseFormDialog(
        facultyUsers: facultyList,
        branches: _branches,
        onSaved: () {
          _loadCourses();
          _loadStatsAndExtras();
        },
      ),
    );
  }

  // ── Edit Course Dialog ─────────────────────────────────────────────────────
  void _showEditCourseDialog(Map<String, dynamic> course) {
    final facultyList = _users
        .where((u) => u['role'] == 'FACULTY' && u['status'] == 'ACTIVE')
        .toList();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AdminCourseFormDialog(
        existingCourse: course,
        facultyUsers: facultyList,
        branches: _branches,
        onSaved: () {
          _loadCourses();
          _loadStatsAndExtras();
        },
      ),
    );
  }

  // ── Delete Course ──────────────────────────────────────────────────────────
  Future<void> _deleteCourse(Map<String, dynamic> course) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: AppTheme.errorColor, size: 24),
            SizedBox(width: 10),
            Text('Delete Course'),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "${course['code']} — ${course['name']}"?\n\nAll student enrollments and session history for this course will be affected. This action cannot be undone.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Course'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await ref.read(apiClientProvider).deleteCourse(course['id'] as String);
      _loadCourses();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Course ${course['code']} deleted!'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(friendlyAdminErrorMessage(e)),
              backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  // ── Edit User Dialog ───────────────────────────────────────────────────────
  void _showEditUserDialog(Map<String, dynamic> user) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AdminUserFormDialog(
        initialRole: (user['role'] as String? ?? 'STUDENT').toUpperCase(),
        lockRole: true,
        existingUser: user,
        branches: _branches,
        onSaved: () {
          _loadUsers();
          _loadStatsAndExtras();
        },
      ),
    );
  }

  // ── Toggle User Status (Activate / Deactivate) ──────────────────────────────
  Future<void> _toggleUserStatus(Map<String, dynamic> user) async {
    final currentStatus = user['status'] as String? ?? 'ACTIVE';
    final newStatus = currentStatus == 'ACTIVE' ? 'DEACTIVATED' : 'ACTIVE';

    if (newStatus == 'DEACTIVATED') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.block_outlined,
                  color: AppTheme.warningColor, size: 24),
              SizedBox(width: 10),
              Text('Deactivate User'),
            ],
          ),
          content: Text(
            'Deactivate account for "${user['fullName']}" (${user['email']})?\n\nThis user will be immediately blocked from logging in or conducting attendance sessions.',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.warningColor,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Deactivate'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    try {
      await ref
          .read(apiClientProvider)
          .setUserStatus(user['id'] as String, newStatus);
      _loadUsers();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('User ${user['fullName']} is now $newStatus'),
            backgroundColor: newStatus == 'ACTIVE'
                ? AppTheme.successColor
                : AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(friendlyAdminErrorMessage(e)),
              backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  // ── Confirm Delete User ────────────────────────────────────────────────────
  Future<void> _confirmDeleteUser(Map<String, dynamic> user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: AppTheme.errorColor, size: 24),
            SizedBox(width: 10),
            Text('Permanently Delete User'),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "${user['fullName']}" (${user['email']})?\n\nAll face biometric data, device registrations, and enrollments will be permanently removed. This action CANNOT be undone.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await ref.read(apiClientProvider).deleteUser(user['id'] as String);
      await Future.wait([_loadUsers(), _loadPendingUsers()]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${user['fullName']} deleted successfully.'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(friendlyAdminErrorMessage(e)),
              backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  // ── Create User / Admin Dialog ─────────────────────────────────────────────
  void _showCreateUserDialog(
      {String initialRole = 'STUDENT', bool lockRole = true}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AdminUserFormDialog(
        initialRole: initialRole,
        lockRole: lockRole,
        branches: _branches,
        onSaved: () {
          _loadUsers();
          _loadStatsAndExtras();
        },
      ),
    );
  }

  // ── Enroll Students Dialog ─────────────────────────────────────────────────
  void _showEnrollDialog(Map<String, dynamic> course) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _CourseEnrollmentDialog(
        course: course,
        allUsers: _users,
        onEnrollmentChanged: _loadCourses,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final pendingCount = _pendingUsers.length + _pendingProfileChanges.length;

    final navItems = [
      const ErpNavItem(
        id: 'overview',
        label: 'Overview',
        icon: Icons.dashboard_outlined,
      ),
      ErpNavItem(
        id: 'courses',
        label: 'Courses',
        icon: Icons.menu_book_outlined,
        badge: '${_courses.length}',
      ),
      ErpNavItem(
        id: 'students',
        label: 'Students',
        icon: Icons.school_outlined,
        badge: '$_studentCount',
      ),
      ErpNavItem(
        id: 'faculty',
        label: 'Faculty',
        icon: Icons.badge_outlined,
        badge: '$_facultyCount',
      ),
      ErpNavItem(
        id: 'approvals',
        label: 'Approvals & Admins',
        icon: Icons.verified_user_outlined,
        badge: pendingCount > 0 ? '$pendingCount' : null,
        badgeColor: AppTheme.kietOrange,
      ),
      ErpNavItem(
        id: 'sessions',
        label: 'Sessions Oversight',
        icon: Icons.sensors_outlined,
        badge: _sessions.where((s) => s['status'] == 'ACTIVE').isNotEmpty
            ? '${_sessions.where((s) => s['status'] == 'ACTIVE').length} Live'
            : null,
        badgeColor: AppTheme.successColor,
      ),
      ErpNavItem(
        id: 'shortages',
        label: 'Shortages (<75%)',
        icon: Icons.analytics_outlined,
        badge: _shortages.isNotEmpty ? '${_shortages.length}' : null,
        badgeColor: AppTheme.errorColor,
      ),
    ];

    final currentMeta = navItems.firstWhere(
      (n) => n.id == _selectedNav,
      orElse: () => navItems.first,
    );

    final compact = isMobileViewport(context);
    return ErpShell(
      portalTitle: 'Admin Portal',
      breadcrumb: 'KIET SecureAttend / ${currentMeta.label}',
      pageTitle: compact
          ? switch (_selectedNav) {
              'approvals' => 'Approvals',
              'sessions' => 'Sessions',
              'shortages' => 'Shortages',
              _ => currentMeta.label,
            }
          : currentMeta.label,
      navItems: navItems,
      selectedNavId: _selectedNav,
      onNavSelected: (id) => setState(() => _selectedNav = id),
      headerActions: [
        IconButton(
          onPressed: _refreshAll,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy),
          tooltip: 'Refresh Data',
        ),
      ],
      child: _buildCurrentErpPage(authState.userId),
    );
  }

  Widget _buildCurrentErpPage(String? currentUserId) {
    switch (_selectedNav) {
      case 'courses':
        return AdminCoursesView(
          courses: _courses,
          loading: _isLoadingCourses,
          search: _courseSearch,
          branchFilter: _courseBranchFilter,
          branches: _branches,
          onSearchChanged: (v) => setState(() => _courseSearch = v),
          onBranchChanged: (v) => setState(() => _courseBranchFilter = v),
          onCreateCourse: _showCreateCourseDialog,
          onRefresh: _loadCourses,
          onEnroll: _showEnrollDialog,
          onMatrix: _showCourseMatrix,
          onEdit: _showEditCourseDialog,
          onDelete: _deleteCourse,
        );
      case 'students':
        return AdminDirectoryView(
          role: 'STUDENT',
          users: _users,
          courses: _courses,
          currentUserId: currentUserId,
          loading: _isLoadingUsers,
          searchController: _studentSearchController,
          searchQuery: _studentSearchQuery,
          branchFilter: _studentBranchFilter,
          yearFilter: _studentYearFilter,
          semesterFilter: _studentSemesterFilter,
          statusFilter: _studentStatusFilter,
          branches: _branches,
          onSearchChanged: (v) => setState(() => _studentSearchQuery = v),
          onBranchChanged: (v) => setState(() => _studentBranchFilter = v),
          onYearChanged: (v) => setState(() => _studentYearFilter = v),
          onSemesterChanged: (v) => setState(() => _studentSemesterFilter = v),
          onStatusChanged: (v) => setState(() => _studentStatusFilter = v),
          onRefresh: _loadUsers,
          onDownloadTemplate: () => _downloadSampleTemplate('STUDENT'),
          onImportExcel: () => _openExcelImport('STUDENT'),
          onCreateUser: () => _showCreateUserDialog(initialRole: 'STUDENT'),
          onEdit: _showEditUserDialog,
          onInspectStudent: (u) => FacultyStudentDetailDialog.show(
            context,
            studentId: u['id'] as String,
            initialSummary: u,
            onDeviceChanged: _loadUsers,
          ),
          onResetPassword: _resetUserPassword,
          onResetDevice: _resetUserDevice,
          onResetFace: _resetUserFace,
          onToggleStatus: _toggleUserStatus,
          onDelete: _confirmDeleteUser,
        );
      case 'faculty':
        return AdminDirectoryView(
          role: 'FACULTY',
          users: _users,
          courses: _courses,
          currentUserId: currentUserId,
          loading: _isLoadingUsers,
          searchController: _facultySearchController,
          searchQuery: _facultySearchQuery,
          branchFilter: _facultyBranchFilter,
          statusFilter: _facultyStatusFilter,
          branches: _branches,
          onSearchChanged: (v) => setState(() => _facultySearchQuery = v),
          onBranchChanged: (v) => setState(() => _facultyBranchFilter = v),
          onStatusChanged: (v) => setState(() => _facultyStatusFilter = v),
          onRefresh: _loadUsers,
          onDownloadTemplate: () => _downloadSampleTemplate('FACULTY'),
          onImportExcel: () => _openExcelImport('FACULTY'),
          onCreateUser: () => _showCreateUserDialog(initialRole: 'FACULTY'),
          onEdit: _showEditUserDialog,
          onResetPassword: _resetUserPassword,
          onResetDevice: _resetUserDevice,
          onToggleStatus: _toggleUserStatus,
          onDelete: _confirmDeleteUser,
        );
      case 'approvals':
        final admins = _users.where((u) => u['role'] == 'ADMIN').toList();
        return AdminApprovalsView(
          pendingUsers: _pendingUsers,
          pendingProfileChanges: _pendingProfileChanges,
          adminUsers: admins,
          currentUserId: currentUserId,
          onApprove: _approveUser,
          onReject: _rejectUser,
          onApproveProfileChange: _approveProfileChange,
          onRejectProfileChange: _rejectProfileChange,
          onCreateAdmin: () => _showCreateUserDialog(initialRole: 'ADMIN'),
          onEditAdmin: _showEditUserDialog,
          onResetPassword: _resetUserPassword,
        );
      case 'sessions':
        return AdminSessionsView(
          sessions: _sessions,
          onRefresh: _loadStatsAndExtras,
        );
      case 'shortages':
        return AdminShortagesView(
          shortages: _shortages,
          threshold: _shortageThreshold,
          branchFilter: _shortageBranchFilter,
          branches: _branches,
          onThresholdChanged: (t) {
            setState(() => _shortageThreshold = t);
            _loadShortagesOnly();
          },
          onBranchChanged: (b) {
            setState(() => _shortageBranchFilter = b);
            _loadShortagesOnly();
          },
          onExportExcel: _exportShortagesExcel,
        );
      case 'overview':
      default:
        return AdminOverviewView(
          courses: _courses,
          users: _users,
          pendingUsers: _pendingUsers,
          sessions: _sessions,
          stats: _stats,
          onNavigate: (id) => setState(() => _selectedNav = id),
          onApproveUser: _approveUser,
          onRejectUser: _rejectUser,
        );
    }
  }
}

// ─── Course Enrollment Eligibility Filter ────────────────────────────────────
/// Returns only ACTIVE students matching the course's branch (case-insensitive),
/// year, semester, and section (case-insensitive). Returns empty if any cohort field is missing on the course.
List<Map<String, dynamic>> filterEligibleStudentsForCourse(
  List<Map<String, dynamic>> allUsers,
  Map<String, dynamic> course,
) {
  final targetBranch = (course['branch'] as String?)?.trim().toLowerCase();
  final courseYear = (course['year'] as num?)?.toInt();
  final courseSemester = (course['semester'] as num?)?.toInt();
  final targetSection = (course['section'] as String?)?.trim().toLowerCase();
  if (targetBranch == null ||
      targetBranch.isEmpty ||
      courseYear == null ||
      courseSemester == null ||
      targetSection == null ||
      targetSection.isEmpty) {
    return const [];
  }

  return allUsers.where((u) {
    final isStudent = u['role'] == 'STUDENT';
    final isActive = u['status'] == 'ACTIVE';
    final studentBranch = (u['branch'] as String?)?.trim().toLowerCase();
    final studentYear = (u['year'] as num?)?.toInt();
    final studentSemester = (u['semester'] as num?)?.toInt();
    final studentSection = (u['section'] as String?)?.trim().toLowerCase();
    return isStudent &&
        isActive &&
        studentBranch == targetBranch &&
        studentYear == courseYear &&
        studentSemester == courseSemester &&
        studentSection == targetSection;
  }).toList();
}

// ─── Comprehensive Course Enrollment & Enrolled Students Dialog ───────────────
class _CourseEnrollmentDialog extends ConsumerStatefulWidget {
  final Map<String, dynamic> course;
  final List<Map<String, dynamic>> allUsers;
  final VoidCallback onEnrollmentChanged;

  const _CourseEnrollmentDialog({
    required this.course,
    required this.allUsers,
    required this.onEnrollmentChanged,
  });

  @override
  ConsumerState<_CourseEnrollmentDialog> createState() =>
      _CourseEnrollmentDialogState();
}

class _CourseEnrollmentDialogState
    extends ConsumerState<_CourseEnrollmentDialog>
    with SingleTickerProviderStateMixin {
  late TabController _dialogTabController;
  List<Map<String, dynamic>> _enrolledStudents = [];
  bool _isLoadingEnrolled = true;
  String? _errorMessage;

  final Set<String> _selectedStudentIds = {};
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _dialogTabController = TabController(length: 2, vsync: this);
    _loadEnrolledStudents();
  }

  @override
  void dispose() {
    _dialogTabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadEnrolledStudents() async {
    setState(() {
      _isLoadingEnrolled = true;
      _errorMessage = null;
    });
    try {
      final list = await ref
          .read(apiClientProvider)
          .listCourseStudents(widget.course['id'] as String);
      if (mounted) {
        setState(() {
          _enrolledStudents = list;
          _isLoadingEnrolled = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoadingEnrolled = false;
        });
      }
    }
  }

  Future<void> _unenrollStudent(Map<String, dynamic> student) async {
    final name = student['fullName'] as String? ?? 'this student';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.person_remove_outlined,
                color: AppTheme.errorColor, size: 24),
            SizedBox(width: 10),
            Text('Remove Student'),
          ],
        ),
        content: Text(
          'Remove "$name" from "${widget.course['code']} — ${widget.course['name']}"?\n\nThis student will no longer be eligible to mark attendance for this course.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorColor,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove Student'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await ref.read(apiClientProvider).unenrollStudent(
            widget.course['id'] as String,
            student['id'] as String,
          );
      setState(() {
        _enrolledStudents.removeWhere((s) => s['id'] == student['id']);
      });
      widget.onEnrollmentChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$name removed from course.'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _enrollSelectedStudents() async {
    if (_selectedStudentIds.isEmpty) return;
    try {
      final res = await ref.read(apiClientProvider).enrollStudents(
            widget.course['id'] as String,
            _selectedStudentIds.toList(),
          );
      final enrolled = res['enrolled'] ?? _selectedStudentIds.length;
      setState(() {
        _selectedStudentIds.clear();
      });
      await _loadEnrolledStudents();
      widget.onEnrollmentChanged();
      _dialogTabController.animateTo(0); // Switch to enrolled tab

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$enrolled student(s) successfully enrolled!'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _showBulkEnrollBranchConfirmation() async {
    final branch = widget.course['branch'] as String?;
    final courseYear = (widget.course['year'] as num?)?.toInt();
    final courseSemester = (widget.course['semester'] as num?)?.toInt();
    final courseSection = (widget.course['section'] as String?)?.trim();
    if (branch == null ||
        branch.trim().isEmpty ||
        courseYear == null ||
        courseSemester == null ||
        courseSection == null ||
        courseSection.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Course must have branch, year, semester, and section assigned. Edit the course first.'),
          backgroundColor: AppTheme.warningColor,
        ),
      );
      return;
    }

    final cohortLabel = '$branch • Year $courseYear • Sem $courseSemester • Sec $courseSection';

    try {
      final preview = await ref
          .read(apiClientProvider)
          .getBulkEnrollPreview(widget.course['id'] as String);

      final total = preview['totalBranchStudents'] ?? 0;
      final already = preview['alreadyEnrolledCount'] ?? 0;
      final newCount = preview['newToEnrollCount'] ?? 0;

      if (!mounted) return;

      if (newCount == 0) {
        await showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Row(
              children: [
                Icon(Icons.check_circle_outline,
                    color: AppTheme.successColor, size: 24),
                SizedBox(width: 10),
                Text('All Students Enrolled'),
              ],
            ),
            content: Text(
              'All $total active students matching "$cohortLabel" are already enrolled in this course.',
            ),
            actions: [
              ElevatedButton(
                  onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
            ],
          ),
        );
        return;
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.group_add_outlined,
                  color: AppTheme.primaryColor, size: 24),
              const SizedBox(width: 10),
              Expanded(child: Text('Bulk Enroll $branch (Yr $courseYear • Sem $courseSemester • Sec $courseSection)')),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Enroll all active students matching "$cohortLabel" into "${widget.course['code']} — ${widget.course['name']}"?',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    _previewRow('Total Active ($cohortLabel)', '$total'),
                    const Divider(height: 12),
                    _previewRow('Already Enrolled', '$already'),
                    const Divider(height: 12),
                    _previewRow('New to be Enrolled', '$newCount',
                        isHighlight: true),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Existing enrollments will not be duplicated. You can still remove individual students later.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Enroll $newCount Students'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;

      final res = await ref
          .read(apiClientProvider)
          .bulkEnrollBranch(widget.course['id'] as String);

      final enrolled = res['enrolledCount'] ?? 0;
      await _loadEnrolledStudents();
      widget.onEnrollmentChanged();
      _dialogTabController.animateTo(0);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                '$enrolled students matching "$cohortLabel" enrolled successfully!'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Widget _previewRow(String label, String value, {bool isHighlight = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 13,
                color: isHighlight ? AppTheme.primaryColor : null)),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: isHighlight ? AppTheme.primaryColor : null,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final courseCode = widget.course['code'] as String? ?? '';
    final courseName = widget.course['name'] as String? ?? '';
    final branch = widget.course['branch'] as String?;
    final courseYear = (widget.course['year'] as num?)?.toInt();
    final courseSemester = (widget.course['semester'] as num?)?.toInt();
    final courseSection = (widget.course['section'] as String?)?.trim();
    final hasCohort = branch != null &&
        branch.trim().isNotEmpty &&
        courseYear != null &&
        courseSemester != null &&
        courseSection != null &&
        courseSection.isNotEmpty;
    final enrolledIds = _enrolledStudents.map((s) => s['id'] as String).toSet();

    // Only active students matching the exact branch, year, and semester of the course
    final allStudents = filterEligibleStudentsForCourse(widget.allUsers, widget.course);

    final q = _searchQuery.toLowerCase();
    final filteredAvailableStudents = allStudents.where((s) {
      final name = (s['fullName'] as String? ?? '').toLowerCase();
      final email = (s['email'] as String? ?? '').toLowerCase();
      final roll = (s['rollNo'] as String? ?? '').toLowerCase();
      final sBranch = (s['branch'] as String? ?? '').toLowerCase();
      return q.isEmpty ||
          name.contains(q) ||
          email.contains(q) ||
          roll.contains(q) ||
          sBranch.contains(q);
    }).toList();

    final compact = isMobileViewport(context);
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(horizontal: compact ? 10 : 24, vertical: compact ? 14 : 24),
      titlePadding: EdgeInsets.fromLTRB(compact ? 14 : 20, compact ? 14 : 20, compact ? 14 : 20, 0),
      contentPadding: EdgeInsets.fromLTRB(compact ? 14 : 20, 12, compact ? 14 : 20, 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(compact ? 16 : 20)),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.school_outlined,
                    color: AppTheme.primaryColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$courseCode — $courseName',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 17),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (branch != null && branch.trim().isNotEmpty) 'Branch: $branch',
                        if (courseYear != null) 'Year $courseYear',
                        if (courseSemester != null) 'Sem $courseSemester',
                        if (courseSection != null && courseSection.isNotEmpty) 'Sec $courseSection',
                        'Course Enrollment Management',
                      ].join(' • '),
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Bulk Enroll from Matching Cohort Button (if branch, year, semester & section assigned)
          if (hasCohort) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _showBulkEnrollBranchConfirmation,
                icon: const Icon(Icons.group_add_outlined, size: 18),
                label: Text(
                  'Enroll All Eligible ($branch • Yr $courseYear • Sem $courseSemester • Sec $courseSection)',
                  overflow: TextOverflow.ellipsis,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      AppTheme.primaryColor.withValues(alpha: 0.12),
                  foregroundColor: AppTheme.primaryColor,
                  elevation: 0,
                  padding:
                      const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                        color: AppTheme.primaryColor.withValues(alpha: 0.3)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Tabs
          TabBar(
            controller: _dialogTabController,
            labelColor: AppTheme.primaryColor,
            unselectedLabelColor: Colors.grey,
            indicatorColor: AppTheme.primaryColor,
            tabs: [
              Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.how_to_reg_outlined, size: 16),
                    const SizedBox(width: 6),
                    Text('Enrolled (${_enrolledStudents.length})'),
                  ],
                ),
              ),
              const Tab(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.person_add_outlined, size: 16),
                    SizedBox(width: 6),
                    Text('Enroll New'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 420),
        child: SizedBox(
          width: double.maxFinite,
          height: 380,
          child: TabBarView(
            controller: _dialogTabController,
            children: [
              // ── Tab 1: Enrolled Students ──────────────────────────────────
              _buildEnrolledTab(),

              // ── Tab 2: Enroll New Students ────────────────────────────────
              _buildEnrollNewTab(filteredAvailableStudents, enrolledIds, branch, courseYear, courseSemester, courseSection),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _buildEnrolledTab() {
    if (_isLoadingEnrolled) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                color: AppTheme.errorColor, size: 36),
            const SizedBox(height: 8),
            Text('Failed to load: $_errorMessage',
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 8),
            ElevatedButton(
                onPressed: _loadEnrolledStudents, child: const Text('Retry')),
          ],
        ),
      );
    }

    if (_enrolledStudents.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.people_outline, size: 56, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            const Text(
              'No students enrolled yet',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            const Text(
              'Switch to the "Enroll New" tab or use "Enroll All from Branch"',
              style: TextStyle(color: Colors.grey, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: _enrolledStudents.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (ctx, i) {
        final student = _enrolledStudents[i];
        final name = student['fullName'] as String? ?? '';
        final email = student['email'] as String? ?? '';
        final rollNo = student['rollNo'] as String?;
        final sBranch = student['branch'] as String?;
        final sYear = (student['year'] as num?)?.toInt();
        final sSemester = (student['semester'] as num?)?.toInt();
        final section = student['section'] as String?;

        final initials = name.trim().isEmpty
            ? '?'
            : name
                .trim()
                .split(' ')
                .map((w) => w[0])
                .take(2)
                .join()
                .toUpperCase();

        return ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          leading: CircleAvatar(
            backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.12),
            child: Text(
              initials,
              style: const TextStyle(
                  color: AppTheme.primaryColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 13),
            ),
          ),
          title: Text(name,
              style:
                  const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(email,
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(height: 2),
              Wrap(
                spacing: 6,
                children: [
                  if (rollNo != null && rollNo.isNotEmpty)
                    Text('Roll: $rollNo',
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey)),
                  if (sBranch != null && sBranch.isNotEmpty)
                    Text('• $sBranch',
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey)),
                  if (sYear != null)
                    Text('• Yr $sYear',
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey)),
                  if (sSemester != null)
                    Text('• Sem $sSemester',
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey)),
                  if (section != null && section.isNotEmpty)
                    Text('• Sec $section',
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ],
          ),
          trailing: Tooltip(
            message: 'Remove student from course',
            child: IconButton(
              icon: const Icon(Icons.person_remove_outlined,
                  color: AppTheme.errorColor, size: 20),
              onPressed: () => _unenrollStudent(student),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEnrollNewTab(
    List<Map<String, dynamic>> students,
    Set<String> enrolledIds,
    String? courseBranch,
    int? courseYear,
    int? courseSemester,
    String? courseSection,
  ) {
    if (courseBranch == null ||
        courseBranch.trim().isEmpty ||
        courseYear == null ||
        courseSemester == null ||
        courseSection == null ||
        courseSection.trim().isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.warning_amber_rounded,
                  size: 48, color: AppTheme.warningColor),
              SizedBox(height: 12),
              Text(
                'Incomplete Course Cohort',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              SizedBox(height: 8),
              Text(
                'Students must match the course branch, year, semester, and section to be enrolled. Please edit this course and assign Branch, Year, Semester, and Section first.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    final cohortLabel = '$courseBranch • Year $courseYear • Sem $courseSemester • Sec $courseSection';
    final unenrolledStudents =
        students.where((s) => !enrolledIds.contains(s['id'])).toList();

    return Column(
      children: [
        const SizedBox(height: 8),

        // Cohort eligibility info banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border:
                Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              const Icon(Icons.account_tree_outlined,
                  size: 15, color: AppTheme.primaryColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Eligible: $cohortLabel (only matching students appear)',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryColor),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Search Input
        TextField(
          controller: _searchController,
          decoration: InputDecoration(
            hintText: 'Search eligible students by name, email, roll...',
            prefixIcon: const Icon(Icons.search, size: 18),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            isDense: true,
          ),
          onChanged: (val) => setState(() => _searchQuery = val.trim()),
        ),
        const SizedBox(height: 8),

        // Quick Selection Bar
        Row(
          children: [
            Text(
              '${_selectedStudentIds.length} selected',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            const Spacer(),
            if (unenrolledStudents.isNotEmpty) ...[
              TextButton(
                onPressed: () {
                  setState(() {
                    _selectedStudentIds.addAll(
                        unenrolledStudents.map((s) => s['id'] as String));
                  });
                },
                child: const Text('Select All Available',
                    style: TextStyle(fontSize: 12)),
              ),
              if (_selectedStudentIds.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => _selectedStudentIds.clear()),
                  child: const Text('Clear',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                ),
            ],
          ],
        ),
        const Divider(height: 1),

        // Student List
        Expanded(
          child: students.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.people_outline,
                            size: 48, color: Colors.grey.shade400),
                        const SizedBox(height: 12),
                        Text(
                          _searchQuery.isEmpty
                              ? 'No active students match $cohortLabel'
                              : 'No eligible students match "$_searchQuery"',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _searchQuery.isEmpty
                              ? 'Only active students matching branch, year, semester, and section can be enrolled in this course.'
                              : 'Try adjusting your search query.',
                          style:
                              const TextStyle(color: Colors.grey, fontSize: 12),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  itemCount: students.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final s = students[i];
                    final id = s['id'] as String;
                    final isEnrolled = enrolledIds.contains(id);
                    final name = s['fullName'] as String? ?? '';
                    final email = s['email'] as String? ?? '';
                    final rollNo = s['rollNo'] as String?;
                    final sBranch = s['branch'] as String?;
                    final sYear = (s['year'] as num?)?.toInt();
                    final sSemester = (s['semester'] as num?)?.toInt();
                    final section = s['section'] as String?;

                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      title: Text(
                        name,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: isEnrolled ? Colors.grey : null,
                        ),
                      ),
                      subtitle: Text(
                        '$email${rollNo != null ? ' • Roll: $rollNo' : ''}${sBranch != null ? ' • $sBranch' : ''}${sYear != null ? ' • Yr $sYear' : ''}${sSemester != null ? ' • Sem $sSemester' : ''}${section != null ? ' (Sec $section)' : ''}',
                        style:
                            const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      trailing: isEnrolled
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppTheme.successColor
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: AppTheme.successColor
                                        .withValues(alpha: 0.3)),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.check,
                                      size: 12, color: AppTheme.successColor),
                                  SizedBox(width: 4),
                                  Text(
                                    'Enrolled',
                                    style: TextStyle(
                                      color: AppTheme.successColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          : Checkbox(
                              value: _selectedStudentIds.contains(id),
                              activeColor: AppTheme.primaryColor,
                              onChanged: (v) {
                                setState(() {
                                  v == true
                                      ? _selectedStudentIds.add(id)
                                      : _selectedStudentIds.remove(id);
                                });
                              },
                            ),
                    );
                  },
                ),
        ),

        // Bottom Enroll Button
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed:
                _selectedStudentIds.isEmpty ? null : _enrollSelectedStudents,
            child: Text('Enroll Selected (${_selectedStudentIds.length})'),
          ),
        ),
      ],
    );
  }
}
