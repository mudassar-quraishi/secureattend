import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/api/api_client.dart';
import '../../../../core/theme/app_theme.dart';

String friendlyAdminErrorMessage(Object e) {
  if (e is DioException) {
    final data = e.response?.data;
    if (data is Map && data['message'] != null && data['message'].toString().trim().isNotEmpty) {
      return data['message'].toString();
    }
    final status = e.response?.statusCode;
    if (status == 401) {
      return 'Your session has expired. Please sign in again.';
    }
    if (status == 403) {
      return 'Access denied. Please verify your admin session and sign in again if needed.';
    }
    if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
      return 'Could not reach the backend server. Please verify it is running.';
    }
    if (e.message != null && e.message!.trim().isNotEmpty) {
      return e.message!;
    }
  }
  return e.toString().replaceFirst('Exception: ', '');
}

/// Modern SaaS/ERP modal dialog for registering or editing a Student, Faculty, or Admin account.
/// When [lockRole] is true, the dialog scopes strictly to [initialRole] (no role-switcher chips).
class AdminUserFormDialog extends ConsumerStatefulWidget {
  final String initialRole;
  final bool lockRole;
  final Map<String, dynamic>? existingUser;
  final List<String> branches;
  final VoidCallback onSaved;

  const AdminUserFormDialog({
    super.key,
    required this.initialRole,
    this.lockRole = true,
    this.existingUser,
    required this.branches,
    required this.onSaved,
  });

  @override
  ConsumerState<AdminUserFormDialog> createState() => _AdminUserFormDialogState();
}

