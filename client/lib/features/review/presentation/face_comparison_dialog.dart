import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';

/// Modal dialog providing side-by-side visual face comparison for flagged scans.
/// Implemented using the shadcn UI & dark Glassmorphism design system.
class FaceComparisonDialog extends ConsumerStatefulWidget {
  final String scanId;
  final String studentId;
  final String studentName;
  final String? studentEmail;
  final String? courseCode;
  final String? flaggedReason;
  final String? submittedAt;
  final List<dynamic>? layerResults;
  final Function(String decision)? onReview;

  const FaceComparisonDialog({
    super.key,
    required this.scanId,
    required this.studentId,
    required this.studentName,
    this.studentEmail,
    this.courseCode,
    this.flaggedReason,
    this.submittedAt,
    this.layerResults,
    this.onReview,
  });

  static Future<void> show(
    BuildContext context, {
    required String scanId,
    required String studentId,
    required String studentName,
    String? studentEmail,
    String? courseCode,
    String? flaggedReason,
    String? submittedAt,
    List<dynamic>? layerResults,
    Function(String decision)? onReview,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (_) => FaceComparisonDialog(
        scanId: scanId,
        studentId: studentId,
        studentName: studentName,
        studentEmail: studentEmail,
        courseCode: courseCode,
        flaggedReason: flaggedReason,
        submittedAt: submittedAt,
        layerResults: layerResults,
        onReview: onReview,
      ),
    );
  }

  @override
  ConsumerState<FaceComparisonDialog> createState() => _FaceComparisonDialogState();
}

