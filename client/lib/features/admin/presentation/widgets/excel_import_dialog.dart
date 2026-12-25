import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/services/file_download_service.dart';
import '../../../../core/theme/app_theme.dart';

/// Reusable Excel (.xlsx / .csv) bulk import dialog for Students and Faculty.
/// Includes one-click sample .xlsx template download directly from the portal.
class ExcelImportDialog extends ConsumerStatefulWidget {
  final String role; // 'STUDENT' or 'FACULTY'
  final VoidCallback onImported;

  const ExcelImportDialog({
    super.key,
    required this.role,
    required this.onImported,
  });

  @override
  ConsumerState<ExcelImportDialog> createState() => _ExcelImportDialogState();
}

class _ExcelImportDialogState extends ConsumerState<ExcelImportDialog> {
  final _defaultPasswordCtrl = TextEditingController();
  PlatformFile? _selectedFile;
  bool _isDownloadingTemplate = false;
  bool _isUploading = false;
  Map<String, dynamic>? _result;
  String? _error;

  bool get _isStudent => widget.role == 'STUDENT';

  @override
  void dispose() {
    _defaultPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _downloadTemplate() async {
    setState(() {
      _isDownloadingTemplate = true;
      _error = null;
    });
    try {
      final bytes = await ref.read(apiClientProvider).downloadImportTemplate(widget.role);
      final filename = _isStudent ? 'student_import_template.xlsx' : 'faculty_import_template.xlsx';
      final msg = await saveFileBytes(
        bytes,
        filename,
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppTheme.successColor),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Failed to download template: $e');
    } finally {
      if (mounted) setState(() => _isDownloadingTemplate = false);
    }
  }

  Future<void> _pickFile() async {
    setState(() => _error = null);
    final res = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls', 'csv'],
      withData: true,
    );
    if (res != null && res.files.isNotEmpty) {
      setState(() {
        _selectedFile = res.files.first;
        _result = null;
      });
    }
  }

  Future<void> _upload() async {
    final file = _selectedFile;
    if (file == null || file.bytes == null) {
      setState(() => _error = 'Please choose an .xlsx or .csv file first.');
      return;
    }
    final defPass = _defaultPasswordCtrl.text.trim();
    if (defPass.isNotEmpty && defPass.length < 8) {
      setState(() => _error = 'Default password must be at least 8 characters if provided.');
      return;
    }

    setState(() {
      _isUploading = true;
      _error = null;
    });
    try {
      final data = await ref.read(apiClientProvider).importUsersExcel(
            bytes: file.bytes!,
            filename: file.name,
            role: widget.role,
            defaultPassword: defPass.isEmpty ? null : defPass,
          );
      if (mounted) {
        setState(() {
          _result = data;
          _isUploading = false;
        });
        widget.onImported();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Import failed: $e';
          _isUploading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roleLabel = _isStudent ? 'Students' : 'Faculty';
    final columnsHint = _isStudent
        ? 'fullName, email, username, password, rollNo, branch, section, year, semester, fatherName'
        : 'fullName, email, username, password, employeeId, branch';

    final compact = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(horizontal: compact ? 10 : 24, vertical: compact ? 14 : 24),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.kietNavySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.upload_file_outlined, color: AppTheme.kietNavy, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Import $roleLabel via Excel',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Step 1: Sample Excel Download Box
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceFrosted,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.borderSilver),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '1. Download Sample Excel Template (.xlsx)',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Columns: $columnsHint',
                      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _isDownloadingTemplate ? null : _downloadTemplate,
                      icon: _isDownloadingTemplate
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.download_rounded, size: 16),
                      label: Text('Download Sample ${_isStudent ? 'Student' : 'Faculty'} Excel (.xlsx)'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Step 2: File Picker & Optional Default Password
              const Text(
                '2. Select Filled Excel (.xlsx / .xls / .csv)',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 8),
              InkWell(
                onTap: _isUploading ? null : _pickFile,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _selectedFile != null ? AppTheme.kietNavy : AppTheme.borderSilver,
                      width: _selectedFile != null ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _selectedFile != null ? Icons.table_view_rounded : Icons.attach_file_rounded,
                        color: AppTheme.kietNavy,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _selectedFile != null
                              ? '${_selectedFile!.name} (${(_selectedFile!.size / 1024).toStringAsFixed(1)} KB)'
                              : 'Click to browse Excel / CSV file...',
                          style: TextStyle(
                            fontSize: 13,
                            color: _selectedFile != null ? AppTheme.textObsidian : AppTheme.textMuted,
                            fontWeight: _selectedFile != null ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (_selectedFile != null)
                        const Text('Change', style: TextStyle(color: AppTheme.kietOrange, fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _defaultPasswordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Fallback Default Password (Optional)',
                  hintText: 'Leave empty to let users set their own via email',
                  prefixIcon: Icon(Icons.lock_outline, size: 18),
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.errorColor.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.errorColor.withValues(alpha: 0.3)),
                  ),
                  child: Text(_error!, style: const TextStyle(color: AppTheme.errorColor, fontSize: 12.5)),
                ),
              ],

              if (_result != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.kietNavySoft,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.kietNavy.withValues(alpha: 0.25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Import Complete: ${_result!['createdCount']} created, ${_result!['skippedCount']} skipped (of ${_result!['totalRows']} rows)',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.kietNavy),
                      ),
                      if (((_result!['inviteEmailsQueued'] as num?)?.toInt() ?? 0) > 0) ...[
                        const SizedBox(height: 4),
                        Text(
                          '${_result!['inviteEmailsQueued']} welcome email(s) queued with password-setup links.',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.successColor),
                        ),
                      ] else if (((_result!['createdCount'] as num?)?.toInt() ?? 0) > 0) ...[
                        const SizedBox(height: 4),
                        const Text(
                          'Password-setup tokens created. Configure RESEND_API_KEY on the server to email links automatically.',
                          style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                        ),
                      ],
                      if (((_result!['errors'] as List?) ?? []).isNotEmpty) ...[
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 140),
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: (_result!['errors'] as List).length,
                            itemBuilder: (_, idx) {
                              final err = _result!['errors'][idx] as Map<String, dynamic>;
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Text(
                                  'Row ${err['rowNumber']} (${err['email'] ?? 'no email'}): ${err['message']}',
                                  style: const TextStyle(fontSize: 12, color: AppTheme.errorColor),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isUploading ? null : () => Navigator.pop(context),
          child: Text(_result != null ? 'Done' : 'Cancel'),
        ),
        ElevatedButton.icon(
          onPressed: _isUploading ? null : _upload,
          icon: _isUploading
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.cloud_upload_outlined, size: 16),
          label: Text(_isUploading ? 'Importing...' : 'Upload & Import'),
        ),
      ],
    );
  }
}
