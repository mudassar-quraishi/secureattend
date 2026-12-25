import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:dio/dio.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:intl/intl.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/device_fingerprint_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/erp_shell.dart';
import '../../auth/providers/auth_provider.dart';
import 'web_interop/web_interop.dart' as web_interop;
import 'widgets/student_location_card.dart';

class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

/// Scan flow state machine
enum _ScanPhase {
  idle,        // Waiting for tap
  scanning,    // QR camera open
  capturing,   // Selfie being captured
  verifying,   // Sending to backend
  done,        // Result shown
}

class _ScanScreenState extends ConsumerState<ScanScreen> {
  _ScanPhase _phase = _ScanPhase.idle;
  Map<String, dynamic>? _verificationResult;
  String? _errorMessage;
  bool _enrollmentChecked = false;
  bool _faceEnrolled = false;
  bool _deviceRegistered = false;
  String _selectedNav = 'dashboard';
  Map<String, dynamic>? _dashboard;
  bool _loadingDashboard = true;

  // Collected signals
  String? _qrToken;
  List<int>? _faceFrameBytes;
  Position? _position;

  // Auto-fetched location state (polled every 5s) & geofence checks
  double? _fetchedLat;
  double? _fetchedLng;
  double? _fetchedAccuracy;
  DateTime? _fetchedAt;
  bool _fetchingLocation = false;
  bool _permissionRequested = false;
  String? _locationError;
  Map<String, Map<String, dynamic>> _geofenceChecks = {};

  // Web-only: live geo cached from watchPosition
  double? _webLat;
  double? _webLng;
  double? _webAcc;
  Timer? _autoGeoTimer;

  // Native-only: continuous location stream
  StreamSubscription<Position>? _locationSub;

  // Native QR scanner controller managed in state
  MobileScannerController? _mobileScannerController;

  // Web QR scanner: completer awaited by _buildQrScannerView
  Completer<String>? _webQrCompleter;
  bool _webQrCameraFailed = false;

  @override
  void initState() {
    super.initState();
    _checkEnrollment();
    _loadDashboard();
    _startLocationStream();
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    _autoGeoTimer?.cancel();
    _disposeScannerController();
    if (kIsWeb) {
      try { web_interop.geoStopStream(); } catch (_) {}
    }
    super.dispose();
  }

  void _disposeScannerController() {
    _mobileScannerController?.dispose();
    _mobileScannerController = null;
  }

  Future<void> _releaseScannerController() async {
    final controller = _mobileScannerController;
    _mobileScannerController = null;
    if (controller == null) return;
    try {
      await controller.stop();
    } catch (_) {}
    try {
      controller.dispose();
    } catch (_) {}
    if (!kIsWeb) {
      // Allow Android CameraX / iOS AVCaptureSession to fully release camera hardware before opening selfie camera
      await Future.delayed(const Duration(milliseconds: 300));
    }
  }