class _FaceComparisonDialogState extends ConsumerState<FaceComparisonDialog> {
  Uint8List? _enrolledImageBytes;
  Uint8List? _scanImageBytes;
  bool _isLoading = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _fetchImages();
  }

  Future<void> _fetchImages() async {
    final api = ref.read(apiClientProvider);
    try {
      final results = await Future.wait([
        api.getEnrolledFaceImage(widget.studentId),
        api.getScanFaceImage(widget.scanId),
      ]);
      if (mounted) {
        setState(() {
          _enrolledImageBytes = results[0];
          _scanImageBytes = results[1];
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleDecision(String decision) async {
    setState(() => _isSubmitting = true);
    try {
      await ref.read(apiClientProvider).reviewScan(widget.scanId, decision: decision);
      if (!mounted) return;
      widget.onReview?.call(decision);
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Attendance $decision successfully'),
          backgroundColor: decision == 'APPROVED' ? AppTheme.successColor : AppTheme.errorColor,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.errorColor),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: compact ? 10 : 16, vertical: compact ? 14 : 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 860),
        decoration: AppTheme.glassDecoration(
          radius: compact ? 14 : 18,
          backgroundColor: Colors.white,
          borderColor: AppTheme.borderSilver,
        ),
        padding: EdgeInsets.all(compact ? 14 : 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header
            _buildHeader(),
            const SizedBox(height: 16),
            Divider(color: AppTheme.borderSilver.withValues(alpha: 0.15), height: 1),
            const SizedBox(height: 16),

            // Flagged Notice Alert Banner
            if (widget.flaggedReason != null && widget.flaggedReason!.isNotEmpty)
              _buildFlagNotice(),

            const SizedBox(height: 16),

            // Images Side by Side
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryColor))
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide = constraints.maxWidth >= 560;
                        if (isWide) {
                          return Row(
                            children: [
                              Expanded(
                                child: _buildImageCard(
                                  'Enrolled Face (Reference Photo)',
                                  'OFFICIAL REFERENCE ID',
                                  _enrolledImageBytes,
                                  Icons.badge_outlined,
                                  isReference: true,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: _buildImageCard(
                                  'Attendance Scan Selfie',
                                  'LIVE CAPTURE SELFIE',
                                  _scanImageBytes,
                                  Icons.camera_front_outlined,
                                  isReference: false,
                                ),
                              ),
                            ],
                          );
                        } else {
                          return ListView(
                            children: [
                              _buildImageCard(
                                'Enrolled Face (Reference Photo)',
                                'OFFICIAL REFERENCE ID',
                                _enrolledImageBytes,
                                Icons.badge_outlined,
                                height: 230,
                                isReference: true,
                              ),
                              const SizedBox(height: 14),
                              _buildImageCard(
                                'Attendance Scan Selfie',
                                'LIVE CAPTURE SELFIE',
                                _scanImageBytes,
                                Icons.camera_front_outlined,
                                height: 230,
                                isReference: false,
                              ),
                            ],
                          );
                        }
                      },
                    ),
            ),

            const SizedBox(height: 16),

            // Telemetry Layer Summary
            if (widget.layerResults != null && widget.layerResults!.isNotEmpty)
              _buildLayerTelemetry(),

            const SizedBox(height: 20),

            // Actions Footer
            _buildActions(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.4), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primaryColor.withValues(alpha: 0.25),
                blurRadius: 12,
              ),
            ],
          ),
          child: const Icon(Icons.face_retouching_natural_rounded, color: AppTheme.primaryColor, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.studentName,
                style: const TextStyle(
                  color: AppTheme.textObsidian,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                [
                  if (widget.studentEmail != null) widget.studentEmail!,
                  if (widget.courseCode != null) 'Course: ${widget.courseCode!}',
                  if (widget.submittedAt != null) 'Time: ${widget.submittedAt!}',
                ].join(' • '),
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.35)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.circle, size: 8, color: AppTheme.primaryColor),
              SizedBox(width: 6),
              Text(
                'FLAGGED SCAN',
                style: TextStyle(
                  color: AppTheme.primaryColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        IconButton(
          icon: const Icon(Icons.close, color: AppTheme.textMuted),
          onPressed: () => Navigator.of(context).pop(),
          splashRadius: 20,
        ),
      ],
    );
  }

  Widget _buildFlagNotice() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppTheme.primaryColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              formatFlaggedReason(widget.flaggedReason!),
              style: const TextStyle(
                color: AppTheme.textObsidian,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageCard(
    String title,
    String badgeText,
    Uint8List? imageBytes,
    IconData fallbackIcon, {
    double? height,
    required bool isReference,
  }) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.borderSilver),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF191919).withValues(alpha: 0.04),
              offset: const Offset(0, 2),
              blurRadius: 8,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Card Title Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isReference
                    ? AppTheme.surfaceFrosted
                    : AppTheme.primaryColor.withValues(alpha: 0.08),
                border: Border(
                  bottom: BorderSide(color: AppTheme.borderSilver.withValues(alpha: 0.7)),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isReference ? Icons.verified_user_outlined : Icons.camera_front_outlined,
                    size: 15,
                    color: isReference ? AppTheme.textObsidian : AppTheme.primaryColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        color: AppTheme.textObsidian,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isReference
                          ? AppTheme.borderSilver.withValues(alpha: 0.4)
                          : AppTheme.primaryColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      badgeText,
                      style: TextStyle(
                        color: isReference ? AppTheme.textObsidian : AppTheme.primaryColor,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Image / Placeholder Container
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (imageBytes != null)
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(
                          imageBytes,
                          fit: BoxFit.contain,
                        ),
                      ),
                    )
                  else
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(fallbackIcon, size: 44, color: AppTheme.borderSilver.withValues(alpha: 0.6)),
                            const SizedBox(height: 10),
                            const Text(
                              'No photo available',
                              style: TextStyle(
                                color: AppTheme.textObsidian,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isReference
                                  ? 'Enrolled embedding is active in database'
                                  : 'Captured during scan; future scans persist photos',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.textMuted,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                // High-tech corner reticles
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.5), width: 1.5),
                        left: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.5), width: 1.5),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.5), width: 1.5),
                        right: BorderSide(color: AppTheme.primaryColor.withValues(alpha: 0.5), width: 1.5),
                      ),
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

  Widget _buildLayerTelemetry() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceFrosted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderSilver),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Multi-Factor Verification Telemetry',
            style: TextStyle(
              color: AppTheme.textObsidian,
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: widget.layerResults!.map((l) {
              final map = l is Map ? l : {};
              final passed = map['passed'] as bool? ?? false;
              final rawName = map['layer']?.toString() ?? '';
              final displayName = formatLayerName(rawName);
              final rawDetail = map['detail']?.toString() ?? '';
              final score = map['score'] as num?;
              final formattedDetail = formatLayerDetail(rawName, rawDetail, score);

              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: passed
                      ? AppTheme.successColor.withValues(alpha: 0.1)
                      : AppTheme.primaryColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: passed
                        ? AppTheme.successColor.withValues(alpha: 0.3)
                        : AppTheme.primaryColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      passed ? Icons.check_circle : Icons.cancel,
                      size: 13,
                      color: passed ? AppTheme.successColor : AppTheme.errorColor,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      formattedDetail.isNotEmpty ? '$displayName • $formattedDetail' : displayName,
                      style: TextStyle(
                        color: passed ? AppTheme.textObsidian : AppTheme.primaryColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildActions() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        OutlinedButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.textObsidian,
            backgroundColor: Colors.white,
            side: const BorderSide(color: AppTheme.borderSilver),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
          child: const Text('Close'),
        ),
        const SizedBox(width: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.close, size: 16),
          label: const Text('Reject Scan'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.errorColor,
            side: BorderSide(color: AppTheme.errorColor.withValues(alpha: 0.5)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onPressed: _isSubmitting ? null : () => _handleDecision('REJECTED'),
        ),
        const SizedBox(width: 12),
        ElevatedButton.icon(
          icon: const Icon(Icons.check_circle_outline, size: 16),
          label: const Text('Approve & Mark Present'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: AppTheme.textPureWhite,
            elevation: 0,
            shadowColor: AppTheme.primaryColor.withValues(alpha: 0.4),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: _isSubmitting ? null : () => _handleDecision('APPROVED'),
        ),
      ],
    );
  }
}
