import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/bhojan_button.dart';
import '../../domain/delivery_schedule_helper.dart';

class DeliverySlotPickerSheet extends StatefulWidget {
  final List<String> availableSlots;
  final String currentSlot;
  final bool isStoreOpen;
  final String? storeClosedMessage;
  final ValueChanged<String> onSlotSelected;

  const DeliverySlotPickerSheet({
    super.key,
    required this.availableSlots,
    required this.currentSlot,
    required this.isStoreOpen,
    this.storeClosedMessage,
    required this.onSlotSelected,
  });

  static Future<String?> show(
    BuildContext context, {
    required List<String> availableSlots,
    required String currentSlot,
    required bool isStoreOpen,
    String? storeClosedMessage,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DeliverySlotPickerSheet(
        availableSlots: availableSlots,
        currentSlot: currentSlot,
        isStoreOpen: isStoreOpen,
        storeClosedMessage: storeClosedMessage,
        onSlotSelected: (slot) => Navigator.of(ctx).pop(slot),
      ),
    );
  }

  @override
  State<DeliverySlotPickerSheet> createState() => _DeliverySlotPickerSheetState();
}

class _DeliverySlotPickerSheetState extends State<DeliverySlotPickerSheet> {
  late String _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.currentSlot;
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final bool hasAsapSlot = widget.availableSlots.any(DeliveryScheduleHelper.isAsapSlot);
    final bool canDeliverAsap = widget.isStoreOpen && hasAsapSlot;

    final todaySlots = widget.availableSlots
        .where((s) => !DeliveryScheduleHelper.isAsapSlot(s) && s.startsWith('Today'))
        .toList();
    final tomorrowSlots = widget.availableSlots
        .where((s) => !DeliveryScheduleHelper.isAsapSlot(s) && s.startsWith('Tomorrow'))
        .toList();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      decoration: const BoxDecoration(
        color: BhojanColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: BhojanColors.outline.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: BhojanColors.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.schedule_rounded,
                    size: 20,
                    color: BhojanColors.primary,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Select Delivery Timing',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: BhojanColors.onSurface,
                        ),
                      ),
                      Text(
                        'Choose standard delivery or a scheduled time slot',
                        style: TextStyle(
                          fontSize: 12,
                          color: BhojanColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: BhojanColors.outline),

          // Scrollable slot list
          Flexible(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              children: [
                // ASAP Delivery Section
                const Text(
                  'INSTANT DELIVERY',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: BhojanColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                _buildSlotCard(
                  slotKey: DeliveryScheduleHelper.asapSlotDefault,
                  title: 'Standard Delivery (ASAP)',
                  subtitle: canDeliverAsap
                      ? 'Delivered fresh in 25–35 minutes'
                      : (widget.storeClosedMessage ?? 'Kitchen is closed for instant delivery'),
                  icon: Icons.bolt_rounded,
                  isEnabled: canDeliverAsap,
                  isSelected: DeliveryScheduleHelper.isAsapSlot(_selected),
                  onTap: () => setState(() => _selected = DeliveryScheduleHelper.asapSlotDefault),
                ),
                const SizedBox(height: 16),

                // Today Scheduled Slots
                if (todaySlots.isNotEmpty) ...[
                  const Text(
                    'TODAY\'S SCHEDULED SLOTS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: BhojanColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...todaySlots.map((slot) {
                    final isExpired = DeliveryScheduleHelper.isSlotExpired(slot, referenceTime: now);
                    final timePart = slot.contains(', ') ? slot.split(', ')[1] : slot;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildSlotCard(
                        slotKey: slot,
                        title: timePart,
                        subtitle: isExpired ? 'Slot booking closed' : 'Today • Small-batch fresh preparation',
                        icon: Icons.calendar_today_rounded,
                        isEnabled: !isExpired,
                        isSelected: _selected == slot,
                        onTap: () => setState(() => _selected = slot),
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                ],

                // Tomorrow Scheduled Slots
                if (tomorrowSlots.isNotEmpty) ...[
                  const Text(
                    'TOMORROW\'S SCHEDULED SLOTS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: BhojanColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...tomorrowSlots.map((slot) {
                    final timePart = slot.contains(', ') ? slot.split(', ')[1] : slot;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _buildSlotCard(
                        slotKey: slot,
                        title: timePart,
                        subtitle: 'Tomorrow • Prepared fresh for your meal',
                        icon: Icons.event_available_rounded,
                        isEnabled: true,
                        isSelected: _selected == slot,
                        onTap: () => setState(() => _selected = slot),
                      ),
                    );
                  }),
                ],

                if (!canDeliverAsap && todaySlots.isEmpty && tomorrowSlots.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        widget.storeClosedMessage ?? 'No delivery slots available at this time.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: BhojanColors.terracotta,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Bottom Action Confirm Button
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: BhojanColors.surface,
              border: Border(top: BorderSide(color: BhojanColors.outline, width: 0.8)),
            ),
            child: SafeArea(
              top: false,
              child: BhojanButton(
                label: 'Confirm Timing: ${DeliveryScheduleHelper.formatSlotDisplay(_selected)}',
                onPressed: () => widget.onSlotSelected(_selected),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSlotCard({
    required String slotKey,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isEnabled,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Opacity(
      opacity: isEnabled ? 1.0 : 0.45,
      child: InkWell(
        onTap: isEnabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isSelected ? BhojanColors.surfaceContainerLow : BhojanColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isSelected ? BhojanColors.primary : BhojanColors.outline,
              width: isSelected ? 1.8 : 0.8,
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: isSelected ? BhojanColors.primary : BhojanColors.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? BhojanColors.primaryDark : BhojanColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 11,
                        color: BhojanColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: BhojanColors.primary,
                )
              else if (!isEnabled)
                const Icon(
                  Icons.block_rounded,
                  size: 16,
                  color: BhojanColors.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