  void _startLocationStream() {
    if (kIsWeb) {
      try { web_interop.geoStartStream(); } catch (_) {}
    } else {
      Geolocator.checkPermission().then((perm) async {
        if (perm == LocationPermission.denied && !_permissionRequested) {
          _permissionRequested = true;
          perm = await Geolocator.requestPermission();
        }
        if (perm == LocationPermission.denied ||
            perm == LocationPermission.deniedForever ||
            !mounted) {
          return;
        }
        _locationSub = Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
          ),
        ).listen((pos) {
          if (!mounted) return;
          _position = pos;
        }, onError: (_) {});
      }).catchError((_) {});
    }

    // Fetch immediately on load, then automatically every 5 seconds
    _fetchCurrentLocationAutomatically();
    _autoGeoTimer?.cancel();
    _autoGeoTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _fetchCurrentLocationAutomatically(),
    );
  }

  Future<void> _checkEnrollment() async {
    try {
      final status = await ref.read(apiClientProvider).getEnrollmentStatus();
      setState(() {
        _faceEnrolled = status['faceEnrolled'] as bool? ?? false;
        _deviceRegistered = status['deviceRegistered'] as bool? ?? false;
        _enrollmentChecked = true;
      });
    } catch (_) {
      setState(() => _enrollmentChecked = true);
    }
  }

  Future<void> _loadDashboard() async {
    setState(() => _loadingDashboard = true);
    try {
      final data = await ref.read(apiClientProvider).getStudentDashboard();
      if (mounted) {
        setState(() {
          _dashboard = data;
          _loadingDashboard = false;
        });
        if (_fetchedLat != null && _fetchedLng != null) {
          _validateGeofenceForActiveSessions(_fetchedLat!, _fetchedLng!);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _loadingDashboard = false);
    }
  }

  Future<void> _fetchCurrentLocationAutomatically() async {
    if (_fetchingLocation || !mounted) return;
    setState(() => _fetchingLocation = true);

    try {
      double? lat;
      double? lng;
      double? acc;
      Position? pos;

      if (kIsWeb) {
        try { web_interop.geoStartStream(); } catch (_) {}
        String? lastErr;
        try {
          final raw = web_interop.geoGetLatest();
          final map = jsonDecode(raw) as Map<String, dynamic>;
          if (map['error'] == null && map['lat'] != null && map['lng'] != null) {
            lat = (map['lat'] as num).toDouble();
            lng = (map['lng'] as num).toDouble();
            acc = (map['acc'] as num?)?.toDouble();
          } else {
            lastErr = map['error']?.toString();
          }
        } catch (_) {}

        if (lat == null || lng == null) {
          try {
            var permission = await Geolocator.checkPermission();
            if (permission == LocationPermission.denied && !_permissionRequested) {
              _permissionRequested = true;
              permission = await Geolocator.requestPermission();
            }
            if (permission == LocationPermission.denied) {
              throw Exception('Location permission denied. Allow GPS access in your browser settings.');
            }
            if (permission == LocationPermission.deniedForever) {
              throw Exception('Location permission permanently denied. Enable it in browser settings.');
            }
            pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
                timeLimit: Duration(seconds: 4),
              ),
            );
            lat = pos.latitude;
            lng = pos.longitude;
            acc = pos.accuracy;
          } catch (err) {
            if (_fetchedLat == null && lastErr != null && lastErr != 'No fix yet') {
              throw Exception('Could not fetch GPS location: $lastErr');
            }
            if (_fetchedLat == null) rethrow;
            return;
          }
        }
      } else {
        final serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (!serviceEnabled) {
          throw Exception('Location services are disabled. Please enable GPS.');
        }
        var permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied && !_permissionRequested) {
          _permissionRequested = true;
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.denied) {
          throw Exception('Location permission denied. Allow GPS access in app settings.');
        }
        if (permission == LocationPermission.deniedForever) {
          throw Exception('Location permission permanently denied. Enable it in app settings.');
        }

        // Reuse a fresh fix from the continuous GPS stream when available
        final streamPos = _position;
        if (streamPos != null &&
            DateTime.now().difference(streamPos.timestamp).inSeconds <= 5) {
          pos = streamPos;
        } else {
          pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 4),
            ),
          );
        }
        lat = pos.latitude;
        lng = pos.longitude;
        acc = pos.accuracy;
      }

      if (!mounted) return;
      final fetchedPos = pos ??
          Position(
            latitude: lat,
            longitude: lng,
            timestamp: DateTime.now(),
            accuracy: acc ?? 20.0,
            altitude: 0.0,
            altitudeAccuracy: 0.0,
            heading: 0.0,
            headingAccuracy: 0.0,
            speed: 0.0,
            speedAccuracy: 0.0,
          );

      setState(() {
        _fetchedLat = lat;
        _fetchedLng = lng;
        _fetchedAccuracy = acc;
        _fetchedAt = DateTime.now();
        _locationError = null;
        _position = fetchedPos;
        if (kIsWeb) {
          _webLat = lat;
          _webLng = lng;
          _webAcc = acc;
        }
      });

      await _validateGeofenceForActiveSessions(lat, lng);
    } catch (e) {
      if (mounted) {
        setState(() {
          _locationError = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _fetchingLocation = false);
    }
  }

  Future<void> _validateGeofenceForActiveSessions(double lat, double lng) async {
    final activeSessions = (_dashboard?['activeSessions'] as List?)
            ?.cast<Map<String, dynamic>>() ??
        const [];
    if (activeSessions.isEmpty) {
      if (mounted) setState(() => _geofenceChecks = {});
      return;
    }

    final api = ref.read(apiClientProvider);
    final updated = <String, Map<String, dynamic>>{};
    await Future.wait(activeSessions.map((live) async {
      final sessionId = live['sessionId']?.toString();
      if (sessionId == null || sessionId.isEmpty) return;
      try {
        final result = await api.checkStudentLocation(
          sessionId: sessionId,
          latitude: lat,
          longitude: lng,
        );
        updated[sessionId] = result;
      } catch (e) {
        updated[sessionId] = {'error': _parseDioError(e)};
      }
    }));

    if (mounted) {
      setState(() => _geofenceChecks = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    if (_phase != _ScanPhase.idle) {
      return Scaffold(
        backgroundColor: AppTheme.canvasWhite,
        appBar: AppBar(
          backgroundColor: AppTheme.kietNavy,
          foregroundColor: Colors.white,
          title: const Text('Attendance Check-In', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
          leading: IconButton(
            icon: const Icon(Icons.close, color: Colors.white),
            tooltip: 'Cancel Check-In',
            onPressed: () {
              _releaseScannerController();
              setState(() => _phase = _ScanPhase.idle);
            },
          ),
        ),
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: _buildPhaseContent(),
        ),
      );
    }

    final activeSessions = (_dashboard?['activeSessions'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final liveUnmarked = activeSessions.where((s) => s['alreadyMarked'] != true).length;

    final navItems = [
      ErpNavItem(
        id: 'dashboard',
        label: 'Academic Dashboard',
        shortLabel: 'Dashboard',
        icon: Icons.dashboard_outlined,
        badge: liveUnmarked > 0 ? '$liveUnmarked Live' : null,
        badgeColor: AppTheme.kietOrange,
      ),
      const ErpNavItem(
        id: 'scan',
        label: 'Mark Attendance',
        shortLabel: 'Scan',
        icon: Icons.qr_code_scanner_rounded,
      ),
      const ErpNavItem(
        id: 'setup',
        label: 'Biometric & Device ID',
        shortLabel: 'Setup',
        icon: Icons.verified_user_outlined,
      ),
    ];

    final currentMeta = navItems.firstWhere((n) => n.id == _selectedNav, orElse: () => navItems.first);
    final compact = isMobileViewport(context);

    return ErpShell(
      portalTitle: 'Student Portal',
      breadcrumb: 'KIET SecureAttend Student / ${currentMeta.label}',
      pageTitle: compact ? (currentMeta.shortLabel ?? currentMeta.label) : currentMeta.label,
      navItems: navItems,
      selectedNavId: _selectedNav,
      onNavSelected: (id) {
        if (id == 'setup') {
          context.go('/student/enrollment');
        } else {
          setState(() => _selectedNav = id);
        }
      },
      mobileHeaderActions: [
        IconButton(
          onPressed: _startScanFlow,
          icon: const Icon(Icons.qr_code_scanner_rounded, color: AppTheme.kietOrange, size: 22),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Scan QR',
        ),
        IconButton(
          onPressed: () => _showAttendanceHistoryModal(context),
          icon: const Icon(Icons.history_rounded, color: AppTheme.kietNavy, size: 22),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Attendance History',
        ),
        IconButton(
          onPressed: () {
            _checkEnrollment();
            _loadDashboard();
          },
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy, size: 21),
          constraints: const BoxConstraints.tightFor(width: 38, height: 38),
          padding: EdgeInsets.zero,
          tooltip: 'Refresh',
        ),
      ],
      headerActions: [
        ElevatedButton.icon(
          onPressed: _startScanFlow,
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
          icon: const Icon(Icons.qr_code_scanner, size: 16),
          label: const Text('Scan QR'),
        ),
        const SizedBox(width: 6),
        IconButton(
          onPressed: () => _showAttendanceHistoryModal(context),
          icon: const Icon(Icons.history_rounded, color: AppTheme.kietNavy),
          tooltip: 'Attendance History',
        ),
        IconButton(
          onPressed: () {
            _checkEnrollment();
            _loadDashboard();
          },
          icon: const Icon(Icons.refresh_rounded, color: AppTheme.kietNavy),
          tooltip: 'Refresh',
        ),
      ],
      child: _selectedNav == 'scan' ? Padding(padding: erpContentPadding(context), child: _buildIdleView()) : _buildStudentDashboardView(authState),
    );
  }

  Widget _buildStudentDashboardView(AuthState authState) {
    final compact = isMobileViewport(context);
    final needsEnrollment = _enrollmentChecked && (!_faceEnrolled || !_deviceRegistered);
    final overallPct = (_dashboard?['overallPercentage'] as num?)?.toDouble() ?? 100.0;
    final totalAttended = (_dashboard?['totalAttended'] as num?)?.toInt() ?? 0;
    final totalSessions = (_dashboard?['totalSessions'] as num?)?.toInt() ?? 0;
    final courses = (_dashboard?['courses'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final activeSessions = (_dashboard?['activeSessions'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    final standingSafe = overallPct >= 75.0 || totalSessions == 0;

    return ListView(
      padding: erpContentPadding(context),
      children: [
        if (needsEnrollment)
          Container(
            margin: EdgeInsets.only(bottom: compact ? 12 : 18),
            padding: EdgeInsets.all(compact ? 12 : 16),
            decoration: BoxDecoration(
              color: AppTheme.kietOrangeSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.kietOrange.withValues(alpha: 0.35)),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 460;
                final msgRow = Row(
                  children: [
                    Container(
                      width: compact ? 34 : 38,
                      height: compact ? 34 : 38,
                      decoration: BoxDecoration(
                        color: AppTheme.kietOrange.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.warning_amber_rounded, color: AppTheme.kietOrange, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Onboarding required: ${[if (!_faceEnrolled) 'Face not enrolled', if (!_deviceRegistered) 'Device not bound'].join(' • ')}',
                        style: TextStyle(
                          color: AppTheme.textObsidian,
                          fontWeight: FontWeight.w600,
                          fontSize: compact ? 12.5 : 13.5,
                        ),
                      ),
                    ),
                  ],
                );
                final btn = ElevatedButton(
                  onPressed: () => context.go('/student/enrollment'),
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
                  child: const Text('Complete Setup'),
                );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [msgRow, const SizedBox(height: 10), btn],
                  );
                }
                return Row(children: [Expanded(child: msgRow), const SizedBox(width: 12), btn]);
              },
            ),
          ),

        // Modern KIET Student Attendance Hero Card
        Container(
          margin: EdgeInsets.only(bottom: compact ? 14 : 20),
          padding: EdgeInsets.all(compact ? 16 : 22),
          decoration: AppTheme.flameGlowDecoration(radius: compact ? 15 : 18),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 520;
              final scoreBadge = Container(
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
                      '${overallPct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: narrow ? 22 : 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'OVERALL',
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
              final textBlock = Column(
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
                              text: totalSessions == 0
                                  ? 'NO LECTURES YET'
                                  : standingSafe
                                      ? 'ABOVE 75% TARGET'
                                      : 'BELOW 75% THRESHOLD',
                              color: standingSafe ? AppTheme.successColor : AppTheme.kietOrange,
                            ),
                            SizedBox(height: compact ? 10 : 12),
                            Text(
                              'Welcome, ${authState.fullName ?? 'Student'}',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: compact ? 17.5 : 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (narrow) ...[
                        const SizedBox(width: 10),
                        scoreBadge,
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    totalSessions == 0
                        ? '${courses.length} enrolled courses • Ready for live attendance scans'
                        : '$totalAttended attended out of $totalSessions held sessions across ${courses.length} subjects',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: compact ? 12 : 13),
                  ),
                  SizedBox(height: compact ? 14 : 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _startScanFlow,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.kietOrange,
                          padding: EdgeInsets.symmetric(horizontal: compact ? 13 : 18, vertical: compact ? 10 : 12),
                        ),
                        icon: const Icon(Icons.qr_code_scanner_rounded, size: 16),
                        label: const Text('Scan Lecture QR'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _showManualTokenDialog,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.14),
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 15, vertical: compact ? 10 : 11),
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                        ),
                        icon: const Icon(Icons.keyboard_alt_outlined, size: 16, color: Colors.white),
                        label: const Text('Enter QR ID'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _showAttendanceHistoryModal(context),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.1),
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 15, vertical: compact ? 10 : 11),
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                        ),
                        icon: const Icon(Icons.history_rounded, size: 16, color: Colors.white),
                        label: const Text('History'),
                      ),
                    ],
                  ),
                ],
              );

              if (narrow) return textBlock;
              return Row(
                children: [
                  Expanded(child: textBlock),
                  const SizedBox(width: 20),
                  scoreBadge,
                ],
              );
            },
          ),
        ),

        // Live lecture banners
        ...activeSessions.map((live) {
          final marked = live['alreadyMarked'] == true;
          final sessionId = live['sessionId']?.toString() ?? '';
          final geoCheck = _geofenceChecks[sessionId];
          return Container(
            margin: EdgeInsets.only(bottom: compact ? 12 : 16),
            padding: EdgeInsets.all(compact ? 14 : 18),
            decoration: AppTheme.glassDecoration(
              radius: compact ? 14 : 16,
              borderColor: marked ? AppTheme.successColor.withValues(alpha: 0.5) : AppTheme.kietOrange.withValues(alpha: 0.6),
              glow: !marked,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 500;
                final infoCol = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ErpStatusPill(
                          text: marked ? 'ATTENDANCE RECORDED' : 'LECTURE LIVE NOW',
                          color: marked ? AppTheme.successColor : AppTheme.kietOrange,
                        ),
                        if (geoCheck != null && geoCheck['error'] == null)
                          ErpStatusPill(
                            text: geoCheck['withinGeofence'] == true
                                ? 'IN GEOFENCE'
                                : 'OUTSIDE GEOFENCE',
                            color: geoCheck['withinGeofence'] == true
                                ? AppTheme.successColor
                                : AppTheme.errorColor,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${live['courseCode']} — ${live['courseName']}',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: compact ? 14.5 : 15.5),
                    ),
                    Text(
                      'Instructor: ${live['facultyName'] ?? 'Faculty'}',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                    ),
                  ],
                );
                final actionBtns = marked
                    ? null
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _showManualTokenDialog,
                            icon: const Icon(Icons.keyboard_alt_outlined, size: 16),
                            label: const Text('Enter QR ID'),
                          ),
                          ElevatedButton.icon(
                            onPressed: _startScanFlow,
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
                            icon: const Icon(Icons.qr_code_scanner, size: 16),
                            label: const Text('Mark Now'),
                          ),
                        ],
                      );
                if (narrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      infoCol,
                      if (actionBtns != null) ...[
                        const SizedBox(height: 12),
                        actionBtns,
                      ],
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: infoCol),
                    if (actionBtns != null) ...[
                      const SizedBox(width: 12),
                      actionBtns,
                    ],
                  ],
                );
              },
            ),
          );
        }),

        // Current Location & Geofence Validation Card
        StudentLocationCard(
          latitude: _fetchedLat,
          longitude: _fetchedLng,
          accuracyMeters: _fetchedAccuracy,
          fetchedAt: _fetchedAt,
          isFetching: _fetchingLocation,
          errorMessage: _locationError,
          activeSessions: activeSessions,
          geofenceChecks: _geofenceChecks,
        ),
        const SizedBox(height: 18),

        // KPI Row
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 780 ? 3 : 1;
            const gap = 14.0;
            final w = (constraints.maxWidth - (cols - 1) * gap) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(
                  width: w,
                  child: ErpKpiCard(
                    label: 'Enrolled Courses',
                    value: '${courses.length}',
                    tag: 'ACTIVE',
                    helper: '$totalAttended / $totalSessions sessions attended',
                    icon: Icons.menu_book_rounded,
                    accentColor: AppTheme.kietNavy,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: ErpKpiCard(
                    label: 'Face Biometrics',
                    value: _faceEnrolled ? 'Verified' : 'Pending',
                    tag: _faceEnrolled ? 'READY' : 'SETUP',
                    helper: _faceEnrolled ? 'ArcFace profile enrolled' : 'Tap to enroll face',
                    icon: Icons.face_retouching_natural,
                    accentColor: _faceEnrolled ? AppTheme.successColor : AppTheme.kietOrange,
                    onTap: () => context.go('/student/enrollment'),
                  ),
                ),
                SizedBox(
                  width: w,
                  child: ErpKpiCard(
                    label: 'Device Binding',
                    value: _deviceRegistered ? 'Bound' : 'Unbound',
                    tag: _deviceRegistered ? 'SECURE' : 'SETUP',
                    helper: authState.branch != null ? 'Branch: ${authState.branch}' : 'Hardware lock status',
                    icon: Icons.phonelink_lock_outlined,
                    accentColor: _deviceRegistered ? AppTheme.kietNavy : AppTheme.kietOrange,
                    onTap: () => context.go('/student/enrollment'),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 20),

          // Subject-wise attendance container
        Container(
          padding: EdgeInsets.all(compact ? 14 : 20),
          decoration: AppTheme.glassDecoration(radius: compact ? 14 : 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Enrolled Subjects', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text('Subject-wise attendance vs 75% target', style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted)),
                    ],
                  ),
                  TextButton.icon(
                    onPressed: () => _showAttendanceHistoryModal(context),
                    icon: const Icon(Icons.history_rounded, size: 16),
                    label: const Text('Scan Audit Log'),
                  ),
                ],
              ),
              const Divider(height: 18),
              if (_loadingDashboard)
                const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()))
              else if (courses.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('You are not enrolled in any active courses yet.', style: TextStyle(color: AppTheme.textMuted)),
                )
              else
                ...courses.map((c) {
                  final pct = (c['attendancePercentage'] as num?)?.toDouble() ?? 100.0;
                  final attended = (c['attendedSessions'] as num?)?.toInt() ?? 0;
                  final total = (c['totalSessions'] as num?)?.toInt() ?? 0;
                  final safe = pct >= 75.0 || total == 0;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: EdgeInsets.all(compact ? 12 : 14),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceFrosted,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.borderSilver),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppTheme.kietNavySoft,
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  child: Text(
                                    '${c['courseCode'] ?? ''}',
                                    style: const TextStyle(color: AppTheme.kietNavy, fontWeight: FontWeight.w800, fontSize: 11),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    '${c['courseName'] ?? ''}',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: compact ? 13 : 14),
                                  ),
                                ),
                              ],
                            ),
                            ErpStatusPill(
                              text: total == 0 ? 'No lectures yet' : '$attended/$total (${pct.toStringAsFixed(1)}%)',
                              color: safe ? AppTheme.successColor : AppTheme.errorColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text('Instructor: ${c['facultyName'] ?? 'Unassigned'}', style: const TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: (pct / 100.0).clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: AppTheme.borderSilver,
                            color: safe ? AppTheme.kietNavy : AppTheme.errorColor,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPhaseContent() {
    switch (_phase) {
      case _ScanPhase.idle:
        return _buildIdleView();
      case _ScanPhase.scanning:
        return _buildQrScannerView();
      case _ScanPhase.capturing:
        return _buildCapturingView();
      case _ScanPhase.verifying:
        return _buildVerifyingView();
      case _ScanPhase.done:
        return _buildResultCard();
    }
  }

  // ─────────────────────────────────────────────
  // PHASE 1: Idle — Big "Scan QR" button
  // ─────────────────────────────────────────────
  Widget _buildIdleView() {
    final needsEnrollment = _enrollmentChecked && (!_faceEnrolled || !_deviceRegistered);

    return SingleChildScrollView(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Enrollment warning banner
            if (needsEnrollment)
              Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.warningColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.warningColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber, color: AppTheme.warningColor),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Enrollment incomplete',
                            style: TextStyle(fontWeight: FontWeight.w600, color: AppTheme.warningColor),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (!_faceEnrolled) 'Face not enrolled',
                              if (!_deviceRegistered) 'Device not registered',
                            ].join(' · '),
                            style: const TextStyle(fontSize: 12, color: AppTheme.warningColor),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => context.go('/student/enrollment'),
                      child: const Text('Fix'),
                    ),
                  ],
                ),
              ),

            // Error banner
            if (_errorMessage != null)
              Container(
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.errorColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.errorColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppTheme.errorColor),
                    const SizedBox(width: 12),
                    Expanded(child: Text(_errorMessage!, style: const TextStyle(color: AppTheme.errorColor))),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16, color: AppTheme.errorColor),
                      onPressed: () => setState(() => _errorMessage = null),
                    ),
                  ],
                ),
              ),
          Container(
            width: isMobileViewport(context) ? 142 : 170,
            height: isMobileViewport(context) ? 142 : 170,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.primaryColor, AppTheme.primaryDark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(isMobileViewport(context) ? 36 : 44),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryColor.withValues(alpha: 0.38),
                  blurRadius: 32,
                  spreadRadius: 2,
                  offset: const Offset(0, 8),
                ),
                BoxShadow(
                  color: const Color(0xFF191919).withValues(alpha: 0.08),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(isMobileViewport(context) ? 36 : 44),
                onTap: _startScanFlow,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.qr_code_scanner, size: isMobileViewport(context) ? 48 : 58, color: Colors.white),
                    const SizedBox(height: 8),
                    Text(
                      'Scan QR',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: isMobileViewport(context) ? 15.5 : 17,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Point camera at the rotating QR code\ndisplayed on the classroom screen',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppTheme.textMuted, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _showManualTokenDialog,
            icon: const Icon(Icons.keyboard_alt_outlined, size: 18),
            label: const Text('Enter QR ID Manually'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.kietNavy,
              backgroundColor: Colors.white,
              side: BorderSide(color: AppTheme.kietNavy.withValues(alpha: 0.35)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          const SizedBox(height: 22),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: StudentLocationCard(
              latitude: _fetchedLat,
              longitude: _fetchedLng,
              accuracyMeters: _fetchedAccuracy,
              fetchedAt: _fetchedAt,
              isFetching: _fetchingLocation,
              errorMessage: _locationError,
              activeSessions: (_dashboard?['activeSessions'] as List?)
                      ?.cast<Map<String, dynamic>>() ??
                  const [],
              geofenceChecks: _geofenceChecks,
            ),
          ),

          // Step indicators
          SizedBox(height: isMobileViewport(context) ? 24 : 40),
          Container(
            padding: EdgeInsets.symmetric(horizontal: isMobileViewport(context) ? 12 : 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceFrosted,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.borderSilver),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _stepChip(Icons.qr_code, 'QR Token'),
                const Icon(Icons.arrow_forward_ios, size: 10, color: AppTheme.borderSilver),
                _stepChip(Icons.face, 'Biometric'),
                const Icon(Icons.arrow_forward_ios, size: 10, color: AppTheme.borderSilver),
                _stepChip(Icons.location_on, 'Geofence'),
                const Icon(Icons.arrow_forward_ios, size: 10, color: AppTheme.borderSilver),
                _stepChip(Icons.shield, 'Verified'),
              ],
            ),
          ),
          const SizedBox(height: 28),
          OutlinedButton.icon(
            onPressed: () => _showAttendanceHistoryModal(context),
            icon: const Icon(Icons.history_rounded, size: 18),
            label: const Text('My Attendance History'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.textObsidian,
              backgroundColor: Colors.white,
              side: const BorderSide(color: AppTheme.borderSilver),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    ),
  );
}

  Widget _stepChip(IconData icon, String label) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.25)),
          ),
          child: Icon(icon, size: 18, color: AppTheme.primaryColor),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 10,
            color: AppTheme.textObsidian,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────
  // PHASE 2: QR Camera Scanner
  // ─────────────────────────────────────────────
  Widget _buildQrScannerView() {
    if (kIsWeb) {
      return _buildWebQrView();
    }

    // Native (Android/iOS) — use controller from state with explicit QR format
    final controller = _mobileScannerController ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
      formats: const [BarcodeFormat.qrCode],
    );

    return Column(
      children: [
        const Text(
          'Point camera at the QR code',
          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: controller,
                  errorBuilder: (context, error, child) {
                    return _buildNativeScannerError(error);
                  },
                  onDetect: (capture) {
                    final barcodes = capture.barcodes;
                    if (barcodes.isNotEmpty) {
                      final value = barcodes.first.rawValue;
                      if (value != null && value.isNotEmpty) {
                        _onQrScanned(value);
                      }
                    }
                  },
                ),
                // Flashlight toggle button overlay
                Positioned(
                  top: 12,
                  right: 12,
                  child: ValueListenableBuilder<MobileScannerState>(
                    valueListenable: controller,
                    builder: (context, state, child) {
                      final isTorchOn = state.torchState == TorchState.on;
                      return IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.black54,
                          foregroundColor: isTorchOn ? Colors.amber : Colors.white,
                        ),
                        icon: Icon(isTorchOn ? Icons.flash_on : Icons.flash_off),
                        onPressed: () => controller.toggleTorch(),
                        tooltip: 'Toggle Flashlight',
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _cancelScanning,
              icon: const Icon(Icons.close),
              label: const Text('Cancel'),
            ),
            const SizedBox(width: 12),
            ElevatedButton.icon(
              onPressed: _showManualTokenDialog,
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietNavy),
              icon: const Icon(Icons.keyboard_alt_outlined, size: 18),
              label: const Text('Enter QR ID'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildNativeScannerError(MobileScannerException error) {
    final isPermission = error.errorCode == MobileScannerErrorCode.permissionDenied;
    final isUnsupported = error.errorCode == MobileScannerErrorCode.unsupported;

    String description;
    if (isPermission) {
      description = 'Camera permission was denied. Please allow camera access to scan.';
    } else if (isUnsupported) {
      description = 'Camera scanning is not supported on this device.';
    } else {
      description = error.errorDetails?.message ?? 'Could not initialize camera hardware.';
    }

    return Container(
      color: const Color(0xFF1E1E2E),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPermission ? Icons.no_photography_rounded : Icons.videocam_off_rounded,
              size: 54,
              color: Colors.amber,
            ),
            const SizedBox(height: 16),
            Text(
              isPermission ? 'Camera Permission Required' : 'Camera Unavailable',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 24),
            if (isPermission)
              ElevatedButton.icon(
                onPressed: () async {
                  await openAppSettings();
                },
                icon: const Icon(Icons.settings, size: 18),
                label: const Text('Open App Settings'),
              )
            else
              ElevatedButton.icon(
                onPressed: () async {
                  try {
                    await _mobileScannerController?.stop();
                    _mobileScannerController?.dispose();
                    _mobileScannerController = MobileScannerController(
                      detectionSpeed: DetectionSpeed.normal,
                      facing: CameraFacing.back,
                      torchEnabled: false,
                      formats: const [BarcodeFormat.qrCode],
                    );
                    setState(() {});
                  } catch (_) {}
                },
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry Camera'),
              ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _showManualTokenDialog,
              icon: const Icon(Icons.keyboard_alt_outlined, size: 16, color: Colors.white70),
              label: const Text('Enter QR ID Manually', style: TextStyle(color: Colors.white70)),
            ),
          ],
        ),
      ),
    );
  }

  void _showPermissionPermanentlyDeniedDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Camera Permission Required'),
        content: const Text(
          'SecureAttend needs camera access to scan attendance QR codes. Please allow camera permission in App Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  void _showManualTokenDialog() {
    showDialog(
      context: context,
      builder: (_) => _ManualQrIdDialog(
        onSubmit: (val) => _onManualQrSubmitted(val),
      ),
    );
  }

  /// Web QR view: launches the fullscreen JS camera overlay and waits for result.
  Widget _buildWebQrView() {
    // Kick off the JS camera overlay as soon as this widget is built
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_webQrCompleter == null || _webQrCompleter!.isCompleted) {
        _webQrCompleter = Completer<String>();
        _webQrCameraFailed = false;

        // Launch Web QR scanner overlay
        web_interop.qrStartScan((result) {
          if (!(_webQrCompleter?.isCompleted ?? true)) {
            _webQrCompleter!.complete(result);
          }
        });

        _webQrCompleter!.future.then((result) {
          if (!mounted) return;
          if (result == '__CANCELLED__') {
            setState(() { _phase = _ScanPhase.idle; _errorMessage = null; });
          } else if (result == '__CAMERA_ERROR__') {
            setState(() { _webQrCameraFailed = true; });
          } else {
            _onQrScanned(result);
          }
        });
      }
    });

    // If camera failed, allow manual QR ID entry directly
    if (_webQrCameraFailed) {
      return _WebQrManualFallback(
        onSubmit: _onManualQrSubmitted,
        onRetryCamera: () => setState(() {
          _webQrCameraFailed = false;
          _webQrCompleter = null;
        }),
        onCancel: () => setState(() {
          _phase = _ScanPhase.idle;
          _webQrCameraFailed = false;
          _webQrCompleter = null;
        }),
      );
    }

    // While JS overlay is active, show waiting controls including manual QR ID option
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.photo_camera_back, size: 80, color: AppTheme.primaryColor),
          const SizedBox(height: 24),
          const Text(
            'Camera scanner is active',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
          ),
          const SizedBox(height: 8),
          Text(
            'Point your back camera at the QR code.\nThe scanner overlay is displayed on screen.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
          const SizedBox(height: 28),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () {
                  try { web_interop.qrCancelScan(); } catch (_) {}
                  setState(() { _phase = _ScanPhase.idle; _errorMessage = null; _webQrCompleter = null; });
                },
                icon: const Icon(Icons.close),
                label: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  try { web_interop.qrCancelScan(); } catch (_) {}
                  _webQrCompleter = null;
                  _showManualTokenDialog();
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietNavy),
                icon: const Icon(Icons.keyboard_alt_outlined, size: 18),
                label: const Text('Enter QR ID'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // PHASE 3: Capturing (selfie + GPS)
  // ─────────────────────────────────────────────
  Widget _buildCapturingView() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 24),
          Text('Capturing selfie & location…', style: TextStyle(fontSize: 16)),
          SizedBox(height: 8),
          Text(
            'Please look at the camera and allow location access',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // PHASE 4: Verifying with backend
  // ─────────────────────────────────────────────
  Widget _buildVerifyingView() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 24),
          Text('Verifying attendance…', style: TextStyle(fontSize: 16)),
          SizedBox(height: 8),
          Text(
            'Running QR · Device · Geofence · Face checks',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  // PHASE 5: Result
  // ─────────────────────────────────────────────
  Widget _buildResultCard() {
    if (_verificationResult == null) {
      return const Center(child: Text('No result'));
    }

    final status = _verificationResult!['finalStatus'] as String? ?? 'REJECTED';
    final layers = (_verificationResult!['layerResults'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    final statusColor = switch (status) {
      'PRESENT' => AppTheme.successColor,
      'FLAGGED' => AppTheme.warningColor,
      _ => AppTheme.errorColor,
    };

    final statusIcon = switch (status) {
      'PRESENT' => Icons.check_circle,
      'FLAGGED' => Icons.warning_amber,
      _ => Icons.cancel,
    };

    final statusMessage = switch (status) {
      'PRESENT' => 'Attendance marked!',
      'FLAGGED' => 'Flagged for review',
      _ => 'Attendance rejected',
    };

    return Column(
      children: [
        // Status header
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: statusColor.withValues(alpha: 0.3)),
          ),
          child: Column(
            children: [
              Icon(statusIcon, size: 56, color: statusColor),
              const SizedBox(height: 12),
              Text(
                formatStatus(status),
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: statusColor),
              ),
              const SizedBox(height: 4),
              Text(statusMessage, style: TextStyle(color: statusColor.withValues(alpha: 0.8))),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Layer breakdown
        if (layers.isNotEmpty) ...[
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('Verification Layers', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: layers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 4),
              itemBuilder: (context, index) {
                final layer = layers[index];
                final passed = layer['passed'] as bool? ?? false;
                final score = layer['score'] as num?;
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: passed ? AppTheme.borderSilver : AppTheme.errorColor.withValues(alpha: 0.4),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF191919).withValues(alpha: 0.03),
                        offset: const Offset(0, 2),
                        blurRadius: 6,
                      ),
                    ],
                  ),
                  child: ListTile(
                    dense: true,
                    leading: Icon(
                      passed ? Icons.check_circle : Icons.cancel,
                      color: passed ? AppTheme.successColor : AppTheme.errorColor,
                      size: 20,
                    ),
                    title: Text(
                      formatLayerName(layer['layer'] as String?),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: AppTheme.textObsidian,
                      ),
                    ),
                    subtitle: Text(
                      formatLayerDetail(layer['layer'] as String?, layer['detail'] as String?, score),
                      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
                    trailing: score != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceFrosted,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppTheme.borderSilver.withValues(alpha: 0.7)),
                            ),
                            child: Text(
                              score.toStringAsFixed(2),
                              style: const TextStyle(fontSize: 11, color: AppTheme.textObsidian, fontWeight: FontWeight.bold),
                            ),
                          )
                        : null,
                  ),
                );
              },
            ),
          ),
        ] else
          const Expanded(child: SizedBox()),

        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => setState(() {
              _phase = _ScanPhase.idle;
              _verificationResult = null;
              _errorMessage = null;
              _qrToken = null;
              _faceFrameBytes = null;
              _position = null;
            }),
            icon: const Icon(Icons.refresh),
            label: const Text('Scan Again'),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────
  // FLOW LOGIC
  // ─────────────────────────────────────────────

  Future<void> _startScanFlow() async {
    if (!kIsWeb) {
      var status = await Permission.camera.status;
      if (!status.isGranted) {
        status = await Permission.camera.request();
      }

      if (status.isPermanentlyDenied) {
        if (!mounted) return;
        _showPermissionPermanentlyDeniedDialog();
        return;
      }

      if (!status.isGranted) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'Camera permission is required to scan QR code.';
        });
        return;
      }

      _mobileScannerController?.dispose();
      _mobileScannerController = MobileScannerController(
        detectionSpeed: DetectionSpeed.normal,
        facing: CameraFacing.back,
        torchEnabled: false,
        formats: const [BarcodeFormat.qrCode],
      );
    }

    setState(() {
      _phase = _ScanPhase.scanning;
      _errorMessage = null;
    });
  }

  void _cancelScanning() {
    _disposeScannerController();
    setState(() {
      _phase = _ScanPhase.idle;
      _errorMessage = null;
    });
  }

  Future<void> _onQrScanned(String token) async {
    if (_phase != _ScanPhase.scanning) return;
    await _proceedWithQrValue(token);
  }

  Future<void> _onManualQrSubmitted(String rawValue) async {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty) return;
    if (kIsWeb) {
      try { web_interop.qrCancelScan(); } catch (_) {}
      _webQrCompleter = null;
      _webQrCameraFailed = false;
    }
    await _proceedWithQrValue(trimmed);
  }

  Future<void> _proceedWithQrValue(String qrValue) async {
    _qrToken = qrValue;
    setState(() {
      _errorMessage = null;
      _phase = _ScanPhase.capturing;
    });
    await _releaseScannerController();
    if (!mounted) return;
    await _captureSelfieAndLocation();
  }

  Future<void> _captureSelfieAndLocation() async {
    try {
      // Step A: Capture selfie via image_picker (front camera)
      final picker = ImagePicker();
      final XFile? photo = await picker.pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        imageQuality: 80,
        maxWidth: 640,
        maxHeight: 640,
      );

      if (photo == null) {
        // User cancelled camera
        setState(() {
          _phase = _ScanPhase.idle;
          _errorMessage = 'Selfie capture cancelled. Please try again.';
        });
        return;
      }

      _faceFrameBytes = await photo.readAsBytes();

      // Step B: Get GPS location
      _position = await _getCurrentLocation();

      // Step C: Verify with backend
      setState(() => _phase = _ScanPhase.verifying);
      await _submitVerification();
    } catch (e) {
      setState(() {
        _phase = _ScanPhase.idle;
        _errorMessage = 'Error during capture: $e';
      });
    }
  }

  /// Returns the auto-fetched location shared across all attendance processes.
  Future<Position> _getCurrentLocation() async {
    if (_fetchedLat != null && _fetchedLng != null) {
      return _position ??
          Position(
            latitude: _fetchedLat!,
            longitude: _fetchedLng!,
            timestamp: _fetchedAt ?? DateTime.now(),
            accuracy: _fetchedAccuracy ?? 20.0,
            altitude: 0.0,
            altitudeAccuracy: 0.0,
            heading: 0.0,
            headingAccuracy: 0.0,
            speed: 0.0,
            speedAccuracy: 0.0,
          );
    }

    await _fetchCurrentLocationAutomatically();
    if (_fetchedLat != null && _fetchedLng != null) {
      return _position ??
          Position(
            latitude: _fetchedLat!,
            longitude: _fetchedLng!,
            timestamp: _fetchedAt ?? DateTime.now(),
            accuracy: _fetchedAccuracy ?? 20.0,
            altitude: 0.0,
            altitudeAccuracy: 0.0,
            heading: 0.0,
            headingAccuracy: 0.0,
            speed: 0.0,
            speedAccuracy: 0.0,
          );
    }

    if (kIsWeb) {
      try { web_interop.geoStartStream(); } catch (_) {}
      for (int i = 0; i < 20 && _webLat == null; i++) {
        await Future.delayed(const Duration(milliseconds: 500));
        try {
          final raw = web_interop.geoGetLatest();
          final map = jsonDecode(raw) as Map<String, dynamic>;
          if (map['error'] == null && map['lat'] != null && map['lng'] != null) {
            _webLat = (map['lat'] as num).toDouble();
            _webLng = (map['lng'] as num).toDouble();
            _webAcc = (map['acc'] as num?)?.toDouble();
          }
        } catch (_) {}
      }

      if (_webLat == null || _webLng == null) {
        throw Exception('Could not obtain GPS location. Please allow location access in your browser and try again.');
      }

      return Position(
        latitude: _webLat!,
        longitude: _webLng!,
        timestamp: DateTime.now(),
        accuracy: _webAcc ?? 20.0,
        altitude: 0.0,
        altitudeAccuracy: 0.0,
        heading: 0.0,
        headingAccuracy: 0.0,
        speed: 0.0,
        speedAccuracy: 0.0,
      );
    }

    if (_position != null) return _position!;

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled. Please enable GPS.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception('Location permission denied.');
      }
    }
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location permission permanently denied. Please enable in Settings.');
    }
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
  }

  Future<void> _submitVerification() async {
    try {
      final lat = _fetchedLat ?? _position?.latitude;
      final lng = _fetchedLng ?? _position?.longitude;
      if (lat == null || lng == null) {
        throw Exception('GPS location not available yet. Please allow location access and wait a few seconds.');
      }
      final fingerprint = await DeviceFingerprintService.getFingerprint();

      final result = await ref.read(apiClientProvider).verifyScan(
        qrToken: _qrToken!,
        deviceFingerprint: fingerprint,
        latitude: lat,
        longitude: lng,
        faceFrameBytes: _faceFrameBytes!,
      );

      setState(() {
        _verificationResult = result;
        _phase = _ScanPhase.done;
      });
    } catch (e) {
      String message = _parseDioError(e);
      setState(() {
        _phase = _ScanPhase.idle;
        _errorMessage = message;
      });
    }
  }

  /// Extracts a human-readable message from a DioException response body.
  String _parseDioError(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      // Try to get 'message' or 'error' field from backend JSON response
      if (data is Map) {
        final msg = data['message'] as String? ??
            data['error'] as String? ??
            data['detail'] as String?;
        if (msg != null && msg.isNotEmpty) {
          return _friendlyBackendMessage(msg);
        }
      }
      // Fall back to HTTP status
      final status = e.response?.statusCode;
      if (status == 400) return 'Request rejected (400). Complete enrollment first, then try again.';
      if (status == 401) return 'Session expired. Please log in again.';
      if (status == 403) return 'Access denied. You are not enrolled in this course.';
      if (status == 404) return 'Session or resource not found.';
      if (status == 409) return 'Already marked present in this session.';
    }
    return _friendlyBackendMessage(e.toString());
  }

  String _friendlyBackendMessage(String raw) {
    if (raw.contains('NOT_ENROLLED') || raw.toLowerCase().contains('not enrolled')) {
      return 'You are not enrolled in this course.';
    }
    if (raw.contains('DEVICE_NOT_REGISTERED') || raw.contains('device') && raw.contains('register')) {
      return 'Device not registered. Go to Enrollment and register this device first.';
    }
    if (raw.contains('SESSION_CLOSED') || raw.contains('closed')) {
      return 'This session is closed. Ask your instructor to start a new one.';
    }
    if (raw.contains('QR') || raw.contains('token') || raw.contains('expired')) {
      return 'QR code or QR ID expired or invalid. Check the current code on screen and try again.';
    }
    if (raw.contains('GEOFENCE') || raw.contains('geofence') || raw.contains('distance')) {
      return 'You are outside the classroom geofence. Move closer and try again.';
    }
    if (raw.contains('FACE') || raw.contains('face') || raw.contains('similarity')) {
      return 'Face verification failed. Ensure good lighting and look directly at the camera.';
    }
    if (raw.contains('already') || raw.contains('ALREADY_PRESENT')) {
      return 'Attendance already recorded for this session.';
    }
    // Return raw if short enough, else generic
    if (raw.length < 120) return raw;
    return 'Verification failed. Please try again.';
  }

  void _showAttendanceHistoryModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _StudentAttendanceHistoryModal(),
    );
  }
}

