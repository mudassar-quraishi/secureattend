import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../api/api_client.dart';
import '../theme/app_theme.dart';
import 'profile_edit_dialog.dart';
import 'secureattend_logo.dart';
import '../../features/auth/providers/auth_provider.dart';

int? parsePhotoVersion(dynamic raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw.toString());
}

/// Shared mobile breakpoint helpers (desktop layout remains unchanged at >= 600px / >= 960px).
bool isMobileViewport(BuildContext context) => MediaQuery.sizeOf(context).width < 600;
EdgeInsets erpContentPadding(BuildContext context) =>
    isMobileViewport(context) ? const EdgeInsets.all(12) : const EdgeInsets.all(24);

/// Reusable circular avatar that fetches JWT-protected profile photos via [ApiClient]
/// when present and falls back cleanly to user initials.
class ErpUserAvatar extends StatefulWidget {
  final String? userId;
  final String fullName;
  final int? photoVersion;
  final String? pendingRequestId;
  final Uint8List? overrideBytes;
  final bool cleared;
  final double radius;
  final Color backgroundColor;
  final Color foregroundColor;
  final double? fontSize;

  const ErpUserAvatar({
    super.key,
    this.userId,
    required this.fullName,
    this.photoVersion,
    this.pendingRequestId,
    this.overrideBytes,
    this.cleared = false,
    this.radius = 18,
    this.backgroundColor = AppTheme.kietOrange,
    this.foregroundColor = Colors.white,
    this.fontSize,
  });

  @override
  State<ErpUserAvatar> createState() => _ErpUserAvatarState();
}

class _ErpUserAvatarState extends State<ErpUserAvatar> {
  Uint8List? _fetchedBytes;

  @override
  void initState() {
    super.initState();
    _maybeLoadPhoto();
  }

