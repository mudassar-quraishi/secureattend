import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/erp_shell.dart';
import '../../../../core/widgets/profile_edit_dialog.dart';

/// Faculty view listing all students enrolled in the instructor's assigned active courses.
/// Clicking any row opens [FacultyStudentDetailDialog] with full student metadata,
/// assigned course breakdown, and bound device management.
class FacultyStudentsView extends StatefulWidget {
  final List<Map<String, dynamic>> students;
  final List<Map<String, dynamic>> courses;
  final List<Map<String, dynamic>> profileChangeRequests;
  final bool loading;
  final VoidCallback onRefresh;
  final ValueChanged<Map<String, dynamic>> onInspectStudent;
  final ValueChanged<Map<String, dynamic>> onRemoveDevice;
  final ValueChanged<Map<String, dynamic>>? onRemoveFace;
  final ValueChanged<Map<String, dynamic>>? onApproveProfileChange;
  final ValueChanged<Map<String, dynamic>>? onRejectProfileChange;

  const FacultyStudentsView({
    super.key,
    required this.students,
    required this.courses,
    this.profileChangeRequests = const [],
    required this.loading,
    required this.onRefresh,
    required this.onInspectStudent,
    required this.onRemoveDevice,
    this.onRemoveFace,
    this.onApproveProfileChange,
    this.onRejectProfileChange,
  });

  @override
  State<FacultyStudentsView> createState() => _FacultyStudentsViewState();
}