class _StudentAttendanceHistoryModal extends ConsumerStatefulWidget {
  const _StudentAttendanceHistoryModal();

  @override
  ConsumerState<_StudentAttendanceHistoryModal> createState() =>
      _StudentAttendanceHistoryModalState();
}

class _StudentAttendanceHistoryModalState
    extends ConsumerState<_StudentAttendanceHistoryModal> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _history = [];
  String? _error;
  String _filter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final records = await ref.read(apiClientProvider).getMyAttendanceHistory();
      if (mounted) {
        setState(() {
          _history = records;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load attendance records: $e';
          _isLoading = false;
        });
      }
    }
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

  IconData _statusIcon(String? status) {
    switch (status) {
      case 'PRESENT':
        return Icons.check_circle_outline;
      case 'FLAGGED':
        return Icons.warning_amber_outlined;
      case 'REJECTED':
        return Icons.cancel_outlined;
      default:
        return Icons.help_outline;
    }
  }

  List<Map<String, dynamic>> get _filteredHistory {
    if (_filter == 'ALL') return _history;
    return _history.where((s) => s['finalStatus'] == _filter).toList();
  }

  Widget _statBadge(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 16, color: color)),
          const SizedBox(height: 2),
          Text(label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final presentCount =
        _history.where((s) => s['finalStatus'] == 'PRESENT').length;
    final flaggedCount =
        _history.where((s) => s['finalStatus'] == 'FLAGGED').length;
    final rejectedCount =
        _history.where((s) => s['finalStatus'] == 'REJECTED').length;
    final attendanceRate = _history.isNotEmpty
        ? ((presentCount / _history.length) * 100).toStringAsFixed(0)
        : '0';

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (_, scrollController) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Drag handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  const Icon(Icons.history_edu, color: AppTheme.primaryColor),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('My Attendance History',
                            style: TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                        Text('Detailed multi-signal verification records',
                            style: TextStyle(color: Colors.grey, fontSize: 12)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh',
                    onPressed: _loadHistory,
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Stats summary row
            if (_history.isNotEmpty)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _statBadge(
                        'Total Scans', '${_history.length}', AppTheme.primaryColor),
                    _statBadge('Present', '$presentCount', AppTheme.successColor),
                    _statBadge('Flagged', '$flaggedCount', AppTheme.warningColor),
                    _statBadge('Rejected', '$rejectedCount', AppTheme.errorColor),
                    _statBadge('Rate', '$attendanceRate%', const Color(0xFF6C5CE7)),
                  ],
                ),
              ),

            // Filter chips
            if (_history.isNotEmpty)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: ErpSegmentedFilter<String>(
                  value: _filter,
                  options: [
                    ErpToolbarOption(
                        value: 'ALL', label: 'All (${_history.length})'),
                    ErpToolbarOption(
                        value: 'PRESENT', label: 'Present ($presentCount)'),
                    ErpToolbarOption(
                        value: 'FLAGGED', label: 'Flagged ($flaggedCount)'),
                    ErpToolbarOption(
                        value: 'REJECTED', label: 'Rejected ($rejectedCount)'),
                  ],
                  onChanged: (v) => setState(() => _filter = v),
                ),
              ),

            const Divider(height: 1),

            // Body
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.error_outline,
                                    size: 48, color: AppTheme.errorColor),
                                const SizedBox(height: 12),
                                Text(_error!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        color: AppTheme.errorColor)),
                                const SizedBox(height: 16),
                                ElevatedButton(
                                    onPressed: _loadHistory,
                                    child: const Text('Retry')),
                              ],
                            ),
                          ),
                        )
                      : _filteredHistory.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.history_toggle_off,
                                      size: 56, color: Colors.grey.shade400),
                                  const SizedBox(height: 12),
                                  const Text('No attendance records found',
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 16)),
                                  const SizedBox(height: 6),
                                  Text(
                                    _filter == 'ALL'
                                        ? 'Scan a classroom QR code to record your first attendance!'
                                        : 'No records matching status "$_filter".',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 13),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              controller: scrollController,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              itemCount: _filteredHistory.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final item = _filteredHistory[index];
                                final status = item['finalStatus'] as String? ??
                                    'UNKNOWN';
                                final courseCode =
                                    item['courseCode'] ?? 'Course';
                                final courseName = item['courseName'] ?? '';
                                final submittedAt = item['submittedAt'] != null
                                    ? DateFormat('MMM dd, yyyy • h:mm a')
                                        .format(DateTime.parse(
                                                item['submittedAt'])
                                            .toLocal())
                                    : '';
                                final layers = List<Map<String, dynamic>>.from(
                                    item['layerResults'] ?? []);

                                return Card(
                                  elevation: 1,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                  child: ExpansionTile(
                                    tilePadding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 4),
                                    leading: CircleAvatar(
                                      backgroundColor: _statusColor(status)
                                          .withValues(alpha: 0.15),
                                      child: Icon(_statusIcon(status),
                                          color: _statusColor(status),
                                          size: 22),
                                    ),
                                    title: Row(
                                      children: [
                                        Text(courseCode,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 15)),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: _statusColor(status)
                                                .withValues(alpha: 0.15),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            formatStatus(status),
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: _statusColor(status),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (courseName.isNotEmpty)
                                            Text(courseName,
                                                style: TextStyle(
                                                    color: Colors.grey.shade700,
                                                    fontSize: 13)),
                                          Text(submittedAt,
                                              style: TextStyle(
                                                  color: Colors.grey.shade500,
                                                  fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                    children: [
                                      if (layers.isEmpty)
                                        const Padding(
                                          padding: EdgeInsets.all(12),
                                          child: Text(
                                              'No layer telemetry recorded for this scan.',
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey)),
                                        )
                                      else
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                              16, 0, 16, 12),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Divider(height: 1),
                                              const SizedBox(height: 8),
                                              const Text(
                                                  'Multi-Factor Layer Telemetry',
                                                  style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold)),
                                              const SizedBox(height: 6),
                                              ...layers.map((l) {
                                                final passed = l['passed']
                                                        as bool? ??
                                                    false;
                                                final layerName =
                                                    formatLayerName(l['layer'] as String?);
                                                final score =
                                                    l['score'] as num?;
                                                final detail =
                                                    formatLayerDetail(l['layer'] as String?, l['detail'] as String?, score);
                                                return Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 3),
                                                  child: Row(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment.start,
                                                    children: [
                                                      Icon(
                                                        passed
                                                            ? Icons.check_circle
                                                            : Icons.cancel,
                                                        color: passed
                                                            ? AppTheme
                                                                .successColor
                                                            : AppTheme
                                                                .errorColor,
                                                        size: 16,
                                                      ),
                                                      const SizedBox(width: 8),
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Text(layerName,
                                                                style: const TextStyle(
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    fontSize:
                                                                        12)),
                                                            if (detail
                                                                .isNotEmpty)
                                                              Text(detail,
                                                                  style: TextStyle(
                                                                      fontSize:
                                                                          11,
                                                                      color: Colors
                                                                          .grey
                                                                          .shade600)),
                                                          ],
                                                        ),
                                                      ),
                                                      if (score != null)
                                                        Text(
                                                            score
                                                                .toStringAsFixed(
                                                                    2),
                                                            style: const TextStyle(
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold)),
                                                    ],
                                                  ),
                                                );
                                              }),
                                            ],
                                          ),
                                        ),
                                    ],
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
}

