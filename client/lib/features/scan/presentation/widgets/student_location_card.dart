import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/erp_shell.dart';

/// Displays the student's current GPS coordinates along with a Fetch Current Location
/// button and server-validated geofence status for each active enrolled lecture.
class StudentLocationCard extends StatelessWidget {
  final double? latitude;
  final double? longitude;
  final double? accuracyMeters;
  final DateTime? fetchedAt;
  final bool isFetching;
  final String? errorMessage;
  final List<Map<String, dynamic>> activeSessions;
  final Map<String, Map<String, dynamic>> geofenceChecks;
  final VoidCallback onFetchLocation;

  const StudentLocationCard({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.fetchedAt,
    required this.isFetching,
    required this.errorMessage,
    required this.activeSessions,
    required this.geofenceChecks,
    required this.onFetchLocation,
  });

  @override
  Widget build(BuildContext context) {
    final compact = isMobileViewport(context);
    final hasCoords = latitude != null && longitude != null;
    final formattedTime = fetchedAt != null
        ? DateFormat('h:mm:ss a').format(fetchedAt!.toLocal())
        : null;

    return Container(
      padding: EdgeInsets.all(compact ? 14 : 18),
      decoration: AppTheme.glassDecoration(radius: compact ? 14 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: compact ? 34 : 38,
                    height: compact ? 34 : 38,
                    decoration: BoxDecoration(
                      color: AppTheme.kietNavySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.my_location_rounded,
                      color: AppTheme.kietNavy,
                      size: compact ? 18 : 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Current Location & Geofence Check',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 13.5 : 15,
                            color: AppTheme.textObsidian,
                          ),
                        ),
                        Text(
                          compact
                              ? 'Verify you are inside the classroom radius'
                              : 'Fetch GPS coordinates to verify you are inside the classroom radius',
                          style: TextStyle(
                            fontSize: compact ? 11.5 : 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: isFetching ? null : onFetchLocation,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.kietNavy,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 13 : 16,
                    vertical: compact ? 10 : 11,
                  ),
                ),
                icon: isFetching
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.gps_fixed_rounded, size: 17),
                label: Text(
                  isFetching ? 'Fetching...' : 'Fetch Current Location',
                ),
              ),
            ],
          ),
          if (errorMessage != null) ...[
            const SizedBox(height: 12),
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
                    Icons.location_off_rounded,
                    color: AppTheme.errorColor,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      errorMessage!,
                      style: const TextStyle(
                        color: AppTheme.errorColor,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (!hasCoords)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.surfaceFrosted,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderSilver),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.location_searching_rounded,
                    color: AppTheme.textMuted,
                    size: 18,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No location fetched yet. Tap "Fetch Current Location" to read your GPS latitude & longitude.',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.textMuted),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                _coordTile('LATITUDE', latitude!.toStringAsFixed(6)),
                _coordTile('LONGITUDE', longitude!.toStringAsFixed(6)),
                if (accuracyMeters != null)
                  _coordTile('ACCURACY', '±${accuracyMeters!.toStringAsFixed(1)} m'),
                if (formattedTime != null)
                  _coordTile('FETCHED AT', formattedTime),
              ],
            ),
            if (activeSessions.isNotEmpty) ...[
              const SizedBox(height: 14),
              ...activeSessions.map((live) {
                final sessionId = live['sessionId']?.toString() ?? '';
                final courseLabel =
                    '${live['courseCode'] ?? ''} — ${live['courseName'] ?? ''}';
                final check = geofenceChecks[sessionId];
                final radius =
                    (live['geofenceRadiusMeters'] as num?)?.toInt();

                if (check == null) {
                  return Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceFrosted,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.borderSilver),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.radar,
                          size: 16,
                          color: AppTheme.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$courseLabel • Checking geofence${radius != null ? ' (limit: ${radius}m)' : ''}...',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final checkError = check['error']?.toString();
                if (checkError != null) {
                  return Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.warningColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppTheme.warningColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      '$courseLabel • $checkError',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.warningColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                }

                final within = check['withinGeofence'] == true;
                final distance =
                    (check['distanceMeters'] as num?)?.toDouble() ?? 0.0;
                final limit =
                    (check['radiusMeters'] as num?)?.toInt() ?? radius ?? 0;
                final color =
                    within ? AppTheme.successColor : AppTheme.errorColor;

                return Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: color.withValues(alpha: 0.3)),
                  ),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            within
                                ? Icons.check_circle_rounded
                                : Icons.cancel_rounded,
                            size: 17,
                            color: color,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '$courseLabel • ${distance.toStringAsFixed(1)}m away (limit: ${limit}m)',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: color,
                              ),
                            ),
                          ),
                        ],
                      ),
                      ErpStatusPill(
                        text: within ? 'WITHIN GEOFENCE' : 'OUTSIDE GEOFENCE',
                        color: color,
                      ),
                    ],
                  ),
                );
              }),
            ] else ...[
              const SizedBox(height: 10),
              const Text(
                'No live lectures right now — these coordinates are ready for geofence validation once a session starts.',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _coordTile(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceFrosted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderSilver),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppTheme.textMuted,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 2),
          SelectableText(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppTheme.kietNavy,
            ),
          ),
        ],
      ),
    );
  }
}
