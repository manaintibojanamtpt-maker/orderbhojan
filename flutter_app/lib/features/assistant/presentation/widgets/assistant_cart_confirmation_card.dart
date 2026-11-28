import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/models/assistant_intent.dart';

class AssistantCartConfirmationCard extends StatelessWidget {
  final AssistantCartProposal proposal;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  const AssistantCartConfirmationCard({
    super.key,
    required this.proposal,
    required this.onConfirm,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final isPending = proposal.status == CartProposalStatus.pending;
    final isConfirmed = proposal.status == CartProposalStatus.confirmed;
    final isCancelled = proposal.status == CartProposalStatus.cancelled;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF261938),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isPending
              ? BhojanColors.goldAccent.withValues(alpha: 0.6)
              : (isConfirmed
                  ? BhojanColors.vegGreen.withValues(alpha: 0.6)
                  : BhojanColors.outlineVariant.withValues(alpha: 0.4)),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Row: Provider Badge, Restaurant, Status
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: BhojanColors.primary.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: BhojanColors.goldAccent,
                    width: 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.kitchen,
                      size: 13,
                      color: BhojanColors.goldAccent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'BHOJANOS DIRECT',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: BhojanColors.goldAccent,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
              if (proposal.isSimulated) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amber, width: 0.6),
                  ),
                  child: const Text(
                    '[SIMULATED]',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.amber,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              if (isConfirmed)
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle, size: 16, color: BhojanColors.vegGreen),
                    SizedBox(width: 4),
                    Text(
                      'Added',
                      style: TextStyle(
                        color: BhojanColors.vegGreen,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                )
              else if (isCancelled)
                const Text(
                  'Cancelled',
                  style: TextStyle(
                    color: Colors.grey,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),

          const SizedBox(height: 8),

          // Restaurant Name
          Text(
            proposal.restaurantName,
            style: const TextStyle(
              color: Color(0xFFC7BED2),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (proposal.isSimulated) ...[
            const SizedBox(height: 2),
            const Text(
              'Simulated External Cart — Isolated from Direct Kitchens',
              style: TextStyle(
                color: Color(0xFFE5A93C),
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],

          const SizedBox(height: 4),

          // Dish Name & Pricing Row
          Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: proposal.isVeg
                        ? BhojanColors.vegGreen
                        : BhojanColors.nonVegRed,
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(3),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: proposal.isVeg
                        ? BhojanColors.vegGreen
                        : BhojanColors.nonVegRed,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${proposal.quantity}x ${proposal.dishName}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '₹${proposal.totalPrice}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (proposal.quantity > 1)
                    Text(
                      '₹${proposal.unitPrice} each',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ],
          ),

          if (isPending) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onCancel,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFFF8B8B),
                      side: const BorderSide(
                        color: Color(0x66FF6B6B),
                        width: 1,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: onConfirm,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: BhojanColors.vegGreen,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      elevation: 0,
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.shopping_cart_checkout, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Confirm & Add',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