/// Dialog allowing students to manually type or paste the rotating QR ID
/// (or full signed QR token) when their camera is unavailable.
/// Submitted values still pass through selfie, GPS, device, and server verification.
class _ManualQrIdDialog extends StatefulWidget {
  final ValueChanged<String> onSubmit;

  const _ManualQrIdDialog({required this.onSubmit});

  @override
  State<_ManualQrIdDialog> createState() => _ManualQrIdDialogState();
}

class _ManualQrIdDialogState extends State<_ManualQrIdDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'Please enter the QR ID shown on the screen.');
      return;
    }
    Navigator.of(context).pop();
    widget.onSubmit(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.keyboard_alt_outlined, color: AppTheme.kietNavy, size: 22),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Enter QR ID',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Type or paste the rotating QR ID displayed alongside the classroom QR code (e.g. 8F4K-29XM). You can also paste the full QR token.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade700, height: 1.4),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                ),
                decoration: InputDecoration(
                  labelText: 'QR ID',
                  hintText: 'e.g. 8F4K-29XM',
                  errorText: _error,
                  prefixIcon: const Icon(Icons.qr_code_rounded),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.verified_user_outlined, size: 15, color: Colors.grey.shade600),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Selfie, location, and device checks still apply to manual QR ID entry.',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietNavy),
          child: const Text('Continue'),
        ),
      ],
    );
  }
}

