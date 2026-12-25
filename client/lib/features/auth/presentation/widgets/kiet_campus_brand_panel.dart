import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/secureattend_logo.dart';

/// Shared KIET campus photography hero sidebar used across ERP authentication screens.
class KietCampusBrandPanel extends StatelessWidget {
  final String badgeText;
  final String headline;
  final String description;
  final Widget? extraContent;
  final Widget? footer;
  final EdgeInsetsGeometry padding;

  const KietCampusBrandPanel({
    super.key,
    required this.badgeText,
    required this.headline,
    required this.description,
    this.extraContent,
    this.footer,
    this.padding = const EdgeInsets.all(44),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.kietNavyDeep,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/kiet_campus.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                stops: const [0.0, 0.5, 1.0],
                colors: [
                  AppTheme.kietNavyDeep.withValues(alpha: 0.86),
                  AppTheme.kietNavy.withValues(alpha: 0.68),
                  AppTheme.kietNavyDeep.withValues(alpha: 0.90),
                ],
              ),
            ),
          ),
          Padding(
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Row(
                  children: [
                    SecureAttendLogo(
                      size: 48,
                      badgeBackgroundColor: Colors.white,
                      padding: 2,
                      borderRadius: 12,
                    ),
                    SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'KIET UNIVERSITY',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                              letterSpacing: 0.5,
                            ),
                          ),
                          Text(
                            'Academic Attendance Portal',
                            overflow: TextOverflow.ellipsis,
                            style:
                                TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.kietOrange,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      headline,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.w800,
                        height: 1.15,
                        letterSpacing: -0.5,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.35),
                            blurRadius: 12,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      description,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 14,
                        height: 1.5,
                        shadows: [
                          Shadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                    if (extraContent != null) ...[
                      const SizedBox(height: 26),
                      extraContent!,
                    ],
                  ],
                ),
                footer ?? const SizedBox.shrink(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Subtle seamless academic doodle pattern layered behind the auth form modal.
class KietDoodleBackground extends StatelessWidget {
  final Widget child;
  final double opacity;

  const KietDoodleBackground({
    super.key,
    required this.child,
    this.opacity = 0.14,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.canvasWhite,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: opacity,
                child: Image.asset(
                  'assets/images/edu_doodle.jpg',
                  repeat: ImageRepeat.repeat,
                  scale: 1.7,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
