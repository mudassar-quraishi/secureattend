import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';
import 'erp_shell.dart';

/// Role-aware profile editor modal accessible from the sidebar user profile card.
/// - Admin updates apply immediately.
/// - Faculty updates submit for Administrator approval.
/// - Student updates submit for Faculty or Administrator approval.
class ProfileEditDialog extends ConsumerStatefulWidget {
  const ProfileEditDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ProfileEditDialog(),
    );
  }

  @override
  ConsumerState<ProfileEditDialog> createState() => _ProfileEditDialogState();
}

class _ProfileEditDialogState extends ConsumerState<ProfileEditDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _fatherCtrl = TextEditingController();
  final _rollCtrl = TextEditingController();
  final _employeeIdCtrl = TextEditingController();

  static const List<String> _defaultBranches = [
    'CSE',
    'CS',
    'CSE-AI',
    'CSE-AIML',
    'IT',
    'ECE',
    'EN',
    'ME',
    'CE',
    'MCA',
    'MTech',
  ];
  static const List<String> _sections = ['A', 'B', 'C', 'D'];
  static const List<int> _years = [1, 2, 3, 4];
  static const List<int> _semesters = [1, 2, 3, 4, 5, 6, 7, 8];

  static const int _maxPhotoBytes = 2 * 1024 * 1024;

  bool _loading = true;
  bool _submitting = false;
  bool _pickingPhoto = false;
  String? _error;
  Map<String, dynamic>? _user;
  Map<String, dynamic>? _pending;
  Map<String, dynamic>? _lastReviewed;

  Uint8List? _pickedPhotoBytes;
  String? _pickedPhotoContentType;
  bool _removeExistingPhoto = false;

  String? _selectedBranch;
  String? _selectedSection;
  int? _selectedYear;
  int? _selectedSemester;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _usernameCtrl.dispose();
    _fatherCtrl.dispose();
    _rollCtrl.dispose();
    _employeeIdCtrl.dispose();
    super.dispose();
  }

  String get _role => ((_user?['role'] as String?) ?? ref.read(authStateProvider).role ?? 'STUDENT').toUpperCase();
  bool get _isAdmin => _role == 'ADMIN';
  bool get _isFaculty => _role == 'FACULTY';
  bool get _isStudent => _role == 'STUDENT';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await ref.read(apiClientProvider).getMyProfile();
      final user = Map<String, dynamic>.from(data['user'] as Map? ?? {});
      if (user.isNotEmpty) {
        await ref.read(authStateProvider.notifier).applyUserProfile(user);
      }
      if (!mounted) return;
      _hydrateFields(user);
      setState(() {
        _user = user;
        _pending = data['pendingRequest'] != null
            ? Map<String, dynamic>.from(data['pendingRequest'] as Map)
            : null;
        _lastReviewed = data['lastReviewedRequest'] != null
            ? Map<String, dynamic>.from(data['lastReviewedRequest'] as Map)
            : null;
        _pickedPhotoBytes = null;
        _pickedPhotoContentType = null;
        _removeExistingPhoto = false;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Failed to load profile: $e';
        });
      }
    }
  }

  void _hydrateFields(Map<String, dynamic> user) {
    _nameCtrl.text = user['fullName'] as String? ?? '';
    _usernameCtrl.text = user['username'] as String? ?? '';
    _fatherCtrl.text = user['fatherName'] as String? ?? '';
    _rollCtrl.text = user['rollNo'] as String? ?? '';
    _employeeIdCtrl.text = user['employeeId'] as String? ?? '';
    _selectedBranch = user['branch'] as String?;
    _selectedSection = user['section'] as String?;
    final yr = user['year'];
    _selectedYear = yr is int ? yr : (yr is num ? yr.toInt() : null);
    final sem = user['semester'];
    _selectedSemester = sem is int ? sem : (sem is num ? sem.toInt() : null);
  }

  String _extractErrorMessage(Object e) {
    if (e is DioException && e.response?.data != null) {
      final data = e.response!.data;
      if (data is Map && data['message'] != null) {
        return data['message'].toString();
      }
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  String? _detectSafeImageMime(Uint8List bytes) {
    if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A) {
      return 'image/png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return 'image/webp';
    }
    return null;
  }

  Future<void> _pickPhoto() async {
    setState(() {
      _pickingPhoto = true;
      _error = null;
    });
    try {
      Uint8List? bytes;
      try {
        final XFile? photo = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 800,
          maxHeight: 800,
          imageQuality: 85,
        );
        if (photo != null) {
          bytes = await photo.readAsBytes();
        }
      } catch (_) {
        final res = await FilePicker.pickFiles(
          type: FileType.image,
          withData: true,
        );
        if (res != null && res.files.isNotEmpty) {
          bytes = res.files.first.bytes;
        }
      }

      if (!mounted) return;
      if (bytes == null) {
        setState(() => _pickingPhoto = false);
        return;
      }

      if (bytes.length > _maxPhotoBytes) {
        setState(() {
          _pickingPhoto = false;
          _error = 'Profile photo must be 2 MB or smaller.';
        });
        return;
      }
      final mime = _detectSafeImageMime(bytes);
      if (mime == null) {
        setState(() {
          _pickingPhoto = false;
          _error = 'Please choose a JPG, PNG, or WEBP image.';
        });
        return;
      }

      setState(() {
        _pickedPhotoBytes = bytes;
        _pickedPhotoContentType = mime;
        _removeExistingPhoto = false;
        _pickingPhoto = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _pickingPhoto = false;
          _error = 'Failed to select photo: $e';
        });
      }
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.updateMyProfile(
        fullName: _nameCtrl.text.trim(),
        username: _usernameCtrl.text.trim().isNotEmpty ? _usernameCtrl.text.trim().toLowerCase() : null,
        fatherName: _isFaculty ? null : (_fatherCtrl.text.trim().isNotEmpty ? _fatherCtrl.text.trim() : null),
        branch: (_isFaculty || _isStudent) ? _selectedBranch : null,
        section: _isStudent ? _selectedSection : null,
        rollNo: (_isStudent && _rollCtrl.text.trim().isNotEmpty) ? _rollCtrl.text.trim() : null,
        employeeId: (_isFaculty && _employeeIdCtrl.text.trim().isNotEmpty) ? _employeeIdCtrl.text.trim() : null,
        year: _isStudent ? _selectedYear : null,
        semester: _isStudent ? _selectedSemester : null,
        profilePhotoBase64: _pickedPhotoBytes != null ? base64Encode(_pickedPhotoBytes!) : null,
        profilePhotoContentType: _pickedPhotoContentType,
        removeProfilePhoto: _removeExistingPhoto && _pickedPhotoBytes == null,
      );

      final applied = res['appliedImmediately'] == true;
      final updatedUser = res['user'] != null ? Map<String, dynamic>.from(res['user'] as Map) : null;
      if (applied && updatedUser != null) {
        await ref.read(authStateProvider.notifier).applyUserProfile(updatedUser);
      }

      if (!mounted) return;
      final msg = res['message'] as String? ??
          (applied ? 'Profile updated immediately.' : 'Profile update submitted for approval.');
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: applied ? AppTheme.successColor : AppTheme.kietNavy,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = _extractErrorMessage(e);
        });
      }
    }
  }

  Future<void> _withdrawPending() async {
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).cancelMyProfileChange();
      if (!mounted) return;
      setState(() {
        _pending = null;
        _submitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] as String? ?? 'Pending request withdrawn.'),
          backgroundColor: AppTheme.textObsidian,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = _extractErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final branchOptions = <String>{
      ..._defaultBranches,
      if (_selectedBranch != null && _selectedBranch!.trim().isNotEmpty) _selectedBranch!.trim(),
    }.toList();
    final sectionOptions = <String>{
      ..._sections,
      if (_selectedSection != null && _selectedSection!.trim().isNotEmpty) _selectedSection!.trim(),
    }.toList();

    final policyColor = _isAdmin
        ? AppTheme.successColor
        : (_isFaculty ? AppTheme.kietOrange : AppTheme.kietNavy);
    final policyText = _isAdmin
        ? 'Administrator profile changes take effect immediately across your account.'
        : _isFaculty
            ? 'Faculty profile updates require Administrator approval before taking effect.'
            : 'Student profile updates require approval from an assigned Faculty member or an Administrator.';

    final compact = MediaQuery.sizeOf(context).width < 600;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(horizontal: compact ? 10 : 24, vertical: compact ? 14 : 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(compact ? 14 : 18)),
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 580,
          maxHeight: MediaQuery.sizeOf(context).height * (compact ? 0.92 : 0.88),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Navy Header
            Container(
              color: AppTheme.kietNavy,
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppTheme.kietOrange,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.manage_accounts_rounded, color: Colors.white, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Edit My Profile',
                          style: TextStyle(color: Colors.white, fontSize: 16.5, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${_user?['email'] ?? ref.read(authStateProvider).email ?? ''} • $_role',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: 'Close',
                    onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            if (_loading)
              const Padding(
                padding: EdgeInsets.all(56),
                child: Center(child: CircularProgressIndicator(color: AppTheme.kietNavy)),
              )
            else
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Approval Policy Banner
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: policyColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: policyColor.withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _isAdmin ? Icons.verified_rounded : Icons.approval_outlined,
                                size: 17,
                                color: policyColor,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  policyText,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textObsidian,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Pending Request Notice
                        if (_pending != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppTheme.kietOrangeSoft,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.kietOrange.withValues(alpha: 0.3)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const ErpStatusPill(text: 'PENDING APPROVAL', color: AppTheme.kietOrange),
                                    const Spacer(),
                                    TextButton(
                                      onPressed: _submitting ? null : _withdrawPending,
                                      style: TextButton.styleFrom(
                                        minimumSize: const Size(0, 28),
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                        foregroundColor: AppTheme.errorColor,
                                      ),
                                      child: const Text('Withdraw', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (_pending!['hasPhotoChange'] == true) ...[
                                  Row(
                                    children: [
                                      ErpUserAvatar(
                                        pendingRequestId: _pending!['id'] as String?,
                                        fullName: _nameCtrl.text.trim(),
                                        radius: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      const Text(
                                        'Requested profile photo awaiting review',
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textObsidian),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                _buildDiffWrap((_pending!['changes'] as List?)?.cast<Map<String, dynamic>>() ?? const []),
                              ],
                            ),
                          ),
                        ] else if (_lastReviewed != null) ...[
                          const SizedBox(height: 12),
                          Builder(builder: (_) {
                            final approved = _lastReviewed!['status'] == 'APPROVED';
                            final c = approved ? AppTheme.successColor : AppTheme.errorColor;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                              decoration: BoxDecoration(
                                color: c.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: c.withValues(alpha: 0.22)),
                              ),
                              child: Row(
                                children: [
                                  Icon(approved ? Icons.check_circle_outline : Icons.cancel_outlined, size: 16, color: c),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Last profile update was ${(approved ? 'approved' : 'rejected')}${_lastReviewed!['reviewedByName'] != null ? ' by ${_lastReviewed!['reviewedByName']}' : ''}.',
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppTheme.textObsidian),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],

                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(11),
                            decoration: BoxDecoration(
                              color: AppTheme.errorColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.errorColor.withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              _error!,
                              style: const TextStyle(fontSize: 12.5, color: AppTheme.errorColor, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],

                        const SizedBox(height: 16),
                        Builder(builder: (_) {
                          final existingVer = parsePhotoVersion(_user?['profilePhotoVersion']);
                          final hasAnyPhoto = _pickedPhotoBytes != null ||
                              (existingVer != null && !_removeExistingPhoto);
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceFrosted,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.borderSilver),
                            ),
                            child: Row(
                              children: [
                                ErpUserAvatar(
                                  userId: _user?['id'] as String?,
                                  fullName: _nameCtrl.text.trim().isNotEmpty
                                      ? _nameCtrl.text.trim()
                                      : (ref.read(authStateProvider).fullName ?? 'U'),
                                  photoVersion: existingVer,
                                  overrideBytes: _pickedPhotoBytes,
                                  cleared: _removeExistingPhoto,
                                  radius: 28,
                                  fontSize: 18,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Text(
                                            'Profile Photo',
                                            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                          ),
                                          if (_pickedPhotoBytes != null) ...[
                                            const SizedBox(width: 8),
                                            const ErpStatusPill(text: 'NEW PHOTO', color: AppTheme.successColor),
                                          ] else if (_removeExistingPhoto) ...[
                                            const SizedBox(width: 8),
                                            const ErpStatusPill(text: 'WILL REMOVE', color: AppTheme.errorColor),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      const Text(
                                        'JPG, PNG, or WEBP up to 2 MB',
                                        style: TextStyle(fontSize: 11.5, color: AppTheme.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    if (hasAnyPhoto)
                                      SizedBox(
                                        height: 34,
                                        child: TextButton(
                                          onPressed: (_submitting || _pickingPhoto)
                                              ? null
                                              : () {
                                                  setState(() {
                                                    if (_pickedPhotoBytes != null) {
                                                      _pickedPhotoBytes = null;
                                                      _pickedPhotoContentType = null;
                                                    } else {
                                                      _removeExistingPhoto = true;
                                                    }
                                                  });
                                                },
                                          style: TextButton.styleFrom(
                                            foregroundColor: AppTheme.errorColor,
                                            padding: const EdgeInsets.symmetric(horizontal: 10),
                                            minimumSize: const Size(0, 34),
                                          ),
                                          child: Text(_pickedPhotoBytes != null ? 'Clear' : 'Remove', style: const TextStyle(fontSize: 12)),
                                        ),
                                      )
                                    else if (_removeExistingPhoto && existingVer != null)
                                      SizedBox(
                                        height: 34,
                                        child: TextButton(
                                          onPressed: (_submitting || _pickingPhoto)
                                              ? null
                                              : () => setState(() => _removeExistingPhoto = false),
                                          style: TextButton.styleFrom(
                                            foregroundColor: AppTheme.kietNavy,
                                            padding: const EdgeInsets.symmetric(horizontal: 10),
                                            minimumSize: const Size(0, 34),
                                          ),
                                          child: const Text('Undo', style: TextStyle(fontSize: 12)),
                                        ),
                                      ),
                                    SizedBox(
                                      height: 34,
                                      child: OutlinedButton.icon(
                                        onPressed: (_submitting || _pickingPhoto) ? null : _pickPhoto,
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(horizontal: 12),
                                          minimumSize: const Size(0, 34),
                                        ),
                                        icon: const Icon(Icons.photo_camera_outlined, size: 15),
                                        label: Text(
                                          _pickingPhoto
                                              ? 'Selecting...'
                                              : (hasAnyPhoto ? 'Change Photo' : 'Upload Photo'),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _nameCtrl,
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(
                            labelText: 'Full Name *',
                            prefixIcon: Icon(Icons.person_outline, size: 18),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Full name is required' : null,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _usernameCtrl,
                                decoration: const InputDecoration(
                                  labelText: 'Username',
                                  prefixIcon: Icon(Icons.alternate_email, size: 18),
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) return null;
                                  if (!RegExp(r'^[a-zA-Z0-9_]{3,30}$').hasMatch(v.trim())) {
                                    return '3-30 chars (letters/numbers/_)';
                                  }
                                  return null;
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _isFaculty
                                  ? TextFormField(
                                      key: const ValueKey('profile_employee_id'),
                                      controller: _employeeIdCtrl,
                                      textCapitalization: TextCapitalization.characters,
                                      decoration: const InputDecoration(
                                        labelText: 'Employee ID *',
                                        hintText: 'e.g. EMP-1042',
                                        prefixIcon: Icon(Icons.badge_outlined, size: 18),
                                      ),
                                      validator: (v) {
                                        final val = v?.trim() ?? '';
                                        if (val.isEmpty) return 'Employee ID is required';
                                        if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._/-]{1,49}$').hasMatch(val)) {
                                          return '2-50 chars (letters, digits, -, _, ., /)';
                                        }
                                        return null;
                                      },
                                    )
                                  : TextFormField(
                                      key: const ValueKey('profile_father_name'),
                                      controller: _fatherCtrl,
                                      textCapitalization: TextCapitalization.words,
                                      decoration: const InputDecoration(
                                        labelText: "Father's Name",
                                        prefixIcon: Icon(Icons.family_restroom_outlined, size: 18),
                                      ),
                                      validator: (v) {
                                        if (!_isAdmin && (v == null || v.trim().isEmpty)) {
                                          return "Father's name is required";
                                        }
                                        return null;
                                      },
                                    ),
                            ),
                          ],
                        ),

                        if (_isFaculty || _isStudent) ...[
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            initialValue: branchOptions.contains(_selectedBranch) ? _selectedBranch : null,
                            decoration: InputDecoration(
                              labelText: _isFaculty ? 'Department / Branch *' : 'Branch *',
                              prefixIcon: const Icon(Icons.account_tree_outlined, size: 18),
                            ),
                            items: branchOptions
                                .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                                .toList(),
                            onChanged: (v) => setState(() => _selectedBranch = v),
                            validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                          ),
                        ],

                        if (_isStudent) ...[
                          const SizedBox(height: 12),
                          TextFormField(
                            controller: _rollCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: const InputDecoration(
                              labelText: 'University Roll No *',
                              prefixIcon: Icon(Icons.numbers_rounded, size: 18),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Roll number is required';
                              if (!RegExp(r'^[0-9]+$').hasMatch(v.trim())) return 'Digits only';
                              return null;
                            },
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: DropdownButtonFormField<int>(
                                  key: ValueKey('profile_year_${_selectedYear ?? 'none'}'),
                                  initialValue: _years.contains(_selectedYear) ? _selectedYear : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Year *',
                                    prefixIcon: Icon(Icons.school_outlined, size: 17),
                                  ),
                                  items: _years
                                      .map((y) => DropdownMenuItem(value: y, child: Text('Year $y', overflow: TextOverflow.ellipsis)))
                                      .toList(),
                                  onChanged: (v) => setState(() => _selectedYear = v),
                                  validator: (v) => v == null ? 'Required' : null,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: DropdownButtonFormField<int>(
                                  initialValue: _semesters.contains(_selectedSemester) ? _selectedSemester : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Semester *',
                                    prefixIcon: Icon(Icons.calendar_today_outlined, size: 17),
                                  ),
                                  items: _semesters
                                      .map((s) => DropdownMenuItem(value: s, child: Text('Sem $s', overflow: TextOverflow.ellipsis)))
                                      .toList(),
                                  onChanged: (v) => setState(() {
                                    _selectedSemester = v;
                                    if (_selectedYear == null && v != null) {
                                      _selectedYear = ((v + 1) ~/ 2).clamp(1, 4);
                                    }
                                  }),
                                  validator: (v) => v == null ? 'Required' : null,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: DropdownButtonFormField<String>(
                                  initialValue: sectionOptions.contains(_selectedSection) ? _selectedSection : null,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Section *',
                                    prefixIcon: Icon(Icons.grid_view_rounded, size: 17),
                                  ),
                                  items: sectionOptions
                                      .map((sec) => DropdownMenuItem(value: sec, child: Text('Sec $sec', overflow: TextOverflow.ellipsis)))
                                      .toList(),
                                  onChanged: (v) => setState(() => _selectedSection = v),
                                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),

            // Footer Actions
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppTheme.borderSilver)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SizedBox(
                    height: 40,
                    child: OutlinedButton(
                      onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 40,
                    child: ElevatedButton.icon(
                      onPressed: (_loading || _submitting) ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.kietNavy,
                        minimumSize: const Size(0, 40),
                      ),
                      icon: Icon(
                        _isAdmin ? Icons.check_rounded : Icons.send_rounded,
                        size: 16,
                      ),
                      label: Text(
                        _submitting
                            ? 'Saving...'
                            : (_isAdmin ? 'Save Changes' : 'Submit for Approval'),
                      ),
                    ),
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

Widget _buildDiffWrap(List<Map<String, dynamic>> changes) {
  if (changes.isEmpty) {
    return const Text('Requested update pending review.', style: TextStyle(fontSize: 12, color: AppTheme.textMuted));
  }
  return Wrap(
    spacing: 8,
    runSpacing: 6,
    children: changes.map((c) {
      final label = c['label'] as String? ?? c['field'] as String? ?? '';
      final fromVal = (c['currentValue'] as String?)?.isNotEmpty == true ? c['currentValue'] as String : '—';
      final toVal = (c['requestedValue'] as String?)?.isNotEmpty == true ? c['requestedValue'] as String : '—';
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.borderSilver),
        ),
        child: RichText(
          text: TextSpan(
            style: const TextStyle(fontSize: 11.5, color: AppTheme.textObsidian),
            children: [
              TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.kietNavy)),
              TextSpan(text: fromVal, style: const TextStyle(color: AppTheme.textMuted, decoration: TextDecoration.lineThrough)),
              const TextSpan(text: '  →  ', style: TextStyle(color: AppTheme.kietOrange, fontWeight: FontWeight.w700)),
              TextSpan(text: toVal, style: const TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );
    }).toList(),
  );
}

/// Shared card displaying pending profile update requests for Admin or Faculty reviewers.
class ErpProfileChangeRequestsCard extends StatelessWidget {
  final String title;
  final String emptyMessage;
  final List<Map<String, dynamic>> requests;
  final ValueChanged<Map<String, dynamic>> onApprove;
  final ValueChanged<Map<String, dynamic>> onReject;

  const ErpProfileChangeRequestsCard({
    super.key,
    required this.title,
    this.emptyMessage = 'No profile change requests awaiting review.',
    required this.requests,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.glassDecoration(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: isMobileViewport(context) ? 14 : 18, vertical: 14),
            child: Row(
              children: [
                const Icon(Icons.manage_accounts_outlined, color: AppTheme.kietOrange, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$title (${requests.length})',
                    style: TextStyle(fontSize: isMobileViewport(context) ? 14 : 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (requests.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(emptyMessage, style: const TextStyle(color: AppTheme.textMuted, fontSize: 13)),
              ),
            )
          else
            ...requests.map((req) {
              final role = (req['targetRole'] as String? ?? 'USER').toUpperCase();
              final changes = (req['changes'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppTheme.borderSilver, width: 0.6)),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final rowLayout = constraints.maxWidth >= 700;
                    final details = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ErpUserAvatar(
                              userId: req['userId'] as String?,
                              fullName: '${req['userFullName'] ?? ''}',
                              photoVersion: parsePhotoVersion(req['userPhotoVersion']),
                              radius: 17,
                              backgroundColor: AppTheme.kietNavy.withValues(alpha: 0.12),
                              foregroundColor: AppTheme.kietNavy,
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                '${req['userFullName'] ?? ''}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ErpStatusPill(
                              text: role,
                              color: role == 'FACULTY' ? AppTheme.successColor : AppTheme.kietNavy,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${req['userEmail'] ?? ''}',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                        if (req['hasPhotoChange'] == true || req['removePhoto'] == true) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceFrosted,
                              borderRadius: BorderRadius.circular(9),
                              border: Border.all(color: AppTheme.borderSilver),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ErpUserAvatar(
                                  userId: req['userId'] as String?,
                                  fullName: '${req['userFullName'] ?? ''}',
                                  photoVersion: parsePhotoVersion(req['userPhotoVersion']),
                                  radius: 18,
                                  backgroundColor: AppTheme.kietNavy.withValues(alpha: 0.12),
                                  foregroundColor: AppTheme.kietNavy,
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 10),
                                  child: Icon(Icons.arrow_forward_rounded, size: 16, color: AppTheme.kietOrange),
                                ),
                                if (req['hasPhotoChange'] == true)
                                  ErpUserAvatar(
                                    pendingRequestId: req['id'] as String?,
                                    fullName: '${req['userFullName'] ?? ''}',
                                    radius: 18,
                                    backgroundColor: AppTheme.successColor.withValues(alpha: 0.12),
                                    foregroundColor: AppTheme.successColor,
                                  )
                                else
                                  const ErpStatusPill(text: 'Photo Removed', color: AppTheme.errorColor),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        _buildDiffWrap(changes),
                      ],
                    );

                    final actions = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SizedBox(
                          height: 36,
                          child: OutlinedButton.icon(
                            onPressed: () => onReject(req),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.errorColor,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              minimumSize: const Size(0, 36),
                            ),
                            icon: const Icon(Icons.close, size: 15),
                            label: const Text('Reject', style: TextStyle(fontSize: 12.5)),
                          ),
                        ),
                        SizedBox(
                          height: 36,
                          child: ElevatedButton.icon(
                            onPressed: () => onApprove(req),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.successColor,
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              minimumSize: const Size(0, 36),
                            ),
                            icon: const Icon(Icons.check, size: 15),
                            label: const Text('Approve', style: TextStyle(fontSize: 12.5)),
                          ),
                        ),
                      ],
                    );

                    if (rowLayout) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: details),
                          const SizedBox(width: 16),
                          actions,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        details,
                        const SizedBox(height: 12),
                        actions,
                      ],
                    );
                  },
                ),
              );
            }),
        ],
      ),
    );
  }
}
