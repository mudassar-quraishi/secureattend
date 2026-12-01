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
import '../../auth/providers/auth_provider.dart';
import '../../review/presentation/face_comparison_dialog.dart';

class SessionDashboardScreen extends ConsumerStatefulWidget {
  const SessionDashboardScreen({super.key});

  @override
  ConsumerState<SessionDashboardScreen> createState() => _SessionDashboardScreenState();
}

class _SessionDashboardScreenState extends ConsumerState<SessionDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _sessions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadSessions();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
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

  List<Map<String, dynamic>> get _activeSessions =>
      _sessions.where((s) => s['status'] == 'ACTIVE').toList();
  List<Map<String, dynamic>> get _closedSessions =>
      _sessions.where((s) => s['status'] == 'CLOSED').toList();

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final activeCount = _activeSessions.length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Sessions'),
            Text(
              authState.fullName ?? '',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          // Live dot if any active session
          if (activeCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.successColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.successColor.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: AppTheme.successColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$activeCount live',
                        style: const TextStyle(color: AppTheme.successColor, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.rate_review_outlined),
            onPressed: () => context.go('/faculty/review'),
            tooltip: 'Review Queue',
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              ref.read(authStateProvider.notifier).logout();
              context.go('/login');
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: 'Active (${_activeSessions.length})'),
            Tab(text: 'Closed (${_closedSessions.length})'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/faculty/sessions/create'),
        icon: const Icon(Icons.add),
        label: const Text('New Session'),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildSessionList(_activeSessions, isActive: true),
                _buildSessionList(_closedSessions, isActive: false),
              ],
            ),
    );
  }

  Widget _buildSessionList(List<Map<String, dynamic>> sessions, {required bool isActive}) {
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
              isActive ? 'Tap + to start a new session' : 'Closed sessions will appear here',
              style: const TextStyle(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadSessions,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        itemCount: sessions.length,
        itemBuilder: (context, index) => _SessionCard(
          session: sessions[index],
          isActive: isActive,
          onDisplayTap: () => context.go('/faculty/display/${sessions[index]['id']}'),
          onReviewTap: () => context.go('/faculty/review'),
          onRosterTap: () => _showAttendanceRoster(context, sessions[index]),
        ),
      ),
    );
  }

  void _showAttendanceRoster(BuildContext context, Map<String, dynamic> session) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _AttendanceRosterModal(session: session),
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

  const _SessionCard({
    required this.session,
    required this.isActive,
    required this.onDisplayTap,
    required this.onReviewTap,
    required this.onRosterTap,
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
    final count = session['attendanceCount'] as int? ?? 0;
    final startedAt = _formatDate(session['startedAt'] as String?);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isActive ? AppTheme.primaryColor.withValues(alpha: 0.5) : AppTheme.borderSilver,
          width: 1,
        ),
        boxShadow: [
          if (isActive)
            BoxShadow(
              color: AppTheme.primaryColor.withValues(alpha: 0.16),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          BoxShadow(
            color: const Color(0xFF191919).withValues(alpha: 0.04),
            offset: const Offset(0, 3),
            blurRadius: 12,
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              children: [
                // Status pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isActive ? AppTheme.primaryColor.withValues(alpha: 0.15) : Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isActive ? AppTheme.primaryColor.withValues(alpha: 0.4) : const Color(0x22CED0CE),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: isActive ? AppTheme.primaryColor : Colors.grey,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isActive ? 'LIVE' : 'CLOSED',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isActive ? AppTheme.primaryColor : Colors.grey,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  startedAt,
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Course Code & Name
            Text(
              session['courseCode'] as String? ?? '',
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppTheme.textObsidian,
                letterSpacing: 0.3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              session['courseName'] as String? ?? '',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 16),

            // Stats row
            Row(
              children: [
                _infoBadge(Icons.people, '$count present', AppTheme.primaryColor),
                const SizedBox(width: 8),
                _infoBadge(Icons.timer_outlined, '${session['qrRotationSeconds'] ?? 10}s QR', AppTheme.borderSilver),
                const SizedBox(width: 8),
                _infoBadge(Icons.radar, '${session['geofenceRadiusMeters'] ?? '?'}m fence', AppTheme.borderSilver),
              ],
            ),
            const SizedBox(height: 16),

            // Actions (shadcn style)
            if (isActive)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.tv, size: 16),
                      label: const Text('Display QR'),
                      onPressed: onDisplayTap,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: AppTheme.textPureWhite,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.people_outline, size: 16),
                      label: const Text('Roster'),
                      onPressed: onRosterTap,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textObsidian,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.borderSilver),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                ],
              )
            else
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.people_outline, size: 16),
                      label: const Text('View Roster'),
                      onPressed: onRosterTap,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.textObsidian,
                        side: const BorderSide(color: AppTheme.borderSilver),
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.rate_review_outlined, size: 16),
                      label: const Text('Review Queue'),
                      onPressed: onReviewTap,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textObsidian,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.borderSilver),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
          Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w500)),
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
  ConsumerState<_AttendanceRosterModal> createState() => _AttendanceRosterModalState();
}

