import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/erp_shell.dart';
import '../../../../core/widgets/profile_edit_dialog.dart';

class AdminOverviewView extends StatelessWidget {
  final List<Map<String, dynamic>> courses;
  final List<Map<String, dynamic>> users;
  final List<Map<String, dynamic>> pendingUsers;
  final List<Map<String, dynamic>> sessions;
  final Map<String, dynamic>? stats;
  final ValueChanged<String> onNavigate;
  final ValueChanged<Map<String, dynamic>> onApproveUser;
  final ValueChanged<Map<String, dynamic>> onRejectUser;

  const AdminOverviewView({
    super.key,
    required this.courses,
    required this.users,
    required this.pendingUsers,
    required this.sessions,
    required this.stats,
    required this.onNavigate,
    required this.onApproveUser,
    required this.onRejectUser,
  });

  @override
  Widget build(BuildContext context) {
    final activeCourses = (stats?['activeCourses'] as num?)?.toInt() ??
        courses.where((c) => c['isActive'] != false).length;
    final studentCount = (stats?['totalStudents'] as num?)?.toInt() ??
        users.where((u) => u['role'] == 'STUDENT').length;
    final facultyCount = (stats?['totalFaculty'] as num?)?.toInt() ??
        users.where((u) => u['role'] == 'FACULTY').length;
    final activeSessions = (stats?['activeSessions'] as num?)?.toInt() ?? 0;
    final pendingReviews = (stats?['pendingReviews'] as num?)?.toInt() ?? 0;
    final trend = (stats?['weeklyTrend'] as List?)?.cast<Map<String, dynamic>>() ?? const [];

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Modern KPI Grid
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 980
                ? 4
                : constraints.maxWidth >= 600
                    ? 2
                    : 1;
            const gap = 16.0;
            final cardWidth = (constraints.maxWidth - (cols - 1) * gap) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: ErpKpiCard(
                    label: 'Active Courses',
                    value: '$activeCourses',
                    tag: 'CATALOG',
                    helper: '${courses.length} courses configured',
                    icon: Icons.menu_book_rounded,
                    accentColor: AppTheme.kietNavy,
                    onTap: () => onNavigate('courses'),
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: ErpKpiCard(
                    label: 'Students Roster',
                    value: '$studentCount',
                    tag: 'ENROLLED',
                    helper: 'Open students directory',
                    icon: Icons.school_rounded,
                    accentColor: AppTheme.kietNavy,
                    onTap: () => onNavigate('students'),
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: ErpKpiCard(
                    label: 'Faculty Directory',
                    value: '$facultyCount',
                    tag: 'TEACHING',
                    helper: 'Manage course instructors',
                    icon: Icons.badge_rounded,
                    accentColor: AppTheme.successColor,
                    onTap: () => onNavigate('faculty'),
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: ErpKpiCard(
                    label: 'Pending Approvals',
                    value: '${pendingUsers.length}',
                    tag: activeSessions > 0 ? '$activeSessions LIVE' : 'QUEUE',
                    helper: '$activeSessions live sessions • $pendingReviews flagged',
                    icon: Icons.pending_actions_rounded,
                    accentColor: AppTheme.kietOrange,
                    onTap: () => onNavigate('approvals'),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // 7-Day Verification Telemetry + Pending Approvals
        LayoutBuilder(
          builder: (context, constraints) {
            final sideBySide = constraints.maxWidth >= 900;
            final chartCard = _WeeklyTrendCard(trend: trend);
            final approvalsCard = _PendingApprovalsSnapshotCard(
              pendingUsers: pendingUsers,
              onOpenQueue: () => onNavigate('approvals'),
              onApproveUser: onApproveUser,
              onRejectUser: onRejectUser,
            );
            if (!sideBySide) {
              return Column(
                children: [chartCard, const SizedBox(height: 20), approvalsCard],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 280),
                    child: chartCard,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  flex: 2,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 280),
                    child: approvalsCard,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

        // Recent Lecture Sessions Preview
        _RecentSessionsCard(
          sessions: sessions,
          onViewAll: () => onNavigate('sessions'),
        ),
      ],
    );
  }
}

class _PendingApprovalsSnapshotCard extends StatelessWidget {
  final List<Map<String, dynamic>> pendingUsers;
  final VoidCallback onOpenQueue;
  final ValueChanged<Map<String, dynamic>> onApproveUser;
  final ValueChanged<Map<String, dynamic>> onRejectUser;

  const _PendingApprovalsSnapshotCard({
    required this.pendingUsers,
    required this.onOpenQueue,
    required this.onApproveUser,
    required this.onRejectUser,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.glassDecoration(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppTheme.kietOrange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.verified_user_outlined, size: 18, color: AppTheme.kietOrange),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Registration Queue',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                      ),
                      Text(
                        '${pendingUsers.length} awaiting review',
                        style: const TextStyle(color: AppTheme.textMuted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: onOpenQueue,
                  child: const Text('Open Queue →'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (pendingUsers.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppTheme.successColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.check_rounded, color: AppTheme.successColor, size: 22),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'All Caught Up',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: AppTheme.textObsidian),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Pending student and faculty self-registrations will appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                  ),
                ],
              ),
            )
          else
            ...pendingUsers.take(4).map((u) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceFrosted,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderSilver),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: AppTheme.kietOrange.withValues(alpha: 0.14),
                          child: Text(
                            ((u['fullName'] as String? ?? '').trim().isNotEmpty
                                ? (u['fullName'] as String).trim()[0].toUpperCase()
                                : 'U'),
                            style: const TextStyle(color: AppTheme.kietOrange, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${u['fullName']} • ${u['role']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                              Text('${u['email']}', overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11.5)),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.check_circle_rounded, color: AppTheme.successColor, size: 22),
                          tooltip: 'Approve',
                          onPressed: () => onApproveUser(u),
                        ),
                        IconButton(
                          icon: const Icon(Icons.cancel_rounded, color: AppTheme.errorColor, size: 22),
                          tooltip: 'Reject',
                          onPressed: () => onRejectUser(u),
                        ),
                      ],
                    ),
                  ),
                )),
        ],
      ),
    );
  }
}

