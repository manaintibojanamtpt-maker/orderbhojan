import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/models/dish_item.dart';

/// Compact verified dish rating & Highly Reordered badge.
/// Fails closed: renders nothing if verifiedRatingCount < 5.
class DishRatingBadge extends StatelessWidget {
  final DishItem dish;

  const DishRatingBadge({super.key, required this.dish});

  @override
  Widget build(BuildContext context) {
    final showRating = dish.hasPublicRating;
    final showReordered = dish.showHighlyReorderedBadge;

    if (!showRating && !showReordered) {
      return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showRating)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF3E7),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: const Color(0xFFE6A23C).withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.star_rounded,
                  size: 13,
                  color: Color(0xFFD97706),
                ),
                const SizedBox(width: 2),
                Text(
                  dish.averageRating!.toStringAsFixed(1),
                  style: GoogleFonts.inter(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF92400E),
                  ),
                ),
                const SizedBox(width: 3),
                Text(
                  '(${dish.verifiedRatingCount})',
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF92400E).withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        if (showReordered)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: const Color(0xFF10B981).withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.repeat_rounded,
                  size: 12,
                  color: Color(0xFF047857),
                ),
                const SizedBox(width: 3),
                Text(
                  'Highly Reordered',
                  style: GoogleFonts.inter(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF065F46),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
