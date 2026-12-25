import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/erp_shell.dart';
import 'face_comparison_dialog.dart';

class ReviewQueueScreen extends ConsumerStatefulWidget {
  const ReviewQueueScreen({super.key});

  @override
  ConsumerState<ReviewQueueScreen> createState() => _ReviewQueueScreenState();
}

class _ReviewQueueScreenState extends ConsumerState<ReviewQueueScreen> {
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _items = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String? _courseFilter;

  @override
  void initState() {
    super.initState();
    _loadQueue();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadQueue() async {
    setState(() => _isLoading = true);
    try {
      final data = await ref.read(apiClientProvider).getReviewQueue();
      if (!mounted) return;
      setState(() {
        _items = List<Map<String, dynamic>>.from(data['content'] ?? []);
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _review(String scanId, String decision) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(apiClientProvider).reviewScan(scanId, decision: decision);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text('Scan ${decision.toLowerCase()}'),
          backgroundColor: decision == 'APPROVED' ? AppTheme.successColor : AppTheme.errorColor,
        ),
      );
      _loadQueue();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
      );
    }
  }

  String _formatTimestamp(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      return DateFormat('d MMM yyyy, h:mm a').format(DateTime.parse(iso).toLocal());
    } catch (_) {
      return iso;
    }
  }

  @override
  Widget build(BuildContext context) {
    final courses = _items
        .map((e) => (e['courseCode'] as String? ?? '').trim())
        .where((c) => c.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final q = _searchQuery.toLowerCase();
    final filtered = _items.where((item) {
      final code = (item['courseCode'] as String? ?? '').trim();
      if (_courseFilter != null && code != _courseFilter) return false;
      if (q.isEmpty) return true;
      final name = (item['studentName'] as String? ?? '').toLowerCase();
      final email = (item['studentEmail'] as String? ?? '').toLowerCase();
      final reason = (item['flaggedReason'] as String? ?? '').toLowerCase();
      return name.contains(q) || email.contains(q) || code.toLowerCase().contains(q) || reason.contains(q);
    }).toList();

    final navItems = [
      const ErpNavItem(
        id: 'sessions',
        label: 'Overview',
        icon: Icons.dashboard_outlined,
      ),
      const ErpNavItem(
        id: 'courses',
        label: 'My Courses & Matrix',
        icon: Icons.grid_on_rounded,
      ),
      const ErpNavItem(
        id: 'students',
        label: 'My Students',
        icon: Icons.groups_outlined,
      ),
      const ErpNavItem(
        id: 'devices',
        label: 'Bound Devices',
        icon: Icons.phonelink_lock_outlined,
      ),
      ErpNavItem(
        id: 'review',
        label: 'Biometric Review',
        icon: Icons.rate_review_outlined,
        badge: _items.isNotEmpty ? '${_items.length}' : null,
        badgeColor: AppTheme.kietOrange,
      ),
    ];

    final compact = isMobileViewport(context);

    return ErpShell(
      portalTitle: 'Faculty Portal',
      pageTitle: compact ? 'Review Queue' : 'Biometric Review Queue',
      navItems: navItems,
      selectedNavId: 'review',
      onNavSelected: (id) {
        if (id == 'review') return;
        if (id == 'sessions') {
          context.go('/faculty/sessions');
        } else {
          context.go('/faculty/sessions?tab=$id');
        }
      },
      mobileHeaderActions: [
        IconButton(
          onPressed: () => context.go('/faculty/sessions'),
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.kietNavy, size: 21),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Back to Overview',
        ),
        IconButton(
          onPressed: _loadQueue,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy, size: 21),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Refresh Queue',
        ),
      ],
      headerActions: [
        SizedBox(
          height: 38,
          child: OutlinedButton.icon(
            onPressed: () => context.go('/faculty/sessions'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 38),
            ),
            icon: const Icon(Icons.arrow_back_rounded, size: 16),
            label: const Text('Back to Overview', style: TextStyle(fontSize: 12.5)),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          onPressed: _loadQueue,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy),
          tooltip: 'Refresh Queue',
        ),
      ],
      child: ListView(
        padding: erpContentPadding(context),
        children: [
          ErpFilterToolbar(
            searchField: ErpToolbarSearch(
              controller: _searchController,
              value: _searchQuery,
              hintText: 'Search student name, email, or course...',
              onChanged: (v) => setState(() => _searchQuery = v),
            ),
            filters: [
              ErpToolbarSelect<String?>(
                prefix: 'Course',
                value: courses.contains(_courseFilter) ? _courseFilter : null,
                options: [
                  const ErpToolbarOption<String?>(value: null, label: 'All Courses'),
                  ...courses.map((c) => ErpToolbarOption<String?>(value: c, label: c)),
                ],
                onChanged: (v) => setState(() => _courseFilter = v),
              ),
            ],
            resultCountLabel: '${filtered.length} pending',
            onClearFilters: (_searchQuery.isNotEmpty || _courseFilter != null)
                ? () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                      _courseFilter = null;
                    });
                  }
                : null,
            actions: [
              ErpSquareIconButton(
                icon: Icons.refresh_rounded,
                tooltip: 'Refresh Review Queue',
                onPressed: _loadQueue,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_isLoading)
            Container(
              padding: const EdgeInsets.all(64),
              decoration: AppTheme.glassDecoration(radius: 16),
              child: const Center(
                child: CircularProgressIndicator(color: AppTheme.kietNavy),
              ),
            )
          else if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 52),
              decoration: AppTheme.glassDecoration(radius: 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: AppTheme.successColor.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.verified_user_outlined,
                          size: 28,
                          color: AppTheme.successColor,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _items.isEmpty ? 'No Flagged Biometric Scans' : 'No Matching Scans',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textObsidian,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _items.isEmpty
                            ? 'All attendance submissions passed verification cleanly. Scans flagged by liveness, face match, or anomaly checks will appear here.'
                            : 'No flagged scans match your current search or course filter.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          SizedBox(
                            height: 40,
                            child: OutlinedButton.icon(
                              onPressed: _loadQueue,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                minimumSize: const Size(0, 40),
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 17),
                              label: const Text('Refresh Queue'),
                            ),
                          ),
                          SizedBox(
                            height: 40,
                            child: ElevatedButton.icon(
                              onPressed: () => context.go('/faculty/sessions'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.kietNavy,
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                minimumSize: const Size(0, 40),
                              ),
                              icon: const Icon(Icons.dashboard_outlined, size: 17),
                              label: const Text('Back to Overview'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            ...filtered.map((item) => _buildReviewCard(item)),
        ],
      ),
    );
  }

  Widget _buildReviewCard(Map<String, dynamic> item) {
    final name = item['studentName'] as String? ?? 'Unknown Student';
    final email = item['studentEmail'] as String? ?? '';
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'S';
    final courseCode = item['courseCode'] as String? ?? '';
    final submittedAt = _formatTimestamp(item['flaggedAt']?.toString());
    final layers = item['layerResults'] != null
        ? List<Map<String, dynamic>>.from(item['layerResults'] as List)
        : const <Map<String, dynamic>>[];

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: AppTheme.glassDecoration(
        radius: 16,
        borderColor: AppTheme.kietOrange.withValues(alpha: 0.35),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: AppTheme.kietOrange.withValues(alpha: 0.12),
                  child: Text(
                    initial,
                    style: const TextStyle(
                      color: AppTheme.kietOrange,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppTheme.textObsidian,
                        ),
                      ),
                      Text(
                        [if (email.isNotEmpty) email, if (submittedAt.isNotEmpty) submittedAt].join(' • '),
                        style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
                if (courseCode.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.kietNavySoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      courseCode,
                      style: const TextStyle(
                        color: AppTheme.kietNavy,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                const ErpStatusPill(text: 'FLAGGED', color: AppTheme.kietOrange),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.kietOrangeSoft,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.kietOrange.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, size: 17, color: AppTheme.kietOrange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      formatFlaggedReason(item['flaggedReason'] as String?),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.textObsidian,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (layers.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceFrosted,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderSilver),
                ),
                child: Column(
                  children: layers.map((layer) {
                    final passed = layer['passed'] as bool? ?? false;
                    final layerName = layer['layer'] as String? ?? '';
                    final detail = layer['detail'] as String? ?? '';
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
                              formatLayerDetail(layerName, detail, layer['score'] as num?),
                              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.end,
                children: [
                  SizedBox(
                    height: 40,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.face_retouching_natural_rounded, size: 16, color: AppTheme.kietNavy),
                      label: const Text('Compare Faces'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () {
                        FaceComparisonDialog.show(
                          context,
                          scanId: item['scanId']?.toString() ?? '',
                          studentId: item['studentId']?.toString() ?? '',
                          studentName: name,
                          studentEmail: email,
                          courseCode: courseCode,
                          flaggedReason: formatFlaggedReason(item['flaggedReason'] as String?),
                          submittedAt: item['flaggedAt']?.toString(),
                          layerResults: item['layerResults'] as List<dynamic>?,
                          onReview: (_) => _loadQueue(),
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    height: 40,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Reject Absent'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.errorColor,
                        side: BorderSide(color: AppTheme.errorColor.withValues(alpha: 0.45)),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _review(item['scanId'].toString(), 'REJECTED'),
                    ),
                  ),
                  SizedBox(
                    height: 40,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text('Approve Present'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.successColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        minimumSize: const Size(0, 40),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => _review(item['scanId'].toString(), 'APPROVED'),
                    ),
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
