import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../auth/providers/auth_provider.dart';

/// Modern ERP modal dialog for launching a live QR + geofenced lecture attendance session.
class StartSessionDialog extends ConsumerStatefulWidget {
  final String? initialCourseId;
  final VoidCallback? onCreated;

  const StartSessionDialog({
    super.key,
    this.initialCourseId,
    this.onCreated,
  });

  static Future<bool?> show(
    BuildContext context, {
    String? initialCourseId,
    VoidCallback? onCreated,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StartSessionDialog(
        initialCourseId: initialCourseId,
        onCreated: onCreated,
      ),
    );
  }

  @override
  ConsumerState<StartSessionDialog> createState() => _StartSessionDialogState();
}

class _StartSessionDialogState extends ConsumerState<StartSessionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _latController = TextEditingController(text: '28.6139');
  final _lonController = TextEditingController(text: '77.2090');
  final _radiusController = TextEditingController(text: '100');
  final _rotationController = TextEditingController(text: '10');

  String? _selectedCourseId;
  String? _resolvedBranch;
  String? _submitError;
  String? _courseError;
  bool _isSubmitting = false;
  bool _isLoadingCourses = false;
  bool _capturingLocation = false;
  List<Map<String, dynamic>> _courses = [];

  @override
  void initState() {
    super.initState();
    _selectedCourseId = widget.initialCourseId;
    _resolvedBranch = ref.read(authStateProvider).branch;
    _loadCourses();
  }

  @override
  void dispose() {
    _latController.dispose();
    _lonController.dispose();
    _radiusController.dispose();
    _rotationController.dispose();
    super.dispose();
  }

  Future<void> _loadCourses() async {
    setState(() {
      _isLoadingCourses = true;
      _courseError = null;
    });

    try {
      final api = ref.read(apiClientProvider);
      final authState = ref.read(authStateProvider);
      final currentUserId = authState.userId;
      final isFaculty = authState.role == 'FACULTY';

      String? facultyBranch = authState.branch;
      if (isFaculty) {
        try {
          final me = await api.getMe();
          facultyBranch = me['branch'] as String? ?? facultyBranch;
        } catch (_) {}
      }

      final data = await api.listCourses(
        facultyId: isFaculty ? currentUserId : null,
        isActive: true,
        size: 100,
      );
      var list = List<Map<String, dynamic>>.from(data['content'] ?? [])
          .where((c) => c['isActive'] != false)
          .toList();

      if (isFaculty && currentUserId != null) {
        final targetBranch = facultyBranch?.trim().toUpperCase();
        list = list.where((c) {
          final isAssigned = c['facultyId'] == currentUserId;
          final courseBranch = (c['branch'] as String?)?.trim().toUpperCase();
          final isSameBranch = targetBranch != null &&
              targetBranch.isNotEmpty &&
              courseBranch == targetBranch;
          return isAssigned && isSameBranch;
        }).toList();
      }

      if (!mounted) return;
      setState(() {
        _resolvedBranch = facultyBranch;
        _courses = list;
        if (widget.initialCourseId != null &&
            list.any((c) => c['id'] == widget.initialCourseId)) {
          _selectedCourseId = widget.initialCourseId;
        } else if (list.length == 1) {
          _selectedCourseId = list.first['id'] as String?;
        } else if (_selectedCourseId != null &&
            !list.any((c) => c['id'] == _selectedCourseId)) {
          _selectedCourseId = null;
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => _courseError = 'Unable to load courses: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoadingCourses = false);
    }
  }

  Future<void> _useMyLocation() async {
    setState(() => _capturingLocation = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _submitError = 'Location permission denied. Allow GPS access in your browser or enter coordinates manually.');
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (!mounted) return;
      setState(() {
        _latController.text = pos.latitude.toStringAsFixed(6);
        _lonController.text = pos.longitude.toStringAsFixed(6);
        _submitError = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Classroom GPS coordinates updated.'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _submitError = 'Could not read GPS location: $e');
      }
    } finally {
      if (mounted) setState(() => _capturingLocation = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _selectedCourseId == null) return;
    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      await ref.read(apiClientProvider).createSession(
        courseId: _selectedCourseId!,
        geofenceLat: double.parse(_latController.text.trim()),
        geofenceLon: double.parse(_lonController.text.trim()),
        geofenceRadiusMeters: int.parse(_radiusController.text.trim()),
        qrRotationSeconds: int.parse(_rotationController.text.trim()),
      );
      if (!mounted) return;
      widget.onCreated?.call();
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Live attendance session started!'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (e) {
      String msg = 'Failed to start session: $e';
      if (e is DioException && e.response?.data is Map) {
        final m = (e.response!.data as Map)['message'];
        if (m != null) msg = m.toString();
      }
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _submitError = msg;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final maxH = MediaQuery.sizeOf(context).height * (compact ? 0.92 : 0.88);
    return Dialog(
      backgroundColor: AppTheme.cardLight,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: compact ? 10 : 20, vertical: compact ? 14 : 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(compact ? 14 : 18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 620, maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Fixed Modal Header
            Container(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 18),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceFrosted,
                border: Border(bottom: BorderSide(color: AppTheme.borderSilver)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppTheme.kietOrange.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.sensors_rounded, color: AppTheme.kietOrange, size: 22),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Start Attendance Session',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textObsidian,
                            letterSpacing: -0.3,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Select assigned course and configure classroom geofence & QR rotation',
                          style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _isSubmitting ? null : () => Navigator.pop(context, false),
                    icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),

            // Scrollable Form Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: StartSessionFormBody(
                  formKey: _formKey,
                  courses: _courses,
                  selectedCourseId: _selectedCourseId,
                  resolvedBranch: _resolvedBranch,
                  isFaculty: ref.watch(authStateProvider).role == 'FACULTY',
                  isLoadingCourses: _isLoadingCourses,
                  capturingLocation: _capturingLocation,
                  courseError: _courseError,
                  submitError: _submitError,
                  latController: _latController,
                  lonController: _lonController,
                  radiusController: _radiusController,
                  rotationController: _rotationController,
                  onCourseChanged: (v) => setState(() => _selectedCourseId = v),
                  onRefreshCourses: _loadCourses,
                  onCaptureGps: _useMyLocation,
                  onPresetRadius: (r) => setState(() => _radiusController.text = r),
                ),
              ),
            ),

            // Fixed Footer Bar
            Container(
              padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 22, vertical: compact ? 12 : 14),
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
                    onPressed: _isSubmitting ? null : () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton.icon(
                    onPressed: (_isSubmitting || _courses.isEmpty) ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.kietOrange,
                      padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 20, vertical: 12),
                    ),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.play_arrow_rounded, size: 18),
                    label: Text(_isSubmitting ? 'Starting...' : (compact ? 'Start Session' : 'Launch Live Session')),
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

/// Shared clean 2-column form body used inside both [StartSessionDialog] and [CreateSessionScreen].
class StartSessionFormBody extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final List<Map<String, dynamic>> courses;
  final String? selectedCourseId;
  final String? resolvedBranch;
  final bool isFaculty;
  final bool isLoadingCourses;
  final bool capturingLocation;
  final String? courseError;
  final String? submitError;
  final TextEditingController latController;
  final TextEditingController lonController;
  final TextEditingController radiusController;
  final TextEditingController rotationController;
  final ValueChanged<String?> onCourseChanged;
  final VoidCallback onRefreshCourses;
  final VoidCallback onCaptureGps;
  final ValueChanged<String> onPresetRadius;

  const StartSessionFormBody({
    super.key,
    required this.formKey,
    required this.courses,
    required this.selectedCourseId,
    required this.resolvedBranch,
    required this.isFaculty,
    required this.isLoadingCourses,
    required this.capturingLocation,
    required this.courseError,
    required this.submitError,
    required this.latController,
    required this.lonController,
    required this.radiusController,
    required this.rotationController,
    required this.onCourseChanged,
    required this.onRefreshCourses,
    required this.onCaptureGps,
    required this.onPresetRadius,
  });

  @override
  Widget build(BuildContext context) {
    final activeRadius = radiusController.text.trim();

    return Form(
      key: formKey,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final twoCol = constraints.maxWidth >= 480;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (submitError != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.errorColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.errorColor.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppTheme.errorColor, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          submitError!,
                          style: const TextStyle(color: AppTheme.errorColor, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              if (isFaculty && courses.isEmpty && !isLoadingCourses) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.kietOrangeSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.kietOrange.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded, color: AppTheme.kietOrange, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          courseError ??
                              'Only active courses assigned to you in ${resolvedBranch?.isNotEmpty == true ? resolvedBranch : 'your department'} can be started. Ask an admin to assign a matching course.',
                          style: const TextStyle(color: AppTheme.textObsidian, fontSize: 12.5, height: 1.4),
                        ),
                      ),
                      TextButton(
                        onPressed: onRefreshCourses,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ],

              const Text(
                'LECTURE COURSE',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.kietNavy, letterSpacing: 0.9),
              ),
              const SizedBox(height: 8),

              DropdownButtonFormField<String>(
                initialValue: courses.any((c) => c['id'] == selectedCourseId) ? selectedCourseId : null,
                decoration: InputDecoration(
                  labelText: 'Course *',
                  hintText: isLoadingCourses
                      ? 'Loading courses...'
                      : (courses.isEmpty ? 'No eligible courses assigned' : 'Select assigned course'),
                  prefixIcon: const Icon(Icons.menu_book_outlined, size: 19),
                  suffixIcon: isLoadingCourses
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : IconButton(
                          icon: const Icon(Icons.refresh_rounded, size: 19),
                          tooltip: 'Refresh courses',
                          onPressed: onRefreshCourses,
                        ),
                ),
                items: courses
                    .map(
                      (c) => DropdownMenuItem(
                        value: c['id'] as String,
                        child: Text('${c['code']} — ${c['name']}${c['branch'] != null ? ' (${c['branch']})' : ''}'),
                      ),
                    )
                    .toList(),
                onChanged: onCourseChanged,
                validator: (v) => v == null ? 'Please select a course' : null,
              ),

              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'CLASSROOM GEOFENCE & QR',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.kietNavy, letterSpacing: 0.9),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: capturingLocation ? null : onCaptureGps,
                    icon: capturingLocation
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.my_location_rounded, size: 15),
                    label: Text(capturingLocation ? 'Locating...' : 'Use Current GPS'),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              twoCol
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: latController,
                            decoration: const InputDecoration(
                              labelText: 'Latitude *',
                              prefixIcon: Icon(Icons.explore_outlined, size: 18),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                            validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: lonController,
                            decoration: const InputDecoration(
                              labelText: 'Longitude *',
                              prefixIcon: Icon(Icons.explore_outlined, size: 18),
                            ),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                            validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        TextFormField(
                          controller: latController,
                          decoration: const InputDecoration(labelText: 'Latitude *'),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: lonController,
                          decoration: const InputDecoration(labelText: 'Longitude *'),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                          validator: (v) => v?.trim().isEmpty == true ? 'Required' : null,
                        ),
                      ],
                    ),
              const SizedBox(height: 14),

              twoCol
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: radiusController,
                            decoration: const InputDecoration(
                              labelText: 'Geofence Radius *',
                              prefixIcon: Icon(Icons.radar, size: 18),
                              suffixText: 'm',
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            validator: (v) {
                              final n = int.tryParse(v ?? '');
                              if (n == null || n < 10 || n > 1000) return '10–1000m';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: rotationController,
                            decoration: const InputDecoration(
                              labelText: 'QR Rotation Interval *',
                              prefixIcon: Icon(Icons.timer_outlined, size: 18),
                              suffixText: 'sec',
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            validator: (v) {
                              final n = int.tryParse(v ?? '');
                              if (n == null || n < 5 || n > 60) return '5–60s';
                              return null;
                            },
                          ),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        TextFormField(
                          controller: radiusController,
                          decoration: const InputDecoration(
                            labelText: 'Geofence Radius *',
                            prefixIcon: Icon(Icons.radar, size: 18),
                            suffixText: 'm',
                          ),
                          keyboardType: TextInputType.number,
                          validator: (v) {
                            final n = int.tryParse(v ?? '');
                            if (n == null || n < 10 || n > 1000) return '10–1000m';
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: rotationController,
                          decoration: const InputDecoration(
                            labelText: 'QR Rotation Interval *',
                            prefixIcon: Icon(Icons.timer_outlined, size: 18),
                            suffixText: 'sec',
                          ),
                          keyboardType: TextInputType.number,
                          validator: (v) {
                            final n = int.tryParse(v ?? '');
                            if (n == null || n < 5 || n > 60) return '5–60s';
                            return null;
                          },
                        ),
                      ],
                    ),

              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _RadiusPresetChip(label: 'Lab • 50m', selected: activeRadius == '50', onTap: () => onPresetRadius('50')),
                  _RadiusPresetChip(label: 'Classroom • 80m', selected: activeRadius == '80', onTap: () => onPresetRadius('80')),
                  _RadiusPresetChip(label: 'Lecture Hall • 120m', selected: activeRadius == '120', onTap: () => onPresetRadius('120')),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RadiusPresetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _RadiusPresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.kietNavySoft : AppTheme.surfaceFrosted,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? AppTheme.kietNavy : AppTheme.borderSilver),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: selected ? AppTheme.kietNavy : AppTheme.textMuted,
          ),
        ),
      ),
    );
  }
}
