import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

    final compact = isMobileViewport(context);
    return ListView(
      padding: erpContentPadding(context),
      children: [
        // Modern KPI Grid
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 980
                ? 4
                : constraints.maxWidth >= 340
                    ? 2
                    : 1;
            final gap = compact ? 10.0 : 16.0;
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
            padding: EdgeInsets.fromLTRB(isMobileViewport(context) ? 14 : 18, 14, 12, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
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
                        color: AppTheme.kietOrange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.verified_user_outlined, size: 18, color: AppTheme.kietOrange),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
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
                  ],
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
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: _ClickableUserNameRole(
                              fullName: '${u['fullName'] ?? ''}',
                              role: '${u['role'] ?? ''}',
                              compact: true,
                              onTap: () => UserRegistrationDetailDialog.show(
                                context,
                                user: u,
                                onApprove: () => onApproveUser(u),
                                onReject: () => onRejectUser(u),
                              ),
                            ),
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

    final compact = isMobileViewport(context);
    return Container(
      padding: EdgeInsets.all(compact ? 14 : 20),
      decoration: AppTheme.glassDecoration(radius: compact ? 14 : 16),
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
                  Flexible(
                    child: Column(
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
                  ),
                ],
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _legendPill('Present', AppTheme.kietNavy),
                  _legendPill('Flagged', AppTheme.kietOrange),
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
                              padding: EdgeInsets.symmetric(horizontal: compact ? 2.5 : 8),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    '$total',
                                    style: TextStyle(
                                      fontSize: compact ? 10 : 11,
                                      fontWeight: FontWeight.w700,
                                      color: total > 0 ? AppTheme.textObsidian : AppTheme.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(maxWidth: compact ? 20 : 28),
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
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      label,
                                      style: TextStyle(fontSize: compact ? 9.5 : 11, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                                    ),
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
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
                                Flexible(
                                  child: Text(
                                    'Attendance scan activity will stream here automatically',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.textMuted),
                                  ),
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
            padding: EdgeInsets.fromLTRB(isMobileViewport(context) ? 14 : 18, 14, 12, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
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
                      child: const Icon(Icons.sensors_rounded, size: 18, color: AppTheme.kietNavy),
                    ),
                    const SizedBox(width: 10),
                    const Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Recent Lecture Sessions', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                          Text('Live campus check-in streams & closed lectures', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                        ],
                      ),
                    ),
                  ],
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
                padding: EdgeInsets.symmetric(horizontal: isMobileViewport(context) ? 12 : 18, vertical: 12),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppTheme.borderSilver, width: 0.7)),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 460) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: AppTheme.kietNavySoft,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  '${s['courseCode'] ?? ''}',
                                  style: const TextStyle(color: AppTheme.kietNavy, fontWeight: FontWeight.w700, fontSize: 11),
                                ),
                              ),
                              const Spacer(),
                              ErpStatusPill(
                                text: isActive ? 'LIVE' : 'CLOSED',
                                color: isActive ? AppTheme.successColor : AppTheme.textMuted,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text('${s['courseName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                          const SizedBox(height: 2),
                          Text('$dtStr • ${s['attendanceCount'] ?? 0} scans', style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                        ],
                      );
                    }
                    return Row(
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
                    );
                  },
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
      padding: erpContentPadding(context),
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
        if (loading)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(48),
            child: const Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(36),
            child: const Center(child: Text('No courses found for current filters.', style: TextStyle(color: AppTheme.textMuted))),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 680) {
                return Column(
                  children: filtered.map((c) {
                    final active = c['isActive'] != false;
                    final facName = c['facultyName'] as String?;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: AppTheme.glassDecoration(radius: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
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
                                text: active ? 'Active' : 'Inactive',
                                color: active ? AppTheme.successColor : AppTheme.errorColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('${c['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                          const SizedBox(height: 2),
                          Text(
                            [
                              '${c['branch'] ?? '—'}${c['section'] != null && '${c['section']}'.isNotEmpty ? ' • Sec ${c['section']}' : ''}',
                              if (c['year'] != null) 'Yr ${c['year']}',
                              if (c['semester'] != null) 'Sem ${c['semester']}',
                              '${c['courseType'] ?? 'CORE'}',
                            ].join(' • '),
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Faculty: ${(facName != null && facName.isNotEmpty) ? facName : 'Unassigned'}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: (facName != null && facName.isNotEmpty) ? AppTheme.textObsidian : AppTheme.kietOrange,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => onEnroll(c),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  minimumSize: const Size(0, 34),
                                ),
                                icon: const Icon(Icons.group_add_outlined, size: 15),
                                label: Text('${c['enrolledCount'] ?? 0} enrolled', style: const TextStyle(fontSize: 12)),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => onMatrix(c),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  minimumSize: const Size(0, 34),
                                ),
                                icon: const Icon(Icons.grid_on_rounded, size: 15, color: AppTheme.kietNavy),
                                label: const Text('Matrix', style: TextStyle(fontSize: 12)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 19, color: AppTheme.kietNavy),
                                constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                                padding: EdgeInsets.zero,
                                tooltip: 'Edit Course',
                                onPressed: () => onEdit(c),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 19, color: AppTheme.errorColor),
                                constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                                padding: EdgeInsets.zero,
                                tooltip: 'Delete Course',
                                onPressed: () => onDelete(c),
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
                                DataCell(
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '${c['branch'] ?? '—'}${c['section'] != null && '${c['section']}'.isNotEmpty ? ' • Sec ${c['section']}' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontWeight: FontWeight.w600),
                                      ),
                                      Text(
                                        [
                                          if (c['year'] != null) 'Yr ${c['year']}',
                                          if (c['semester'] != null) 'Sem ${c['semester']}',
                                        ].join(' • '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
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
              );
            },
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
  final int? yearFilter;
  final int? semesterFilter;
  final String statusFilter;
  final List<String> branches;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onBranchChanged;
  final ValueChanged<int?>? onYearChanged;
  final ValueChanged<int?>? onSemesterChanged;
  final ValueChanged<String> onStatusChanged;
  final VoidCallback onRefresh;
  final VoidCallback onDownloadTemplate;
  final VoidCallback onImportExcel;
  final VoidCallback onCreateUser;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final ValueChanged<Map<String, dynamic>>? onInspectStudent;
  final ValueChanged<Map<String, dynamic>> onResetPassword;
  final ValueChanged<Map<String, dynamic>> onResetDevice;
  final ValueChanged<Map<String, dynamic>>? onResetFace;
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
    this.yearFilter,
    this.semesterFilter,
    required this.statusFilter,
    required this.branches,
    required this.onSearchChanged,
    required this.onBranchChanged,
    this.onYearChanged,
    this.onSemesterChanged,
    required this.onStatusChanged,
    required this.onRefresh,
    required this.onDownloadTemplate,
    required this.onImportExcel,
    required this.onCreateUser,
    required this.onEdit,
    this.onInspectStudent,
    required this.onResetPassword,
    required this.onResetDevice,
    this.onResetFace,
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
      if (_isStudent && yearFilter != null && (u['year'] as num?)?.toInt() != yearFilter) {
        return false;
      }
      if (_isStudent && semesterFilter != null && (u['semester'] as num?)?.toInt() != semesterFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final name = (u['fullName'] as String? ?? '').toLowerCase();
      final email = (u['email'] as String? ?? '').toLowerCase();
      final username = (u['username'] as String? ?? '').toLowerCase();
      final rollNo = (u['rollNo'] as String? ?? '').toLowerCase();
      final employeeId = (u['employeeId'] as String? ?? '').toLowerCase();
      return name.contains(q) || email.contains(q) || username.contains(q) || rollNo.contains(q) || employeeId.contains(q);
    }).toList();

    final titleLabel = _isStudent ? 'Students' : 'Faculty';

    return ListView(
      padding: erpContentPadding(context),
      children: [
        // Unified Single-Row ERP Filter & Action Toolbar
        ErpFilterToolbar(
          searchField: ErpToolbarSearch(
            controller: searchController,
            value: searchQuery,
            hintText: _isStudent ? 'Search name, email, roll no...' : 'Search name, email, employee ID...',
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
            if (_isStudent && onYearChanged != null)
              ErpToolbarSelect<int?>(
                prefix: 'Year',
                value: yearFilter,
                options: const [
                  ErpToolbarOption<int?>(value: null, label: 'All Years'),
                  ErpToolbarOption<int?>(value: 1, label: 'Yr 1'),
                  ErpToolbarOption<int?>(value: 2, label: 'Yr 2'),
                  ErpToolbarOption<int?>(value: 3, label: 'Yr 3'),
                  ErpToolbarOption<int?>(value: 4, label: 'Yr 4'),
                ],
                onChanged: onYearChanged!,
              ),
            if (_isStudent && onSemesterChanged != null)
              ErpToolbarSelect<int?>(
                prefix: 'Sem',
                value: semesterFilter,
                options: [
                  const ErpToolbarOption<int?>(value: null, label: 'All Sems'),
                  for (int s = 1; s <= 8; s++)
                    ErpToolbarOption<int?>(value: s, label: 'Sem $s'),
                ],
                onChanged: onSemesterChanged!,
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
          onClearFilters: (searchQuery.isNotEmpty ||
                  branchFilter != null ||
                  (_isStudent && (yearFilter != null || semesterFilter != null)) ||
                  statusFilter != 'ALL')
              ? () {
                  searchController.clear();
                  onSearchChanged('');
                  onBranchChanged(null);
                  if (_isStudent) {
                    onYearChanged?.call(null);
                    onSemesterChanged?.call(null);
                  }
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

        // Directory Table (Desktop) / Compact Cards (Mobile)
        if (loading)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(48),
            child: const Center(child: CircularProgressIndicator()),
          )
        else if (filtered.isEmpty)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(36),
            child: Center(child: Text('No $titleLabel match the current filter.', style: const TextStyle(color: AppTheme.textMuted))),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 680) {
                return Column(
                  children: filtered.map((u) {
                    final isSelf = u['id'] == currentUserId;
                    final isActive = (u['status'] as String? ?? 'ACTIVE') == 'ACTIVE';
                    final faceOk = u['faceEnrolled'] == true;
                    final deviceOk = u['deviceRegistered'] == true;
                    final fullName = u['fullName'] as String? ?? '';
                    final assignedCount = _isStudent
                        ? 0
                        : courses.where((c) => c['facultyId'] == u['id']).length;
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: (_isStudent && onInspectStudent != null)
                          ? () => onInspectStudent!(u)
                          : (!_isStudent
                              ? () => UserRegistrationDetailDialog.show(
                                    context,
                                    user: u,
                                    assignedCoursesCount: assignedCount,
                                  )
                              : null),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(13),
                        decoration: AppTheme.glassDecoration(radius: 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ErpUserAvatar(
                                  userId: u['id'] as String?,
                                  fullName: fullName,
                                  photoVersion: parsePhotoVersion(u['profilePhotoVersion']),
                                  radius: 18,
                                  backgroundColor: (_isStudent ? AppTheme.kietNavy : AppTheme.successColor).withValues(alpha: 0.12),
                                  foregroundColor: _isStudent ? AppTheme.kietNavy : AppTheme.successColor,
                                  fontSize: 12.5,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(fullName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                                      Text(
                                        '${u['email'] ?? ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.kietNavy),
                                  constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                                  padding: EdgeInsets.zero,
                                  onPressed: () => onEdit(u),
                                ),
                                PopupMenuButton<String>(
                                  tooltip: 'More actions',
                                  icon: const Icon(Icons.more_vert_rounded, size: 18, color: AppTheme.textMuted),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  onSelected: (action) {
                                    if (action == 'inspect' && onInspectStudent != null) onInspectStudent!(u);
                                    if (action == 'view_details') {
                                      UserRegistrationDetailDialog.show(context, user: u, assignedCoursesCount: assignedCount);
                                    }
                                    if (action == 'reset_pw') onResetPassword(u);
                                    if (action == 'reset_dev') onResetDevice(u);
                                    if (action == 'reset_face' && onResetFace != null) onResetFace!(u);
                                    if (action == 'toggle') onToggleStatus(u);
                                    if (action == 'delete') onDelete(u);
                                  },
                                  itemBuilder: (_) => [
                                    if (_isStudent && onInspectStudent != null)
                                      const PopupMenuItem(value: 'inspect', child: Text('View Devices & Courses', style: TextStyle(fontSize: 13))),
                                    if (!_isStudent)
                                      const PopupMenuItem(value: 'view_details', child: Text('View Details', style: TextStyle(fontSize: 13))),
                                    if (_isStudent && deviceOk)
                                      const PopupMenuItem(value: 'reset_dev', child: Text('Unbind Device', style: TextStyle(fontSize: 13))),
                                    if (_isStudent && faceOk && onResetFace != null)
                                      const PopupMenuItem(value: 'reset_face', child: Text('Remove Face', style: TextStyle(fontSize: 13))),
                                    const PopupMenuItem(value: 'reset_pw', child: Text('Reset Password', style: TextStyle(fontSize: 13))),
                                    if (!isSelf) ...[
                                      PopupMenuItem(value: 'toggle', child: Text(isActive ? 'Deactivate' : 'Activate', style: const TextStyle(fontSize: 13))),
                                      const PopupMenuItem(value: 'delete', child: Text('Delete Account', style: TextStyle(fontSize: 13, color: AppTheme.errorColor))),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _isStudent
                                  ? [
                                      'Roll: ${u['rollNo'] ?? '—'}',
                                      if (u['branch'] != null) '${u['branch']}',
                                      if (u['year'] != null) 'Yr ${u['year']}',
                                      if (u['semester'] != null) 'Sem ${u['semester']}',
                                      if (u['section'] != null) 'Sec ${u['section']}',
                                    ].join(' • ')
                                  : [
                                      'Emp ID: ${u['employeeId'] ?? '—'}',
                                      '${u['branch'] ?? 'Unassigned'}',
                                      '$assignedCount ${assignedCount == 1 ? 'course' : 'courses'}',
                                    ].join(' • '),
                              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (_isStudent) ...[
                                  ErpStatusPill(text: faceOk ? 'Face OK' : 'No Face', color: faceOk ? AppTheme.successColor : AppTheme.warningColor),
                                  ErpStatusPill(text: deviceOk ? 'Bound' : 'Unbound', color: deviceOk ? AppTheme.successColor : AppTheme.textMuted),
                                ],
                                ErpStatusPill(
                                  text: isActive ? 'ACTIVE' : 'DEACTIVATED',
                                  color: isActive ? AppTheme.successColor : AppTheme.errorColor,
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
                      minWidth: _isStudent ? 820 : 720,
                      columnSpacing: _isStudent ? 10 : 12,
                      horizontalMargin: 12,
                      columns: [
                            DataColumn(label: Text(_isStudent ? 'Roll No' : 'Employee ID', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text(_isStudent ? 'Student' : 'Faculty Member', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            DataColumn(label: Text(_isStudent ? 'Branch / Info' : 'Department', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            if (_isStudent) ...[
                              const DataColumn(label: Text('Face ID', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                              const DataColumn(label: Text('Bound Device', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
                            ] else
                              const DataColumn(label: Text('Courses', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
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
                                  : (!_isStudent
                                      ? (_) => UserRegistrationDetailDialog.show(
                                            context,
                                            user: u,
                                            assignedCoursesCount: assignedCount,
                                          )
                                      : null),
                              cells: [
                                DataCell(
                                  Text(
                                    _isStudent ? '${u['rollNo'] ?? '—'}' : '${u['employeeId'] ?? '—'}',
                                    style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600),
                                  ),
                                ),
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
                                        constraints: BoxConstraints(maxWidth: _isStudent ? 230 : 190),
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
                                  _isStudent
                                      ? Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              '${u['branch'] ?? '—'}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontWeight: FontWeight.w600),
                                            ),
                                            Text(
                                              [
                                                if (u['year'] != null) 'Yr ${u['year']}',
                                                if (u['semester'] != null) 'Sem ${u['semester']}',
                                                if (u['section'] != null) 'Sec ${u['section']}',
                                              ].join(' • '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                            ),
                                          ],
                                        )
                                      : Text('${u['branch'] ?? 'Unassigned'}'),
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
                                          if (action == 'view_details') {
                                            UserRegistrationDetailDialog.show(
                                              context,
                                              user: u,
                                              assignedCoursesCount: assignedCount,
                                            );
                                          }
                                          if (action == 'reset_pw') onResetPassword(u);
                                          if (action == 'reset_dev') onResetDevice(u);
                                          if (action == 'reset_face' && onResetFace != null) onResetFace!(u);
                                          if (action == 'toggle') onToggleStatus(u);
                                          if (action == 'delete') onDelete(u);
                                        },
                                        itemBuilder: (_) => [
                                          if (!_isStudent)
                                            const PopupMenuItem(
                                              value: 'view_details',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.badge_outlined, size: 17, color: AppTheme.kietNavy),
                                                  SizedBox(width: 10),
                                                  Text('View Details', style: TextStyle(fontSize: 13)),
                                                ],
                                              ),
                                            ),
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
                                          if (_isStudent && faceOk && onResetFace != null)
                                            const PopupMenuItem(
                                              value: 'reset_face',
                                              child: Row(
                                                children: [
                                                  Icon(Icons.face_retouching_off_rounded, size: 17, color: AppTheme.kietOrange),
                                                  SizedBox(width: 10),
                                                  Text('Remove Face', style: TextStyle(fontSize: 13)),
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
              );
            },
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
      padding: erpContentPadding(context),
      children: [
        Container(
          decoration: AppTheme.glassDecoration(radius: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: isMobileViewport(context) ? 14 : 18, vertical: 14),
                child: Row(
                  children: [
                    const Icon(Icons.pending_actions_rounded, color: AppTheme.kietOrange, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Pending Self-Registrations (${pendingUsers.length})',
                        style: TextStyle(fontSize: isMobileViewport(context) ? 14 : 15, fontWeight: FontWeight.w700),
                      ),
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
                ...pendingUsers.map((u) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: AppTheme.borderSilver, width: 0.6)),
                      ),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final inline = constraints.maxWidth >= 520;
                          final identity = _ClickableUserNameRole(
                            fullName: '${u['fullName'] ?? ''}',
                            role: '${u['role'] ?? ''}',
                            onTap: () => UserRegistrationDetailDialog.show(
                              context,
                              user: u,
                              onApprove: () => onApprove(u),
                              onReject: () => onReject(u),
                            ),
                          );
                          final actions = Wrap(
                            spacing: 8,
                            runSpacing: 8,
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
                          );
                          if (inline) {
                            return Row(
                              children: [
                                Expanded(child: Align(alignment: Alignment.centerLeft, child: identity)),
                                const SizedBox(width: 12),
                                actions,
                              ],
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              identity,
                              const SizedBox(height: 10),
                              actions,
                            ],
                          );
                        },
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
                padding: EdgeInsets.symmetric(horizontal: isMobileViewport(context) ? 14 : 18, vertical: 14),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.admin_panel_settings_outlined, color: AppTheme.kietNavy, size: 20),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'System Administrators (${adminUsers.length})',
                            style: TextStyle(fontSize: isMobileViewport(context) ? 14 : 15, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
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
      padding: erpContentPadding(context),
      children: [
        Container(
          decoration: AppTheme.glassDecoration(radius: 16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.symmetric(horizontal: isMobileViewport(context) ? 14 : 18, vertical: 12),
                child: Row(
                  children: [
                    const Icon(Icons.sensors_rounded, color: AppTheme.kietNavy, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Campus Lecture Sessions (${sessions.length})',
                        style: TextStyle(fontSize: isMobileViewport(context) ? 14 : 15, fontWeight: FontWeight.w700),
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
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 680) {
                      return Column(
                        children: sessions.map((s) {
                          final isActive = s['status'] == 'ACTIVE';
                          String dtStr = '${s['startedAt'] ?? ''}';
                          try {
                            dtStr = DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(dtStr).toLocal());
                          } catch (_) {}
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            decoration: const BoxDecoration(
                              border: Border(bottom: BorderSide(color: AppTheme.borderSilver, width: 0.7)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text('${s['courseCode']} — ${s['courseName']}',
                                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                                    ),
                                    const SizedBox(width: 8),
                                    ErpStatusPill(text: '${s['status']}', color: isActive ? AppTheme.successColor : AppTheme.textMuted),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text('$dtStr • ${s['attendanceCount'] ?? 0} scans',
                                    style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                              ],
                            ),
                          );
                        }).toList(),
                      );
                    }
                    return ErpResponsiveDataTable(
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
                    );
                  },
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
      padding: erpContentPadding(context),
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
                label: Text(isMobileViewport(context) ? 'Export (.xlsx)' : 'Export Shortages (.xlsx)'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (shortages.isEmpty)
          Container(
            decoration: AppTheme.glassDecoration(radius: 16),
            padding: const EdgeInsets.all(36),
            child: Center(
              child: Text(
                'No students below ${threshold.toInt()}% attendance.',
                style: const TextStyle(color: AppTheme.textMuted),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < 680) {
                return Column(
                  children: shortages.map((item) {
                    final pct = (item['attendancePercentage'] as num?)?.toDouble() ?? 0.0;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(13),
                      decoration: AppTheme.glassDecoration(radius: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('${item['studentName'] ?? ''}',
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                              ),
                              const SizedBox(width: 8),
                              ErpStatusPill(text: '${pct.toStringAsFixed(1)}%', color: AppTheme.errorColor),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text('${item['rollNo'] ?? '—'} • ${item['branch'] ?? '—'} • ${item['courseCode']}',
                              style: const TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                          const SizedBox(height: 4),
                          Text('Attended: ${item['attendedCount']} / ${item['totalSessions']} sessions',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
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
              );
            },
          ),
      ],
    );
  }
}

/// Interactive Name + Role display used in the Admin Approval Panel main list.
/// Displays ONLY the user's name and role; clicking opens [UserRegistrationDetailDialog].
class _ClickableUserNameRole extends StatefulWidget {
  final String fullName;
  final String role;
  final VoidCallback onTap;
  final bool compact;

  const _ClickableUserNameRole({
    required this.fullName,
    required this.role,
    required this.onTap,
    this.compact = false,
  });

  @override
  State<_ClickableUserNameRole> createState() => _ClickableUserNameRoleState();
}

class _ClickableUserNameRoleState extends State<_ClickableUserNameRole> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final normalizedRole = widget.role.toUpperCase();
    final roleColor = switch (normalizedRole) {
      'FACULTY' => AppTheme.successColor,
      'ADMIN' => AppTheme.kietOrange,
      _ => AppTheme.kietNavy,
    };

    return Tooltip(
      message: 'View registration details',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  widget.fullName,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: widget.compact ? 13 : 14.5,
                    color: _hovered ? AppTheme.kietNavy : AppTheme.textObsidian,
                    decoration: _hovered ? TextDecoration.underline : TextDecoration.none,
                    decorationColor: AppTheme.kietNavy,
                  ),
                ),
                ErpStatusPill(
                  text: normalizedRole,
                  color: roleColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Role-adaptive pop-up modal displaying complete registration/profile details.
/// - Faculty: highlights college-assigned Employee ID on its own; omits Roll Number and Father's Name.
/// - Student: shows University Roll No, Father's Name, Branch, Semester, and Section; omits Employee ID.
class UserRegistrationDetailDialog extends StatelessWidget {
  final Map<String, dynamic> user;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final int? assignedCoursesCount;

  const UserRegistrationDetailDialog({
    super.key,
    required this.user,
    this.onApprove,
    this.onReject,
    this.assignedCoursesCount,
  });

  static Future<void> show(
    BuildContext context, {
    required Map<String, dynamic> user,
    VoidCallback? onApprove,
    VoidCallback? onReject,
    int? assignedCoursesCount,
  }) {
    return showDialog(
      context: context,
      builder: (_) => UserRegistrationDetailDialog(
        user: user,
        onApprove: onApprove,
        onReject: onReject,
        assignedCoursesCount: assignedCoursesCount,
      ),
    );
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return '—';
    try {
      return DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(raw.toString()).toLocal());
    } catch (_) {
      return raw.toString();
    }
  }

  String _valueOrDash(dynamic raw, {String prefix = ''}) {
    final s = raw?.toString().trim() ?? '';
    if (s.isEmpty) return '—';
    return '$prefix$s';
  }

  @override
  Widget build(BuildContext context) {
    final role = (user['role'] as String? ?? 'STUDENT').toUpperCase();
    final isFaculty = role == 'FACULTY';
    final isStudent = role == 'STUDENT';
    final status = (user['status'] as String? ?? 'PENDING').toUpperCase();
    final isPending = status == 'PENDING';
    final fullName = _valueOrDash(user['fullName']);
    final employeeId = (user['employeeId'] as String?)?.trim() ?? '';
    final accent = isFaculty
        ? AppTheme.successColor
        : (role == 'ADMIN' ? AppTheme.kietOrange : AppTheme.kietNavy);

    final statusColor = switch (status) {
      'ACTIVE' => AppTheme.successColor,
      'DEACTIVATED' => AppTheme.errorColor,
      _ => AppTheme.kietOrange,
    };

    final detailItems = <(String label, String value, bool mono)>[
      ('Full Name', fullName, false),
      ('Username', _valueOrDash(user['username'], prefix: '@'), false),
      ('Email Address', _valueOrDash(user['email']), false),
      if (isFaculty) ...[
        ('Department / Branch', _valueOrDash(user['branch']), false),
        if (assignedCoursesCount != null)
          ('Assigned Courses', '$assignedCoursesCount', false),
      ],
      if (isStudent) ...[
        ('University Roll No', _valueOrDash(user['rollNo']), true),
        ("Father's Name", _valueOrDash(user['fatherName']), false),
        ('Branch', _valueOrDash(user['branch']), false),
        ('Year', user['year'] != null ? 'Year ${user['year']}' : '—', false),
        ('Semester', user['semester'] != null ? 'Semester ${user['semester']}' : '—', false),
        ('Section', _valueOrDash(user['section'], prefix: 'Section '), false),
      ],
      ('Role', role, false),
      ('Registered On', _formatDate(user['createdAt']), false),
    ];

    final compact = isMobileViewport(context);
    final maxH = MediaQuery.sizeOf(context).height * (compact ? 0.92 : 0.86);

    return Dialog(
      backgroundColor: AppTheme.cardLight,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: compact ? 10 : 20, vertical: compact ? 14 : 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(compact ? 14 : 18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560, maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 18),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceFrosted,
                border: Border(bottom: BorderSide(color: AppTheme.borderSilver)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isFaculty
                          ? Icons.badge_outlined
                          : (isStudent ? Icons.school_outlined : Icons.admin_panel_settings_outlined),
                      color: accent,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fullName,
                          style: const TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textObsidian,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ErpStatusPill(text: role, color: accent),
                            ErpStatusPill(
                              text: isPending ? 'PENDING APPROVAL' : status,
                              color: statusColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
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
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Highlighted Employee ID verification card for Faculty only
                    if (isFaculty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: (employeeId.isNotEmpty ? AppTheme.successColor : AppTheme.warningColor)
                              .withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (employeeId.isNotEmpty ? AppTheme.successColor : AppTheme.warningColor)
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.borderSilver),
                              ),
                              child: Icon(
                                Icons.verified_user_outlined,
                                size: 19,
                                color: employeeId.isNotEmpty ? AppTheme.successColor : AppTheme.warningColor,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'EMPLOYEE ID (COLLEGE ASSIGNED)',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.7,
                                      color: employeeId.isNotEmpty ? AppTheme.successColor : AppTheme.warningColor,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  SelectableText(
                                    employeeId.isNotEmpty ? employeeId : 'Not provided',
                                    style: TextStyle(
                                      fontFamily: employeeId.isNotEmpty ? 'monospace' : null,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: employeeId.isNotEmpty ? AppTheme.textObsidian : AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (employeeId.isNotEmpty)
                              IconButton(
                                tooltip: 'Copy Employee ID',
                                icon: const Icon(Icons.copy_rounded, size: 18, color: AppTheme.kietNavy),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: employeeId));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Copied Employee ID: $employeeId'),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],

                    Text(
                      isFaculty
                          ? 'FACULTY REGISTRATION DETAILS'
                          : (isStudent ? 'STUDENT REGISTRATION DETAILS' : 'ACCOUNT DETAILS'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 10),

                    LayoutBuilder(
                      builder: (context, constraints) {
                        final twoCol = constraints.maxWidth >= 420;
                        const gap = 10.0;
                        final cellWidth = twoCol ? (constraints.maxWidth - gap) / 2 : constraints.maxWidth;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: detailItems.map((item) {
                            return Container(
                              width: cellWidth,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceFrosted,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.borderSilver),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.$1,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  SelectableText(
                                    item.$2,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: item.$3 ? 'monospace' : null,
                                      color: AppTheme.textObsidian,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        );
                      },
                    ),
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
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                  if (onReject != null)
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onReject!();
                      },
                      style: OutlinedButton.styleFrom(foregroundColor: AppTheme.errorColor),
                      icon: const Icon(Icons.close, size: 16),
                      label: const Text('Reject'),
                    ),
                  if (onApprove != null)
                    ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        onApprove!();
                      },
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.successColor),
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Approve'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
