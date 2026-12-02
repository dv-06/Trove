import 'package:flutter/material.dart';

import '../core/theme.dart';

/// The TROVE header: brand mark, wordmark and an on-device badge.
///
/// Mirrors the reference project's header so the two apps share one visual
/// language, with the privacy indicator reduced to the one fact TROVE always
/// holds: everything on screen is stored on this device.
class TroveAppHeader extends StatelessWidget implements PreferredSizeWidget {
  const TroveAppHeader({
    super.key,
    this.showBrand = true,
    this.subtitle,
    this.actions,
    this.onBack,
  });

  final bool showBrand;
  final String? subtitle;
  final List<Widget>? actions;
  final VoidCallback? onBack;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      automaticallyImplyLeading: false,
      backgroundColor: TroveColors.surface.withValues(alpha: 0.85),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: onBack == null
          ? null
          : IconButton(
              onPressed: onBack,
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back, size: 20),
            ),
      titleSpacing: onBack == null ? TroveSpacing.marginMobile : 0,
      title: showBrand
          ? Row(
              children: [
                Image.asset(
                  'assets/branding/trove_mark.png',
                  width: 26,
                  height: 26,
                  filterQuality: FilterQuality.medium,
                  semanticLabel: 'TROVE',
                ),
                const SizedBox(width: TroveSpacing.sm),
                Text(
                  'TROVE',
                  style: TroveTypography.headlineSm.copyWith(
                    color: TroveColors.onSurface,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2.4,
                  ),
                ),
                const SizedBox(width: TroveSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: TroveColors.privacyGreen.withValues(alpha: 0.1),
                    borderRadius: TroveRadius.borderSm,
                    border: Border.all(
                      color: TroveColors.privacyGreen.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 13,
                        color: TroveColors.privacyGreen,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        'Offline',
                        style: TroveTypography.labelSm.copyWith(
                          color: TroveColors.privacyGreen,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            )
          : Text(
              subtitle ?? '',
              style: TroveTypography.headlineSm.copyWith(
                color: TroveColors.onSurface,
                fontWeight: FontWeight.w600,
              ),
            ),
      actions: actions,
    );
  }
}
