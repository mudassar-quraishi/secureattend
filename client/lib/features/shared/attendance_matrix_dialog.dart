import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/file_download_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/erp_shell.dart';

/// Shared Course Attendance Register Matrix dialog for Admin and Faculty.
/// Displays Roll No x Session Date grid, overall %, Excel export, and manual attendance override.
class AttendanceMatrixDialog extends ConsumerStatefulWidget {
  final String courseId;
  final String courseCode;
  final String courseName;

  const AttendanceMatrixDialog({
    super.key,
    required this.courseId,
    required this.courseCode,
    required this.courseName,
  });

  @override
  ConsumerState<AttendanceMatrixDialog> createState() => _AttendanceMatrixDialogState();
}

class _AttendanceMatrixDialogState extends ConsumerState<AttendanceMatrixDialog> {
  Map<String, dynamic>? _matrix;
  bool _loading = true;
  bool _exporting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref.read(apiClientProvider).getCourseAttendanceMatrix(widget.courseId);
      if (mounted) {
        setState(() {
          _matrix = data;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _exportExcel() async {
    setState(() => _exporting = true);
    try {
      final bytes = await ref.read(apiClientProvider).downloadCourseAttendanceExcel(widget.courseId);
      final msg = await saveFileBytes(
        bytes,
        'attendance_${widget.courseCode}.xlsx',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.successColor),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e'), backgroundColor: AppTheme.errorColor),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _manualOverride(Map<String, dynamic> student, Map<String, dynamic> session, String currentMark) async {
    final nextStatus = currentMark == 'P' ? 'REJECTED' : 'PRESENT';
    final notesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Manual Attendance Override (${widget.courseCode})'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Student: ${student['fullName']} (${student['rollNo'] ?? student['email']})'),
              const SizedBox(height: 6),
              Text(
                'Mark status as $nextStatus for this session?',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                decoration: const InputDecoration(
                  labelText: 'Audit Reason (e.g., Medical / Duty Leave)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Mark $nextStatus')),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ref.read(apiClientProvider).manualMarkAttendance(
              sessionId: session['sessionId'] as String,
              studentId: student['studentId'] as String,
              status: nextStatus,
              notes: notesCtrl.text.trim(),
            );
        await _load();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Override failed: $e'), backgroundColor: AppTheme.errorColor),
          );
        }
      }
    }
    notesCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessions = (_matrix?['sessions'] as List?)?.cast<Map<String, dynamic>>() ?? [];
    final students = (_matrix?['students'] as List?)?.cast<Map<String, dynamic>>() ?? [];

    final compact = isMobileViewport(context);
    return Dialog(
      insetPadding: EdgeInsets.all(compact ? 10 : 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 960, maxHeight: MediaQuery.sizeOf(context).height * 0.88),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 20, vertical: compact ? 12 : 14),
              decoration: const BoxDecoration(
                color: AppTheme.kietNavy,
                borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${widget.courseCode} — ${widget.courseName}',
                        style: TextStyle(color: Colors.white, fontSize: compact ? 14.5 : 16, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Attendance Matrix (${sessions.length} sessions • ${students.length} students)',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11.5),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        onPressed: (_exporting || _loading) ? null : _exportExcel,
                        icon: const Icon(Icons.download_rounded, size: 15, color: Colors.white),
                        label: Text(_exporting ? 'Exporting...' : (compact ? 'Export' : 'Export Excel'), style: const TextStyle(color: Colors.white, fontSize: 12.5)),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppTheme.kietOrange,
                          padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: 8),
                          side: BorderSide.none,
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                        padding: EdgeInsets.zero,
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(child: Text(_error!, style: const TextStyle(color: AppTheme.errorColor)))
                      : students.isEmpty
                          ? const Center(child: Text('No students enrolled in this course yet.'))
                          : SingleChildScrollView(
                              padding: const EdgeInsets.all(16),
                              child: ErpResponsiveDataTable(
                                minWidth: 340.0 + sessions.length * 76.0,
                                columnSpacing: 20,
                                horizontalMargin: 20,
                                dataRowMinHeight: 50,
                                dataRowMaxHeight: 58,
                                compactLastColumn: false,
                                columns: [
                                    const DataColumn(label: Text('Roll No', style: TextStyle(fontWeight: FontWeight.w700))),
                                    const DataColumn(label: Text('Student', style: TextStyle(fontWeight: FontWeight.w700))),
                                    ...sessions.map((s) {
                                      String label = '';
                                      try {
                                        label = DateFormat('d MMM\nHH:mm').format(DateTime.parse(s['startedAt'].toString()).toLocal());
                                      } catch (_) {}
                                      return DataColumn(label: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)));
                                    }),
                                    const DataColumn(label: Text('Total', style: TextStyle(fontWeight: FontWeight.w700))),
                                    const DataColumn(label: Text('%', style: TextStyle(fontWeight: FontWeight.w700))),
                                  ],
                                  rows: students.map((st) {
                                    final marks = ((st['marks'] as List?) ?? []).map((e) => e.toString()).toList();
                                    final totalSessionsForStudent = (st['totalSessions'] as num?)?.toInt() ?? sessions.length;
                                    final pct = (st['attendancePercentage'] as num?)?.toDouble() ?? 0.0;
                                    final safe = pct >= 75.0 || totalSessionsForStudent == 0;
                                    return DataRow(
                                      cells: [
                                        DataCell(Text('${st['rollNo'] ?? '—'}', style: const TextStyle(fontFamily: 'monospace'))),
                                        DataCell(Text('${st['fullName'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600))),
                                        ...List.generate(sessions.length, (i) {
                                          final mark = i < marks.length ? marks[i] : 'A';
                                          final color = mark == 'P'
                                              ? AppTheme.successColor
                                              : mark == 'F'
                                                  ? AppTheme.warningColor
                                                  : mark == '—'
                                                      ? AppTheme.textMuted
                                                      : AppTheme.errorColor;
                                          return DataCell(
                                            InkWell(
                                              onTap: () => _manualOverride(st, sessions[i], mark),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                decoration: BoxDecoration(
                                                  color: color.withValues(alpha: 0.1),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(mark, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
                                              ),
                                            ),
                                          );
                                        }),
                                        DataCell(Text('${st['attendedCount']}/${st['totalSessions']}')),
                                        DataCell(
                                          Text(
                                            '${pct.toStringAsFixed(1)}%',
                                            style: TextStyle(
                                              color: safe ? AppTheme.successColor : AppTheme.errorColor,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  }).toList(),
                              ),
                            ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceFrosted,
                border: Border(top: BorderSide(color: AppTheme.borderSilver)),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(10)),
              ),
              child: const Text(
                'Tip: Click any P / A / F cell to manually override attendance (recorded in audit trail).',
                style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