/// Fallback view displayed when the web camera fails to start, allowing
/// manual QR ID entry through the exact same verification pipeline.
class _WebQrManualFallback extends StatefulWidget {
  final ValueChanged<String> onSubmit;
  final VoidCallback onRetryCamera;
  final VoidCallback onCancel;

  const _WebQrManualFallback({
    required this.onSubmit,
    required this.onRetryCamera,
    required this.onCancel,
  });

  @override
  State<_WebQrManualFallback> createState() => _WebQrManualFallbackState();
}

class _WebQrManualFallbackState extends State<_WebQrManualFallback> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'Please enter the QR ID shown on the screen.');
      return;
    }
    widget.onSubmit(value);
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.qr_code_rounded, size: 56, color: AppTheme.primaryColor),
              const SizedBox(height: 16),
              const Text(
                'Camera Unavailable',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Enter or paste the rotating QR ID displayed alongside the classroom QR code to continue verification.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600, height: 1.4),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _controller,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.8,
                ),
                decoration: InputDecoration(
                  labelText: 'QR ID',
                  hintText: 'e.g. 8F4K-29XM',
                  errorText: _error,
                  prefixIcon: const Icon(Icons.keyboard_alt_outlined),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.kietNavy,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                  label: const Text('Continue Verification'),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: widget.onRetryCamera,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry Camera'),
                  ),
                  TextButton(
                    onPressed: widget.onCancel,
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

