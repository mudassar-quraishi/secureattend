/// Human-friendly text formatters for SecureAttend layers, statuses, and telemetry.
library;

String formatLayerName(String? layer) {
  if (layer == null || layer.isEmpty) return '';
  switch (layer.toUpperCase()) {
    case 'QR_VALIDATION':
      return 'QR Code Validation';
    case 'DEVICE_MATCH':
      return 'Device Match';
    case 'GEOFENCE':
      return 'Geofence Proximity';
    case 'FACE_VERIFICATION':
      return 'Face Verification & Liveness';
    case 'ANOMALY':
      return 'Behavioral Anomaly';
    default:
      return layer.split('_').map((w) {
        if (w.isEmpty) return '';
        return w[0].toUpperCase() + w.substring(1).toLowerCase();
      }).join(' ');
  }
}

String formatStatus(String? status) {
  if (status == null || status.isEmpty) return '';
  switch (status.toUpperCase()) {
    case 'PRESENT':
      return 'Present';
    case 'FLAGGED':
      return 'Flagged';
    case 'REJECTED':
      return 'Rejected';
    default:
      return status;
  }
}

/// Formats verification layer detail strings to replace raw threshold comparisons
/// with clear confidence scores or human-friendly statements.
String formatLayerDetail(String? layer, String? detail, [num? score]) {
  if (detail == null || detail.isEmpty) return '';

  final isFace = layer != null && layer.toUpperCase().contains('FACE');
  final lowerDetail = detail.toLowerCase();

  if (isFace || lowerDetail.contains('similarity') || lowerDetail.contains('threshold')) {
    if (lowerDetail.contains('liveness check failed')) {
      return detail;
    }

    double? similarity;
    if (score != null) {
      similarity = score.toDouble();
    } else {
      final simMatch = RegExp(r'(?:similarity\s+)?([0-9]+\.[0-9]+)', caseSensitive: false).firstMatch(detail);
      if (simMatch != null) {
        similarity = double.tryParse(simMatch.group(1)!);
      }
    }

    if (similarity != null) {
      final pct = (similarity * 100).toStringAsFixed(1);
      return 'Confidence score: $pct%';
    }
  }

  // Anomaly layer: format anomaly score nicely if mentioning threshold
  if (layer != null && layer.toUpperCase().contains('ANOMALY') && lowerDetail.contains('threshold')) {
    final scoreMatch = RegExp(r'([0-9]+\.[0-9]+)').firstMatch(detail);
    if (scoreMatch != null) {
      return 'Anomaly score: ${scoreMatch.group(1)}';
    }
  }

  return detail;
}

/// Formats flagged reasons to show confidence score instead of raw threshold text
String formatFlaggedReason(String? reason) {
  if (reason == null || reason.isEmpty) return '';
  final lower = reason.toLowerCase();
  if (lower.contains('similarity') || lower.contains('threshold')) {
    final match = RegExp(r'([0-9]+\.[0-9]+)').firstMatch(reason);
    if (match != null) {
      final val = double.tryParse(match.group(1)!);
      if (val != null) {
        final pct = (val * 100).toStringAsFixed(1);
        return 'Low face confidence score: $pct%';
      }
    }
    return 'Low face confidence score';
  }
  return reason;
}