class _AdminUserFormDialogState extends ConsumerState<AdminUserFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _usernameController;
  late final TextEditingController _emailController;
  late final TextEditingController _fatherNameController;
  late final TextEditingController _rollNoController;
  late final TextEditingController _employeeIdController;
  final _passwordController = TextEditingController();

  late String _role;
  String? _selectedBranch;
  String? _selectedSection;
  int? _selectedYear;
  int? _selectedSemester;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMessage;

  static const _sections = ['A', 'B', 'C', 'D'];
  static const _years = [1, 2, 3, 4];

  bool get _isEditing => widget.existingUser != null;
  bool get _isStudent => _role == 'STUDENT';
  bool get _isFaculty => _role == 'FACULTY';
  bool get _isAdmin => _role == 'ADMIN';

  @override
  void initState() {
    super.initState();
    final u = widget.existingUser;
    _role = (u?['role'] as String? ?? widget.initialRole).toUpperCase();
    _nameController = TextEditingController(text: u?['fullName'] as String? ?? '');
    _usernameController = TextEditingController(text: u?['username'] as String? ?? '');
    _emailController = TextEditingController(text: u?['email'] as String? ?? '');
    _fatherNameController = TextEditingController(text: u?['fatherName'] as String? ?? '');
    _rollNoController = TextEditingController(text: u?['rollNo'] as String? ?? '');
    _employeeIdController = TextEditingController(text: u?['employeeId'] as String? ?? '');

    final rawBranch = u?['branch'] as String?;
    _selectedBranch = (rawBranch != null && widget.branches.contains(rawBranch)) ? rawBranch : null;

    final rawSection = u?['section'] as String?;
    _selectedSection = (rawSection != null && _sections.contains(rawSection)) ? rawSection : null;

    final rawYear = (u?['year'] as num?)?.toInt();
    _selectedYear = (rawYear != null && rawYear >= 1 && rawYear <= 4) ? rawYear : null;

    final rawSem = (u?['semester'] as num?)?.toInt();
    _selectedSemester = (rawSem != null && rawSem >= 1 && rawSem <= 8) ? rawSem : null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _emailController.dispose();
    _fatherNameController.dispose();
    _rollNoController.dispose();
    _employeeIdController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  (String title, String subtitle, String submitLabel, IconData icon, Color accent) _roleMeta() {
    if (_isEditing) {
      return switch (_role) {
        'FACULTY' => (
            'Edit Faculty Profile',
            'Update instructor identity and department assignment',
            'Save Changes',
            Icons.badge_outlined,
            AppTheme.successColor,
          ),
        'ADMIN' => (
            'Edit Administrator',
            'Update system administrator account credentials',
            'Save Changes',
            Icons.admin_panel_settings_outlined,
            AppTheme.kietNavy,
          ),
        _ => (
            'Edit Student Profile',
            'Update student academic and contact information',
            'Save Changes',
            Icons.school_outlined,
            AppTheme.kietNavy,
          ),
      };
    }

    return switch (_role) {
      'FACULTY' => (
          'Register New Faculty',
          'Create an active instructor account in KIET SecureAttend',
          'Register Faculty',
          Icons.badge_outlined,
          AppTheme.successColor,
        ),
      'ADMIN' => (
          'Add Administrator',
          'Create an active portal operator with administrative access',
          'Create Admin',
          Icons.admin_panel_settings_outlined,
          AppTheme.kietNavy,
        ),
      _ => (
          'Register New Student',
          'Create an active student profile ready for biometric onboarding',
          'Register Student',
          Icons.school_outlined,
          AppTheme.kietOrange,
        ),
    };
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final api = ref.read(apiClientProvider);
      if (_isEditing) {
        await api.updateUser(
          widget.existingUser!['id'] as String,
          fullName: _nameController.text.trim(),
          username: _usernameController.text.trim().isNotEmpty
              ? _usernameController.text.trim().toLowerCase()
              : null,
          email: _emailController.text.trim().toLowerCase(),
          fatherName: _isStudent && _fatherNameController.text.trim().isNotEmpty
              ? _fatherNameController.text.trim()
              : null,
          branch: !_isAdmin ? _selectedBranch : null,
          section: _isStudent ? _selectedSection : null,
          rollNo: _isStudent && _rollNoController.text.trim().isNotEmpty
              ? _rollNoController.text.trim()
              : null,
          employeeId: _isFaculty && _employeeIdController.text.trim().isNotEmpty
              ? _employeeIdController.text.trim()
              : null,
          year: _isStudent ? _selectedYear : null,
          semester: _isStudent ? _selectedSemester : null,
        );
      } else {
        await api.createUser(
          email: _emailController.text.trim().toLowerCase(),
          username: _usernameController.text.trim().isNotEmpty
              ? _usernameController.text.trim().toLowerCase()
              : null,
          password: _passwordController.text,
          fullName: _nameController.text.trim(),
          role: _role,
          branch: !_isAdmin ? _selectedBranch : null,
          section: _isStudent ? _selectedSection : null,
          rollNo: _isStudent ? _rollNoController.text.trim() : null,
          fatherName: _isStudent && _fatherNameController.text.trim().isNotEmpty
              ? _fatherNameController.text.trim()
              : null,
          employeeId: _isFaculty ? _employeeIdController.text.trim() : null,
          year: _isStudent ? _selectedYear : null,
          semester: _isStudent ? _selectedSemester : null,
        );
      }

      if (!mounted) return;
      widget.onSaved();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? '${_nameController.text.trim()} updated successfully.'
                : '${_nameController.text.trim()} registered as ${_role.toLowerCase()}.',
          ),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = friendlyAdminErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, submitLabel, icon, accent) = _roleMeta();
    final maxH = MediaQuery.sizeOf(context).height * 0.88;

    return Dialog(
      backgroundColor: AppTheme.cardLight,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width < 600 ? 10 : 20,
        vertical: MediaQuery.sizeOf(context).width < 600 ? 14 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 640, maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Sleek Fixed Header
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
                      color: accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: accent, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textObsidian,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _submitting ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),

            // Scrollable Form Body (never collides with footer)
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                child: Form(
                  key: _formKey,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final twoCol = constraints.maxWidth >= 500;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_errorMessage != null) ...[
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
                                      _errorMessage!,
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

                          // Only show role selector when explicitly unlocked (legacy callers)
                          if (!widget.lockRole && !_isEditing) ...[
                            const _SectionHeading(label: 'ACCOUNT ROLE'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: ['STUDENT', 'FACULTY', 'ADMIN'].map((r) {
                                final selected = _role == r;
                                return ChoiceChip(
                                  label: Text(r),
                                  selected: selected,
                                  onSelected: (_) => setState(() => _role = r),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 18),
                          ],

                          _SectionHeading(
                            label: _isStudent
                                ? 'STUDENT IDENTITY'
                                : _isAdmin
                                    ? 'ADMINISTRATOR CREDENTIALS'
                                    : 'FACULTY IDENTITY',
                          ),
                          const SizedBox(height: 10),

                          _responsivePair(
                            twoCol: twoCol,
                            left: TextFormField(
                              controller: _nameController,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) {
                                if (!_submitting) _submit();
                              },
                              decoration: InputDecoration(
                                labelText: 'Full Name *',
                                hintText: _isStudent ? 'e.g. Aarav Verma' : 'e.g. Prof. Anita Sharma',
                                prefixIcon: const Icon(Icons.person_outline, size: 19),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'Full name is required' : null,
                            ),
                            right: TextFormField(
                              controller: _usernameController,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) {
                                if (!_submitting) _submit();
                              },
                              decoration: InputDecoration(
                                labelText: _isAdmin ? 'Username (optional)' : 'Username *',
                                hintText: 'letters, numbers, _',
                                prefixIcon: const Icon(Icons.alternate_email, size: 19),
                              ),
                              validator: (v) {
                                final val = v?.trim() ?? '';
                                if (!_isAdmin && val.isEmpty) return 'Username is required';
                                if (val.isNotEmpty && !RegExp(r'^[a-zA-Z0-9_]{3,30}$').hasMatch(val)) {
                                  return '3-30 chars (A-Z, 0-9, _)';
                                }
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(height: 14),

                          _responsivePair(
                            twoCol: twoCol,
                            left: TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) {
                                if (!_submitting) _submit();
                              },
                              decoration: InputDecoration(
                                labelText: (!_isAdmin && allowedEmailDomain.isNotEmpty)
                                    ? 'College Email ($allowedEmailDomain) *'
                                    : 'Email Address *',
                                hintText: (!_isAdmin && allowedEmailDomain.isNotEmpty)
                                    ? 'name$allowedEmailDomain'
                                    : 'admin@secureattend.com',
                                prefixIcon: const Icon(Icons.email_outlined, size: 19),
                              ),
                              validator: (v) {
                                final val = v?.trim().toLowerCase() ?? '';
                                if (val.isEmpty) return 'Email is required';
                                if (!val.contains('@')) return 'Enter a valid email';
                                if (!_isAdmin &&
                                    allowedEmailDomain.isNotEmpty &&
                                    !val.endsWith(allowedEmailDomain.toLowerCase())) {
                                  return 'Must end with $allowedEmailDomain';
                                }
                                return null;
                              },
                            ),
                            right: _isEditing
                                ? (!_isAdmin
                                    ? _buildBranchField()
                                    : const SizedBox.shrink())
                                : TextFormField(
                                    controller: _passwordController,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) {
                                      if (!_submitting) _submit();
                                    },
                                    decoration: InputDecoration(
                                      labelText: 'Initial Password *',
                                      hintText: 'Minimum 8 characters',
                                      prefixIcon: const Icon(Icons.lock_outline, size: 19),
                                      suffixIcon: IconButton(
                                        icon: Icon(
                                          _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                          size: 18,
                                        ),
                                        onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                      ),
                                    ),
                                    validator: (v) {
                                      if (v == null || v.trim().isEmpty) return 'Password is required';
                                      if (v.length < 8) return 'At least 8 characters';
                                      return null;
                                    },
                                  ),
                          ),

                          if (_isFaculty) ...[
                            const SizedBox(height: 20),
                            const _SectionHeading(label: 'EMPLOYMENT DETAILS'),
                            const SizedBox(height: 10),
                            if (!_isEditing)
                              _responsivePair(
                                twoCol: twoCol,
                                left: _buildEmployeeIdField(),
                                right: _buildBranchField(),
                              )
                            else
                              _buildEmployeeIdField(),
                          ],

                          if (_isStudent) ...[
                            const SizedBox(height: 20),
                            const _SectionHeading(label: 'ACADEMIC DETAILS'),
                            const SizedBox(height: 10),
                            _responsivePair(
                              twoCol: twoCol,
                              left: TextFormField(
                                key: const ValueKey('admin_user_roll_no'),
                                controller: _rollNoController,
                                keyboardType: TextInputType.number,
                                textInputAction: TextInputAction.next,
                                onFieldSubmitted: (_) {
                                  if (!_submitting) _submit();
                                },
                                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                decoration: const InputDecoration(
                                  labelText: 'University Roll No *',
                                  hintText: 'e.g. 2200290100001',
                                  prefixIcon: Icon(Icons.badge_outlined, size: 19),
                                ),
                                validator: (v) {
                                  final val = v?.trim() ?? '';
                                  if (val.isEmpty) return 'Roll number is required';
                                  if (!RegExp(r'^[0-9]+$').hasMatch(val)) return 'Digits only';
                                  return null;
                                },
                              ),
                              right: TextFormField(
                                key: const ValueKey('admin_user_father_name'),
                                controller: _fatherNameController,
                                textCapitalization: TextCapitalization.words,
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) {
                                  if (!_submitting) _submit();
                                },
                                decoration: const InputDecoration(
                                  labelText: "Father's Name *",
                                  hintText: "Enter father's full name",
                                  prefixIcon: Icon(Icons.family_restroom_outlined, size: 19),
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().isEmpty) ? "Father's name is required" : null,
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (!_isEditing) ...[
                              _responsivePair(
                                twoCol: twoCol,
                                left: _buildBranchField(),
                                right: _buildYearField(),
                              ),
                              const SizedBox(height: 14),
                              _responsivePair(
                                twoCol: twoCol,
                                left: _buildSemesterField(),
                                right: _buildSectionField(),
                              ),
                            ] else
                              twoCol
                                  ? Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(child: _buildYearField()),
                                        const SizedBox(width: 12),
                                        Expanded(child: _buildSemesterField()),
                                        const SizedBox(width: 12),
                                        Expanded(child: _buildSectionField()),
                                      ],
                                    )
                                  : Column(
                                      children: [
                                        _buildYearField(),
                                        const SizedBox(height: 14),
                                        _buildSemesterField(),
                                        const SizedBox(height: 14),
                                        _buildSectionField(),
                                      ],
                                    ),
                          ],
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),

            // Fixed Footer Action Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceFrosted,
                border: Border(top: BorderSide(color: AppTheme.borderSilver)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _submitting ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _submitting ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accent,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    icon: _submitting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Icon(_isEditing ? Icons.check_rounded : Icons.person_add_alt_1_rounded, size: 17),
                    label: Text(_submitting ? 'Saving...' : submitLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmployeeIdField() {
    return TextFormField(
      key: const ValueKey('admin_user_employee_id'),
      controller: _employeeIdController,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) {
        if (!_submitting) _submit();
      },
      decoration: const InputDecoration(
        labelText: 'Employee ID *',
        hintText: 'e.g. EMP-1042 (college-assigned)',
        prefixIcon: Icon(Icons.badge_outlined, size: 19),
      ),
      validator: (v) {
        final val = v?.trim() ?? '';
        if (val.isEmpty) return 'Employee ID is required';
        if (!RegExp(r'^[A-Za-z0-9][A-Za-z0-9._/-]{1,49}$').hasMatch(val)) {
          return '2-50 chars (letters, digits, -, _, ., /)';
        }
        return null;
      },
    );
  }

  Widget _buildYearField() {
    return DropdownButtonFormField<int>(
      key: ValueKey('admin_user_year_${_selectedYear ?? 'none'}'),
      initialValue: _selectedYear,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Year *',
        prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
      ),
      items: _years
          .map((y) => DropdownMenuItem(value: y, child: Text('Year $y', overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: (val) => setState(() => _selectedYear = val),
      validator: (v) => v == null ? 'Select year' : null,
    );
  }

  Widget _buildSemesterField() {
    return DropdownButtonFormField<int>(
      initialValue: _selectedSemester,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Semester *',
        prefixIcon: Icon(Icons.school_outlined, size: 19),
      ),
      items: [1, 2, 3, 4, 5, 6, 7, 8]
          .map((s) => DropdownMenuItem(value: s, child: Text('Sem $s', overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: (val) => setState(() {
        _selectedSemester = val;
        if (_selectedYear == null && val != null) {
          _selectedYear = ((val + 1) ~/ 2).clamp(1, 4);
        }
      }),
      validator: (v) => v == null ? 'Select semester' : null,
    );
  }

  Widget _buildSectionField() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedSection,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Section *',
        prefixIcon: Icon(Icons.group_outlined, size: 19),
      ),
      items: _sections
          .map((s) => DropdownMenuItem(value: s, child: Text('Sec $s', overflow: TextOverflow.ellipsis)))
          .toList(),
      onChanged: (val) => setState(() => _selectedSection = val),
      validator: (v) => v == null ? 'Select section' : null,
    );
  }

  Widget _buildBranchField() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedBranch,
      decoration: InputDecoration(
        labelText: _isStudent ? 'Branch *' : 'Department / Branch *',
        prefixIcon: const Icon(Icons.account_tree_outlined, size: 19),
      ),
      items: widget.branches.map((b) => DropdownMenuItem(value: b, child: Text(b))).toList(),
      onChanged: (val) => setState(() => _selectedBranch = val),
      validator: (v) => v == null ? 'Select a branch' : null,
    );
  }

  Widget _responsivePair({
    required bool twoCol,
    required Widget left,
    required Widget right,
  }) {
    if (!twoCol) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [left, const SizedBox(height: 14), right],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: 14),
        Expanded(child: right),
      ],
    );
  }
}

