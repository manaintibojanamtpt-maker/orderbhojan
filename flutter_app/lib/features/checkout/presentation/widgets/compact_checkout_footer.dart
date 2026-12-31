import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

/// Compact, premium sticky footer for Cart and Checkout screens.
/// Features a low-profile single-row layout that respects Android navigation
/// insets and keyboard boundaries without obscuring payment controls or scrollable items.
class CompactOrderFooter extends StatelessWidget {
  final int totalAmount;
  final String? subtitle;
  final Widget? subtitleWidget;
  final String ctaLabel;
  final IconData? ctaIcon;
  final bool isLoading;
  final bool isEnabled;
  final bool isPricingPending;
  final VoidCallback? onPressed;
  final Color? ctaColor;

  const CompactOrderFooter({
    super.key,
    required this.totalAmount,
    this.subtitle,
    this.subtitleWidget,
    required this.ctaLabel,
    this.ctaIcon,
    this.isLoading = false,
    this.isEnabled = true,
    this.isPricingPending = false,
    this.onPressed,
    this.ctaColor,
  });

  @override
  Widget build(BuildContext context) {
    // If the soft keyboard is visible, don't crowd the viewport
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 50;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: BhojanColors.surface.withValues(alpha: 0.98),
        border: const Border(
          top: BorderSide(
            color: BhojanColors.outline,
            width: 0.8,
          ),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, -3),
          ),
        ],
      ),
      child: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: SafeArea(
            top: false,
            bottom: true,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: isKeyboardOpen ? 6 : 10,
              ),
              child: Row(
                children: [
                  // Total price & payment/bill indicator
                  Expanded(
                    flex: 4,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isPricingPending)
                          const Text(
                            'Calculating...',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: BhojanColors.onSurfaceVariant,
                            ),
                          )
                        else
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              const Text(
                                '₹',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: BhojanColors.primaryDark,
                                ),
                              ),
                              Text(
                                '$totalAmount',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: BhojanColors.onSurface,
                                  letterSpacing: -0.5,
                                ),
                              ),
                            ],
                          ),
                        if (subtitleWidget != null)
                          subtitleWidget!
                        else if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: BhojanColors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 12),

                  // Compact Action CTA Button
                  Expanded(
                    flex: 6,
                    child: SizedBox(
                      height: 46,
                      child: ElevatedButton(
                        onPressed: (!isEnabled || isLoading) ? null : onPressed,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: ctaColor ?? BhojanColors.primary,
                          foregroundColor: BhojanColors.surface,
                          disabledBackgroundColor: BhojanColors.outline.withValues(alpha: 0.5),
                          disabledForegroundColor: BhojanColors.onSurfaceVariant.withValues(alpha: 0.6),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      ctaLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.2,
                                      ),
                                    ),
                                  ),
                                  if (ctaIcon != null) ...[
                                    const SizedBox(width: 6),
                                    Icon(ctaIcon, size: 16),
                                  ],
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
