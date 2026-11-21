import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import 'face_comparison_dialog.dart';

class ReviewQueueScreen extends ConsumerStatefulWidget {
  const ReviewQueueScreen({super.key});

  @override
  ConsumerState<ReviewQueueScreen> createState() => _ReviewQueueScreenState();
}

class _ReviewQueueScreenState extends ConsumerState<ReviewQueueScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadQueue();
  }

  Future<void> _loadQueue() async {
    try {
      final data = await ref.read(apiClientProvider).getReviewQueue();
      setState(() {
        _items = List<Map<String, dynamic>>.from(data['content'] ?? []);
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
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
      _loadQueue(); // Refresh
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Queue'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/faculty/sessions'),
          tooltip: 'Back',
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_outline, size: 64, color: Colors.grey.shade400),
                      const SizedBox(height: 16),
                      Text('No flagged scans', style: TextStyle(color: Colors.grey.shade600, fontSize: 18)),
                      const SizedBox(height: 8),
                      const Text('All clear! No scans require review.'),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadQueue,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.length,
                    itemBuilder: (context, index) {
                      final item = _items[index];
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppTheme.borderSilver,
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF191919).withValues(alpha: 0.05),
                              blurRadius: 16,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primaryColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.warning_amber_rounded, color: AppTheme.primaryColor, size: 20),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      item['studentName'] ?? 'Unknown Student',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: AppTheme.textObsidian,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: AppTheme.surfacePlatinum,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: AppTheme.borderSilver, width: 0.8),
                                    ),
                                    child: Text(
                                      item['courseCode'] ?? '',
                                      style: const TextStyle(
                                        color: AppTheme.textObsidian,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.primaryColor.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.2)),
                                ),
                                child: Text(
                                  formatFlaggedReason(item['flaggedReason'] as String?),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: AppTheme.textObsidian,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),

                              // Layer results
                              if (item['layerResults'] != null)
                                ...List<Map<String, dynamic>>.from(item['layerResults']).map((layer) {
                                  final passed = layer['passed'] as bool? ?? false;
                                  final layerName = layer['layer'] as String? ?? '';
                                  final detail = layer['detail'] as String? ?? '';
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      children: [
                                        Icon(
                                          passed ? Icons.check_circle : Icons.cancel,
                                          size: 15,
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
                                }),

                              const SizedBox(height: 14),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  ElevatedButton.icon(
                                    icon: const Icon(Icons.face_retouching_natural_rounded, size: 16),
                                    label: const Text('Compare Faces'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.primaryColor,
                                      foregroundColor: AppTheme.canvasWhite,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    onPressed: () {
                                      FaceComparisonDialog.show(
                                        context,
                                        scanId: item['scanId']?.toString() ?? '',
                                        studentId: item['studentId']?.toString() ?? '',
                                        studentName: item['studentName'] ?? 'Student',
                                        studentEmail: item['studentEmail'],
                                        courseCode: item['courseCode'],
                                        flaggedReason: formatFlaggedReason(item['flaggedReason'] as String?),
                                        submittedAt: item['flaggedAt']?.toString(),
                                        layerResults: item['layerResults'] as List<dynamic>?,
                                        onReview: (_) => _loadQueue(),
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 10),
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.close, size: 16),
                                    label: const Text('Reject'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.errorColor,
                                      side: BorderSide(color: AppTheme.errorColor.withValues(alpha: 0.5)),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    onPressed: () => _review(item['scanId'], 'REJECTED'),
                                  ),
                                  const SizedBox(width: 10),
                                  ElevatedButton.icon(
                                    icon: const Icon(Icons.check, size: 16),
                                    label: const Text('Approve'),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.successColor,
                                      foregroundColor: AppTheme.canvasWhite,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                    ),
                                    onPressed: () => _review(item['scanId'], 'APPROVED'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