class _FacultyStudentsViewState extends State<FacultyStudentsView> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedCourseId;
  int? _yearFilter;
  int? _semesterFilter;
  String _deviceFilter = 'ALL'; // ALL | BOUND | UNBOUND

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchQuery.toLowerCase();
    final filtered = widget.students.where((s) {
      final assignedCourses =
          (s['assignedCourses'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
      if (_selectedCourseId != null &&
          !assignedCourses.any((c) => c['courseId'] == _selectedCourseId)) {
        return false;
      }
      if (_yearFilter != null && (s['year'] as num?)?.toInt() != _yearFilter) {
        return false;
      }
      if (_semesterFilter != null && (s['semester'] as num?)?.toInt() != _semesterFilter) {
        return false;
      }
      final bound = s['deviceRegistered'] == true;
      if (_deviceFilter == 'BOUND' && !bound) return false;
      if (_deviceFilter == 'UNBOUND' && bound) return false;

      if (q.isEmpty) return true;
      final name = (s['fullName'] as String? ?? '').toLowerCase();
      final email = (s['email'] as String? ?? '').toLowerCase();
      final roll = (s['rollNo'] as String? ?? '').toLowerCase();
      final branch = (s['branch'] as String? ?? '').toLowerCase();
      final courseMatch = assignedCourses.any((c) =>
          (c['courseCode'] as String? ?? '').toLowerCase().contains(q) ||
          (c['courseName'] as String? ?? '').toLowerCase().contains(q));
      return name.contains(q) ||
          email.contains(q) ||
          roll.contains(q) ||
          branch.contains(q) ||
          courseMatch;
    }).toList();

    return ListView(
      padding: erpContentPadding(context),
      children: [
        if (widget.profileChangeRequests.isNotEmpty &&
            widget.onApproveProfileChange != null &&
            widget.onRejectProfileChange != null) ...[
          ErpProfileChangeRequestsCard(
            title: 'Student Profile Update Requests',
            requests: widget.profileChangeRequests,
            onApprove: widget.onApproveProfileChange!,
            onReject: widget.onRejectProfileChange!,
          ),
          const SizedBox(height: 16),
        ],
        // Unified Single-Row Filter Toolbar
        ErpFilterToolbar(
          searchField: ErpToolbarSearch(
            controller: _searchController,
            value: _searchQuery,
            hintText: 'Search student, roll no, course...',
            onChanged: (v) => setState(() => _searchQuery = v),
          ),
          filters: [
            ErpToolbarSelect<String?>(
              prefix: 'Course',
              maxWidth: 260,
              value: widget.courses.any((c) => c['id'] == _selectedCourseId) ? _selectedCourseId : null,
              options: [
                const ErpToolbarOption<String?>(value: null, label: 'All Assigned'),
                ...widget.courses.map(
                  (c) => ErpToolbarOption<String?>(
                    value: c['id'] as String,
                    label: '${c['code']} — ${c['name']}',
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _selectedCourseId = v),
            ),
            ErpToolbarSelect<int?>(
              prefix: 'Year',
              value: _yearFilter,
              options: const [
                ErpToolbarOption<int?>(value: null, label: 'All Years'),
                ErpToolbarOption<int?>(value: 1, label: 'Yr 1'),
                ErpToolbarOption<int?>(value: 2, label: 'Yr 2'),
                ErpToolbarOption<int?>(value: 3, label: 'Yr 3'),
                ErpToolbarOption<int?>(value: 4, label: 'Yr 4'),
              ],
              onChanged: (v) => setState(() => _yearFilter = v),
            ),
            ErpToolbarSelect<int?>(
              prefix: 'Sem',
              value: _semesterFilter,
              options: [
                const ErpToolbarOption<int?>(value: null, label: 'All Sems'),
                for (int s = 1; s <= 8; s++)
                  ErpToolbarOption<int?>(value: s, label: 'Sem $s'),
              ],
              onChanged: (v) => setState(() => _semesterFilter = v),
            ),
            ErpToolbarSelect<String>(
              prefix: 'Device',
              value: _deviceFilter,
              options: const [
                ErpToolbarOption(value: 'ALL', label: 'All'),
                ErpToolbarOption(value: 'BOUND', label: 'Bound Only'),
                ErpToolbarOption(value: 'UNBOUND', label: 'Unbound Only'),
              ],
              onChanged: (v) => setState(() => _deviceFilter = v ?? 'ALL'),
            ),
          ],
          resultCountLabel: '${filtered.length} ${filtered.length == 1 ? 'student' : 'students'}',
          onClearFilters: (_searchQuery.isNotEmpty ||
                  _selectedCourseId != null ||
                  _yearFilter != null ||
                  _semesterFilter != null ||
                  _deviceFilter != 'ALL')
              ? () {
                  _searchController.clear();
                  setState(() {
                    _searchQuery = '';
                    _selectedCourseId = null;
                    _yearFilter = null;
                    _semesterFilter = null;
                    _deviceFilter = 'ALL';
                  });
                }
              : null,
          actions: [
            ErpSquareIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh Assigned Students',
              onPressed: widget.onRefresh,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Info Hint Banner
        Padding(
          padding: const EdgeInsets.only(bottom: 10, left: 4),
          child: Row(
            children: [
              const Icon(Icons.touch_app_outlined, size: 15, color: AppTheme.kietNavy),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Showing ${filtered.length} assigned students — click any student row to inspect complete profile, enrolled courses, and bound devices.',
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),

        // Students DataTable (Desktop) / Compact Cards (Mobile)
        if (widget.loading)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(48),
            child: const Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(32),
            child: const Center(
              child: Text(
                'No students are currently enrolled in your assigned courses matching this filter.',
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
                  children: filtered.map((s) {
                    final fullName = s['fullName'] as String? ?? 'Student';
                    final faceOk = s['faceEnrolled'] == true;
                    final deviceOk = s['deviceRegistered'] == true;
                    final activeDevice = s['activeDevice'] as Map<String, dynamic>?;
                    final deviceLabel = activeDevice?['deviceLabel'] as String? ?? 'Bound Device';
                    final assignedCourses =
                        (s['assignedCourses'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => widget.onInspectStudent(s),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: AppTheme.glassDecoration(radius: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ErpUserAvatar(
                                  userId: s['id'] as String?,
                                  fullName: fullName,
                                  photoVersion: parsePhotoVersion(s['profilePhotoVersion']),
                                  radius: 18,
                                  backgroundColor: AppTheme.kietNavy.withValues(alpha: 0.1),
                                  foregroundColor: AppTheme.kietNavy,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                                      Text(
                                        '${s['rollNo'] ?? 'No Roll'} • ${s['branch'] ?? '—'}${s['semester'] != null ? ' • Sem ${s['semester']}' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded, color: AppTheme.kietNavy, size: 20),
                              ],
                            ),
                            if (assignedCourses.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: assignedCourses
                                    .map((c) => Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                          decoration: BoxDecoration(
                                            color: AppTheme.kietNavySoft,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '${c['courseCode']}',
                                            style: const TextStyle(color: AppTheme.kietNavy, fontSize: 10.5, fontWeight: FontWeight.w700),
                                          ),
                                        ))
                                    .toList(),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                ErpStatusPill(
                                  text: faceOk ? 'Face OK' : 'No Face',
                                  color: faceOk ? AppTheme.successColor : AppTheme.warningColor,
                                ),
                                ErpStatusPill(
                                  text: deviceOk ? deviceLabel : 'Unbound',
                                  color: deviceOk ? AppTheme.successColor : AppTheme.textMuted,
                                ),
                                if (deviceOk)
                                  TextButton.icon(
                                    onPressed: () => widget.onRemoveDevice(s),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppTheme.kietOrange,
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      minimumSize: const Size(0, 28),
                                    ),
                                    icon: const Icon(Icons.phonelink_erase_outlined, size: 15),
                                    label: const Text('Unbind', style: TextStyle(fontSize: 11.5)),
                                  ),
                                if (faceOk && widget.onRemoveFace != null)
                                  TextButton.icon(
                                    onPressed: () => widget.onRemoveFace!(s),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppTheme.errorColor,
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      minimumSize: const Size(0, 28),
                                    ),
                                    icon: const Icon(Icons.face_retouching_off_rounded, size: 15),
                                    label: const Text('Remove Face', style: TextStyle(fontSize: 11.5)),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              }
              return Container(
                decoration: AppTheme.glassDecoration(radius: 16),
                clipBehavior: Clip.antiAlias,
                child: ErpResponsiveDataTable(
                      minWidth: 880,
                      columnSpacing: 18,
                      horizontalMargin: 20,
                      dataRowMinHeight: 62,
                      dataRowMaxHeight: 74,
                      columns: const [
                            DataColumn(label: Text('Roll No', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Student', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Academic Info', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('My Courses Enrolled', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Face ID', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Bound Device', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Inspect', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                          ],
                          rows: filtered.map((s) {
                            final fullName = s['fullName'] as String? ?? 'Student';
                            final faceOk = s['faceEnrolled'] == true;
                            final deviceOk = s['deviceRegistered'] == true;
                            final activeDevice = s['activeDevice'] as Map<String, dynamic>?;
                            final deviceLabel = activeDevice?['deviceLabel'] as String? ?? 'Bound Device';
                            final assignedCourses =
                                (s['assignedCourses'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

                            return DataRow(
                              onSelectChanged: (_) => widget.onInspectStudent(s),
                              cells: [
                                DataCell(
                                  Text(
                                    '${s['rollNo'] ?? '—'}',
                                    style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700),
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ErpUserAvatar(
                                        userId: s['id'] as String?,
                                        fullName: fullName,
                                        photoVersion: parsePhotoVersion(s['profilePhotoVersion']),
                                        radius: 17,
                                        backgroundColor: AppTheme.kietNavy.withValues(alpha: 0.1),
                                        foregroundColor: AppTheme.kietNavy,
                                        fontSize: 12.5,
                                      ),
                                      const SizedBox(width: 10),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 215),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                            Text(
                                              '${s['email'] ?? ''}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    '${s['branch'] ?? '—'}${s['semester'] != null ? ' • Sem ${s['semester']}' : ''}${s['section'] != null ? ' (${s['section']})' : ''}',
                                  ),
                                ),
                                DataCell(
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: assignedCourses
                                        .map(
                                          (c) => Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: AppTheme.kietNavySoft,
                                              borderRadius: BorderRadius.circular(7),
                                            ),
                                            child: Text(
                                              '${c['courseCode']} • ${c['courseName']}',
                                              style: const TextStyle(
                                                color: AppTheme.kietNavy,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ErpStatusPill(
                                        text: faceOk ? 'Enrolled' : 'Missing',
                                        color: faceOk ? AppTheme.successColor : AppTheme.warningColor,
                                      ),
                                      if (faceOk && widget.onRemoveFace != null) ...[
                                        const SizedBox(width: 4),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.face_retouching_off_rounded,
                                            size: 18,
                                            color: AppTheme.kietOrange,
                                          ),
                                          tooltip: 'Remove Face Embedding',
                                          onPressed: () => widget.onRemoveFace!(s),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (deviceOk)
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            const ErpStatusPill(
                                              text: 'Bound',
                                              color: AppTheme.successColor,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              deviceLabel,
                                              style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                            ),
                                          ],
                                        )
                                      else
                                        const ErpStatusPill(
                                          text: 'Unbound',
                                          color: AppTheme.textMuted,
                                        ),
                                      if (deviceOk) ...[
                                        const SizedBox(width: 4),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.phonelink_erase_outlined,
                                            size: 18,
                                            color: AppTheme.kietOrange,
                                          ),
                                          tooltip: 'Remove Device Binding',
                                          onPressed: () => widget.onRemoveDevice(s),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                DataCell(
                                  IconButton(
                                    icon: const Icon(Icons.chevron_right_rounded, color: AppTheme.kietNavy),
                                    tooltip: 'View Full Details',
                                    onPressed: () => widget.onInspectStudent(s),
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Dedicated Faculty view for auditing & unbinding hardware devices across assigned students.
class FacultyBoundDevicesView extends StatefulWidget {
  final List<Map<String, dynamic>> students;
  final bool loading;
  final VoidCallback onRefresh;
  final ValueChanged<Map<String, dynamic>> onInspectStudent;
  final ValueChanged<Map<String, dynamic>> onRemoveDevice;

  const FacultyBoundDevicesView({
    super.key,
    required this.students,
    required this.loading,
    required this.onRefresh,
    required this.onInspectStudent,
    required this.onRemoveDevice,
  });

  @override
  State<FacultyBoundDevicesView> createState() => _FacultyBoundDevicesViewState();
}

class _FacultyBoundDevicesViewState extends State<FacultyBoundDevicesView> {
  final _searchController = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(String? iso) {
    if (iso == null) return '—';
    try {
      return DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.toLowerCase();
    final boundStudents = widget.students.where((s) {
      if (s['deviceRegistered'] != true) return false;
      if (q.isEmpty) return true;
      final name = (s['fullName'] as String? ?? '').toLowerCase();
      final roll = (s['rollNo'] as String? ?? '').toLowerCase();
      final email = (s['email'] as String? ?? '').toLowerCase();
      final dev = s['activeDevice'] as Map<String, dynamic>?;
      final devLabel = (dev?['deviceLabel'] as String? ?? '').toLowerCase();
      return name.contains(q) || roll.contains(q) || email.contains(q) || devLabel.contains(q);
    }).toList();

    return ListView(
      padding: erpContentPadding(context),
      children: [
        ErpFilterToolbar(
          searchField: ErpToolbarSearch(
            controller: _searchController,
            value: _search,
            hintText: 'Search student, roll no, or device...',
            onChanged: (v) => setState(() => _search = v),
          ),
          resultCountLabel: '${boundStudents.length} ${boundStudents.length == 1 ? 'device' : 'devices'}',
          onClearFilters: _search.isNotEmpty
              ? () {
                  _searchController.clear();
                  setState(() => _search = '');
                }
              : null,
          actions: [
            ErpSquareIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh Bound Devices',
              onPressed: widget.onRefresh,
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (widget.loading)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(48),
            child: const Center(child: CircularProgressIndicator()),
          )
        else if (boundStudents.isEmpty)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppTheme.kietNavy.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.phonelink_off_outlined, color: AppTheme.kietNavy, size: 22),
                ),
                const SizedBox(height: 12),
                const Text(
                  'No Bound Devices Found',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 4),
                const Text(
                  'When students enrolled in your courses bind a phone or browser, their device will appear here for inspection or unbinding.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12.5),
                ),
              ],
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 680) {
                return Column(
                  children: boundStudents.map((s) {
                    final dev = s['activeDevice'] as Map<String, dynamic>? ?? const {};
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: AppTheme.glassDecoration(radius: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${s['fullName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          Text('${s['rollNo'] ?? 'No Roll'} • ${s['email'] ?? ''}', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.smartphone_rounded, size: 16, color: AppTheme.kietNavy),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${dev['deviceLabel'] ?? 'Registered Device'} (${(dev['platform'] as String? ?? 'unknown').toUpperCase()})',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text('ID: ${dev['maskedFingerprint'] ?? '••••'} • ${_formatDate(dev['registeredAt'] as String?)}',
                              style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: AppTheme.textMuted)),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed: () => widget.onInspectStudent(s),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  minimumSize: const Size(0, 34),
                                ),
                                child: const Text('Details', style: TextStyle(fontSize: 12)),
                              ),
                              ElevatedButton.icon(
                                onPressed: () => widget.onRemoveDevice(s),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.errorColor,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  minimumSize: const Size(0, 34),
                                ),
                                icon: const Icon(Icons.link_off_rounded, size: 15),
                                label: const Text('Remove Binding', style: TextStyle(fontSize: 12)),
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
                      columnSpacing: 18,
                      horizontalMargin: 20,
                      dataRowMinHeight: 62,
                      dataRowMaxHeight: 74,
                      columns: const [
                            DataColumn(label: Text('Student', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Bound Device', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Fingerprint ID', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Bound Since', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Courses', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                          ],
                          rows: boundStudents.map((s) {
                            final dev = s['activeDevice'] as Map<String, dynamic>? ?? const {};
                            final courses =
                                (s['assignedCourses'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
                            return DataRow(
                              onSelectChanged: (_) => widget.onInspectStudent(s),
                              cells: [
                                DataCell(
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text('${s['fullName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                      Text(
                                        '${s['rollNo'] ?? 'No Roll'} • ${s['email'] ?? ''}',
                                        style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.smartphone_rounded, size: 17, color: AppTheme.kietNavy),
                                      const SizedBox(width: 8),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            '${dev['deviceLabel'] ?? 'Registered Device'}',
                                            style: const TextStyle(fontWeight: FontWeight.w600),
                                          ),
                                          Text(
                                            'Platform: ${(dev['platform'] as String? ?? 'unknown').toUpperCase()}',
                                            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(
                                  Text(
                                    '${dev['maskedFingerprint'] ?? '••••'}',
                                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                                  ),
                                ),
                                DataCell(Text(_formatDate(dev['registeredAt'] as String?), style: const TextStyle(fontSize: 12))),
                                DataCell(
                                  Text(
                                    courses.map((c) => c['courseCode']).join(', '),
                                    style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.kietNavy),
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        height: 34,
                                        child: OutlinedButton(
                                          onPressed: () => widget.onInspectStudent(s),
                                          style: OutlinedButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(horizontal: 12),
                                            minimumSize: const Size(0, 34),
                                            side: const BorderSide(color: AppTheme.borderSilver),
                                          ),
                                          child: const Text('Details', style: TextStyle(fontSize: 12)),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        height: 34,
                                        child: ElevatedButton.icon(
                                          onPressed: () => widget.onRemoveDevice(s),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: AppTheme.errorColor,
                                            padding: const EdgeInsets.symmetric(horizontal: 12),
                                            minimumSize: const Size(0, 34),
                                          ),
                                          icon: const Icon(Icons.link_off_rounded, size: 15),
                                          label: const Text('Remove Binding', style: TextStyle(fontSize: 12)),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Modal dialog presenting complete information about an assigned student:
/// Profile details, assigned courses + attendance stats, and full bound device history with unbind action.
class FacultyStudentDetailDialog extends ConsumerStatefulWidget {
  final String studentId;
  final Map<String, dynamic>? initialSummary;
  final VoidCallback onDeviceChanged;

  const FacultyStudentDetailDialog({
    super.key,
    required this.studentId,
    this.initialSummary,
    required this.onDeviceChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required String studentId,
    Map<String, dynamic>? initialSummary,
    required VoidCallback onDeviceChanged,
  }) {
    return showDialog(
      context: context,
      builder: (_) => FacultyStudentDetailDialog(
        studentId: studentId,
        initialSummary: initialSummary,
        onDeviceChanged: onDeviceChanged,
      ),
    );
  }

  @override
  ConsumerState<FacultyStudentDetailDialog> createState() =>
      _FacultyStudentDetailDialogState();
}

class _FacultyStudentDetailDialogState extends ConsumerState<FacultyStudentDetailDialog> {
  Map<String, dynamic>? _detail;
  bool _loading = true;
  bool _unbinding = false;
  bool _removingFace = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _detail = widget.initialSummary;
    _loadDetail();
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref.read(apiClientProvider).getFacultyStudentDetail(widget.studentId);
      if (mounted) {
        setState(() {
          _detail = data;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load full student details: $e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _confirmRemoveBinding(Map<String, dynamic> device) async {
    final fullName = _detail?['fullName'] as String? ?? 'this student';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Bound Device'),
        content: Text(
          'Unbind "${device['deviceLabel']}" from $fullName?\n\nOnce removed, the student can register a new phone or device during their next setup.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove Binding'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _unbinding = true);
    try {
      await ref.read(apiClientProvider).unbindFacultyStudentDevice(
            widget.studentId,
            deviceId: device['id'] as String?,
          );
      widget.onDeviceChanged();
      await _loadDetail();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Device binding removed for $fullName.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove binding: ${_extractError(e)}'), backgroundColor: AppTheme.errorColor),
        );
      }
    } finally {
      if (mounted) setState(() => _unbinding = false);
    }
  }

  String _extractError(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] != null && data['message'].toString().trim().isNotEmpty) {
        return data['message'].toString();
      }
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  Future<void> _confirmRemoveFace() async {
    final fullName = _detail?['fullName'] as String? ?? 'this student';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Face Embedding'),
        content: Text(
          'Remove the stored face embedding and enrolled reference photo for $fullName?\n\nThey will be required to enroll their face again before marking attendance.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove Face'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _removingFace = true);
    try {
      await ref.read(apiClientProvider).removeFacultyStudentFace(widget.studentId);
      widget.onDeviceChanged();
      await _loadDetail();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Face embedding removed for $fullName.'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove face embedding: ${_extractError(e)}'), backgroundColor: AppTheme.errorColor),
        );
      }
    } finally {
      if (mounted) setState(() => _removingFace = false);
    }
  }

  String _formatDate(String? iso) {
    if (iso == null) return '—';
    try {
      return DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _detail ?? const {};
    final fullName = d['fullName'] as String? ?? 'Student';
    final faceOk = d['faceEnrolled'] == true;
    final deviceOk = d['deviceRegistered'] == true;
    final courses = (d['assignedCourses'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final devices = (d['devices'] as List?)?.cast<Map<String, dynamic>>() ??
        (d['activeDevice'] != null ? [d['activeDevice'] as Map<String, dynamic>] : const []);

    final maxH = MediaQuery.sizeOf(context).height * 0.9;

    return Dialog(
      backgroundColor: AppTheme.cardLight,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 740, maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal Header
            Container(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 18),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceFrosted,
                border: Border(bottom: BorderSide(color: AppTheme.borderSilver)),
              ),
              child: Row(
                children: [
                  ErpUserAvatar(
                    userId: widget.studentId,
                    fullName: fullName,
                    photoVersion: parsePhotoVersion(d['profilePhotoVersion']),
                    radius: 22,
                    backgroundColor: AppTheme.kietNavy,
                    foregroundColor: Colors.white,
                    fontSize: 16,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName,
                          style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, letterSpacing: -0.3),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${d['rollNo'] ?? 'No Roll No'} • ${d['email'] ?? ''}',
                          style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  ErpStatusPill(
                    text: '${d['status'] ?? 'ACTIVE'}',
                    color: (d['status'] ?? 'ACTIVE') == 'ACTIVE' ? AppTheme.successColor : AppTheme.errorColor,
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_error != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.errorColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(_error!, style: const TextStyle(color: AppTheme.errorColor, fontSize: 12.5)),
                      ),

                    // Complete Student Profile Metadata Grid
                    const Text(
                      'STUDENT PROFILE & IDENTITY',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.kietNavy, letterSpacing: 0.9),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceFrosted,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.borderSilver),
                      ),
                      child: Wrap(
                        spacing: 24,
                        runSpacing: 14,
                        children: [
                          _infoCell('University Roll No', '${d['rollNo'] ?? '—'}'),
                          _infoCell('Username', d['username'] != null ? '@${d['username']}' : '—'),
                          _infoCell('Branch', '${d['branch'] ?? '—'}'),
                          _infoCell('Year', d['year'] != null ? 'Year ${d['year']}' : '—'),
                          _infoCell('Semester', d['semester'] != null ? 'Semester ${d['semester']}' : '—'),
                          _infoCell('Section', '${d['section'] ?? '—'}'),
                          _infoCell("Father's Name", '${d['fatherName'] ?? '—'}'),
                          _infoCell('Joined Portal', _formatDate(d['createdAt'] as String?)),
                          _infoCell('Face Biometrics', faceOk ? 'Enrolled (Active)' : 'Not Enrolled'),
                          _infoCell('Hardware Binding', deviceOk ? 'Device Bound' : 'Unbound'),
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Assigned Courses Section
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'ASSIGNED COURSES & ATTENDANCE',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.kietNavy, letterSpacing: 0.9),
                          ),
                        ),
                        Text(
                          '${courses.length} course(s)',
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (courses.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: AppTheme.glassDecoration(radius: 12),
                        child: const Text('No assigned courses found for this student.', style: TextStyle(color: AppTheme.textMuted)),
                      )
                    else
                      ...courses.map((c) {
                        final pct = (c['attendancePercentage'] as num?)?.toDouble() ?? 100.0;
                        final attended = (c['attendedSessions'] as num?)?.toInt() ?? 0;
                        final flagged = (c['flaggedSessions'] as num?)?.toInt() ?? 0;
                        final total = (c['totalSessions'] as num?)?.toInt() ?? 0;
                        final safe = pct >= 75.0 || total == 0;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: AppTheme.glassDecoration(radius: 12),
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
                                      '${c['courseCode'] ?? ''}',
                                      style: const TextStyle(color: AppTheme.kietNavy, fontWeight: FontWeight.w800, fontSize: 11.5),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '${c['courseName'] ?? ''}',
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                    ),
                                  ),
                                  ErpStatusPill(
                                    text: total == 0 ? 'No lectures yet' : '$attended/$total (${pct.toStringAsFixed(1)}%)',
                                    color: safe ? AppTheme.successColor : AppTheme.errorColor,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 14,
                                runSpacing: 4,
                                children: [
                                  Text(
                                    'Branch: ${c['branch'] ?? '—'}${c['semester'] != null ? ' • Sem ${c['semester']}' : ''}',
                                    style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                  ),
                                  if (c['credits'] != null)
                                    Text('Credits: ${c['credits']}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                  if (c['academicSession'] != null)
                                    Text('Session: ${c['academicSession']}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                  Text('Enrolled: ${_formatDate(c['enrolledAt'] as String?)}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                                  if (flagged > 0)
                                    Text('$flagged flagged', style: const TextStyle(fontSize: 12, color: AppTheme.kietOrange, fontWeight: FontWeight.w600)),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(5),
                                child: LinearProgressIndicator(
                                  value: (pct / 100.0).clamp(0.0, 1.0),
                                  minHeight: 6,
                                  backgroundColor: AppTheme.borderSilver,
                                  color: safe ? AppTheme.kietNavy : AppTheme.errorColor,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                    const SizedBox(height: 22),

                    // Face Biometrics & Embedding
                    const Text(
                      'FACE BIOMETRICS & EMBEDDING',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.kietNavy, letterSpacing: 0.9),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: AppTheme.glassDecoration(
                        radius: 12,
                        borderColor: faceOk ? AppTheme.successColor.withValues(alpha: 0.45) : null,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: (faceOk ? AppTheme.successColor : AppTheme.warningColor).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              faceOk ? Icons.face_retouching_natural : Icons.face_retouching_off_rounded,
                              size: 19,
                              color: faceOk ? AppTheme.successColor : AppTheme.warningColor,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    const Text(
                                      'Face Verification Profile',
                                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                    ),
                                    ErpStatusPill(
                                      text: faceOk ? 'ENROLLED' : 'NOT ENROLLED',
                                      color: faceOk ? AppTheme.successColor : AppTheme.warningColor,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  faceOk
                                      ? 'Stored face embedding and enrolled reference photo are active for attendance verification.'
                                      : 'No face embedding enrolled. Student will be prompted to enroll during setup.',
                                  style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                ),
                              ],
                            ),
                          ),
                          if (faceOk) ...[
                            const SizedBox(width: 10),
                            ElevatedButton.icon(
                              onPressed: _removingFace ? null : _confirmRemoveFace,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.errorColor,
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                              ),
                              icon: const Icon(Icons.face_retouching_off_rounded, size: 15),
                              label: const Text('Remove Face', style: TextStyle(fontSize: 12)),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 22),

                    // Bound Devices & Audit History
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'BOUND HARDWARE DEVICES & HISTORY',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.kietNavy, letterSpacing: 0.9),
                          ),
                        ),
                        if (_loading)
                          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        else
                          Text(
                            '${devices.length} record(s)',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (!_loading && devices.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: AppTheme.glassDecoration(radius: 12),
                        child: const Text(
                          'This student has not bound any phone or browser device yet.',
                          style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                        ),
                      )
                    else
                      ...devices.map((dev) {
                        final isActive = dev['isActive'] == true;
                        final meta = (dev['deviceInfo'] as Map?)?.cast<String, dynamic>() ?? const {};
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: AppTheme.glassDecoration(
                            radius: 12,
                            borderColor: isActive ? AppTheme.successColor.withValues(alpha: 0.45) : null,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: (isActive ? AppTheme.successColor : AppTheme.textMuted).withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      Icons.smartphone_rounded,
                                      size: 19,
                                      color: isActive ? AppTheme.successColor : AppTheme.textMuted,
                                    ),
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
                                                '${dev['deviceLabel'] ?? 'Registered Device'}',
                                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            ErpStatusPill(
                                              text: isActive ? 'ACTIVE BINDING' : 'REMOVED',
                                              color: isActive ? AppTheme.successColor : AppTheme.textMuted,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Fingerprint: ${dev['maskedFingerprint'] ?? '••••'} • Bound: ${_formatDate(dev['registeredAt'] as String?)}${dev['deactivatedAt'] != null ? ' • Removed: ${_formatDate(dev['deactivatedAt'] as String?)}' : ''}',
                                          style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isActive)
                                    ElevatedButton.icon(
                                      onPressed: _unbinding ? null : () => _confirmRemoveBinding(dev),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.errorColor,
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                      ),
                                      icon: const Icon(Icons.link_off_rounded, size: 15),
                                      label: const Text('Remove Binding', style: TextStyle(fontSize: 12)),
                                    ),
                                ],
                              ),
                              if (meta.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: meta.entries
                                      .where((e) => e.value != null && e.value.toString().isNotEmpty)
                                      .map(
                                        (e) => Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: AppTheme.surfaceFrosted,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: AppTheme.borderSilver),
                                          ),
                                          child: Text(
                                            '${e.key}: ${e.value}',
                                            style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceFrosted,
                border: Border(top: BorderSide(color: AppTheme.borderSilver)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoCell(String label, String value) {
    return SizedBox(
      width: 195,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textMuted)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textObsidian)),
        ],
      ),
    );
  }
}
