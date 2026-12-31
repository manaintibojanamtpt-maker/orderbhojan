import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/widgets/veg_badge.dart';
import '../../domain/entities/customer_order.dart';
import '../../domain/repositories/orders_repository.dart';

/// Non-blocking prompt card shown on OrderTrackingScreen after delivery.
class PostDeliveryFeedbackCard extends StatelessWidget {
  final CustomerOrder order;
  final VoidCallback onRateNow;
  final VoidCallback onDismiss;

  const PostDeliveryFeedbackCard({
    super.key,
    required this.order,
    required this.onRateNow,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('post_delivery_feedback_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BhojanDimens.roundedCard,
        border: Border.all(
          color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
        ),
        boxShadow: BhojanDimens.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.restaurant_rounded,
                  size: 20,
                  color: Color(0xFFD97706),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'How was your food?',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: BhojanColors.onSurface,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Tap to rate the dishes from your order',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: BhojanColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('dismiss_feedback_prompt_btn'),
                tooltip: 'Dismiss',
                onPressed: onDismiss,
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  key: const Key('open_dish_feedback_btn'),
                  onPressed: onRateNow,
                  icon: const Icon(Icons.star_rounded, size: 18),
                  label: const Text('Rate Dishes'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: BhojanColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Modal bottom sheet for overall order rating and dish-by-dish ratings.
Future<bool?> showPostDeliveryFeedbackSheet({
  required BuildContext context,
  required CustomerOrder order,
  required OrdersRepository repository,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: BhojanColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _PostDeliveryFeedbackSheetBody(
      order: order,
      repository: repository,
    ),
  );
}

class _PostDeliveryFeedbackSheetBody extends StatefulWidget {
  final CustomerOrder order;
  final OrdersRepository repository;

  const _PostDeliveryFeedbackSheetBody({
    required this.order,
    required this.repository,
  });

  @override
  State<_PostDeliveryFeedbackSheetBody> createState() =>
      _PostDeliveryFeedbackSheetBodyState();
}

class _PostDeliveryFeedbackSheetBodyState
    extends State<_PostDeliveryFeedbackSheetBody> {
  late int _overallRating;
  final Map<String, int> _dishRatings = {};
  final TextEditingController _noteController = TextEditingController();
  bool _submitting = false;
  String? _error;

  bool get _isAlreadySubmitted =>
      widget.order.feedbackSubmitted || widget.order.rating != null;

  @override
  void initState() {
    super.initState();
    _overallRating = widget.order.rating ?? 0;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      !_isAlreadySubmitted &&
      !_submitting &&
      (_overallRating > 0 || _dishRatings.isNotEmpty);

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final dishSubmissions = _dishRatings.entries
          .where((e) => e.value >= 1 && e.value <= 5)
          .map((e) => DishFeedbackSubmission(dishId: e.key, rating: e.value))
          .toList();

      await widget.repository.submitDishFeedback(
        widget.order.id,
        overallRating: _overallRating > 0 ? _overallRating : null,
        feedback: _noteController.text,
        dishRatings: dishSubmissions,
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = 'Could not submit feedback right now. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Deduplicate dishes by id so multi-quantity items are rated once.
    final uniqueDishes = <String, CustomerOrderItem>{};
    for (final item in widget.order.items) {
      if (item.id.trim().isNotEmpty) {
        uniqueDishes.putIfAbsent(item.id, () => item);
      }
    }

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Rate your meal from ${widget.order.kitchenName}',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: BhojanColors.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Overall Experience',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: BhojanColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            _StarRow(
              keyPrefix: 'overall_star',
              selected: _overallRating,
              onSelect: (v) => setState(() => _overallRating = v),
            ),
            if (uniqueDishes.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Text(
                'Rate Individual Dishes',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: BhojanColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              ...uniqueDishes.values.map((dish) {
                final selected = _dishRatings[dish.id] ?? 0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            BhojanVegBadge(isVeg: dish.isVeg, size: 13),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                dish.name,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: BhojanColors.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        _StarRow(
                          keyPrefix: 'dish_star_${dish.id}',
                          selected: selected,
                          onSelect: (v) =>
                              setState(() => _dishRatings[dish.id] = v),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'Share a quick note about taste or packaging (optional)',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: Colors.red),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                key: const Key('submit_dish_feedback_btn'),
                onPressed: _canSubmit ? _submit : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: BhojanColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(_isAlreadySubmitted
                        ? 'Feedback Already Submitted'
                        : 'Submit Feedback'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarRow extends StatelessWidget {
  final String keyPrefix;
  final int selected;
  final ValueChanged<int> onSelect;

  const _StarRow({
    required this.keyPrefix,
    required this.selected,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final star = index + 1;
        final isSelected = star <= selected;
        return IconButton(
          key: Key('${keyPrefix}_$star'),
          onPressed: () => onSelect(star),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          icon: Icon(
            isSelected ? Icons.star_rounded : Icons.star_border_rounded,
            size: 28,
            color: isSelected ? const Color(0xFFF59E0B) : Colors.grey.shade400,
          ),
        );
      }),
    );
  }
}