class _AttendanceRosterModalState extends ConsumerState<_AttendanceRosterModal> {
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
                try {
                  // Parse minimal JSON: {scanId, studentName, finalStatus, submittedAt}
                  final body = frame.body!;
                  final nameMatch = RegExp(r'"studentName"\s*:\s*"([^"]+)"').firstMatch(body);
                  final statusMatch = RegExp(r'"finalStatus"\s*:\s*"([^"]+)"').firstMatch(body);
                  final timeMatch = RegExp(r'"submittedAt"\s*:\s*"([^"]+)"').firstMatch(body);
                  final scanIdMatch = RegExp(r'"scanId"\s*:\s*"([^"]+)"').firstMatch(body);

                  if (nameMatch != null && statusMatch != null) {
                    final newEntry = {
                      'scanId': scanIdMatch?.group(1) ?? '',
                      'studentName': nameMatch.group(1)!,
                      'studentEmail': '',
                      'studentId': '',
                      'finalStatus': statusMatch.group(1)!,
                      'submittedAt': timeMatch?.group(1),
                      'layerResults': <dynamic>[],
                    };
                    setState(() {
                      // Prepend the new entry so newest is at top
                      _attendees = [newEntry, ..._attendees];
                    });
                  }
                } catch (_) {}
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

  Future<void> _loadAttendance() async {
    setState(() => _isLoading = true);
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
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> get _filteredAttendees {
    return _attendees.where((a) {
      final statusMatch = _filter == 'ALL' || a['finalStatus'] == _filter;
      final name = (a['studentName'] ?? '').toString().toLowerCase();
      final email = (a['studentEmail'] ?? '').toString().toLowerCase();
      final query = _searchQuery.toLowerCase();
      final searchMatch = query.isEmpty || name.contains(query) || email.contains(query);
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
      buffer.writeln('"${a['studentName'] ?? ''}","${a['studentEmail'] ?? ''}","${a['finalStatus'] ?? ''}","${a['submittedAt'] ?? ''}"');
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
    final presentCount = _attendees.where((a) => a['finalStatus'] == 'PRESENT').length;
    final flaggedCount = _attendees.where((a) => a['finalStatus'] == 'FLAGGED').length;
    final rejectedCount = _attendees.where((a) => a['finalStatus'] == 'REJECTED').length;

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: const Border(
            top: BorderSide(color: AppTheme.borderSilver, width: 1),
            left: BorderSide(color: AppTheme.borderSilver, width: 1),
            right: BorderSide(color: AppTheme.borderSilver, width: 1),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF191919).withValues(alpha: 0.1),
              blurRadius: 32,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        child: Column(
          children: [
            // Handle bar
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.borderSilver.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              '$courseCode — Attendance Roster',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textObsidian,
                              ),
                            ),
                            if (isActive) ...[
                              const SizedBox(width: 10),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _isLive
                                      ? AppTheme.primaryColor.withValues(alpha: 0.15)
                                      : Colors.white.withValues(alpha: 0.05),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: _isLive
                                        ? AppTheme.primaryColor.withValues(alpha: 0.45)
                                        : const Color(0x22CED0CE),
                                  ),
                                  boxShadow: _isLive
                                      ? [
                                          BoxShadow(
                                            color: AppTheme.primaryColor.withValues(alpha: 0.25),
                                            blurRadius: 8,
                                            spreadRadius: 1,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 7,
                                      height: 7,
                                      decoration: BoxDecoration(
                                        color: _isLive ? AppTheme.primaryColor : Colors.grey,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _isLive ? 'LIVE' : 'Connecting...',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: _isLive ? AppTheme.primaryColor : Colors.grey,
                                        letterSpacing: 0.8,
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
                          Text(courseName, style: const TextStyle(color: AppTheme.borderSilver, fontSize: 13)),
                        ],
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.download, size: 16),
                    label: const Text('Export CSV'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.textObsidian,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: AppTheme.borderSilver),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                    onPressed: _exportCsv,
                  ),
                ],
              ),
            ),

            // Stat Bento Chips
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  _statChip('Present', '$presentCount', AppTheme.successColor),
                  const SizedBox(width: 8),
                  _statChip('Flagged', '$flaggedCount', AppTheme.primaryColor),
                  const SizedBox(width: 8),
                  _statChip('Rejected', '$rejectedCount', AppTheme.errorColor),
                  const SizedBox(width: 8),
                  _statChip('Total', '${_attendees.length}', AppTheme.borderSilver),
                ],
              ),
            ),

            // Search Bar & Filter Chips
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Column(
                children: [
                  TextField(
                    style: const TextStyle(color: AppTheme.textObsidian, fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Search by student name or email...',
                      hintStyle: const TextStyle(color: Color(0x805F5E5E), fontSize: 13),
                      prefixIcon: const Icon(Icons.search, size: 18, color: AppTheme.borderSilver),
                      isDense: true,
                      filled: true,
                      fillColor: AppTheme.surfaceFrosted,
                      contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppTheme.borderSilver),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppTheme.borderSilver),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: AppTheme.primaryColor, width: 1.5),
                      ),
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['ALL', 'PRESENT', 'FLAGGED', 'REJECTED'].map((f) {
                        final isSelected = _filter == f;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              f,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isSelected ? Colors.white : AppTheme.textObsidian,
                              ),
                            ),
                            selected: isSelected,
                            selectedColor: AppTheme.primaryColor,
                            backgroundColor: Colors.white,
                            side: BorderSide(
                              color: isSelected ? AppTheme.primaryColor : AppTheme.borderSilver,
                            ),
                            onSelected: (_) => setState(() => _filter = f),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0x22CED0CE)),

            // Attendees list
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryColor))
                  : _filteredAttendees.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.person_off_outlined, size: 48, color: AppTheme.borderSilver.withValues(alpha: 0.4)),
                              const SizedBox(height: 12),
                              const Text('No attendees found', style: TextStyle(color: AppTheme.borderSilver, fontSize: 16)),
                            ],
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          itemCount: _filteredAttendees.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final item = _filteredAttendees[index];
                            final name = item['studentName'] ?? 'Unknown';
                            final email = item['studentEmail'] ?? '';
                            final status = item['finalStatus'] as String? ?? 'UNKNOWN';
                            final isFlagged = status.toUpperCase() == 'FLAGGED';
                            final time = item['submittedAt'] != null
                                ? DateFormat('h:mm:ss a').format(DateTime.parse(item['submittedAt']).toLocal())
                                : '';
                            final layers = List<Map<String, dynamic>>.from(item['layerResults'] ?? []);

                            return Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isFlagged
                                      ? AppTheme.primaryColor.withValues(alpha: 0.5)
                                      : AppTheme.borderSilver,
                                  width: isFlagged ? 1.5 : 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF191919).withValues(alpha: 0.03),
                                    offset: const Offset(0, 2),
                                    blurRadius: 8,
                                  ),
                                  if (isFlagged)
                                    BoxShadow(
                                      color: AppTheme.primaryColor.withValues(alpha: 0.12),
                                      blurRadius: 12,
                                      spreadRadius: 1,
                                    ),
                                ],
                              ),
                              child: Theme(
                                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                                child: ExpansionTile(
                                  leading: CircleAvatar(
                                    backgroundColor: _statusColor(status).withValues(alpha: 0.15),
                                    child: Text(
                                      name.isNotEmpty ? name[0].toUpperCase() : '?',
                                      style: TextStyle(color: _statusColor(status), fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  title: Text(
                                    name,
                                    style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textObsidian),
                                  ),
                                  subtitle: Text(
                                    '$email • $time',
                                    style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                  ),
                                  trailing: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: _statusColor(status).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: _statusColor(status).withValues(alpha: 0.3)),
                                    ),
                                    child: Text(
                                      formatStatus(status),
                                      style: TextStyle(
                                        color: _statusColor(status),
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                                      decoration: BoxDecoration(
                                        color: AppTheme.surfaceFrosted,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: AppTheme.borderSilver),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Verification Layer Breakdown:',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.textObsidian,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          if (layers.isEmpty)
                                            const Text(
                                              'No layer telemetry recorded',
                                              style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                            )
                                          else
                                            ...layers.map((l) {
                                              final passed = l['passed'] as bool? ?? false;
                                              final layerName = l['layer']?.toString() ?? '';
                                              final detail = l['detail']?.toString() ?? '';
                                              return Padding(
                                                padding: const EdgeInsets.symmetric(vertical: 3),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      passed ? Icons.check_circle : Icons.cancel,
                                                      size: 14,
                                                      color: passed ? AppTheme.successColor : AppTheme.errorColor,
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      formatLayerName(layerName),
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w600,
                                                        color: AppTheme.textObsidian,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Text(
                                                        formatLayerDetail(layerName, detail, l['score'] as num?),
                                                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                                                        overflow: TextOverflow.ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              );
                                            }),
                                          const SizedBox(height: 12),
                                          // Face comparison and manual override button
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: ElevatedButton.icon(
                                              icon: const Icon(Icons.face_retouching_natural_rounded, size: 16),
                                              label: const Text('Compare Face Images & Review'),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: isFlagged
                                                    ? AppTheme.primaryColor
                                                    : const Color(0xFF2A2A2A),
                                                foregroundColor: Colors.white,
                                                side: BorderSide(
                                                  color: isFlagged
                                                      ? AppTheme.primaryDark
                                                      : const Color(0x33CED0CE),
                                                ),
                                                elevation: 0,
                                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                                                textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                              ),
                                              onPressed: () {
                                                final rawReason = item['flaggedReason']?.toString();
                                                FaceComparisonDialog.show(
                                                  context,
                                                  scanId: item['scanId']?.toString() ?? '',
                                                  studentId: item['studentId']?.toString() ?? '',
                                                  studentName: name,
                                                  studentEmail: email,
                                                  courseCode: null,
                                                  flaggedReason: rawReason != null
                                                      ? formatFlaggedReason(rawReason)
                                                      : (status == 'FLAGGED' ? 'Flagged for verification' : null),
                                                  submittedAt: item['submittedAt']?.toString(),
                                                  layerResults: layers,
                                                  onReview: (_) => _loadAttendance(),
                                                );
                                              },
                                            ),
                                          ),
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
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              offset: const Offset(0, 2),
              blurRadius: 6,
            ),
          ],
        ),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: color)),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 11, color: color.withValues(alpha: 0.9), fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}
