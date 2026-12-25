import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/theme/app_theme.dart';

/// Modal dialog allowing faculty (or admins) to update QR rotation time and
/// geofencing settings on an already-created active attendance session.
/// Changes apply immediately to subsequent verification attempts without
/// affecting students who have already marked their attendance.
class EditSessionSettingsDialog extends ConsumerStatefulWidget {
  final String sessionId;
  final String courseLabel;
  final double initialLat;
  final double initialLon;
  final int initialRadiusMeters;
  final int initialRotationSeconds;
  final ValueChanged<Map<String, dynamic>>? onSaved;

  const EditSessionSettingsDialog({
    super.key,
    required this.sessionId,
    required this.courseLabel,
    required this.initialLat,
    required this.initialLon,
    required this.initialRadiusMeters,
    required this.initialRotationSeconds,
    this.onSaved,
  });

  static Future<Map<String, dynamic>?> show(
    BuildContext context, {
    required String sessionId,
    required String courseLabel,
    required double initialLat,
    required double initialLon,
    required int initialRadiusMeters,
    required int initialRotationSeconds,
    ValueChanged<Map<String, dynamic>>? onSaved,
  }) {
    return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditSessionSettingsDialog(
        sessionId: sessionId,
        courseLabel: courseLabel,
        initialLat: initialLat,
        initialLon: initialLon,
        initialRadiusMeters: initialRadiusMeters,
        initialRotationSeconds: initialRotationSeconds,
        onSaved: onSaved,
      ),
    );
  }

  @override
  ConsumerState<EditSessionSettingsDialog> createState() =>
      _EditSessionSettingsDialogState();
}