class _WeeklyTrendCard extends StatelessWidget {
  final List<Map<String, dynamic>> trend;

  const _WeeklyTrendCard({required this.trend});

  @override
  Widget build(BuildContext context) {
    int weeklyTotal = 0;
    final maxVal = trend.fold<int>(
      1,
      (prev, item) {
        final sum = ((item['present'] as num?)?.toInt() ?? 0) +
            ((item['flagged'] as num?)?.toInt() ?? 0) +
            ((item['rejected'] as num?)?.toInt() ?? 0);
        weeklyTotal += sum;
        return sum > prev ? sum : prev;
      },
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: AppTheme.glassDecoration(radius: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppTheme.kietNavy.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.bar_chart_rounded, size: 19, color: AppTheme.kietNavy),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '7-Day Verification Telemetry',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                      ),
                      Text(
                        'Total weekly scans: $weeklyTotal',
                        style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _legendPill('Present', AppTheme.kietNavy),
                  const SizedBox(width: 8),
                  _legendPill('Flagged', AppTheme.kietOrange),
                  const SizedBox(width: 8),
                  _legendPill('Rejected', AppTheme.errorColor),
                ],
              ),
            ],
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 170,
            child: trend.isEmpty
                ? const Center(
                    child: Text(
                      'No scan telemetry recorded yet.',
                      style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                    ),
                  )
                : Stack(
                    children: [
                      // Subtle horizontal reference grid
                      Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List.generate(
                          4,
                          (_) => Container(
                            height: 1,
                            color: AppTheme.borderSilver.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: trend.map((pt) {
                          final p = (pt['present'] as num?)?.toInt() ?? 0;
                          final f = (pt['flagged'] as num?)?.toInt() ?? 0;
                          final r = (pt['rejected'] as num?)?.toInt() ?? 0;
                          final total = p + f + r;
                          final label = (pt['date'] as String? ?? '').length >= 10
                              ? (pt['date'] as String).substring(5)
                              : (pt['date'] as String? ?? '');
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    '$total',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: total > 0 ? AppTheme.textObsidian : AppTheme.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 28),
                                        child: FractionallySizedBox(
                                          heightFactor: total == 0 ? 0.05 : (total / maxVal).clamp(0.1, 1.0),
                                          child: ClipRRect(
                                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(3)),
                                            child: Column(
                                              children: [
                                                if (r > 0) Expanded(flex: r, child: Container(color: AppTheme.errorColor)),
                                                if (f > 0) Expanded(flex: f, child: Container(color: AppTheme.kietOrange)),
                                                Expanded(
                                                  flex: p > 0 ? p : 1,
                                                  child: Container(
                                                    color: total == 0 ? AppTheme.borderSilver : AppTheme.kietNavy,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    label,
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      if (weeklyTotal == 0)
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppTheme.cardLight.withValues(alpha: 0.92),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: AppTheme.borderSilver),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.timeline_rounded, size: 15, color: AppTheme.kietNavy),
                                SizedBox(width: 6),
                                Text(
                                  'Attendance scan activity will stream here automatically',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _legendPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}

class _RecentSessionsCard extends StatelessWidget {
  final List<Map<String, dynamic>> sessions;
  final VoidCallback onViewAll;

  const _RecentSessionsCard({
    required this.sessions,
    required this.onViewAll,
  });

  @override
  Widget build(BuildContext context) {
    final recent = sessions.take(4).toList();
    return Container(
      decoration: AppTheme.glassDecoration(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppTheme.kietNavy.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.sensors_rounded, size: 18, color: AppTheme.kietNavy),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Recent Lecture Sessions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                      Text('Live campus check-in streams & closed lectures', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: onViewAll,
                  child: const Text('View All →'),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (recent.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20, vertical: 22),
              child: Row(
                children: [
                  Icon(Icons.sensors_off_rounded, size: 18, color: AppTheme.textMuted),
                  SizedBox(width: 10),
                  Text(
                    'No lecture sessions have been started yet.',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                  ),
                ],
              ),
            )
          else
            ...recent.map((s) {
              final isActive = s['status'] == 'ACTIVE';
              String dtStr = '${s['startedAt'] ?? ''}';
              try {
                dtStr = DateFormat('d MMM, h:mm a').format(DateTime.parse(dtStr).toLocal());
              } catch (_) {}
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppTheme.borderSilver, width: 0.7)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.kietNavySoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${s['courseCode'] ?? ''}',
                        style: const TextStyle(color: AppTheme.kietNavy, fontWeight: FontWeight.w700, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${s['courseName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                          Text(dtStr, style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                        ],
                      ),
                    ),
                    Text(
                      '${s['attendanceCount'] ?? 0} scans',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: AppTheme.textObsidian),
                    ),
                    const SizedBox(width: 12),
                    ErpStatusPill(
                      text: isActive ? 'LIVE' : 'CLOSED',
                      color: isActive ? AppTheme.successColor : AppTheme.textMuted,
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class AdminCoursesView extends StatelessWidget {
  final List<Map<String, dynamic>> courses;
  final bool loading;
  final String search;
  final String? branchFilter;
  final List<String> branches;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onBranchChanged;
  final VoidCallback onCreateCourse;
  final VoidCallback onRefresh;
  final ValueChanged<Map<String, dynamic>> onEnroll;
  final ValueChanged<Map<String, dynamic>> onMatrix;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>> onDelete;

  const AdminCoursesView({
    super.key,
    required this.courses,
    required this.loading,
    required this.search,
    required this.branchFilter,
    required this.branches,
    required this.onSearchChanged,
    required this.onBranchChanged,
    required this.onCreateCourse,
    required this.onRefresh,
    required this.onEnroll,
    required this.onMatrix,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final q = search.toLowerCase();
    final filtered = courses.where((c) {
      final code = (c['code'] as String? ?? '').toLowerCase();
      final name = (c['name'] as String? ?? '').toLowerCase();
      final fac = (c['facultyName'] as String? ?? '').toLowerCase();
      final b = c['branch'] as String?;
      return (q.isEmpty || code.contains(q) || name.contains(q) || fac.contains(q)) &&
          (branchFilter == null || b == branchFilter);
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        ErpFilterToolbar(
          searchField: ErpToolbarSearch(
            value: search,
            hintText: 'Search code, title, faculty...',
            onChanged: onSearchChanged,
          ),
          filters: [
            ErpToolbarSelect<String?>(
              prefix: 'Branch',
              value: branchFilter,
              options: [
                const ErpToolbarOption<String?>(value: null, label: 'All Branches'),
                ...branches.map((b) => ErpToolbarOption<String?>(value: b, label: b)),
              ],
              onChanged: onBranchChanged,
            ),
          ],
          resultCountLabel: '${filtered.length} ${filtered.length == 1 ? 'course' : 'courses'}',
          onClearFilters: branchFilter != null ? () => onBranchChanged(null) : null,
          actions: [
            SizedBox(
              height: 40,
              child: ElevatedButton.icon(
                onPressed: onCreateCourse,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(0, 40),
                ),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('New Course'),
              ),
            ),
            ErpSquareIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh Courses',
              onPressed: onRefresh,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          decoration: AppTheme.glassDecoration(radius: 16),
          clipBehavior: Clip.antiAlias,
          child: loading
              ? const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
              : filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(44),
                      child: Center(child: Text('No courses found for current filters.', style: TextStyle(color: AppTheme.textMuted))),
                    )
                  : ErpResponsiveDataTable(
                      minWidth: 840,
                      columnSpacing: 18,
                      horizontalMargin: 20,
                      dataRowMinHeight: 56,
                      dataRowMaxHeight: 66,
                      columns: const [
                            DataColumn(label: Text('Code', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Course Title', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Branch / Term', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Assigned Faculty', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Enrolled', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                          ],
                          rows: filtered.map((c) {
                            final active = c['isActive'] != false;
                            final facName = c['facultyName'] as String?;
                            return DataRow(
                              cells: [
                                DataCell(
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppTheme.kietNavySoft,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${c['code'] ?? ''}',
                                      style: const TextStyle(color: AppTheme.kietNavy, fontWeight: FontWeight.w800, fontSize: 12),
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text('${c['name'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                      Text(
                                        '${c['courseType'] ?? 'CORE'}${c['credits'] != null ? ' • ${c['credits']} Cr' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                DataCell(Text('${c['branch'] ?? '—'}${c['semester'] != null ? ' • Sem ${c['semester']}' : ''}')),
                                DataCell(
                                  Text(
                                    (facName != null && facName.isNotEmpty) ? facName : 'Unassigned',
                                    style: TextStyle(
                                      color: (facName != null && facName.isNotEmpty) ? AppTheme.textObsidian : AppTheme.kietOrange,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  TextButton.icon(
                                    onPressed: () => onEnroll(c),
                                    icon: const Icon(Icons.group_add_outlined, size: 15),
                                    label: Text('${c['enrolledCount'] ?? 0}'),
                                  ),
                                ),
                                DataCell(
                                  ErpStatusPill(
                                    text: active ? 'Active' : 'Inactive',
                                    color: active ? AppTheme.successColor : AppTheme.errorColor,
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.grid_on_rounded, size: 18, color: AppTheme.kietNavy),
                                        tooltip: 'Attendance Matrix & Excel Export',
                                        onPressed: () => onMatrix(c),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.kietNavy),
                                        tooltip: 'Edit Course',
                                        onPressed: () => onEdit(c),
                                      ),
                                      PopupMenuButton<String>(
                                        tooltip: 'More actions',
                                        icon: const Icon(Icons.more_vert_rounded, size: 18, color: AppTheme.textMuted),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        onSelected: (action) {
                                          if (action == 'enroll') onEnroll(c);
                                          if (action == 'delete') onDelete(c);
                                        },
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                            value: 'enroll',
                                            child: Row(
                                              children: [
                                                Icon(Icons.group_add_outlined, size: 17, color: AppTheme.kietNavy),
                                                SizedBox(width: 10),
                                                Text('Manage Enrollment', style: TextStyle(fontSize: 13)),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Row(
                                              children: [
                                                Icon(Icons.delete_outline, size: 17, color: AppTheme.errorColor),
                                                SizedBox(width: 10),
                                                Text('Delete Course', style: TextStyle(fontSize: 13, color: AppTheme.errorColor)),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                    ),
        ),
      ],
    );
  }
}

/// Dedicated Students or Faculty directory view with Excel template download, bulk import,
/// Device Reset (for students), Password Reset, and clean modern ERP data table.
class AdminDirectoryView extends StatelessWidget {
  final String role; // 'STUDENT' or 'FACULTY'
  final List<Map<String, dynamic>> users;
  final List<Map<String, dynamic>> courses;
  final String? currentUserId;
  final bool loading;
  final TextEditingController searchController;
  final String searchQuery;
  final String? branchFilter;
  final String statusFilter;
  final List<String> branches;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onBranchChanged;
  final ValueChanged<String> onStatusChanged;
  final VoidCallback onRefresh;
  final VoidCallback onDownloadTemplate;
  final VoidCallback onImportExcel;
  final VoidCallback onCreateUser;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>>? onInspectStudent;
  final ValueChanged<Map<String, dynamic>> onResetPassword;
  final ValueChanged<Map<String, dynamic>> onResetDevice;
  final ValueChanged<Map<String, dynamic>> onToggleStatus;
  final ValueChanged<Map<String, dynamic>> onDelete;

  const AdminDirectoryView({
    super.key,
    required this.role,
    required this.users,
    required this.courses,
    required this.currentUserId,
    required this.loading,
    required this.searchController,
    required this.searchQuery,
    required this.branchFilter,
    required this.statusFilter,
    required this.branches,
    required this.onSearchChanged,
    required this.onBranchChanged,
    required this.onStatusChanged,
    required this.onRefresh,
    required this.onDownloadTemplate,
    required this.onImportExcel,
    required this.onCreateUser,
    required this.onEdit,
    this.onInspectStudent,
    required this.onResetPassword,
    required this.onResetDevice,
    required this.onToggleStatus,
    required this.onDelete,
  });

  bool get _isStudent => role == 'STUDENT';

  @override
  Widget build(BuildContext context) {
    final q = searchQuery.toLowerCase();
    final filtered = users.where((u) {
      if ((u['role'] as String? ?? '') != role) return false;
      final status = (u['status'] as String? ?? 'ACTIVE').toUpperCase();
      if (status == 'PENDING') return false;
      if (statusFilter != 'ALL' && status != statusFilter) return false;
      if (branchFilter != null && u['branch'] != branchFilter) return false;
      if (q.isEmpty) return true;
      final name = (u['fullName'] as String? ?? '').toLowerCase();
      final email = (u['email'] as String? ?? '').toLowerCase();
      final username = (u['username'] as String? ?? '').toLowerCase();
      final rollNo = (u['rollNo'] as String? ?? '').toLowerCase();
      return name.contains(q) || email.contains(q) || username.contains(q) || rollNo.contains(q);
    }).toList();

    final titleLabel = _isStudent ? 'Students' : 'Faculty';

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Unified Single-Row ERP Filter & Action Toolbar
        ErpFilterToolbar(
          searchField: ErpToolbarSearch(
            controller: searchController,
            value: searchQuery,
            hintText: _isStudent ? 'Search name, email, roll no...' : 'Search faculty name, email...',
            onChanged: onSearchChanged,
          ),
          filters: [
            ErpToolbarSelect<String?>(
              prefix: _isStudent ? 'Branch' : 'Dept',
              value: branchFilter,
              options: [
                ErpToolbarOption<String?>(
                  value: null,
                  label: _isStudent ? 'All Branches' : 'All Depts',
                ),
                ...branches.map((b) => ErpToolbarOption<String?>(value: b, label: b)),
              ],
              onChanged: onBranchChanged,
            ),
            ErpToolbarSelect<String>(
              prefix: 'Status',
              value: statusFilter,
              options: const [
                ErpToolbarOption(value: 'ALL', label: 'All'),
                ErpToolbarOption(value: 'ACTIVE', label: 'Active'),
                ErpToolbarOption(value: 'DEACTIVATED', label: 'Inactive'),
              ],
              onChanged: (v) => onStatusChanged(v ?? 'ALL'),
            ),
          ],
          resultCountLabel: '${filtered.length} ${_isStudent ? (filtered.length == 1 ? 'student' : 'students') : 'faculty'}',
          onClearFilters: (searchQuery.isNotEmpty || branchFilter != null || statusFilter != 'ALL')
              ? () {
                  searchController.clear();
                  onSearchChanged('');
                  onBranchChanged(null);
                  onStatusChanged('ALL');
                }
              : null,
          actions: [
            ErpExcelSplitAction(
              onImport: onImportExcel,
              onDownloadSample: onDownloadTemplate,
              sampleTooltip: 'Download Sample ${_isStudent ? 'Student' : 'Faculty'} Excel (.xlsx)',
            ),
            SizedBox(
              height: 40,
              child: ElevatedButton.icon(
                onPressed: onCreateUser,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(0, 40),
                ),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 16),
                label: Text('New ${_isStudent ? 'Student' : 'Faculty'}'),
              ),
            ),
            ErpSquareIconButton(
              icon: Icons.refresh_rounded,
              tooltip: 'Refresh $titleLabel',
              onPressed: onRefresh,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Directory Table
        Container(
          decoration: AppTheme.glassDecoration(radius: 16),
          clipBehavior: Clip.antiAlias,
          child: loading
              ? const Padding(padding: EdgeInsets.all(48), child: Center(child: CircularProgressIndicator()))
              : filtered.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(44),
                      child: Center(child: Text('No $titleLabel match the current filter.', style: const TextStyle(color: AppTheme.textMuted))),
                    )
                  : ErpResponsiveDataTable(
                      minWidth: _isStudent ? 820 : 680,
                      columnSpacing: _isStudent ? 14 : 24,
                      horizontalMargin: _isStudent ? 16 : 24,
                      columns: [
                            if (_isStudent)
                              const DataColumn(label: Text('Roll No', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text(_isStudent ? 'Student' : 'Faculty Member', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            const DataColumn(label: Text('Branch / Info', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            if (_isStudent) ...[
                              const DataColumn(label: Text('Face ID', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                              const DataColumn(label: Text('Bound Device', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            ] else
                              const DataColumn(label: Text('Assigned Courses', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            const DataColumn(label: Text('Account', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            const DataColumn(label: Text('Actions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                          ],
                          rows: filtered.map((u) {
                            final isSelf = u['id'] == currentUserId;
                            final isActive = (u['status'] as String? ?? 'ACTIVE') == 'ACTIVE';
                            final faceOk = u['faceEnrolled'] == true;
                            final deviceOk = u['deviceRegistered'] == true;
                            final fullName = u['fullName'] as String? ?? '';
                            final assignedCount = _isStudent
                                ? 0
                                : courses.where((c) => c['facultyId'] == u['id']).length;

                            return DataRow(
                              onSelectChanged: (_isStudent && onInspectStudent != null)
                                  ? (_) => onInspectStudent!(u)
                                  : null,
                              cells: [
                                if (_isStudent)
                                  DataCell(Text('${u['rollNo'] ?? '—'}', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600))),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ErpUserAvatar(
                                        userId: u['id'] as String?,
                                        fullName: fullName,
                                        photoVersion: parsePhotoVersion(u['profilePhotoVersion']),
                                        radius: 17,
                                        backgroundColor: (_isStudent ? AppTheme.kietNavy : AppTheme.successColor).withValues(alpha: 0.12),
                                        foregroundColor: _isStudent ? AppTheme.kietNavy : AppTheme.successColor,
                                        fontSize: 12.5,
                                      ),
                                      const SizedBox(width: 10),
                                      ConstrainedBox(
                                        constraints: BoxConstraints(maxWidth: _isStudent ? 230 : 280),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                            Text(
                                              '${u['email'] ?? ''}${u['username'] != null ? ' (@${u['username']})' : ''}',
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
                                    _isStudent
                                        ? '${u['branch'] ?? '—'}${u['semester'] != null ? ' • Sem ${u['semester']}' : ''}${u['section'] != null ? ' (${u['section']})' : ''}'
                                        : '${u['branch'] ?? 'Unassigned'}',
                                  ),
                                ),
                                if (_isStudent) ...[
                                  DataCell(
                                    ErpStatusPill(
                                      text: faceOk ? 'Enrolled' : 'Missing',
                                      color: faceOk ? AppTheme.successColor : AppTheme.warningColor,
                                    ),
                                  ),
                                  DataCell(
                                    ErpStatusPill(
                                      text: deviceOk ? 'Bound' : 'Unbound',
                                      color: deviceOk ? AppTheme.successColor : AppTheme.textMuted,
                                    ),
                                  ),
                                ] else
                                  DataCell(Text('$assignedCount ${assignedCount == 1 ? 'course' : 'courses'}', style: const TextStyle(fontWeight: FontWeight.w600))),
                                DataCell(
                                  ErpStatusPill(
                                    text: isActive ? 'ACTIVE' : 'DEACTIVATED',
                                    color: isActive ? AppTheme.successColor : AppTheme.errorColor,
                                  ),
                                ),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (_isStudent && onInspectStudent != null)
                                        IconButton(
                                          icon: const Icon(Icons.devices_outlined, size: 18, color: AppTheme.kietNavy),
                                          tooltip: 'View Bound Devices & Courses',
                                          constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                                          padding: EdgeInsets.zero,
                                          onPressed: () => onInspectStudent!(u),
                                        ),
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.kietNavy),
                                        tooltip: 'Edit Profile',
                                        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                                        padding: EdgeInsets.zero,
                                        onPressed: () => onEdit(u),
                                      ),
                                      PopupMenuButton<String>(
                                        tooltip: 'More actions',
                                        icon: const Icon(Icons.more_vert_rounded, size: 18, color: AppTheme.textMuted),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        onSelected: (action) {
                                          if (action == 'reset_pw') onResetPassword(u);
                                          if (action == 'reset_dev') onResetDevice(u);
                                          if (action == 'toggle') onToggleStatus(u);
                                          if (action == 'delete') onDelete(u);
                                        },
                                        itemBuilder: (_) => [
                                          if (_isStudent && deviceOk)
                                            const PopupMenuItem(
                                              value: 'reset_dev',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.phonelink_erase_outlined, size: 17, color: AppTheme.kietOrange),
                                                  SizedBox(width: 10),
                                                  Text('Unbind Device', style: TextStyle(fontSize: 13)),
                                                ],
                                              ),
                                            ),
                                          const PopupMenuItem(
                                            value: 'reset_pw',
                                            child: Row(
                                              children: [
                                                Icon(Icons.key_outlined, size: 17, color: AppTheme.kietNavy),
                                                SizedBox(width: 10),
                                                Text('Reset Password', style: TextStyle(fontSize: 13)),
                                              ],
                                            ),
                                          ),
                                          if (!isSelf) ...[
                                            PopupMenuItem(
                                              value: 'toggle',
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    isActive ? Icons.block_outlined : Icons.check_circle_outline,
                                                    size: 17,
                                                    color: isActive ? AppTheme.warningColor : AppTheme.successColor,
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Text(
                                                    isActive ? 'Deactivate' : 'Activate',
                                                    style: const TextStyle(fontSize: 13),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const PopupMenuItem(
                                              value: 'delete',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.delete_outline, size: 17, color: AppTheme.errorColor),
                                                  SizedBox(width: 10),
                                                  Text('Delete Account', style: TextStyle(fontSize: 13, color: AppTheme.errorColor)),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          }).toList(),
                    ),
        ),
      ],
    );
  }
}

class AdminApprovalsView extends StatelessWidget {
  final List<Map<String, dynamic>> pendingUsers;
  final List<Map<String, dynamic>> pendingProfileChanges;
  final List<Map<String, dynamic>> adminUsers;
  final String? currentUserId;
  final ValueChanged<Map<String, dynamic>> onApprove;
  final ValueChanged<Map<String, dynamic>> onReject;
  final ValueChanged<Map<String, dynamic>> onApproveProfileChange;
  final ValueChanged<Map<String, dynamic>> onRejectProfileChange;
  final VoidCallback onCreateAdmin;
  final ValueChanged<Map<String, dynamic>> onEditAdmin;
  final ValueChanged<Map<String, dynamic>> onResetPassword;

  const AdminApprovalsView({
    super.key,
    required this.pendingUsers,
    required this.pendingProfileChanges,
    required this.adminUsers,
    required this.currentUserId,
    required this.onApprove,
    required this.onReject,
    required this.onApproveProfileChange,
    required this.onRejectProfileChange,
    required this.onCreateAdmin,
    required this.onEditAdmin,
    required this.onResetPassword,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Container(
          decoration: AppTheme.glassDecoration(radius: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Row(
                  children: [
                    const Icon(Icons.pending_actions_rounded, color: AppTheme.kietOrange, size: 20),
                    const SizedBox(width: 10),
                    Text(
                      'Pending Self-Registrations (${pendingUsers.length})',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (pendingUsers.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('No accounts awaiting approval.', style: TextStyle(color: AppTheme.textMuted))),
                )
              else
                ...pendingUsers.map((u) => ListTile(
                      title: Text('${u['fullName']} • ${u['role']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text('${u['email']} • Branch: ${u['branch'] ?? '—'} • Roll: ${u['rollNo'] ?? '—'}'),
                      trailing: Wrap(
                        spacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => onApprove(u),
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.successColor),
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('Approve'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => onReject(u),
                            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.errorColor),
                            icon: const Icon(Icons.close, size: 16),
                            label: const Text('Reject'),
                          ),
                        ],
                      ),
                    )),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ErpProfileChangeRequestsCard(
          title: 'Pending Profile Change Requests',
          emptyMessage: 'No faculty or student profile updates awaiting approval.',
          requests: pendingProfileChanges,
          onApprove: onApproveProfileChange,
          onReject: onRejectProfileChange,
        ),
        const SizedBox(height: 20),
        Container(
          decoration: AppTheme.glassDecoration(radius: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Row(
                  children: [
                    const Icon(Icons.admin_panel_settings_outlined, color: AppTheme.kietNavy, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'System Administrators (${adminUsers.length})',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                    ElevatedButton.icon(
                      onPressed: onCreateAdmin,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('New Admin'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              ...adminUsers.map((a) => ListTile(
                    title: Text('${a['fullName']}${a['id'] == currentUserId ? ' (You)' : ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${a['email']}'),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton(icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => onEditAdmin(a)),
                        IconButton(icon: const Icon(Icons.key_outlined, size: 18), onPressed: () => onResetPassword(a)),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      ],
    );
  }
}

class AdminSessionsView extends StatelessWidget {
  final List<Map<String, dynamic>> sessions;
  final VoidCallback onRefresh;

  const AdminSessionsView({
    super.key,
    required this.sessions,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Container(
          decoration: AppTheme.glassDecoration(radius: 16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                child: Row(
                  children: [
                    const Icon(Icons.sensors_rounded, color: AppTheme.kietNavy, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Campus Lecture Sessions (${sessions.length})',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(onPressed: onRefresh, icon: const Icon(Icons.refresh_rounded)),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (sessions.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(36),
                  child: Center(child: Text('No sessions recorded yet.', style: TextStyle(color: AppTheme.textMuted))),
                )
              else
                ErpResponsiveDataTable(
                  minWidth: 680,
                  dataRowMinHeight: 54,
                  dataRowMaxHeight: 60,
                  columns: const [
                        DataColumn(label: Text('Course', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Started At', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Total Scans', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Status', style: TextStyle(fontWeight: FontWeight.w700))),
                      ],
                      rows: sessions.map((s) {
                        final isActive = s['status'] == 'ACTIVE';
                        String dtStr = '${s['startedAt'] ?? ''}';
                        try {
                          dtStr = DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(dtStr).toLocal());
                        } catch (_) {}
                        return DataRow(cells: [
                          DataCell(Text('${s['courseCode']} — ${s['courseName']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                          DataCell(Text(dtStr)),
                          DataCell(Text('${s['attendanceCount'] ?? 0}')),
                          DataCell(ErpStatusPill(text: '${s['status']}', color: isActive ? AppTheme.successColor : AppTheme.textMuted)),
                        ]);
                      }).toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class AdminShortagesView extends StatelessWidget {
  final List<Map<String, dynamic>> shortages;
  final double threshold;
  final String? branchFilter;
  final List<String> branches;
  final ValueChanged<double> onThresholdChanged;
  final ValueChanged<String?> onBranchChanged;
  final VoidCallback onExportExcel;

  const AdminShortagesView({
    super.key,
    required this.shortages,
    required this.threshold,
    required this.branchFilter,
    required this.branches,
    required this.onThresholdChanged,
    required this.onBranchChanged,
    required this.onExportExcel,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        ErpFilterToolbar(
          filters: [
            ErpToolbarSelect<double>(
              prefix: 'Threshold',
              value: threshold,
              options: const [
                ErpToolbarOption(value: 75.0, label: 'Below 75% (Standard)'),
                ErpToolbarOption(value: 70.0, label: 'Below 70%'),
                ErpToolbarOption(value: 65.0, label: 'Below 65%'),
              ],
              onChanged: (v) {
                if (v != null) onThresholdChanged(v);
              },
            ),
            ErpToolbarSelect<String?>(
              prefix: 'Branch',
              value: branchFilter,
              options: [
                const ErpToolbarOption<String?>(value: null, label: 'All Branches'),
                ...branches.map((b) => ErpToolbarOption<String?>(value: b, label: b)),
              ],
              onChanged: onBranchChanged,
            ),
          ],
          resultCountLabel: '${shortages.length} ${shortages.length == 1 ? 'record' : 'records'}',
          onClearFilters: (threshold != 75.0 || branchFilter != null)
              ? () {
                  onThresholdChanged(75.0);
                  onBranchChanged(null);
                }
              : null,
          actions: [
            SizedBox(
              height: 40,
              child: ElevatedButton.icon(
                onPressed: onExportExcel,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.kietNavy,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(0, 40),
                ),
                icon: const Icon(Icons.download_rounded, size: 16),
                label: const Text('Export Shortages (.xlsx)'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          decoration: AppTheme.glassDecoration(radius: 16),
          clipBehavior: Clip.antiAlias,
          child: shortages.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(40),
                  child: Center(
                    child: Text(
                      'No students below ${threshold.toInt()}% attendance.',
                      style: const TextStyle(color: AppTheme.textMuted),
                    ),
                  ),
                )
              : ErpResponsiveDataTable(
                  minWidth: 760,
                  columnSpacing: 18,
                  horizontalMargin: 20,
                  dataRowMinHeight: 56,
                  dataRowMaxHeight: 64,
                  columns: const [
                        DataColumn(label: Text('Roll No', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Branch', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Course', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Attended', style: TextStyle(fontWeight: FontWeight.w700))),
                        DataColumn(label: Text('Attendance %', style: TextStyle(fontWeight: FontWeight.w700))),
                      ],
                      rows: shortages.map((item) {
                        final pct = (item['attendancePercentage'] as num?)?.toDouble() ?? 0.0;
                        return DataRow(cells: [
                          DataCell(Text('${item['rollNo'] ?? '—'}', style: const TextStyle(fontFamily: 'monospace'))),
                          DataCell(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('${item['studentName'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text('${item['studentEmail'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                              ],
                            ),
                          ),
                          DataCell(Text('${item['branch'] ?? '—'}')),
                          DataCell(Text('${item['courseCode']} • ${item['courseName']}')),
                          DataCell(Text('${item['attendedCount']} / ${item['totalSessions']}')),
                          DataCell(
                            ErpStatusPill(
                              text: '${pct.toStringAsFixed(1)}%',
                              color: AppTheme.errorColor,
                            ),
                          ),
                        ]);
                      }).toList(),
                ),
        ),
      ],
    );
  }
}
