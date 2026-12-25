import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/auth_provider.dart';
import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import 'widgets/kiet_campus_brand_panel.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _fatherNameController = TextEditingController();
  final _rollNoController = TextEditingController();
  final _employeeIdController = TextEditingController();
  final _passwordController = TextEditingController();

  String _selectedRole = 'STUDENT';
  String? _selectedBranch;
  String? _selectedSection;
  int? _selectedYear;
  int? _selectedSemester;
  bool _obscurePassword = true;

  static const List<String> _branches = [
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

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    final isStudent = _selectedRole == 'STUDENT';

    final success = await ref.read(authStateProvider.notifier).register(
      email: _emailController.text.trim().toLowerCase(),
      username: _usernameController.text.trim().toLowerCase(),
      password: _passwordController.text,
      fullName: _nameController.text.trim(),
      role: _selectedRole,
      branch: _selectedBranch,
      section: isStudent ? _selectedSection : null,
      rollNo: isStudent ? _rollNoController.text.trim() : null,
      fatherName: isStudent ? _fatherNameController.text.trim() : null,
      employeeId: isStudent ? null : _employeeIdController.text.trim(),
      year: isStudent ? _selectedYear : null,
      semester: isStudent ? _selectedSemester : null,
    );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Registration submitted! Your account is awaiting admin approval.'),
          backgroundColor: AppTheme.successColor,
          duration: Duration(seconds: 5),
        ),
      );
      context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 960;
    final isMobile = screenWidth < 600;
    final compactTabs = screenWidth < 460;
    final isStudent = _selectedRole == 'STUDENT';

    return Scaffold(
      backgroundColor: AppTheme.canvasWhite,
      body: Row(
        children: [
          if (isWide)
            Expanded(
              flex: 4,
              child: KietCampusBrandPanel(
                badgeText: 'CAMPUS ONBOARDING • KIET PORTAL',
                headline: 'Institutional\nAccount Setup',
                description:
                    'Register with your official @kiet.edu credentials to join your department roster.',
                extraContent: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _OnboardingStepRow(
                      step: '01',
                      title: 'Submit Academic Profile',
                      subtitle: isStudent
                          ? 'Provide official KIET email & roll/academic details'
                          : 'Provide official KIET email, Employee ID & department',
                    ),
                    const SizedBox(height: 14),
                    const _OnboardingStepRow(
                      step: '02',
                      title: 'Admin Verification',
                      subtitle: 'Accounts enter the approval queue for activation',
                    ),
                    const SizedBox(height: 14),
                    const _OnboardingStepRow(
                      step: '03',
                      title: 'Biometric & Device Lock',
                      subtitle: 'Enroll 512-d face ID and bind your primary phone',
                    ),
                  ],
                ),
                footer: InkWell(
                  onTap: () => context.go('/login'),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.arrow_back_rounded, size: 16, color: Colors.white),
                        SizedBox(width: 8),
                        Text(
                          'Back to Sign In',
                          style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          Expanded(
            flex: 7,
            child: KietDoodleBackground(
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, viewport) => SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 12 : 24,
                      vertical: isMobile ? 14 : 24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (viewport.maxHeight - (isMobile ? 28 : 48)).clamp(0, double.infinity),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 660),
                          child: Container(
                            padding: EdgeInsets.all(isMobile ? 16 : 28),
                            decoration: AppTheme.glassDecoration(radius: isMobile ? 15 : 18, glow: true),
                          child: Form(
                            key: _formKey,
                            child: LayoutBuilder(
                              builder: (context, cardConstraints) {
                                final twoCol = cardConstraints.maxWidth >= 500;
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    // Card Header
                                    Row(
                                      children: [
                                        if (!isWide) ...[
                                          IconButton(
                                            onPressed: () => context.go('/login'),
                                            icon: Icon(Icons.arrow_back_rounded, color: AppTheme.kietNavy, size: isMobile ? 20 : 24),
                                            constraints: isMobile ? const BoxConstraints.tightFor(width: 36, height: 36) : null,
                                            padding: isMobile ? EdgeInsets.zero : null,
                                            tooltip: 'Back to Sign In',
                                          ),
                                          SizedBox(width: isMobile ? 4 : 4),
                                        ],
                                        Container(
                                          width: isMobile ? 36 : 42,
                                          height: isMobile ? 36 : 42,
                                          decoration: BoxDecoration(
                                            color: AppTheme.kietNavy.withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Icon(
                                            isStudent ? Icons.school_outlined : Icons.badge_outlined,
                                            color: AppTheme.kietNavy,
                                            size: isMobile ? 19 : 22,
                                          ),
                                        ),
                                        SizedBox(width: isMobile ? 10 : 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Institutional Onboarding',
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: isMobile ? 16.5 : 20,
                                                  fontWeight: FontWeight.w800,
                                                  color: AppTheme.textObsidian,
                                                  letterSpacing: -0.4,
                                                ),
                                              ),
                                              Text(
                                                isMobile
                                                    ? 'Requires admin approval'
                                                    : 'Create your KIET SecureAttend account (requires admin approval)',
                                                style: TextStyle(fontSize: isMobile ? 11.5 : 12.5, color: AppTheme.textMuted),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    SizedBox(height: isMobile ? 16 : 20),

                                    // Segmented Role Pill Selector
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: AppTheme.surfacePlatinum,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: AppTheme.borderSilver),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: _RolePillTab(
                                              label: compactTabs ? 'Student' : 'Student Registration',
                                              icon: Icons.school_outlined,
                                              selected: _selectedRole == 'STUDENT',
                                              onTap: () => setState(() => _selectedRole = 'STUDENT'),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Expanded(
                                            child: _RolePillTab(
                                              label: compactTabs ? 'Faculty' : 'Faculty Registration',
                                              icon: Icons.badge_outlined,
                                              selected: _selectedRole == 'FACULTY',
                                              onTap: () => setState(() => _selectedRole = 'FACULTY'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 20),

                                    if (authState.error != null) ...[
                                      Container(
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
                                                authState.error!,
                                                style: const TextStyle(
                                                  color: AppTheme.errorColor,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                    ],

                                    // Identity Row 1
                                    _pair(
                                      twoCol: twoCol,
                                      left: TextFormField(
                                        controller: _nameController,
                                        textCapitalization: TextCapitalization.words,
                                        textInputAction: TextInputAction.next,
                                        onFieldSubmitted: (_) {
                                          if (!authState.isLoading) _handleRegister();
                                        },
                                        decoration: const InputDecoration(
                                          labelText: 'Full Name *',
                                          hintText: 'e.g. Aarav Verma',
                                          prefixIcon: Icon(Icons.person_outline, size: 19),
                                        ),
                                        validator: (v) => v?.trim().isEmpty == true ? 'Full name is required' : null,
                                      ),
                                      right: TextFormField(
                                        controller: _usernameController,
                                        textInputAction: TextInputAction.next,
                                        onFieldSubmitted: (_) {
                                          if (!authState.isLoading) _handleRegister();
                                        },
                                        decoration: const InputDecoration(
                                          labelText: 'Username *',
                                          hintText: '3-30 chars (A-Z, 0-9, _)',
                                          prefixIcon: Icon(Icons.alternate_email, size: 19),
                                        ),
                                        validator: (v) {
                                          final val = v?.trim() ?? '';
                                          if (val.isEmpty) return 'Username is required';
                                          if (!RegExp(r'^[a-zA-Z0-9_]{3,30}$').hasMatch(val)) {
                                            return '3-30 chars (letters, numbers, _)';
                                          }
                                          return null;
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 14),

                                    // Identity Row 2
                                    _pair(
                                      twoCol: twoCol,
                                      left: TextFormField(
                                        controller: _emailController,
                                        keyboardType: TextInputType.emailAddress,
                                        textInputAction: TextInputAction.next,
                                        onFieldSubmitted: (_) {
                                          if (!authState.isLoading) _handleRegister();
                                        },
                                        decoration: InputDecoration(
                                          labelText: allowedEmailDomain.isNotEmpty
                                              ? (isStudent
                                                  ? 'Student Email ($allowedEmailDomain) *'
                                                  : 'Faculty Email ($allowedEmailDomain) *')
                                              : (isStudent ? 'Student Email *' : 'Faculty Email *'),
                                          hintText: allowedEmailDomain.isNotEmpty
                                              ? 'name$allowedEmailDomain'
                                              : 'name@institution.edu',
                                          prefixIcon: const Icon(Icons.email_outlined, size: 19),
                                        ),
                                        validator: (v) {
                                          final val = v?.trim().toLowerCase() ?? '';
                                          if (val.isEmpty) return 'Email is required';
                                          if (!val.contains('@') || val.indexOf('@') == 0) {
                                            return 'Enter a valid email address';
                                          }
                                          if (allowedEmailDomain.isNotEmpty &&
                                              !val.endsWith(allowedEmailDomain.toLowerCase())) {
                                            return 'Must end with $allowedEmailDomain';
                                          }
                                          return null;
                                        },
                                      ),
                                      right: TextFormField(
                                        controller: _passwordController,
                                        obscureText: _obscurePassword,
                                        textInputAction: TextInputAction.next,
                                        onFieldSubmitted: (_) {
                                          if (!authState.isLoading) _handleRegister();
                                        },
                                        decoration: InputDecoration(
                                          labelText: 'Password *',
                                          hintText: 'Minimum 8 characters',
                                          prefixIcon: const Icon(Icons.lock_outline, size: 19),
                                          suffixIcon: IconButton(
                                            icon: Icon(
                                              _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                              size: 19,
                                            ),
                                            onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                          ),
                                        ),
                                        validator: (v) {
                                          if (v == null || v.isEmpty) return 'Password is required';
                                          if (v.length < 8) return 'At least 8 characters';
                                          return null;
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 14),

                                    // Academic / Department Row 3
                                    _pair(
                                      twoCol: twoCol,
                                      left: isStudent
                                          ? TextFormField(
                                              key: const ValueKey('register_father_name'),
                                              controller: _fatherNameController,
                                              textCapitalization: TextCapitalization.words,
                                              textInputAction: TextInputAction.next,
                                              onFieldSubmitted: (_) {
                                                if (!authState.isLoading) _handleRegister();
                                              },
                                              decoration: const InputDecoration(
                                                labelText: "Father's Name *",
                                                hintText: "Enter father's name",
                                                prefixIcon: Icon(Icons.family_restroom_outlined, size: 19),
                                              ),
                                              validator: (v) =>
                                                  v?.trim().isEmpty == true ? "Father's name is required" : null,
                                            )
                                          : TextFormField(
                                              key: const ValueKey('register_employee_id'),
                                              controller: _employeeIdController,
                                              textCapitalization: TextCapitalization.characters,
                                              textInputAction: TextInputAction.done,
                                              onFieldSubmitted: (_) {
                                                if (!authState.isLoading) _handleRegister();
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
                                            ),
                                      right: DropdownButtonFormField<String>(
                                        initialValue: _selectedBranch,
                                        decoration: InputDecoration(
                                          labelText: isStudent ? 'Branch *' : 'Department / Branch *',
                                          prefixIcon: const Icon(Icons.account_tree_outlined, size: 19),
                                        ),
                                        items: _branches
                                            .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                                            .toList(),
                                        onChanged: (val) => setState(() => _selectedBranch = val),
                                        validator: (v) => v == null ? 'Please select your branch' : null,
                                      ),
                                    ),

                                    if (isStudent) ...[
                                      const SizedBox(height: 14),
                                      TextFormField(
                                        controller: _rollNoController,
                                        keyboardType: TextInputType.number,
                                        textInputAction: TextInputAction.done,
                                        onFieldSubmitted: (_) {
                                          if (!authState.isLoading) _handleRegister();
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
                                          if (!RegExp(r'^\d+$').hasMatch(val)) return 'Digits only';
                                          return null;
                                        },
                                      ),
                                      const SizedBox(height: 14),
                                      twoCol
                                          ? Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: DropdownButtonFormField<int>(
                                                    key: ValueKey('register_year_${_selectedYear ?? 'none'}'),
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
                                                    validator: (v) => v == null ? 'Select' : null,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: DropdownButtonFormField<int>(
                                                    initialValue: _selectedSemester,
                                                    isExpanded: true,
                                                    decoration: const InputDecoration(
                                                      labelText: 'Sem *',
                                                      prefixIcon: Icon(Icons.school_outlined, size: 18),
                                                    ),
                                                    items: _semesters
                                                        .map((s) => DropdownMenuItem(value: s, child: Text('Sem $s', overflow: TextOverflow.ellipsis)))
                                                        .toList(),
                                                    onChanged: (val) => setState(() {
                                                      _selectedSemester = val;
                                                      if (_selectedYear == null && val != null) {
                                                        _selectedYear = ((val + 1) ~/ 2).clamp(1, 4);
                                                      }
                                                    }),
                                                    validator: (v) => v == null ? 'Select' : null,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: DropdownButtonFormField<String>(
                                                    initialValue: _selectedSection,
                                                    isExpanded: true,
                                                    decoration: const InputDecoration(
                                                      labelText: 'Sec *',
                                                      prefixIcon: Icon(Icons.group_outlined, size: 18),
                                                    ),
                                                    items: _sections
                                                        .map((s) => DropdownMenuItem(value: s, child: Text('Sec $s', overflow: TextOverflow.ellipsis)))
                                                        .toList(),
                                                    onChanged: (val) => setState(() => _selectedSection = val),
                                                    validator: (v) => v == null ? 'Select' : null,
                                                  ),
                                                ),
                                              ],
                                            )
                                          : Column(
                                              children: [
                                                DropdownButtonFormField<int>(
                                                  key: ValueKey('register_year_narrow_${_selectedYear ?? 'none'}'),
                                                  initialValue: _selectedYear,
                                                  isExpanded: true,
                                                  decoration: const InputDecoration(labelText: 'Year *'),
                                                  items: _years
                                                      .map((y) => DropdownMenuItem(value: y, child: Text('Year $y')))
                                                      .toList(),
                                                  onChanged: (val) => setState(() => _selectedYear = val),
                                                  validator: (v) => v == null ? 'Select' : null,
                                                ),
                                                const SizedBox(height: 14),
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: DropdownButtonFormField<int>(
                                                        initialValue: _selectedSemester,
                                                        isExpanded: true,
                                                        decoration: const InputDecoration(labelText: 'Semester *'),
                                                        items: _semesters
                                                            .map((s) => DropdownMenuItem(value: s, child: Text('Sem $s')))
                                                            .toList(),
                                                        onChanged: (val) => setState(() {
                                                          _selectedSemester = val;
                                                          if (_selectedYear == null && val != null) {
                                                            _selectedYear = ((val + 1) ~/ 2).clamp(1, 4);
                                                          }
                                                        }),
                                                        validator: (v) => v == null ? 'Select' : null,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 12),
                                                    Expanded(
                                                      child: DropdownButtonFormField<String>(
                                                        initialValue: _selectedSection,
                                                        isExpanded: true,
                                                        decoration: const InputDecoration(labelText: 'Section *'),
                                                        items: _sections
                                                            .map((s) => DropdownMenuItem(value: s, child: Text('Sec $s')))
                                                            .toList(),
                                                        onChanged: (val) => setState(() => _selectedSection = val),
                                                        validator: (v) => v == null ? 'Select' : null,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                    ],

                                    const SizedBox(height: 22),

                                    // Submit CTA
                                    SizedBox(
                                      height: 46,
                                      child: ElevatedButton.icon(
                                        onPressed: authState.isLoading ? null : _handleRegister,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: isStudent ? AppTheme.kietOrange : AppTheme.kietNavy,
                                          foregroundColor: Colors.white,
                                        ),
                                        icon: authState.isLoading
                                            ? const SizedBox(
                                                height: 18,
                                                width: 18,
                                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                              )
                                            : const Icon(Icons.person_add_alt_1_rounded, size: 18),
                                        label: Text(
                                          authState.isLoading
                                              ? 'Submitting Registration...'
                                              : (isStudent ? 'Create Student Account' : 'Create Faculty Account'),
                                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),

                                    Center(
                                      child: TextButton(
                                        onPressed: () => context.go('/login'),
                                        child: RichText(
                                          textAlign: TextAlign.center,
                                          text: TextSpan(
                                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                                  fontSize: 13,
                                                  color: AppTheme.textMuted,
                                                ),
                                            children: const [
                                              TextSpan(text: 'Already have an institutional account? '),
                                              TextSpan(
                                                text: 'Sign In',
                                                style: TextStyle(
                                                  color: AppTheme.kietNavy,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pair({required bool twoCol, required Widget left, required Widget right}) {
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

class _RolePillTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _RolePillTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: const Color(0xFF0F172A).withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 17, color: selected ? AppTheme.kietNavy : AppTheme.textMuted),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: selected ? AppTheme.kietNavy : AppTheme.textMuted,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingStepRow extends StatelessWidget {
  final String step;
  final String title;
  final String subtitle;

  const _OnboardingStepRow({
    required this.step,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
          ),
          child: Text(
            step,
            style: const TextStyle(color: AppTheme.kietOrange, fontWeight: FontWeight.w800, fontSize: 11),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
              ),
              Text(
                subtitle,
                style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