/// Modern SaaS/ERP modal dialog for creating or editing an institutional course.
class AdminCourseFormDialog extends ConsumerStatefulWidget {
  final Map<String, dynamic>? existingCourse;
  final List<Map<String, dynamic>> facultyUsers;
  final List<String> branches;
  final VoidCallback onSaved;

  const AdminCourseFormDialog({
    super.key,
    this.existingCourse,
    required this.facultyUsers,
    required this.branches,
    required this.onSaved,
  });

  @override
  ConsumerState<AdminCourseFormDialog> createState() => _AdminCourseFormDialogState();
}

class _AdminCourseFormDialogState extends ConsumerState<AdminCourseFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _codeController;
  late final TextEditingController _nameController;
  late final TextEditingController _sessionController;
  late final TextEditingController _creditsController;

  String? _selectedBranch;
  late int _selectedYear;
  late int _selectedSemester;
  String? _selectedSection;
  String? _selectedFacultyId;
  late String _selectedCourseType;
  late bool _isActive;
  bool _submitting = false;
  String? _errorMessage;

  static const _courseTypes = ['CORE', 'ELECTIVE', 'LAB', 'PROJECT', 'SEMINAR'];
  static const _sections = ['A', 'B', 'C', 'D'];

  bool get _isEditing => widget.existingCourse != null;

  @override
  void initState() {
    super.initState();
    final c = widget.existingCourse;
    _codeController = TextEditingController(text: c?['code'] as String? ?? '');
    _nameController = TextEditingController(text: c?['name'] as String? ?? '');
    _sessionController = TextEditingController(text: c?['academicSession'] as String? ?? '2024-2025');
    _creditsController = TextEditingController(text: (c?['credits'] ?? 4).toString());

    final rawBranch = c?['branch'] as String? ?? 'CSE';
    _selectedBranch = widget.branches.contains(rawBranch) ? rawBranch : null;
    _selectedYear = (c?['year'] as num?)?.toInt() ?? 3;
    _selectedSemester = (c?['semester'] as num?)?.toInt() ?? 6;
    final rawSection = (c?['section'] as String?)?.trim().toUpperCase();
    _selectedSection = (rawSection != null && rawSection.isNotEmpty) ? rawSection : null;

    final rawFacultyId = c?['facultyId'] as String?;
    final hasFaculty = rawFacultyId != null && widget.facultyUsers.any((f) => f['id'] == rawFacultyId);
    _selectedFacultyId = hasFaculty ? rawFacultyId : null;

    final rawType = (c?['courseType'] as String? ?? 'CORE').toUpperCase();
    _selectedCourseType = _courseTypes.contains(rawType) ? rawType : 'CORE';
    _isActive = c?['isActive'] as bool? ?? true;
  }

  @override
  void dispose() {
    _codeController.dispose();
    _nameController.dispose();
    _sessionController.dispose();
    _creditsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final api = ref.read(apiClientProvider);
      if (_isEditing) {
        await api.updateCourse(
          widget.existingCourse!['id'] as String,
          code: _codeController.text.trim().toUpperCase(),
          name: _nameController.text.trim(),
          branch: _selectedBranch,
          year: _selectedYear,
          semester: _selectedSemester,
          section: _selectedSection,
          facultyId: _selectedFacultyId,
          clearFaculty: _selectedFacultyId == null,
          academicSession: _sessionController.text.trim(),
          courseType: _selectedCourseType,
          credits: int.tryParse(_creditsController.text.trim()),
          isActive: _isActive,
        );
      } else {
        await api.createCourse(
          code: _codeController.text.trim().toUpperCase(),
          name: _nameController.text.trim(),
          branch: _selectedBranch,
          year: _selectedYear,
          semester: _selectedSemester,
          section: _selectedSection,
          facultyId: _selectedFacultyId,
          academicSession: _sessionController.text.trim(),
          courseType: _selectedCourseType,
          credits: int.tryParse(_creditsController.text.trim()),
          isActive: _isActive,
        );
      }

      if (!mounted) return;
      widget.onSaved();
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isEditing ? 'Course updated successfully!' : 'Course created successfully!'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = friendlyAdminErrorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxH = MediaQuery.sizeOf(context).height * 0.88;
    return Dialog(
      backgroundColor: AppTheme.cardLight,
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(
        horizontal: MediaQuery.sizeOf(context).width < 600 ? 10 : 20,
        vertical: MediaQuery.sizeOf(context).width < 600 ? 14 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 620, maxHeight: maxH),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                      color: AppTheme.kietNavy.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _isEditing ? Icons.edit_outlined : Icons.menu_book_rounded,
                      color: AppTheme.kietNavy,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEditing ? 'Edit Course Details' : 'Create New Course',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textObsidian,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Configure course metadata and assigned instructor',
                          style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: _submitting ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
                  ),
                ],
              ),
            ),

            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_errorMessage != null) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.errorColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.errorColor.withValues(alpha: 0.3)),
                          ),
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(color: AppTheme.errorColor, fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _codeController,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) {
                                if (!_submitting) _submit();
                              },
                              decoration: const InputDecoration(
                                labelText: 'Course Code *',
                                hintText: 'e.g. KCS-602',
                                prefixIcon: Icon(Icons.tag, size: 19),
                              ),
                              textCapitalization: TextCapitalization.characters,
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 3,
                            child: TextFormField(
                              controller: _nameController,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) {
                                if (!_submitting) _submit();
                              },
                              decoration: const InputDecoration(
                                labelText: 'Course Name *',
                                hintText: 'e.g. Web Development',
                                prefixIcon: Icon(Icons.book_outlined, size: 19),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              initialValue: _selectedBranch,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Branch / Department',
                                prefixIcon: Icon(Icons.account_tree_outlined, size: 19),
                              ),
                              items: widget.branches.map((b) => DropdownMenuItem(value: b, child: Text(b, overflow: TextOverflow.ellipsis))).toList(),
                              onChanged: (val) => setState(() => _selectedBranch = val),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('course_section_${_selectedSection ?? 'none'}'),
                              initialValue: _selectedSection,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Section *',
                                prefixIcon: Icon(Icons.group_outlined, size: 18),
                              ),
                              items: {
                                ..._sections,
                                if (_selectedSection != null && _selectedSection!.isNotEmpty) _selectedSection!,
                              }
                                  .map((sec) => DropdownMenuItem(value: sec, child: Text('Sec $sec', overflow: TextOverflow.ellipsis)))
                                  .toList(),
                              onChanged: (val) => setState(() => _selectedSection = val),
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: _selectedYear,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Year',
                                prefixIcon: Icon(Icons.calendar_today_outlined, size: 18),
                              ),
                              items: [1, 2, 3, 4].map((y) => DropdownMenuItem(value: y, child: Text('Yr $y', overflow: TextOverflow.ellipsis))).toList(),
                              onChanged: (val) => setState(() => _selectedYear = val ?? 3),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: _selectedSemester,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Sem',
                                prefixIcon: Icon(Icons.school_outlined, size: 18),
                              ),
                              items: [1, 2, 3, 4, 5, 6, 7, 8]
                                  .map((s) => DropdownMenuItem(value: s, child: Text('Sem $s', overflow: TextOverflow.ellipsis)))
                                  .toList(),
                              onChanged: (val) => setState(() => _selectedSemester = val ?? 6),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String?>(
                        initialValue: _selectedFacultyId,
                        decoration: const InputDecoration(
                          labelText: 'Assigned Faculty',
                          prefixIcon: Icon(Icons.person_pin_outlined, size: 19),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(value: null, child: Text('Unassigned / None')),
                          ...widget.facultyUsers.map((f) => DropdownMenuItem<String?>(
                                value: f['id'] as String,
                                child: Text('${f['fullName']} (${f['email']})', overflow: TextOverflow.ellipsis),
                              )),
                        ],
                        onChanged: (val) => setState(() => _selectedFacultyId = val),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _sessionController,
                              textInputAction: TextInputAction.next,
                              onFieldSubmitted: (_) {
                                if (!_submitting) _submit();
                              },
                              decoration: const InputDecoration(
                                labelText: 'Academic Session',
                                hintText: '2024-2025',
                                prefixIcon: Icon(Icons.access_time_outlined, size: 19),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _selectedCourseType,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Course Type',
                                prefixIcon: Icon(Icons.category_outlined, size: 19),
                              ),
                              items: _courseTypes.map((t) => DropdownMenuItem(value: t, child: Text(t, overflow: TextOverflow.ellipsis))).toList(),
                              onChanged: (val) => setState(() => _selectedCourseType = val ?? 'CORE'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _creditsController,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              onFieldSubmitted: (_) {
                                if (!_submitting) _submit();
                              },
                              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                              decoration: const InputDecoration(
                                labelText: 'Credits',
                                prefixIcon: Icon(Icons.stars_outlined, size: 19),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Active Course', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          _isActive ? 'Faculty can conduct live attendance sessions' : 'Sessions disabled',
                          style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                        ),
                        value: _isActive,
                        activeThumbColor: AppTheme.successColor,
                        onChanged: (val) => setState(() => _isActive = val),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceFrosted,
                border: Border(top: BorderSide(color: AppTheme.borderSilver)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _submitting ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: _submitting ? null : _submit,
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.kietOrange),
                    icon: _submitting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check_rounded, size: 17),
                    label: Text(_submitting ? 'Saving...' : (_isEditing ? 'Save Changes' : 'Create Course')),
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

class _SectionHeading extends StatelessWidget {
  final String label;

  const _SectionHeading({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: AppTheme.kietNavy,
        letterSpacing: 0.9,
      ),
    );
  }
}