class _EditSessionSettingsDialogState
    extends ConsumerState<EditSessionSettingsDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _latController;
  late final TextEditingController _lonController;
  late final TextEditingController _radiusController;
  late final TextEditingController _rotationController;

  bool _isSaving = false;
  bool _capturingLocation = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _latController = TextEditingController(
      text: widget.initialLat.toStringAsFixed(6),
    );
    _lonController = TextEditingController(
      text: widget.initialLon.toStringAsFixed(6),
    );
    _radiusController = TextEditingController(
      text: widget.initialRadiusMeters.toString(),
    );
    _rotationController = TextEditingController(
      text: widget.initialRotationSeconds.toString(),
    );
  }

  @override
  void dispose() {
    _latController.dispose();
    _lonController.dispose();
    _radiusController.dispose();
    _rotationController.dispose();
    super.dispose();
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _capturingLocation = true;
      _error = null;
    });
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(
            () => _error =
                'Location permission denied. Allow GPS access or enter coordinates manually.',
          );
        }
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      setState(() {
        _latController.text = pos.latitude.toStringAsFixed(6);
        _lonController.text = pos.longitude.toStringAsFixed(6);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not read GPS location: $e');
      }
    } finally {
      if (mounted) setState(() => _capturingLocation = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final updated = await ref.read(apiClientProvider).updateSessionSettings(
            widget.sessionId,
            geofenceLat: double.parse(_latController.text.trim()),
            geofenceLon: double.parse(_lonController.text.trim()),
            geofenceRadiusMeters: int.parse(_radiusController.text.trim()),
            qrRotationSeconds: int.parse(_rotationController.text.trim()),
          );
      if (!mounted) return;
      widget.onSaved?.call(updated);
      Navigator.of(context).pop(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Session settings updated for subsequent scans.'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (e) {
      String msg = 'Failed to update session settings: $e';
      if (e is DioException && e.response?.data is Map) {
        final m = (e.response!.data as Map)['message'];
        if (m != null && m.toString().isNotEmpty) msg = m.toString();
      }
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = msg;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    final maxH = MediaQuery.sizeOf(context).height * (compact ? 0.92 : 0.88);
    final activeRadius = _radiusController.text.trim();
    final activeRotation = _rotationController.text.trim();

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
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppTheme.kietNavySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.tune_rounded,
                      color: AppTheme.kietNavy,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Edit Active Session Settings',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textObsidian,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.courseLabel,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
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
                child: Form(
                  key: _formKey,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 430;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.kietNavySoft.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.kietNavy.withValues(alpha: 0.18),
                              ),
                            ),
                            child: const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline_rounded,
                                  size: 17,
                                  color: AppTheme.kietNavy,
                                ),
                                SizedBox(width: 9),
                                Expanded(
                                  child: Text(
                                    'Changes apply immediately to subsequent scans without affecting students who have already marked their attendance.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppTheme.kietNavy,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 14),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.errorColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: AppTheme.errorColor.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.error_outline,
                                    color: AppTheme.errorColor,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      _error!,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppTheme.errorColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 18),
                          const Text(
                            'QR CODE ROTATION',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.kietNavy,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _rotationController,
                            decoration: const InputDecoration(
                              labelText: 'QR Rotation Time *',
                              prefixIcon: Icon(Icons.timer_outlined, size: 18),
                              suffixText: 'sec',
                              helperText: 'How frequently the QR code and QR ID refresh (5–60s)',
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            onChanged: (_) => setState(() {}),
                            validator: (v) {
                              final n = int.tryParse(v ?? '');
                              if (n == null || n < 5 || n > 60) return 'Enter 5–60 seconds';
                              return null;
                            },
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: ['5', '10', '15', '30'].map((sec) {
                              return _PresetChip(
                                label: '${sec}s',
                                selected: activeRotation == sec,
                                onTap: () => setState(() => _rotationController.text = sec),
                              );
                            }).toList(),
                          ),

                          const SizedBox(height: 22),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                'GEOFENCING SETTINGS',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.kietNavy,
                                  letterSpacing: 0.9,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _capturingLocation ? null : _useMyLocation,
                                icon: _capturingLocation
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.my_location_rounded, size: 15),
                                label: Text(
                                  _capturingLocation ? 'Locating...' : 'Use Current GPS',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _radiusController,
                            decoration: const InputDecoration(
                              labelText: 'Geofence Radius *',
                              prefixIcon: Icon(Icons.radar, size: 18),
                              suffixText: 'm',
                              helperText: 'Permitted distance from classroom coordinates (10–1000m)',
                            ),
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            onChanged: (_) => setState(() {}),
                            validator: (v) {
                              final n = int.tryParse(v ?? '');
                              if (n == null || n < 10 || n > 1000) return 'Enter 10–1000 meters';
                              return null;
                            },
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _PresetChip(
                                label: 'Lab • 50m',
                                selected: activeRadius == '50',
                                onTap: () => setState(() => _radiusController.text = '50'),
                              ),
                              _PresetChip(
                                label: 'Classroom • 80m',
                                selected: activeRadius == '80',
                                onTap: () => setState(() => _radiusController.text = '80'),
                              ),
                              _PresetChip(
                                label: 'Lecture Hall • 120m',
                                selected: activeRadius == '120',
                                onTap: () => setState(() => _radiusController.text = '120'),
                              ),
                              _PresetChip(
                                label: 'Wide • 250m',
                                selected: activeRadius == '250',
                                onTap: () => setState(() => _radiusController.text = '250'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          twoCol
                              ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: _latField()),
                                    const SizedBox(width: 12),
                                    Expanded(child: _lonField()),
                                  ],
                                )
                              : Column(
                                  children: [
                                    _latField(),
                                    const SizedBox(height: 12),
                                    _lonField(),
                                  ],
                                ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),

            // Footer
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
                    onPressed: _isSaving ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton.icon(
                    onPressed: _isSaving ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.kietNavy,
                      padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 20, vertical: 12),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded, size: 17),
                    label: Text(_isSaving ? 'Saving...' : 'Save Settings'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _latField() {
    return TextFormField(
      controller: _latController,
      decoration: const InputDecoration(
        labelText: 'Latitude *',
        prefixIcon: Icon(Icons.explore_outlined, size: 18),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      validator: (v) {
        final n = double.tryParse(v?.trim() ?? '');
        if (n == null || n < -90 || n > 90) return 'Enter -90 to 90';
        return null;
      },
    );
  }

  Widget _lonField() {
    return TextFormField(
      controller: _lonController,
      decoration: const InputDecoration(
        labelText: 'Longitude *',
        prefixIcon: Icon(Icons.explore_outlined, size: 18),
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
      validator: (v) {
        final n = double.tryParse(v?.trim() ?? '');
        if (n == null || n < -180 || n > 180) return 'Enter -180 to 180';
        return null;
      },
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _PresetChip({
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
          border: Border.all(
            color: selected ? AppTheme.kietNavy : AppTheme.borderSilver,
          ),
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