  @override
  void didUpdateWidget(covariant ErpUserAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userId != widget.userId ||
        oldWidget.photoVersion != widget.photoVersion ||
        oldWidget.pendingRequestId != widget.pendingRequestId ||
        oldWidget.cleared != widget.cleared) {
      _fetchedBytes = null;
      _maybeLoadPhoto();
    }
  }

  Future<void> _maybeLoadPhoto() async {
    if (widget.cleared || widget.overrideBytes != null) return;
    final hasPending = widget.pendingRequestId != null && widget.pendingRequestId!.isNotEmpty;
    final hasProfile = widget.userId != null && widget.userId!.isNotEmpty && widget.photoVersion != null;
    if (!hasPending && !hasProfile) return;

    ApiClient? api;
    try {
      api = ProviderScope.containerOf(context, listen: false).read(apiClientProvider);
    } catch (_) {
      return;
    }
    if (api == null) return;

    final bytes = hasPending
        ? await api.getPendingProfilePhotoBytes(widget.pendingRequestId!)
        : await api.getProfilePhotoBytes(widget.userId!, version: widget.photoVersion);
    if (mounted && bytes != null) {
      setState(() => _fetchedBytes = bytes);
    }
  }

  String _initials() {
    final trimmed = widget.fullName.trim();
    if (trimmed.isEmpty) return 'U';
    return trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) => w[0]).take(2).join().toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = widget.cleared ? null : (widget.overrideBytes ?? _fetchedBytes);
    final size = widget.radius * 2;
    if (bytes != null && bytes.isNotEmpty) {
      return SizedBox(
        width: size,
        height: size,
        child: ClipOval(
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => _fallbackCircle(),
          ),
        ),
      );
    }
    return _fallbackCircle();
  }

  Widget _fallbackCircle() {
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: widget.backgroundColor,
      child: Text(
        _initials(),
        style: TextStyle(
          color: widget.foregroundColor,
          fontSize: widget.fontSize ?? (widget.radius * 0.68).clamp(11.0, 22.0),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class ErpNavItem {
  final String id;
  final String label;
  final String? shortLabel;
  final IconData icon;
  final String? badge;
  final Color? badgeColor;

  const ErpNavItem({
    required this.id,
    required this.label,
    this.shortLabel,
    required this.icon,
    this.badge,
    this.badgeColor,
  });
}

/// Shared KIET-styled modern institutional ERP shell with gradient navy sidebar on desktop
/// and collapsible drawer (+ compact bottom bar for <= 3 items) navigation on mobile viewports.
class ErpShell extends ConsumerWidget {
  final String portalTitle;
  final String pageTitle;
  final String breadcrumb;
  final List<ErpNavItem> navItems;
  final String selectedNavId;
  final ValueChanged<String> onNavSelected;
  final List<Widget> headerActions;
  final List<Widget>? mobileHeaderActions;
  final Widget child;
  final Widget? floatingActionButton;

  const ErpShell({
    super.key,
    required this.portalTitle,
    required this.pageTitle,
    this.breadcrumb = '',
    required this.navItems,
    required this.selectedNavId,
    required this.onNavSelected,
    this.headerActions = const [],
    this.mobileHeaderActions,
    required this.child,
    this.floatingActionButton,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 960;
    final isMobile = screenWidth < 600;
    final showMobileBottomNav = isMobile && navItems.length <= 3 && navItems.length >= 2;
    final currentNavIndex = navItems.indexWhere((n) => n.id == selectedNavId).clamp(0, navItems.length - 1);

    final sidebar = _ErpSidebar(
      portalTitle: portalTitle,
      navItems: navItems,
      selectedNavId: selectedNavId,
      userId: authState.userId,
      fullName: authState.fullName ?? 'User',
      email: authState.email ?? '',
      role: authState.role ?? '',
      photoVersion: authState.profilePhotoVersion,
      onSelect: (id) {
        if (!isWide) Navigator.of(context).maybePop();
        onNavSelected(id);
      },
      onChangePassword: () => _showChangePasswordDialog(context, ref),
      onEditProfile: () => ProfileEditDialog.show(context),
      onLogout: () {
        ref.read(authStateProvider.notifier).logout();
        context.go('/login');
      },
    );

    return Scaffold(
      backgroundColor: AppTheme.canvasWhite,
      drawer: isWide
          ? null
          : Drawer(
              width: (screenWidth * 0.84).clamp(240.0, 290.0),
              child: sidebar,
            ),
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: showMobileBottomNav
          ? Container(
              decoration: const BoxDecoration(
                color: AppTheme.cardLight,
                border: Border(top: BorderSide(color: AppTheme.borderSilver)),
              ),
              child: SafeArea(
                top: false,
                child: NavigationBar(
                  height: 62,
                  backgroundColor: AppTheme.cardLight,
                  elevation: 0,
                  indicatorColor: AppTheme.kietNavySoft,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
                  selectedIndex: currentNavIndex,
                  onDestinationSelected: (idx) => onNavSelected(navItems[idx].id),
                  destinations: navItems
                      .map(
                        (item) => NavigationDestination(
                          icon: Icon(item.icon, size: 22, color: AppTheme.textMuted),
                          selectedIcon: Icon(item.icon, size: 22, color: AppTheme.kietNavy),
                          label: item.shortLabel ?? item.label.split(' ').first,
                        ),
                      )
                      .toList(),
                ),
              ),
            )
          : null,
      body: Row(
        children: [
          if (isWide) SizedBox(width: 260, child: sidebar),
          Expanded(
            child: Column(
              children: [
                _ErpHeaderBar(
                  showMenuButton: !isWide,
                  isMobile: isMobile,
                  pageTitle: pageTitle,
                  actions: (isMobile && mobileHeaderActions != null) ? mobileHeaderActions! : headerActions,
                ),
                Expanded(child: child),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> _showChangePasswordDialog(BuildContext context, WidgetRef ref) async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> submitPassword() async {
            if (saving || !formKey.currentState!.validate()) return;
            setDialogState(() => saving = true);
            try {
              await ref.read(apiClientProvider).changePassword(
                    currentPassword: currentCtrl.text,
                    newPassword: newCtrl.text,
                  );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Password changed successfully.'),
                    backgroundColor: AppTheme.successColor,
                  ),
                );
              }
            } catch (e) {
              setDialogState(() => saving = false);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Failed: $e'), backgroundColor: AppTheme.errorColor),
                );
              }
            }
          }

          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            title: const Text('Change Account Password'),
            content: Form(
              key: formKey,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextFormField(
                      controller: currentCtrl,
                      obscureText: true,
                      textInputAction: TextInputAction.next,
                      onFieldSubmitted: (_) => submitPassword(),
                      decoration: const InputDecoration(labelText: 'Current Password'),
                      validator: (v) => (v == null || v.isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: newCtrl,
                      obscureText: true,
                      textInputAction: TextInputAction.next,
                      onFieldSubmitted: (_) => submitPassword(),
                      decoration: const InputDecoration(labelText: 'New Password (min 8 chars)'),
                      validator: (v) => (v == null || v.length < 8) ? 'At least 8 characters' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: confirmCtrl,
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => submitPassword(),
                      decoration: const InputDecoration(labelText: 'Confirm New Password'),
                      validator: (v) => v != newCtrl.text ? 'Passwords do not match' : null,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: saving ? null : submitPassword,
                child: Text(saving ? 'Updating...' : 'Update Password'),
              ),
            ],
          );
        },
      ),
    );
    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }
}

class _ErpSidebar extends StatelessWidget {
  final String portalTitle;
  final List<ErpNavItem> navItems;
  final String selectedNavId;
  final String? userId;
  final String fullName;
  final String email;
  final String role;
  final int? photoVersion;
  final ValueChanged<String> onSelect;
  final VoidCallback onEditProfile;
  final VoidCallback onChangePassword;
  final VoidCallback onLogout;

  const _ErpSidebar({
    required this.portalTitle,
    required this.navItems,
    required this.selectedNavId,
    this.userId,
    required this.fullName,
    required this.email,
    required this.role,
    this.photoVersion,
    required this.onSelect,
    required this.onEditProfile,
    required this.onChangePassword,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.kietNavy, AppTheme.kietNavyDeep],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            // Sleek Brand Header
            Container(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
              ),
              child: Row(
                children: [
                  const SecureAttendLogo(
                    size: 42,
                    badgeBackgroundColor: Colors.white,
                    padding: 2,
                    borderRadius: 11,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'KIET SecureAttend',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          portalTitle,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Workspace Navigation
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'WORKSPACE',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                itemCount: navItems.length,
                separatorBuilder: (_, __) => const SizedBox(height: 4),
                itemBuilder: (context, idx) {
                  final item = navItems[idx];
                  final isSelected = item.id == selectedNavId;
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () => onSelect(item.id),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10.5),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Colors.white.withValues(alpha: 0.13)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          border: isSelected
                              ? Border.all(color: Colors.white.withValues(alpha: 0.14))
                              : null,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 3,
                              height: 18,
                              decoration: BoxDecoration(
                                color: isSelected ? AppTheme.kietOrange : Colors.transparent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Icon(
                              item.icon,
                              size: 18,
                              color: isSelected
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.7),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                item.label,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white.withValues(alpha: 0.8),
                                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                  fontSize: 13,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ),
                            if (item.badge != null && item.badge!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppTheme.kietOrange
                                      : (item.badgeColor ?? Colors.white.withValues(alpha: 0.14)),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  item.badge!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // Sleek Operator Profile Card
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Column(
                children: [
                  Tooltip(
                    message: 'Edit Profile',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: onEditProfile,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                        child: Row(
                          children: [
                            ErpUserAvatar(
                              userId: userId,
                              fullName: fullName,
                              photoVersion: photoVersion,
                              radius: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fullName,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                  Text(
                                    email.isNotEmpty ? email : role,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.65),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.all(5),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: const Icon(
                                Icons.edit_outlined,
                                size: 13.5,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: onChangePassword,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.key_outlined, size: 13.5, color: Colors.white70),
                                SizedBox(width: 5),
                                Text('Password', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: onLogout,
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.logout_rounded, size: 13.5, color: Colors.white70),
                                SizedBox(width: 5),
                                Text('Sign Out', style: TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w500)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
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

class _ErpHeaderBar extends StatelessWidget {
  final bool showMenuButton;
  final bool isMobile;
  final String pageTitle;
  final List<Widget> actions;

  const _ErpHeaderBar({
    required this.showMenuButton,
    required this.isMobile,
    required this.pageTitle,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: isMobile ? 54 : 64),
      padding: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 24,
        vertical: isMobile ? 8 : 14,
      ),
      decoration: const BoxDecoration(
        color: AppTheme.cardLight,
        border: Border(bottom: BorderSide(color: AppTheme.borderSilver)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            if (showMenuButton) ...[
              Builder(
                builder: (ctx) => IconButton(
                  icon: Icon(Icons.menu_rounded, size: isMobile ? 22 : 24),
                  constraints: isMobile ? const BoxConstraints.tightFor(width: 40, height: 40) : null,
                  padding: isMobile ? EdgeInsets.zero : null,
                  tooltip: 'Open Menu',
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                ),
              ),
              SizedBox(width: isMobile ? 6 : 8),
            ],
            Expanded(
              child: Text(
                pageTitle,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: TextStyle(
                  color: AppTheme.textObsidian,
                  fontSize: isMobile ? 16 : 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: isMobile ? -0.3 : -0.5,
                ),
              ),
            ),
            if (actions.isNotEmpty) SizedBox(width: isMobile ? 4 : 8),
            ...actions,
          ],
        ),
      ),
    );
  }
}

/// Modern SaaS/ERP KPI stat card with tabular metrics, top semantic tag, and soft accent depth.
class ErpKpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String? helper;
  final String? tag;
  final IconData icon;
  final Color accentColor;
  final VoidCallback? onTap;

  const ErpKpiCard({
    super.key,
    required this.label,
    required this.value,
    this.helper,
    this.tag,
    required this.icon,
    this.accentColor = AppTheme.kietNavy,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final compact = isMobileViewport(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(compact ? 13 : 16),
      child: Container(
        padding: EdgeInsets.all(compact ? 13 : 18),
        decoration: AppTheme.glassDecoration(radius: compact ? 13 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: compact ? 34 : 42,
                  height: compact ? 34 : 42,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        accentColor.withValues(alpha: 0.14),
                        accentColor.withValues(alpha: 0.05),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(compact ? 9 : 12),
                  ),
                  child: Icon(icon, color: accentColor, size: compact ? 18 : 21),
                ),
                const Spacer(),
                if (tag != null && tag!.isNotEmpty)
                  Flexible(
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: compact ? 6.5 : 8, vertical: compact ? 2.5 : 3.5),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tag!,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 9.5 : 10.5,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(height: compact ? 10 : 16),
            Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 11.5 : 12.5,
                color: AppTheme.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              style: TextStyle(
                fontSize: compact ? 21 : 28,
                fontWeight: FontWeight.w800,
                color: AppTheme.textObsidian,
                letterSpacing: compact ? -0.5 : -0.8,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (helper != null) ...[
              SizedBox(height: compact ? 6 : 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      helper!,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 11 : 12,
                        color: onTap != null ? accentColor : AppTheme.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onTap != null)
                    Icon(Icons.arrow_forward_rounded, size: compact ? 13 : 14, color: accentColor),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Reusable semantic ERP status badge pill.
class ErpStatusPill extends StatelessWidget {
  final String text;
  final Color color;

  const ErpStatusPill({
    super.key,
    required this.text,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final compact = isMobileViewport(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 3 : 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 5 : 6,
            height: compact ? 5 : 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          SizedBox(width: compact ? 4.5 : 6),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: compact ? 10 : 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Option item used by [ErpToolbarSelect].
class ErpToolbarOption<T> {
  final T value;
  final String label;

  const ErpToolbarOption({required this.value, required this.label});
}

/// Modern unified single-row ERP filter & action bar (stacks cleanly on narrow screens).
class ErpFilterToolbar extends StatelessWidget {
  final Widget? searchField;
  final List<Widget> filters;
  final List<Widget> actions;
  final String? resultCountLabel;
  final VoidCallback? onClearFilters;

  const ErpFilterToolbar({
    super.key,
    this.searchField,
    this.filters = const [],
    this.actions = const [],
    this.resultCountLabel,
    this.onClearFilters,
  });

  @override
  Widget build(BuildContext context) {
    final compact = isMobileViewport(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: compact ? 10 : 12),
      decoration: AppTheme.glassDecoration(radius: compact ? 12 : 14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final singleRow = constraints.maxWidth >= 980;
          final showCount = resultCountLabel != null && (!singleRow || constraints.maxWidth >= 1120);
          final metaPill = (showCount || onClearFilters != null)
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showCount)
                      Container(
                        height: 28,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppTheme.surfacePlatinum,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          resultCountLabel!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ),
                    if (onClearFilters != null) ...[
                      if (showCount) const SizedBox(width: 4),
                      TextButton(
                        onPressed: onClearFilters,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          foregroundColor: AppTheme.kietOrange,
                        ),
                        child: const Text(
                          'Reset',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ],
                )
              : null;

          if (singleRow) {
            final searchWidth = (constraints.maxWidth * 0.22).clamp(175.0, 270.0);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (searchField != null)
                        SizedBox(
                          width: searchWidth,
                          child: searchField!,
                        ),
                      ...filters,
                      if (metaPill != null) metaPill,
                    ],
                  ),
                ),
                if (actions.isNotEmpty) const SizedBox(width: 12),
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  actions[i],
                ],
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (searchField != null)
                    SizedBox(
                      width: constraints.maxWidth >= 560 ? 280 : constraints.maxWidth,
                      child: searchField!,
                    ),
                  ...filters,
                  if (metaPill != null) metaPill,
                ],
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Divider(height: 1, color: AppTheme.borderSilver),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: constraints.maxWidth < 460 ? WrapAlignment.start : WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Crisp 40px height toolbar search box aligned flush with filters and action pills.
class ErpToolbarSearch extends StatelessWidget {
  final TextEditingController? controller;
  final String value;
  final String hintText;
  final ValueChanged<String> onChanged;
  final VoidCallback? onClear;

  const ErpToolbarSearch({
    super.key,
    this.controller,
    required this.value,
    required this.hintText,
    required this.onChanged,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      padding: const EdgeInsets.only(left: 11, right: 6),
      decoration: BoxDecoration(
        color: AppTheme.surfaceFrosted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderSilver),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(Icons.search_rounded, size: 17, color: AppTheme.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              textAlignVertical: TextAlignVertical.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: AppTheme.textObsidian,
              ),
              decoration: InputDecoration(
                hintText: hintText,
                hintStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textMuted,
                ),
                isCollapsed: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.only(right: 6),
              ),
              onChanged: (v) => onChanged(v.trim()),
            ),
          ),
          if ((controller != null || onClear != null) && value.isNotEmpty)
            IconButton(
              onPressed: () {
                controller?.clear();
                onChanged('');
                onClear?.call();
              },
              icon: const Icon(Icons.close_rounded, size: 15, color: AppTheme.textMuted),
              tooltip: 'Clear search',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
        ],
      ),
    );
  }
}

/// Crisp 40px height inline-labeled dropdown selector without floating outline label jitter.
class ErpToolbarSelect<T> extends StatelessWidget {
  final String prefix;
  final T value;
  final List<ErpToolbarOption<T>> options;
  final ValueChanged<T?> onChanged;
  final double? maxWidth;

  const ErpToolbarSelect({
    super.key,
    required this.prefix,
    required this.value,
    required this.options,
    required this.onChanged,
    this.maxWidth,
  });

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isMobile = screenWidth < 600;
    final safeMaxWidth = maxWidth != null && isMobile
        ? maxWidth!.clamp(120.0, (screenWidth - 48).clamp(140.0, 600.0))
        : maxWidth;
    final expanded = safeMaxWidth != null || isMobile;
    return Container(
      height: 40,
      width: safeMaxWidth,
      constraints: isMobile ? BoxConstraints(maxWidth: (screenWidth - 48).clamp(140.0, 600.0)) : null,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceFrosted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderSilver),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          isExpanded: expanded,
          borderRadius: BorderRadius.circular(10),
          dropdownColor: Colors.white,
          icon: const Padding(
            padding: EdgeInsets.only(left: 4),
            child: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppTheme.textMuted),
          ),
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.textObsidian,
          ),
          selectedItemBuilder: (context) => options
              .map(
                (o) => Align(
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
                    children: [
                      Text(
                        '$prefix: ',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textMuted,
                        ),
                      ),
                      if (expanded)
                        Expanded(
                          child: Text(
                            o.label,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textObsidian,
                            ),
                          ),
                        )
                      else
                        Text(
                          o.label,
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textObsidian,
                          ),
                        ),
                    ],
                  ),
                ),
              )
              .toList(),
          items: options
              .map(
                (o) => DropdownMenuItem<T>(
                  value: o.value,
                  child: Text(
                    o.label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: AppTheme.textObsidian),
                  ),
                ),
              )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}

/// Unified 40px height Excel split control (Upload .xlsx | Download Sample .xlsx).
class ErpExcelSplitAction extends StatelessWidget {
  final VoidCallback onImport;
  final VoidCallback onDownloadSample;
  final String sampleTooltip;

  const ErpExcelSplitAction({
    super.key,
    required this.onImport,
    required this.onDownloadSample,
    required this.sampleTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final compact = isMobileViewport(context);
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderSilver),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onImport,
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 11),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.upload_file_rounded, size: 15, color: AppTheme.kietOrange),
                    SizedBox(width: compact ? 4 : 6),
                    Text(
                      compact ? 'Import' : 'Import .xlsx',
                      style: TextStyle(
                        fontSize: compact ? 12 : 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textObsidian,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 1, height: 22, color: AppTheme.borderSilver),
          Tooltip(
            message: sampleTooltip,
            child: InkWell(
              onTap: onDownloadSample,
              child: SizedBox(
                height: 40,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.download_rounded, size: 15, color: AppTheme.textMuted),
                      const SizedBox(width: 4),
                      Text(
                        'Sample',
                        style: TextStyle(
                          fontSize: compact ? 11.5 : 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Crisp 40x40 bordered icon button aligned flush with toolbar pills.
class ErpSquareIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const ErpSquareIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: SizedBox(
        width: 40,
        height: 40,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(40, 40),
            side: const BorderSide(color: AppTheme.borderSilver),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            backgroundColor: Colors.white,
          ),
          child: Icon(icon, size: 18, color: AppTheme.kietNavy),
        ),
      ),
    );
  }
}

/// Full-width responsive [DataTable] wrapper that distributes column widths cleanly
/// across the card/modal width without inflating narrow columns or causing horizontal
/// scrolling on desktop viewports, while still scrolling gracefully on narrow mobile screens.
class ErpResponsiveDataTable extends StatelessWidget {
  final double minWidth;
  final List<DataColumn> columns;
  final List<DataRow> rows;
  final bool showCheckboxColumn;
  final WidgetStateProperty<Color?>? headingRowColor;
  final double? dataRowMinHeight;
  final double? dataRowMaxHeight;
  final double dividerThickness;
  final double columnSpacing;
  final double horizontalMargin;
  final bool compactLastColumn;

  const ErpResponsiveDataTable({
    super.key,
    required this.minWidth,
    required this.columns,
    required this.rows,
    this.showCheckboxColumn = false,
    this.headingRowColor,
    this.dataRowMinHeight = 58,
    this.dataRowMaxHeight = 68,
    this.dividerThickness = 0.6,
    this.columnSpacing = 28,
    this.horizontalMargin = 24,
    this.compactLastColumn = true,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.hasBoundedWidth ? constraints.maxWidth : minWidth;
        final targetWidth = available > minWidth ? available : minWidth;
        final effectiveColumnSpacing = available < 1080
            ? (columns.length >= 6
                ? (columnSpacing < 14 ? columnSpacing : 14.0)
                : (columnSpacing < 20 ? columnSpacing : 20.0))
            : columnSpacing;
        final effectiveHorizontalMargin = available < 1080
            ? (horizontalMargin < 16 ? horizontalMargin : 16.0)
            : horizontalMargin;
        final lastIndex = columns.length - 1;
        final alignTrailingEnd = compactLastColumn && columns.length > 1;

        final sizedColumns = List<DataColumn>.generate(columns.length, (index) {
          final col = columns[index];
          final isTrailing = alignTrailingEnd && index == lastIndex;
          return DataColumn(
            label: col.label,
            tooltip: col.tooltip,
            numeric: col.numeric,
            onSort: col.onSort,
            mouseCursor: col.mouseCursor,
            headingRowAlignment:
                col.headingRowAlignment ?? (isTrailing ? MainAxisAlignment.end : null),
            columnWidth: col.columnWidth ?? const IntrinsicColumnWidth(),
          );
        });

        final alignedRows = alignTrailingEnd
            ? rows.map((row) {
                if (row.cells.isEmpty) return row;
                final updatedCells = List<DataCell>.generate(row.cells.length, (index) {
                  final cell = row.cells[index];
                  if (index != lastIndex || columns[index].numeric) return cell;
                  return DataCell(
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: cell.child,
                    ),
                    placeholder: cell.placeholder,
                    showEditIcon: cell.showEditIcon,
                    onTap: cell.onTap,
                    onLongPress: cell.onLongPress,
                    onTapDown: cell.onTapDown,
                    onDoubleTap: cell.onDoubleTap,
                    onTapCancel: cell.onTapCancel,
                  );
                });
                return DataRow(
                  key: row.key,
                  selected: row.selected,
                  onSelectChanged: row.onSelectChanged,
                  onLongPress: row.onLongPress,
                  color: row.color,
                  mouseCursor: row.mouseCursor,
                  cells: updatedCells,
                );
              }).toList()
            : rows;

        return ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: targetWidth),
              child: DataTable(
                showCheckboxColumn: showCheckboxColumn,
                headingRowColor:
                    headingRowColor ?? WidgetStateProperty.all(AppTheme.surfaceFrosted),
                dataRowMinHeight: dataRowMinHeight,
                dataRowMaxHeight: dataRowMaxHeight,
                dividerThickness: dividerThickness,
                columnSpacing: effectiveColumnSpacing,
                horizontalMargin: effectiveHorizontalMargin,
                columns: sizedColumns,
                rows: alignedRows,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Clean horizontal segmented filter pills matching the KIET ERP button system (no Material checkmarks).
class ErpSegmentedFilter<T> extends StatelessWidget {
  final T value;
  final List<ErpToolbarOption<T>> options;
  final ValueChanged<T> onChanged;

  const ErpSegmentedFilter({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: options.map((opt) {
          final selected = opt.value == value;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () => onChanged(opt.value),
              borderRadius: BorderRadius.circular(9),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 13),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: selected ? AppTheme.kietNavy : Colors.white,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: selected ? AppTheme.kietNavy : AppTheme.borderSilver,
                  ),
                ),
                child: Text(
                  opt.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : AppTheme.textObsidian,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
