/// Helper to parse and format authoritative delivery time slots from BhojanOS.
/// Aligned strictly with `backend-lib/marketplace/deliveryTimeSlots.ts`.
class DeliveryScheduleHelper {
  static const String asapSlotDefault = 'Standard Delivery (ASAP)';
  static const String asapShort = 'ASAP';

  /// Check if a slot string represents immediate ASAP delivery.
  static bool isAsapSlot(String? slot) {
    if (slot == null || slot.trim().isEmpty) return true;
    final trimmed = slot.trim();
    return trimmed == asapSlotDefault ||
        trimmed == asapShort ||
        trimmed.toUpperCase() == 'ASAP' ||
        trimmed.toLowerCase().contains('standard delivery');
  }

  /// Format a slot for user-friendly UI display.
  static String formatSlotDisplay(String slot) {
    if (isAsapSlot(slot)) {
      return 'Standard Delivery (ASAP)';
    }
    return slot;
  }

  /// Parse a slot string (e.g. "Today, 02:00 PM - 02:30 PM" or "Tomorrow, 09:30 AM - 10:00 AM")
  /// into an authoritative ISO 8601 UTC timestamp corresponding to the slot's start time in IST (+05:30).
  ///
  /// Matches backend function `getScheduledForTimestamp` in `deliveryTimeSlots.ts`.
  static String? parseSlotToUtcIso(String slot, {DateTime? referenceTime}) {
    if (isAsapSlot(slot)) return null;

    final parts = slot.split(', ');
    if (parts.length != 2) return null;

    final dayStr = parts[0].trim();
    final timeRange = parts[1].trim();
    final startTimeStr = timeRange.split(' - ')[0].trim();

    final nowUtc = referenceTime?.toUtc() ?? DateTime.now().toUtc();
    final nowIst = nowUtc.add(const Duration(hours: 5, minutes: 30));

    final isTomorrow = dayStr.toLowerCase() == 'tomorrow';
    final targetDateIst = isTomorrow
        ? DateTime.utc(nowIst.year, nowIst.month, nowIst.day + 1)
        : DateTime.utc(nowIst.year, nowIst.month, nowIst.day);

    final match = RegExp(r'^(\d+):(\d+)\s*(AM|PM)$', caseSensitive: false)
        .firstMatch(startTimeStr);
    if (match == null) return null;

    int hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    final ampm = match.group(3)!.toUpperCase();

    if (ampm == 'PM' && hour < 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;

    // Convert calendar date & time in IST to absolute UTC
    final slotStartUtc = DateTime.utc(
      targetDateIst.year,
      targetDateIst.month,
      targetDateIst.day,
      hour,
      minute,
    ).subtract(const Duration(hours: 5, minutes: 30));

    return slotStartUtc.toIso8601String();
  }

  /// Check whether a slot has already expired relative to current IST time.
  static bool isSlotExpired(String slot, {DateTime? referenceTime}) {
    if (isAsapSlot(slot)) return false;

    final parts = slot.split(', ');
    if (parts.length != 2) return true;

    final dayStr = parts[0].trim();
    final timeRange = parts[1].trim();
    final rangeParts = timeRange.split(' - ');
    if (rangeParts.length != 2) return true;

    final endTimeStr = rangeParts[1].trim();
    final nowUtc = referenceTime?.toUtc() ?? DateTime.now().toUtc();
    final nowIst = nowUtc.add(const Duration(hours: 5, minutes: 30));

    final isTomorrow = dayStr.toLowerCase() == 'tomorrow';
    if (isTomorrow) return false; // Tomorrow's slots are not expired today

    final match = RegExp(r'^(\d+):(\d+)\s*(AM|PM)$', caseSensitive: false)
        .firstMatch(endTimeStr);
    if (match == null) return true;

    int hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    final ampm = match.group(3)!.toUpperCase();

    if (ampm == 'PM' && hour < 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;

    final slotEndUtc = DateTime.utc(
      nowIst.year,
      nowIst.month,
      nowIst.day,
      hour,
      minute,
    ).subtract(const Duration(hours: 5, minutes: 30));

    return nowUtc.isAfter(slotEndUtc);
  }
}
