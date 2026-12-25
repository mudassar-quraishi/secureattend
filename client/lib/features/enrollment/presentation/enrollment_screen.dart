import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/device_fingerprint_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/erp_shell.dart';

class EnrollmentScreen extends ConsumerStatefulWidget {
  const EnrollmentScreen({super.key});

  @override
  ConsumerState<EnrollmentScreen> createState() => _EnrollmentScreenState();
}

class _EnrollmentScreenState extends ConsumerState<EnrollmentScreen> {
  bool _faceEnrolled = false;
  bool _deviceRegistered = false;
  bool _isLoading = true;
  bool _faceUploading = false;
  bool _deviceRegistering = false;
  Uint8List? _capturedFacePreview;
  Map<String, String> _currentDeviceInfo = const {};

  @override
  void initState() {
    super.initState();
    _loadStatus();
    _loadLocalDevicePreview();
  }

  Future<void> _loadLocalDevicePreview() async {
    try {
      final info = await DeviceFingerprintService.getDeviceInfo();
      if (mounted) setState(() => _currentDeviceInfo = info);
    } catch (_) {}
  }

  Future<void> _loadStatus() async {
    setState(() => _isLoading = true);
    try {
      final status = await ref.read(apiClientProvider).getEnrollmentStatus();
      if (!mounted) return;
      setState(() {
        _faceEnrolled = status['faceEnrolled'] ?? false;
        _deviceRegistered = status['deviceRegistered'] ?? false;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final completedSteps = (_faceEnrolled ? 1 : 0) + (_deviceRegistered ? 1 : 0);
    final allComplete = _faceEnrolled && _deviceRegistered;

    final navItems = [
      const ErpNavItem(
        id: 'dashboard',
        label: 'Academic Dashboard',
        shortLabel: 'Dashboard',
        icon: Icons.dashboard_outlined,
      ),
      const ErpNavItem(
        id: 'scan',
        label: 'Mark Attendance',
        shortLabel: 'Scan',
        icon: Icons.qr_code_scanner_rounded,
      ),
      ErpNavItem(
        id: 'setup',
        label: 'Biometric & Device ID',
        shortLabel: 'Setup',
        icon: Icons.verified_user_outlined,
        badge: allComplete ? 'Done' : '$completedSteps/2',
        badgeColor: allComplete ? AppTheme.successColor : AppTheme.kietOrange,
      ),
    ];

    final compact = isMobileViewport(context);

    return ErpShell(
      portalTitle: 'Student Portal',
      breadcrumb: 'KIET SecureAttend Student / Biometric & Device ID',
      pageTitle: compact ? 'Setup' : 'Biometric & Device Setup',
      navItems: navItems,
      selectedNavId: 'setup',
      onNavSelected: (id) {
        if (id != 'setup') {
          context.go('/student/scan');
        }
      },
      mobileHeaderActions: [
        IconButton(
          onPressed: () => context.go('/student/scan'),
          icon: const Icon(Icons.arrow_back_rounded, color: AppTheme.kietNavy, size: 21),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Dashboard',
        ),
        IconButton(
          onPressed: _loadStatus,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy, size: 21),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Refresh Setup Status',
        ),
      ],
      headerActions: [
        OutlinedButton.icon(
          onPressed: () => context.go('/student/scan'),
          icon: const Icon(Icons.arrow_back_rounded, size: 16),
          label: const Text('Dashboard'),
        ),
        const SizedBox(width: 6),
        IconButton(
          onPressed: _loadStatus,
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy),
          tooltip: 'Refresh Setup Status',
        ),
      ],
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: erpContentPadding(context),
              children: [
                // Onboarding Summary Hero Card (matches Student Dashboard Hero)
                Container(
                  margin: EdgeInsets.only(bottom: compact ? 14 : 20),
                  padding: EdgeInsets.all(compact ? 16 : 22),
                  decoration: AppTheme.flameGlowDecoration(radius: compact ? 15 : 18),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < 520;
                      final stepsBadge = Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: narrow ? 14 : 20,
                          vertical: narrow ? 10 : 16,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(narrow ? 12 : 16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$completedSteps / 2',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: narrow ? 20 : 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'STEPS',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1,
                              ),
                            ),
                          ],
                        ),
                      );
                      final infoCol = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ErpStatusPill(
                                      text: allComplete ? 'VERIFICATION READY' : 'ONBOARDING REQUIRED',
                                      color: allComplete ? AppTheme.successColor : AppTheme.kietOrange,
                                    ),
                                    SizedBox(height: compact ? 10 : 12),
                                    Text(
                                      'Identity & Device Security',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: compact ? 17 : 20,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (narrow) ...[
                                const SizedBox(width: 10),
                                stepsBadge,
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            allComplete
                                ? 'Your face profile and hardware device are bound. You are cleared to scan classroom QR codes.'
                                : 'Complete both verification steps below before attending live QR attendance sessions.',
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: compact ? 12 : 13),
                          ),
                          if (allComplete) ...[
                            const SizedBox(height: 14),
                            ElevatedButton.icon(
                              onPressed: () => context.go('/student/scan'),
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
                              icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                              label: const Text('Go to Mark Attendance'),
                            ),
                          ],
                        ],
                      );
                      if (narrow) return infoCol;
                      return Row(
                        children: [
                          Expanded(child: infoCol),
                          const SizedBox(width: 20),
                          stepsBadge,
                        ],
                      );
                    },
                  ),
                ),

                // Two-Column Step Cards
                LayoutBuilder(
                  builder: (context, constraints) {
                    final twoCol = constraints.maxWidth >= 820;
                    final faceCard = _buildFaceCard();
                    final deviceCard = _buildDeviceCard();
                    if (!twoCol) {
                      return Column(
                        children: [faceCard, const SizedBox(height: 16), deviceCard],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: faceCard),
                        const SizedBox(width: 18),
                        Expanded(child: deviceCard),
                      ],
                    );
                  },
                ),
              ],
            ),
    );
  }

  Widget _buildFaceCard() {
    final compact = isMobileViewport(context);
    return Container(
      padding: EdgeInsets.all(compact ? 15 : 22),
      decoration: AppTheme.glassDecoration(
        radius: compact ? 14 : 16,
        borderColor: _faceEnrolled ? AppTheme.successColor.withValues(alpha: 0.45) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.kietNavySoft,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Text(
                  'STEP 01',
                  style: TextStyle(color: AppTheme.kietNavy, fontWeight: FontWeight.w800, fontSize: 11),
                ),
              ),
              const Spacer(),
              ErpStatusPill(
                text: _faceEnrolled ? 'ENROLLED' : 'PENDING',
                color: _faceEnrolled ? AppTheme.successColor : AppTheme.kietOrange,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              if (_capturedFacePreview != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.memory(_capturedFacePreview!, width: 52, height: 52, fit: BoxFit.cover),
                )
              else
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: (_faceEnrolled ? AppTheme.successColor : AppTheme.kietNavy).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    _faceEnrolled ? Icons.verified_user_rounded : Icons.face_retouching_natural,
                    size: 26,
                    color: _faceEnrolled ? AppTheme.successColor : AppTheme.kietNavy,
                  ),
                ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Face Biometric Enrollment',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _faceEnrolled
                          ? 'Your facial profile is verified for classroom check-in.'
                          : 'Capture a clear front-facing photo to enable biometric attendance.',
                      style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceFrosted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderSilver),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CAPTURE GUIDELINES',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.kietNavy, letterSpacing: 0.8),
                ),
                SizedBox(height: 8),
                _GuidelineRow(text: 'Use bright, even lighting on your face'),
                SizedBox(height: 5),
                _GuidelineRow(text: 'Look straight into the front camera with no mask'),
                SizedBox(height: 5),
                _GuidelineRow(text: 'Ensure only your face is visible in frame'),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 44,
            child: _faceEnrolled
                ? OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.check_circle_rounded, size: 17, color: AppTheme.successColor),
                    label: const Text('Face Profile Active', style: TextStyle(color: AppTheme.successColor, fontWeight: FontWeight.w700)),
                  )
                : ElevatedButton.icon(
                    onPressed: _faceUploading ? null : _startFaceEnrollment,
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
                    icon: _faceUploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.camera_alt_outlined, size: 17),
                    label: Text(_faceUploading ? 'Uploading Face Profile...' : 'Capture & Enroll Face'),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceCard() {
    final compact = isMobileViewport(context);
    final deviceSummary = _describeDevice(_currentDeviceInfo);

    return Container(
      padding: EdgeInsets.all(compact ? 15 : 22),
      decoration: AppTheme.glassDecoration(
        radius: compact ? 14 : 16,
        borderColor: _deviceRegistered ? AppTheme.successColor.withValues(alpha: 0.45) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.kietNavySoft,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: const Text(
                  'STEP 02',
                  style: TextStyle(color: AppTheme.kietNavy, fontWeight: FontWeight.w800, fontSize: 11),
                ),
              ),
              const Spacer(),
              ErpStatusPill(
                text: _deviceRegistered ? 'BOUND' : 'UNBOUND',
                color: _deviceRegistered ? AppTheme.successColor : AppTheme.kietOrange,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: (_deviceRegistered ? AppTheme.successColor : AppTheme.kietNavy).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  _deviceRegistered ? Icons.phonelink_lock_rounded : Icons.smartphone_rounded,
                  size: 26,
                  color: _deviceRegistered ? AppTheme.successColor : AppTheme.kietNavy,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Hardware Device Binding',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.2),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _deviceRegistered
                          ? 'Your account is locked to your registered device.'
                          : 'Bind this phone or browser as your single attendance device.',
                      style: const TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceFrosted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderSilver),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'DETECTED THIS DEVICE',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.kietNavy, letterSpacing: 0.8),
                ),
                const SizedBox(height: 8),
                Text(
                  deviceSummary,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.textObsidian),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Note: Only your Faculty instructor or Admin can unbind a device once registered.',
                  style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 44,
            child: _deviceRegistered
                ? OutlinedButton.icon(
                    onPressed: null,
                    icon: const Icon(Icons.check_circle_rounded, size: 17, color: AppTheme.successColor),
                    label: const Text('Device Bound to Account', style: TextStyle(color: AppTheme.successColor, fontWeight: FontWeight.w700)),
                  )
                : ElevatedButton.icon(
                    onPressed: _deviceRegistering ? null : _registerDevice,
                    icon: _deviceRegistering
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.link_rounded, size: 17),
                    label: Text(_deviceRegistering ? 'Binding Device...' : 'Bind This Device'),
                  ),
          ),
        ],
      ),
    );
  }

  String _describeDevice(Map<String, String> info) {
    final platform = (info['platform'] ?? '').toLowerCase();
    if (platform == 'android') {
      final brand = info['brand'] ?? '';
      final model = info['model'] ?? 'Android Phone';
      final ver = info['version'] != null ? ' • Android ${info['version']}' : '';
      return '${[brand, model].where((e) => e.isNotEmpty).join(' ')}$ver';
    }
    if (platform == 'ios') {
      final name = info['name'] ?? info['model'] ?? 'iOS Device';
      final ver = info['systemVersion'] != null ? ' • iOS ${info['systemVersion']}' : '';
      return '$name$ver';
    }
    if (platform == 'web') {
      final browser = info['browser'] ?? 'Web Browser';
      return 'Browser Client ($browser)';
    }
    if (platform == 'windows') {
      return info['computerName'] ?? 'Windows Workstation';
    }
    return 'Current Attendance Device';
  }

  Future<void> _startFaceEnrollment() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Face Enrollment'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.face_retouching_natural, size: 48, color: AppTheme.kietNavy),
            SizedBox(height: 16),
            Text(
              'Please:\n'
              '• Ensure good, even lighting\n'
              '• Look directly at the front camera\n'
              '• Remove glasses if possible\n'
              '• Keep a neutral expression',
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Open Camera')),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final picker = ImagePicker();
    final XFile? photo = await picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      imageQuality: 90,
      maxWidth: 800,
      maxHeight: 800,
    );

    if (photo == null || !mounted) return;

    setState(() => _faceUploading = true);

    try {
      final bytes = await photo.readAsBytes();
      _capturedFacePreview = bytes;

      await ref.read(apiClientProvider).enrollFace(
        bytes,
        'face_enrollment.jpg',
      );

      if (mounted) {
        setState(() {
          _faceEnrolled = true;
          _faceUploading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Face enrolled successfully!'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _faceUploading = false;
          _capturedFacePreview = null;
        });
        String msg = e.toString();
        if (msg.contains('no face') || msg.contains('face_not_detected')) {
          msg = 'No face detected. Please ensure your face is clearly visible.';
        } else if (msg.contains('multiple')) {
          msg = 'Multiple faces detected. Please ensure only your face is in frame.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }

  Future<void> _registerDevice() async {
    setState(() => _deviceRegistering = true);
    try {
      final fingerprint = await DeviceFingerprintService.getFingerprint();
      final deviceInfo = await DeviceFingerprintService.getDeviceInfo();

      await ref.read(apiClientProvider).registerDevice(
        fingerprintHash: fingerprint,
        deviceInfo: deviceInfo,
      );

      if (mounted) {
        setState(() {
          _deviceRegistered = true;
          _deviceRegistering = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Device registered successfully!'),
            backgroundColor: AppTheme.successColor,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _deviceRegistering = false);
        String msg = e.toString();
        if (msg.contains('already registered') || msg.contains('CONFLICT')) {
          msg = 'A device is already registered for your account. Contact admin or faculty to replace it.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.errorColor),
        );
      }
    }
  }
}

class _GuidelineRow extends StatelessWidget {
  final String text;

  const _GuidelineRow({required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.check_circle_outline, size: 14, color: AppTheme.successColor),
        const SizedBox(width: 7),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
        ),
      ],
    );
  }
}
