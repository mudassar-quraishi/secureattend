import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/erp_shell.dart';
import '../../auth/providers/auth_provider.dart';
import '../../review/presentation/face_comparison_dialog.dart';
import '../../shared/attendance_matrix_dialog.dart';
import 'widgets/edit_session_settings_dialog.dart';
import 'widgets/faculty_students_view.dart';
import 'widgets/start_session_dialog.dart';

class SessionDashboardScreen extends ConsumerStatefulWidget {
  final String? initialTab;

  const SessionDashboardScreen({super.key, this.initialTab});

  @override
  ConsumerState<SessionDashboardScreen> createState() =>
      _SessionDashboardScreenState();
}

class _SessionDashboardScreenState extends ConsumerState<SessionDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _myCourses = [];
  List<Map<String, dynamic>> _students = [];
  List<Map<String, dynamic>> _profileChangeRequests = [];
  List<Map<String, dynamic>> _reviewQueue = [];
  bool _isLoading = true;
  bool _loadingStudents = true;
  String _selectedNav = 'sessions';

  @override
  void initState() {
    super.initState();
    const allowedTabs = {
      'sessions',
      'courses',
      'students',
      'devices',
      'review'
    };
    _selectedNav =
        (widget.initialTab != null && allowedTabs.contains(widget.initialTab))
            ? widget.initialTab!
            : 'sessions';
    _tabController = TabController(length: 2, vsync: this);
    _loadAll();
  }

  @override
  void didUpdateWidget(covariant SessionDashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != null) {
      const allowedTabs = {
        'sessions',
        'courses',
        'students',
        'devices',
        'review'
      };
      if (allowedTabs.contains(widget.initialTab)) {
        setState(() => _selectedNav = widget.initialTab!);
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    await Future.wait([
      _loadSessions(),
      _loadMyCourses(),
      _loadStudents(),
      _loadProfileChangeRequests(),
      _loadReviewQueue(),
    ]);
  }

  Future<void> _loadSessions() async {
    setState(() => _isLoading = true);
    try {
      final data = await ref.read(apiClientProvider).listSessions();
      setState(() {
        _sessions = List<Map<String, dynamic>>.from(data['content'] ?? []);
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadMyCourses() async {
    try {
      final api = ref.read(apiClientProvider);
      final authState = ref.read(authStateProvider);
      String? userId = authState.userId;
      String? role = authState.role;
      if (userId == null) {
        final me = await api.getMe();
        userId = me['id'] as String?;
        role = me['role'] as String?;
      }
      final data = await api.listCourses(
        facultyId: role == 'FACULTY' ? userId : null,
        isActive: true,
        size: 100,
      );
      if (mounted) {
        setState(() {
          _myCourses = List<Map<String, dynamic>>.from(data['content'] ?? []);
        });
      }
    } catch (_) {}
  }

  Future<void> _loadStudents() async {
    setState(() => _loadingStudents = true);
    try {
      final items = await ref.read(apiClientProvider).getFacultyStudents();
      if (mounted) {
        setState(() {
          _students = items;
          _loadingStudents = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingStudents = false);
    }
  }

  Future<void> _loadProfileChangeRequests() async {
    try {
      final items = await ref.read(apiClientProvider).listFacultyProfileChanges();
      if (mounted) {
        setState(() => _profileChangeRequests = items);
      }
    } catch (_) {}
  }

  Future<void> _approveStudentProfileChange(Map<String, dynamic> req) async {
    try {
      await ref.read(apiClientProvider).approveFacultyProfileChange(req['id'] as String);
      await Future.wait([_loadProfileChangeRequests(), _loadStudents()]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Approved profile update for ${req['userFullName']}.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to approve: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _rejectStudentProfileChange(Map<String, dynamic> req) async {
    try {
      await ref.read(apiClientProvider).rejectFacultyProfileChange(req['id'] as String);
      await _loadProfileChangeRequests();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Rejected profile update for ${req['userFullName']}.'),
            backgroundColor: AppTheme.warningColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to reject: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _removeStudentDevice(Map<String, dynamic> student) async {
    final dev = student['activeDevice'] as Map<String, dynamic>?;
    final devName = dev?['deviceLabel'] as String? ?? 'registered device';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Bound Device'),
        content: Text(
          'Unbind "$devName" for ${student['fullName']}?\n\nOnce removed, the student can register a new phone during their next setup.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove Binding'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(apiClientProvider).unbindFacultyStudentDevice(
            student['id'] as String,
            deviceId: dev?['id'] as String?,
          );
      await _loadStudents();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Device binding removed for ${student['fullName']}.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Failed to remove binding: $e'),
              backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _removeStudentFace(Map<String, dynamic> student) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Face Embedding'),
        content: Text(
          'Remove the stored face embedding and enrolled reference photo for ${student['fullName']}?\n\nThey will be required to enroll their face again before marking attendance.',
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
      await ref
          .read(apiClientProvider)
          .removeFacultyStudentFace(student['id'] as String);
      await _loadStudents();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('Face embedding removed for ${student['fullName']}.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Failed to remove face embedding: $e'),
              backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _loadReviewQueue() async {
    try {
      final data = await ref.read(apiClientProvider).getReviewQueue();
      if (mounted) {
        setState(() {
          _reviewQueue = List<Map<String, dynamic>>.from(data['content'] ?? []);
        });
      }
    } catch (_) {}
  }

  List<Map<String, dynamic>> get _activeSessions =>
      _sessions.where((s) => s['status'] == 'ACTIVE').toList();
  List<Map<String, dynamic>> get _closedSessions =>
      _sessions.where((s) => s['status'] == 'CLOSED').toList();

  @override
  Widget build(BuildContext context) {
    final activeCount = _activeSessions.length;
    final reviewCount = _reviewQueue.length;
    final boundDeviceCount =
        _students.where((s) => s['deviceRegistered'] == true).length;

    final navItems = [
      ErpNavItem(
        id: 'sessions',
        label: 'Overview',
        icon: Icons.dashboard_outlined,
        badge: activeCount > 0 ? '$activeCount Live' : null,
        badgeColor: AppTheme.successColor,
      ),
      ErpNavItem(
        id: 'courses',
        label: 'My Courses & Matrix',
        icon: Icons.grid_on_rounded,
        badge: '${_myCourses.length}',
      ),
      ErpNavItem(
        id: 'students',
        label: 'My Students',
        icon: Icons.groups_outlined,
        badge: _profileChangeRequests.isNotEmpty
            ? '${_profileChangeRequests.length} req'
            : '${_students.length}',
        badgeColor: _profileChangeRequests.isNotEmpty ? AppTheme.kietOrange : null,
      ),
      ErpNavItem(
        id: 'devices',
        label: 'Bound Devices',
        icon: Icons.phonelink_lock_outlined,
        badge: '$boundDeviceCount',
        badgeColor: AppTheme.kietNavy,
      ),
      ErpNavItem(
        id: 'review',
        label: 'Biometric Review',
        icon: Icons.rate_review_outlined,
        badge: reviewCount > 0 ? '$reviewCount' : null,
        badgeColor: AppTheme.kietOrange,
      ),
    ];

    final currentMeta = navItems.firstWhere(
      (n) => n.id == _selectedNav,
      orElse: () => navItems.first,
    );

    final compact = isMobileViewport(context);

    return ErpShell(
      portalTitle: 'Faculty Portal',
      breadcrumb: 'KIET SecureAttend Faculty / ${currentMeta.label}',
      pageTitle: compact
          ? switch (_selectedNav) {
              'courses' => 'My Courses',
              'devices' => 'Devices',
              'review' => 'Review Queue',
              _ => currentMeta.label,
            }
          : currentMeta.label,
      navItems: navItems,
      selectedNavId: _selectedNav,
      onNavSelected: (id) => setState(() => _selectedNav = id),
      mobileHeaderActions: [
        IconButton.filled(
          onPressed: () =>
              StartSessionDialog.show(context, onCreated: _loadAll),
          style: IconButton.styleFrom(
            backgroundColor: AppTheme.kietOrange,
            foregroundColor: Colors.white,
            minimumSize: const Size(36, 36),
            padding: EdgeInsets.zero,
          ),
          icon: const Icon(Icons.add, size: 19),
          tooltip: 'Start Session',
        ),
        const SizedBox(width: 2),
        IconButton(
          onPressed: _loadAll,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy, size: 21),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Refresh',
        ),
      ],
      headerActions: [
        ElevatedButton.icon(
          onPressed: () =>
              StartSessionDialog.show(context, onCreated: _loadAll),
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Start Session'),
        ),
        const SizedBox(width: 6),
        IconButton(
          onPressed: _loadAll,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy),
          tooltip: 'Refresh',
        ),
      ],
      child: _buildSelectedBody(),
    );
  }

  Widget _buildSelectedBody() {
    switch (_selectedNav) {
      case 'courses':
        return _buildCoursesMatrixView();
      case 'students':
        return FacultyStudentsView(
          students: _students,
          courses: _myCourses,
          profileChangeRequests: _profileChangeRequests,
          loading: _loadingStudents,
          onRefresh: () {
            _loadStudents();
            _loadProfileChangeRequests();
          },
          onInspectStudent: (s) => FacultyStudentDetailDialog.show(
            context,
            studentId: s['id'] as String,
            initialSummary: s,
            onDeviceChanged: _loadStudents,
          ),
          onRemoveDevice: _removeStudentDevice,
          onRemoveFace: _removeStudentFace,
          onApproveProfileChange: _approveStudentProfileChange,
          onRejectProfileChange: _rejectStudentProfileChange,
        );
      case 'devices':
        return FacultyBoundDevicesView(
          students: _students,
          loading: _loadingStudents,
          onRefresh: _loadStudents,
          onInspectStudent: (s) => FacultyStudentDetailDialog.show(
            context,
            studentId: s['id'] as String,
            initialSummary: s,
            onDeviceChanged: _loadStudents,
          ),
          onRemoveDevice: _removeStudentDevice,
        );
      case 'review':
        return _buildInlineReviewView();
      case 'sessions':
      default:
        final boundCount =
            _students.where((s) => s['deviceRegistered'] == true).length;
        final compact = isMobileViewport(context);
        return Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 12 : 24,
                compact ? 12 : 20,
                compact ? 12 : 24,
                compact ? 8 : 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 980
                          ? 4
                          : constraints.maxWidth >= 340
                              ? 2
                              : 1;
                      final gap = compact ? 10.0 : 14.0;
                      final w =
                          (constraints.maxWidth - (cols - 1) * gap) / cols;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          SizedBox(
                            width: w,
                            child: ErpKpiCard(
                              label: 'Live Lecture Sessions',
                              value: '${_activeSessions.length}',
                              tag: _activeSessions.isNotEmpty
                                  ? 'STREAMING'
                                  : 'IDLE',
                              helper:
                                  '${_closedSessions.length} completed this term',
                              icon: Icons.sensors_rounded,
                              accentColor: AppTheme.successColor,
                            ),
                          ),
                          SizedBox(
                            width: w,
                            child: ErpKpiCard(
                              label: 'My Assigned Courses',
                              value: '${_myCourses.length}',
                              tag: 'COURSES',
                              helper: 'View matrix & Excel register',
                              icon: Icons.menu_book_rounded,
                              accentColor: AppTheme.kietNavy,
                              onTap: () =>
                                  setState(() => _selectedNav = 'courses'),
                            ),
                          ),
                          SizedBox(
                            width: w,
                            child: ErpKpiCard(
                              label: 'Assigned Students',
                              value: '${_students.length}',
                              tag: 'ROSTER',
                              helper: '$boundCount device(s) bound',
                              icon: Icons.groups_outlined,
                              accentColor: AppTheme.kietNavy,
                              onTap: () =>
                                  setState(() => _selectedNav = 'students'),
                            ),
                          ),
                          SizedBox(
                            width: w,
                            child: ErpKpiCard(
                              label: 'Flagged Biometrics',
                              value: '${_reviewQueue.length}',
                              tag: _reviewQueue.isNotEmpty ? 'ACTION' : 'CLEAR',
                              helper: 'Compare face verification queue',
                              icon: Icons.rate_review_outlined,
                              accentColor: AppTheme.kietOrange,
                              onTap: () =>
                                  setState(() => _selectedNav = 'review'),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  SizedBox(height: compact ? 12 : 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: LayoutBuilder(
                      builder: (context, constraints) => Container(
                        width: constraints.maxWidth < 380 ? constraints.maxWidth : 340,
                        padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppTheme.surfacePlatinum,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.borderSilver),
                      ),
                      child: TabBar(
                        controller: _tabController,
                        dividerColor: Colors.transparent,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(9),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0F172A)
                                  .withValues(alpha: 0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        labelColor: AppTheme.kietNavy,
                        unselectedLabelColor: AppTheme.textMuted,
                        labelStyle: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                        tabs: [
                          Tab(
                              height: 36,
                              text: 'Active (${_activeSessions.length})'),
                          Tab(
                              height: 36,
                              text: 'Closed (${_closedSessions.length})'),
                        ],
                      ),
                    ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildSessionList(_activeSessions, isActive: true),
                        _buildSessionList(_closedSessions, isActive: false),
                      ],
                    ),
            ),
          ],
        );
    }
  }

  Widget _buildCoursesMatrixView() {
    final compact = isMobileViewport(context);
    return ListView(
      padding: erpContentPadding(context),
      children: [
        if (_myCourses.isEmpty)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: EdgeInsets.all(compact ? 24 : 44),
            child: const Center(
              child: Text(
                'No courses are assigned to your faculty profile yet. Contact an admin to assign courses.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textMuted),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 680) {
                return Column(
                  children: _myCourses.map((c) {
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: AppTheme.glassDecoration(radius: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: AppTheme.kietNavySoft,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  '${c['code'] ?? ''}',
                                  style: const TextStyle(color: AppTheme.kietNavy, fontWeight: FontWeight.w800, fontSize: 11.5),
                                ),
                              ),
                              const Spacer(),
                              ErpStatusPill(
                                text: '${c['enrolledCount'] ?? 0} students',
                                color: AppTheme.kietNavy,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('${c['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                          const SizedBox(height: 2),
                          Text(
                            '${c['branch'] ?? '—'}${c['semester'] != null ? ' • Sem ${c['semester']}' : ''} • ${c['courseType'] ?? 'CORE'}${c['credits'] != null ? ' • ${c['credits']} Cr' : ''}',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (_) => AttendanceMatrixDialog(
                                      courseId: c['id'] as String,
                                      courseCode: c['code'] as String? ?? '',
                                      courseName: c['name'] as String? ?? '',
                                    ),
                                  );
                                },
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                  side: const BorderSide(color: AppTheme.borderSilver),
                                ),
                                icon: const Icon(Icons.grid_on_rounded, size: 15, color: AppTheme.kietNavy),
                                label: const Text('Register', style: TextStyle(fontSize: 12.5)),
                              ),
                              ElevatedButton.icon(
                                onPressed: () => StartSessionDialog.show(
                                  context,
                                  initialCourseId: c['id'] as String?,
                                  onCreated: _loadAll,
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.kietNavy,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                ),
                                icon: const Icon(Icons.play_arrow_rounded, size: 16),
                                label: const Text('Start Lecture', style: TextStyle(fontSize: 12.5)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                );
              }
              return Container(
                decoration: AppTheme.glassDecoration(radius: 16),
                clipBehavior: Clip.antiAlias,
                child: ErpResponsiveDataTable(
                  minWidth: 800,
                  columns: const [
                    DataColumn(
                        label: Text('Code',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12.5))),
                    DataColumn(
                        label: Text('Course Name',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12.5))),
                    DataColumn(
                        label: Text('Branch / Sem',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12.5))),
                    DataColumn(
                        label: Text('Enrolled',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12.5))),
                    DataColumn(
                        label: Text('Actions',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12.5))),
                  ],
                  rows: _myCourses.map((c) {
                    return DataRow(cells: [
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.kietNavySoft,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${c['code'] ?? ''}',
                            style: const TextStyle(
                              color: AppTheme.kietNavy,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text('${c['name'] ?? ''}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(
                              '${c['courseType'] ?? 'CORE'}${c['credits'] != null ? ' • ${c['credits']} Cr' : ''}',
                              style: const TextStyle(
                                  fontSize: 11.5, color: AppTheme.textMuted),
                            ),
                          ],
                        ),
                      ),
                      DataCell(Text(
                          '${c['branch'] ?? '—'}${c['semester'] != null ? ' • Sem ${c['semester']}' : ''}')),
                      DataCell(
                        ErpStatusPill(
                          text: '${c['enrolledCount'] ?? 0} students',
                          color: AppTheme.kietNavy,
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Tooltip(
                              message:
                                  'Open Attendance Register & Excel Export',
                              child: SizedBox(
                                height: 34,
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    showDialog(
                                      context: context,
                                      builder: (_) => AttendanceMatrixDialog(
                                        courseId: c['id'] as String,
                                        courseCode: c['code'] as String? ?? '',
                                        courseName: c['name'] as String? ?? '',
                                      ),
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12),
                                    minimumSize: const Size(0, 34),
                                    side: const BorderSide(
                                        color: AppTheme.borderSilver),
                                  ),
                                  icon: const Icon(Icons.grid_on_rounded,
                                      size: 14, color: AppTheme.kietNavy),
                                  label: const Text(
                                    'Attendance Register',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 34,
                              child: ElevatedButton.icon(
                                onPressed: () => StartSessionDialog.show(
                                  context,
                                  initialCourseId: c['id'] as String?,
                                  onCreated: _loadAll,
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.kietNavy,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                  minimumSize: const Size(0, 34),
                                ),
                                icon: const Icon(Icons.play_arrow_rounded,
                                    size: 16),
                                label: const Text(
                                  'Start Lecture',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]);
                  }).toList(),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildInlineReviewView() {
    return ListView(
      padding: erpContentPadding(context),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Flagged Scans Pending Review (${_reviewQueue.length})',
              style: TextStyle(
                  fontSize: isMobileViewport(context) ? 14 : 15,
                  fontWeight: FontWeight.w700),
            ),
            SizedBox(
              height: 36,
              child: OutlinedButton.icon(
                onPressed: () => context.go('/faculty/review'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 36),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('Full Review Screen',
                    style: TextStyle(fontSize: 12)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_reviewQueue.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 48),
            decoration: AppTheme.glassDecoration(radius: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: AppTheme.successColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.verified_user_outlined,
                      size: 26, color: AppTheme.successColor),
                ),
                const SizedBox(height: 14),
                const Text(
                  'No Flagged Biometric Scans',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textObsidian,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'All attendance check-ins passed verification cleanly.',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                ),
              ],
            ),
          )
        else
          ..._reviewQueue.map((item) => Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(18),
                decoration: AppTheme.glassDecoration(radius: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${item['studentName'] ?? 'Unknown'} (${item['courseCode'] ?? ''})',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                        ),
                        const ErpStatusPill(
                            text: 'FLAGGED', color: AppTheme.kietOrange),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('${item['flaggedReason'] ?? ''}',
                        style: const TextStyle(
                            color: AppTheme.textMuted, fontSize: 12.5)),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            FaceComparisonDialog.show(
                              context,
                              scanId: item['scanId'] as String,
                              studentId: item['studentId'] as String,
                              studentName:
                                  item['studentName'] as String? ?? 'Student',
                              studentEmail: item['studentEmail'] as String?,
                              courseCode: item['courseCode'] as String?,
                              flaggedReason: item['flaggedReason'] as String?,
                              submittedAt: item['flaggedAt'] as String?,
                              layerResults: (item['layerResults'] as List?)
                                  ?.cast<Map<String, dynamic>>(),
                              onReview: (decision) async {
                                await ref.read(apiClientProvider).reviewScan(
                                    item['scanId'] as String,
                                    decision: decision);
                                _loadReviewQueue();
                              },
                            );
                          },
                          icon: const Icon(Icons.compare_rounded, size: 16),
                          label: const Text('Compare Face Photos'),
                        ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.successColor),
                          onPressed: () async {
                            await ref.read(apiClientProvider).reviewScan(
                                item['scanId'] as String,
                                decision: 'APPROVED');
                            _loadReviewQueue();
                          },
                          child: const Text('Approve Present'),
                        ),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.errorColor),
                          onPressed: () async {
                            await ref.read(apiClientProvider).reviewScan(
                                item['scanId'] as String,
                                decision: 'REJECTED');
                            _loadReviewQueue();
                          },
                          child: const Text('Reject Absent'),
                        ),
                      ],
                    ),
                  ],
                ),
              )),
      ],
    );
  }

  Widget _buildSessionList(List<Map<String, dynamic>> sessions,
      {required bool isActive}) {
    if (sessions.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isActive ? Icons.play_circle_outline : Icons.history,
              size: 64,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 16),
            Text(
              isActive ? 'No active sessions' : 'No closed sessions',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            Text(
              isActive
                  ? 'Tap + to start a new session'
                  : 'Closed sessions will appear here',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    final compact = isMobileViewport(context);
    return RefreshIndicator(
      onRefresh: _loadSessions,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(compact ? 12 : 16, compact ? 10 : 16, compact ? 12 : 16, 88),
        itemCount: sessions.length,
        itemBuilder: (context, index) => _SessionCard(
          session: sessions[index],
          isActive: isActive,
          onDisplayTap: () =>
              context.go('/faculty/display/${sessions[index]['id']}'),
          onReviewTap: () => context.go('/faculty/review'),
          onRosterTap: () => _showAttendanceRoster(context, sessions[index]),
          onEditSettingsTap: () => _editSessionSettings(context, sessions[index]),
        ),
      ),
    );
  }

  Future<void> _editSessionSettings(
      BuildContext context, Map<String, dynamic> session) async {
    final sessionId = session['id'] as String;
    final courseLabel =
        '${session['courseCode'] ?? ''} — ${session['courseName'] ?? ''}';
    final lat = (session['geofenceLat'] as num?)?.toDouble() ?? 0.0;
    final lon = (session['geofenceLon'] as num?)?.toDouble() ?? 0.0;
    final radius = (session['geofenceRadiusMeters'] as num?)?.toInt() ?? 100;
    final rotation = (session['qrRotationSeconds'] as num?)?.toInt() ?? 10;

    await EditSessionSettingsDialog.show(
      context,
      sessionId: sessionId,
      courseLabel: courseLabel,
      initialLat: lat,
      initialLon: lon,
      initialRadiusMeters: radius,
      initialRotationSeconds: rotation,
      onSaved: (updated) {
        if (!mounted) return;
        setState(() {
          _sessions = _sessions.map((s) {
            if (s['id'] != sessionId) return s;
            return {
              ...s,
              'geofenceLat': updated['geofenceLat'] ?? s['geofenceLat'],
              'geofenceLon': updated['geofenceLon'] ?? s['geofenceLon'],
              'geofenceRadiusMeters':
                  updated['geofenceRadiusMeters'] ?? s['geofenceRadiusMeters'],
              'qrRotationSeconds':
                  updated['qrRotationSeconds'] ?? s['qrRotationSeconds'],
            };
          }).toList();
        });
      },
    );
  }

  void _showAttendanceRoster(
      BuildContext context, Map<String, dynamic> session) {
    showDialog(
      context: context,
      builder: (_) => _AttendanceRosterModal(session: session),
    );
  }
}

// ─── Session Card ─────────────────────────────────────────────────────────────
class _SessionCard extends StatelessWidget {
  final Map<String, dynamic> session;
  final bool isActive;
  final VoidCallback onDisplayTap;
  final VoidCallback onReviewTap;
  final VoidCallback onRosterTap;
  final VoidCallback onEditSettingsTap;

  const _SessionCard({
    required this.session,
    required this.isActive,
    required this.onDisplayTap,
    required this.onReviewTap,
    required this.onRosterTap,
    required this.onEditSettingsTap,
  });

  String _formatDate(String? isoString) {
    if (isoString == null) return '';
    try {
      final dt = DateTime.parse(isoString).toLocal();
      return DateFormat('d MMM, h:mm a').format(dt);
    } catch (_) {
      return isoString;
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = isMobileViewport(context);
    final count = session['attendanceCount'] as int? ?? 0;
    final startedAt = _formatDate(session['startedAt'] as String?);

    return Container(
      margin: EdgeInsets.fromLTRB(compact ? 0 : 8, 0, compact ? 0 : 8, compact ? 12 : 14),
      decoration: AppTheme.glassDecoration(
        radius: compact ? 14 : 16,
        borderColor:
            isActive ? AppTheme.successColor.withValues(alpha: 0.45) : null,
        glow: isActive,
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ErpStatusPill(
                  text: isActive ? 'LIVE SESSION' : 'CLOSED',
                  color: isActive ? AppTheme.successColor : AppTheme.textMuted,
                ),
                Text(
                  startedAt,
                  style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textMuted),
                ),
              ],
            ),
            SizedBox(height: compact ? 10 : 14),

            // Course Code & Name
            Text(
              session['courseCode'] as String? ?? '',
              style: TextStyle(
                fontSize: compact ? 17 : 20,
                fontWeight: FontWeight.w800,
                color: AppTheme.textObsidian,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              session['courseName'] as String? ?? '',
              style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: compact ? 12.5 : 13.5,
                  fontWeight: FontWeight.w500),
            ),
            SizedBox(height: compact ? 12 : 16),

            // Stats row
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _infoBadge(
                    Icons.people_outline, '$count present', AppTheme.kietNavy),
                _infoBadge(
                    Icons.timer_outlined,
                    '${session['qrRotationSeconds'] ?? 10}s QR rotation',
                    AppTheme.textMuted),
                _infoBadge(
                    Icons.radar,
                    '${session['geofenceRadiusMeters'] ?? '?'}m fence',
                    AppTheme.kietOrange),
              ],
            ),
            const SizedBox(height: 16),

            // Actions
            if (isActive)
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  SizedBox(
                    height: 40,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                      label: const Text('Display QR'),
                      onPressed: onDisplayTap,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.kietNavy,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 40,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.tune_rounded, size: 16),
                      label: const Text('Edit Settings'),
                      onPressed: onEditSettingsTap,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.kietNavy,
                        backgroundColor: Colors.white,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        side: BorderSide(
                            color: AppTheme.kietNavy.withValues(alpha: 0.35)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 40,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.groups_outlined, size: 17),
                      label: const Text('Roster'),
                      onPressed: onRosterTap,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textObsidian,
                        backgroundColor: Colors.white,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        side: const BorderSide(color: AppTheme.borderSilver),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.groups_outlined, size: 17),
                        label: const Text('View Roster'),
                        onPressed: onRosterTap,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.kietNavy,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 40,
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.rate_review_outlined, size: 16),
                        label: const Text('Review Queue'),
                        onPressed: onReviewTap,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.textObsidian,
                          backgroundColor: Colors.white,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          side: const BorderSide(color: AppTheme.borderSilver),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _infoBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  fontSize: 11, color: color, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

// ─── Attendance Roster Modal ──────────────────────────────────────────────────
class _AttendanceRosterModal extends ConsumerStatefulWidget {
  final Map<String, dynamic> session;

  const _AttendanceRosterModal({required this.session});

  @override
  ConsumerState<_AttendanceRosterModal> createState() =>
      _AttendanceRosterModalState();
}

class _AttendanceRosterModalState
    extends ConsumerState<_AttendanceRosterModal> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _attendees = [];
  bool _isLoading = true;
  String _filter = 'ALL';
  String _searchQuery = '';
  StompClient? _stompClient;
  bool _isLive = false;

  @override
  void initState() {
    super.initState();
    _loadAttendance();
    // Connect WebSocket for live feed only on ACTIVE sessions
    if (widget.session['status'] == 'ACTIVE') {
      _connectStomp();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _stompClient?.deactivate();
    super.dispose();
  }

  void _connectStomp() {
    const storage = FlutterSecureStorage();
    Future.microtask(() async {
      final token = await storage.read(key: 'access_token');
      final sessionId = widget.session['id'] as String;
      _stompClient = StompClient(
        config: StompConfig(
          url: defaultWsUrl,
          onConnect: (frame) {
            if (!mounted) return;
            setState(() => _isLive = true);
            _stompClient!.subscribe(
              destination: '/topic/session/$sessionId/attendance',
              callback: (frame) {
                if (!mounted || frame.body == null) return;
                // Refetch from API so live rows include full email, studentId,
                // and per-layer pass/fail telemetry (including rejection reasons).
                _loadAttendance(silent: true);
              },
            );
          },
          onDisconnect: (_) {
            if (mounted) setState(() => _isLive = false);
          },
          onStompError: (_) {
            if (mounted) setState(() => _isLive = false);
          },
          onWebSocketError: (_) {
            if (mounted) setState(() => _isLive = false);
          },
          connectionTimeout: const Duration(seconds: 5),
          heartbeatIncoming: const Duration(seconds: 15),
          heartbeatOutgoing: const Duration(seconds: 15),
          stompConnectHeaders: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
          webSocketConnectHeaders: {
            if (token != null) 'Authorization': 'Bearer $token',
          },
        ),
      );
      _stompClient!.activate();
    });
  }

  Future<void> _loadAttendance({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    try {
      final sessionId = widget.session['id'] as String;
      final data = await ref.read(apiClientProvider).getAttendance(sessionId);
      if (mounted) {
        setState(() {
          _attendees = List<Map<String, dynamic>>.from(data['content'] ?? []);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredAttendees {
    return _attendees.where((a) {
      final statusMatch = _filter == 'ALL' || a['finalStatus'] == _filter;
      final name = (a['studentName'] ?? '').toString().toLowerCase();
      final email = (a['studentEmail'] ?? '').toString().toLowerCase();
      final query = _searchQuery.toLowerCase();
      final searchMatch =
          query.isEmpty || name.contains(query) || email.contains(query);
      return statusMatch && searchMatch;
    }).toList();
  }

  void _exportCsv() {
    if (_attendees.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No attendance records to export.')),
      );
      return;
    }

    final buffer = StringBuffer();
    buffer.writeln('Student Name,Student Email,Status,Submitted At');
    for (final a in _attendees) {
      buffer.writeln(
          '"${a['studentName'] ?? ''}","${a['studentEmail'] ?? ''}","${a['finalStatus'] ?? ''}","${a['submittedAt'] ?? ''}"');
    }

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Attendance exported! CSV copied to clipboard.'),
        backgroundColor: AppTheme.successColor,
      ),
    );
  }

  Color _statusColor(String? status) {
    switch (status) {
      case 'PRESENT':
        return AppTheme.successColor;
      case 'FLAGGED':
        return AppTheme.warningColor;
      case 'REJECTED':
        return AppTheme.errorColor;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final courseCode = widget.session['courseCode'] ?? 'Session';
    final courseName = widget.session['courseName'] ?? '';
    final isActive = widget.session['status'] == 'ACTIVE';
    final presentCount =
        _attendees.where((a) => a['finalStatus'] == 'PRESENT').length;
    final flaggedCount =
        _attendees.where((a) => a['finalStatus'] == 'FLAGGED').length;
    final rejectedCount =
        _attendees.where((a) => a['finalStatus'] == 'REJECTED').length;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780, maxHeight: 680),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Unified KIET Navy Header
            Container(
              color: AppTheme.kietNavy,
              padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.groups_rounded,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '$courseCode — Attendance Roster',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            if (isActive) ...[
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 3),
                                decoration: BoxDecoration(
                                  color: _isLive
                                      ? AppTheme.successColor
                                          .withValues(alpha: 0.2)
                                      : Colors.white.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: _isLive
                                        ? AppTheme.successColor
                                            .withValues(alpha: 0.65)
                                        : Colors.white.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: _isLive
                                            ? AppTheme.successColor
                                            : Colors.white70,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _isLive ? 'LIVE' : 'Connecting',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: _isLive
                                            ? Colors.white
                                            : Colors.white70,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (courseName.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            courseName,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.78),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 36,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.download_rounded, size: 15),
                      label: const Text('Export CSV',
                          style: TextStyle(fontSize: 12.5)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: Colors.white.withValues(alpha: 0.12),
                        side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.28)),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 36),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9)),
                      ),
                      onPressed: _exportCsv,
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Clean ERP Stat Summary Strip
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Row(
                children: [
                  _statChip('Present', '$presentCount', AppTheme.successColor),
                  const SizedBox(width: 10),
                  _statChip('Flagged', '$flaggedCount', AppTheme.kietOrange),
                  const SizedBox(width: 10),
                  _statChip('Rejected', '$rejectedCount', AppTheme.errorColor),
                  const SizedBox(width: 10),
                  _statChip('Total', '${_attendees.length}', AppTheme.kietNavy),
                ],
              ),
            ),

            // Unified Search & Segmented Filter Strip
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ErpToolbarSearch(
                    controller: _searchController,
                    value: _searchQuery,
                    hintText: 'Search by student name or email...',
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                  const SizedBox(height: 10),
                  ErpSegmentedFilter<String>(
                    value: _filter,
                    options: [
                      ErpToolbarOption(
                          value: 'ALL', label: 'All (${_attendees.length})'),
                      ErpToolbarOption(
                          value: 'PRESENT', label: 'Present ($presentCount)'),
                      ErpToolbarOption(
                          value: 'FLAGGED', label: 'Flagged ($flaggedCount)'),
                      ErpToolbarOption(
                          value: 'REJECTED',
                          label: 'Rejected ($rejectedCount)'),
                    ],
                    onChanged: (v) => setState(() => _filter = v),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppTheme.borderSilver),

            // Attendees list
            Expanded(
              child: _isLoading
                  ? const Center(
                      child:
                          CircularProgressIndicator(color: AppTheme.kietNavy))
                  : _filteredAttendees.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 54,
                                  height: 54,
                                  decoration: const BoxDecoration(
                                    color: AppTheme.surfacePlatinum,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.groups_outlined,
                                      size: 26, color: AppTheme.kietNavy),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'No attendees found',
                                  style: TextStyle(
                                    color: AppTheme.textObsidian,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Verified check-ins and flagged attempts for this session will appear here.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: AppTheme.textMuted,
                                      fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 14),
                          itemCount: _filteredAttendees.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final item = _filteredAttendees[index];
                            final name = item['studentName'] ?? 'Unknown';
                            final email = item['studentEmail'] ?? '';
                            final status =
                                item['finalStatus'] as String? ?? 'UNKNOWN';
                            final isFlagged = status.toUpperCase() == 'FLAGGED';
                            final isRejected =
                                status.toUpperCase() == 'REJECTED';
                            final time = item['submittedAt'] != null
                                ? DateFormat('h:mm:ss a').format(
                                    DateTime.parse(item['submittedAt'])
                                        .toLocal())
                                : '';
                            final layers = List<Map<String, dynamic>>.from(
                                item['layerResults'] ?? []);
                            final failedLayers = layers
                                .where((l) => l['passed'] == false)
                                .toList();

                            return Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isFlagged
                                      ? AppTheme.kietOrange
                                          .withValues(alpha: 0.5)
                                      : isRejected
                                          ? AppTheme.errorColor
                                              .withValues(alpha: 0.45)
                                          : AppTheme.borderSilver,
                                  width: (isFlagged || isRejected) ? 1.5 : 1,
                                ),
                              ),
                              child: Theme(
                                data: Theme.of(context)
                                    .copyWith(dividerColor: Colors.transparent),
                                child: ExpansionTile(
                                  leading: CircleAvatar(
                                    backgroundColor: _statusColor(status)
                                        .withValues(alpha: 0.12),
                                    child: Text(
                                      name.isNotEmpty
                                          ? name[0].toUpperCase()
                                          : '?',
                                      style: TextStyle(
                                          color: _statusColor(status),
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  title: Text(
                                    name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.textObsidian),
                                  ),
                                  subtitle: Text(
                                    '$email${time.isNotEmpty ? ' • $time' : ''}${isRejected ? ' • Click to view rejection reason' : ''}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: isRejected
                                            ? AppTheme.errorColor
                                                .withValues(alpha: 0.85)
                                            : AppTheme.textMuted),
                                  ),
                                  trailing: ErpStatusPill(
                                    text: formatStatus(status),
                                    color: _statusColor(status),
                                  ),
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      margin: const EdgeInsets.fromLTRB(
                                          12, 0, 12, 12),
                                      decoration: BoxDecoration(
                                        color: AppTheme.surfaceFrosted,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                            color: AppTheme.borderSilver),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (isRejected) ...[
                                            Container(
                                              width: double.infinity,
                                              padding: const EdgeInsets.all(12),
                                              margin: const EdgeInsets.only(
                                                  bottom: 12),
                                              decoration: BoxDecoration(
                                                color: AppTheme.errorColor
                                                    .withValues(alpha: 0.08),
                                                borderRadius:
                                                    BorderRadius.circular(9),
                                                border: Border.all(
                                                  color: AppTheme.errorColor
                                                      .withValues(alpha: 0.35),
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  const Row(
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .error_outline_rounded,
                                                        size: 16,
                                                        color:
                                                            AppTheme.errorColor,
                                                      ),
                                                      SizedBox(width: 6),
                                                      Text(
                                                        'Why Attendance Was Rejected',
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: AppTheme
                                                              .errorColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 6),
                                                  if (failedLayers.isEmpty)
                                                    const Text(
                                                      'No rejection reason recorded for this attempt.',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: AppTheme
                                                            .textObsidian,
                                                      ),
                                                    )
                                                  else
                                                    ...failedLayers.map((l) {
                                                      final layerName =
                                                          l['layer']
                                                                  ?.toString() ??
                                                              '';
                                                      final detail =
                                                          l['detail']
                                                                  ?.toString() ??
                                                              '';
                                                      final formatted =
                                                          formatLayerDetail(
                                                              layerName,
                                                              detail,
                                                              l['score']
                                                                  as num?);
                                                      return Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(top: 3),
                                                        child: Text(
                                                          '• ${formatLayerName(layerName)}: ${formatted.isNotEmpty ? formatted : 'Verification check failed'}',
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color: AppTheme
                                                                .textObsidian,
                                                          ),
                                                        ),
                                                      );
                                                    }),
                                                ],
                                              ),
                                            ),
                                          ],
                                          const Text(
                                            'Verification Layer Breakdown:',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: AppTheme.textObsidian,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          if (layers.isEmpty)
                                            const Text(
                                              'No layer telemetry recorded',
                                              style: TextStyle(
                                                  fontSize: 11.5,
                                                  color: AppTheme.textMuted),
                                            )
                                          else
                                            ...layers.map((l) {
                                              final passed =
                                                  l['passed'] as bool? ?? false;
                                              final layerName =
                                                  l['layer']?.toString() ?? '';
                                              final detail =
                                                  l['detail']?.toString() ?? '';
                                              return Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        vertical: 3),
                                                child: Row(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 2),
                                                      child: Icon(
                                                        passed
                                                            ? Icons.check_circle
                                                            : Icons.cancel,
                                                        size: 14,
                                                        color: passed
                                                            ? AppTheme
                                                                .successColor
                                                            : AppTheme
                                                                .errorColor,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      formatLayerName(
                                                          layerName),
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: AppTheme
                                                            .textObsidian,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        formatLayerDetail(
                                                            layerName,
                                                            detail,
                                                            l['score'] as num?),
                                                        style: TextStyle(
                                                          fontSize: 11.5,
                                                          color: passed
                                                              ? AppTheme
                                                                  .textMuted
                                                              : AppTheme
                                                                  .errorColor,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              );
                                            }),
                                          if (!isRejected) ...[
                                            const SizedBox(height: 12),
                                            Align(
                                              alignment: Alignment.centerRight,
                                              child: SizedBox(
                                                height: 38,
                                                child: ElevatedButton.icon(
                                                  icon: const Icon(
                                                      Icons
                                                          .face_retouching_natural_rounded,
                                                      size: 16),
                                                  label: const Text(
                                                      'Compare Face Images & Review'),
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                    backgroundColor: isFlagged
                                                        ? AppTheme.kietOrange
                                                        : AppTheme.kietNavy,
                                                    foregroundColor:
                                                        Colors.white,
                                                    elevation: 0,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 14),
                                                    minimumSize:
                                                        const Size(0, 38),
                                                    textStyle: const TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w600),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        10)),
                                                  ),
                                                  onPressed: () {
                                                    final rawReason =
                                                        item['flaggedReason']
                                                            ?.toString();
                                                    FaceComparisonDialog.show(
                                                      context,
                                                      scanId: item['scanId']
                                                              ?.toString() ??
                                                          '',
                                                      studentId:
                                                          item['studentId']
                                                                  ?.toString() ??
                                                              '',
                                                      studentName: name,
                                                      studentEmail: email,
                                                      courseCode: null,
                                                      flaggedReason: rawReason !=
                                                              null
                                                          ? formatFlaggedReason(
                                                              rawReason)
                                                          : (status == 'FLAGGED'
                                                              ? 'Flagged for verification'
                                                              : null),
                                                      submittedAt:
                                                          item['submittedAt']
                                                              ?.toString(),
                                                      layerResults: layers,
                                                      onReview: (_) =>
                                                          _loadAttendance(),
                                                    );
                                                  },
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statChip(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                color: color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppTheme.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
