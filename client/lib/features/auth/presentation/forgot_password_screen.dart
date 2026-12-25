import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/secureattend_logo.dart';
import 'widgets/kiet_campus_brand_panel.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _submitting = false;
  bool _sent = false;
  String? _error;
  String? _successMessage;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_submitting || !_formKey.currentState!.validate()) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final res = await ref
          .read(apiClientProvider)
          .forgotPassword(_emailController.text.trim().toLowerCase());
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _sent = true;
        _successMessage = res['message']?.toString() ??
            'If an active account exists for that email address, a password reset link has been sent.';
      });
    } catch (e) {
      if (!mounted) return;
      String message = 'Could not send reset email. Please try again.';
      if (e is DioException) {
        final data = e.response?.data;
        if (data is Map &&
            data['message'] != null &&
            data['message'].toString().trim().isNotEmpty) {
          message = data['message'].toString();
        }
      }
      setState(() {
        _submitting = false;
        _error = message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 900;
    final isMobile = screenWidth < 600;

    return Scaffold(
      backgroundColor: AppTheme.canvasWhite,
      body: Row(
        children: [
          if (isWide)
            const Expanded(
              flex: 5,
              child: KietCampusBrandPanel(
                padding: EdgeInsets.all(48),
                badgeText: 'ACCOUNT RECOVERY • SECURE ACCESS',
                headline: 'Reset Your Portal\nPassword Securely',
                description:
                    'Enter your registered institutional email to receive a single-use, time-limited password reset link.',
              ),
            ),
          Expanded(
            flex: 6,
            child: KietDoodleBackground(
              child: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 14 : 24,
                      vertical: isMobile ? 16 : 32,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: Container(
                        padding: EdgeInsets.all(isMobile ? 20 : 32),
                        decoration: AppTheme.glassDecoration(
                          radius: isMobile ? 16 : 18,
                          glow: true,
                        ),
                        child: _sent
                            ? _buildConfirmation(isMobile)
                            : _buildForm(isMobile),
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

  Widget _buildHeader(bool isMobile) {
    return Row(
      children: [
        SecureAttendLogo(size: isMobile ? 42 : 48),
        SizedBox(width: isMobile ? 10 : 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Forgot Password',
                style: TextStyle(
                  fontSize: isMobile ? 18 : 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textObsidian,
                ),
              ),
              Text(
                'Recover access to your SecureAttend account',
                style: TextStyle(
                  fontSize: isMobile ? 11.5 : 12.5,
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildForm(bool isMobile) {
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(isMobile),
          SizedBox(height: isMobile ? 18 : 22),
          const Text(
            'Enter your registered email address and we will email you a link to set a new password.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: AppTheme.textMuted,
            ),
          ),
          const SizedBox(height: 18),
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppTheme.errorColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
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
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _error!,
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
          ],
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleSubmit(),
            style: const TextStyle(
              color: AppTheme.textObsidian,
              fontSize: 14,
            ),
            decoration: const InputDecoration(
              labelText: 'Registered Email Address',
              hintText: 'name@kiet.edu',
              prefixIcon: Icon(
                Icons.email_outlined,
                color: AppTheme.textMuted,
                size: 20,
              ),
            ),
            validator: (value) {
              final v = value?.trim() ?? '';
              if (v.isEmpty) return 'Email address is required';
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 46,
            child: ElevatedButton.icon(
              onPressed: _submitting ? null : _handleSubmit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.kietNavy,
                foregroundColor: Colors.white,
              ),
              icon: _submitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.mark_email_read_outlined, size: 18),
              label: Text(
                _submitting ? 'Sending Link...' : 'Send Reset Link',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextButton.icon(
            onPressed: () => context.go('/login'),
            icon: const Icon(
              Icons.arrow_back_rounded,
              size: 16,
              color: AppTheme.kietNavy,
            ),
            label: const Text(
              'Back to Sign In',
              style: TextStyle(
                color: AppTheme.kietNavy,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmation(bool isMobile) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(isMobile),
        const SizedBox(height: 22),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.successColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppTheme.successColor.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.mark_email_read_rounded,
                size: 40,
                color: AppTheme.successColor,
              ),
              const SizedBox(height: 10),
              const Text(
                'Check Your Inbox',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.textObsidian,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _successMessage ??
                    'If an active account exists for that email address, a password reset link has been sent.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 46,
          child: ElevatedButton(
            onPressed: () => context.go('/login'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.kietNavy,
              foregroundColor: Colors.white,
            ),
            child: const Text(
              'Back to Sign In',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
