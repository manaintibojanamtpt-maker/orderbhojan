import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';

class AssistantLanguageSelector extends StatelessWidget {
  final String selectedLanguage; // 'unknown', 'te-IN', 'hi-IN', 'en-IN'
  final ValueChanged<String> onLanguageSelected;

  const AssistantLanguageSelector({
    super.key,
    required this.selectedLanguage,
    required this.onLanguageSelected,
  });

  @override
  Widget build(BuildContext context) {
    final options = [
      {'code': 'unknown', 'label': 'Auto'},
      {'code': 'te-IN', 'label': 'తెలుగు'},
      {'code': 'hi-IN', 'label': 'हिंदी'},
      {'code': 'en-IN', 'label': 'English'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.map((opt) {
          final isSelected = selectedLanguage == opt['code'];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              selected: isSelected,
              label: Text(
                opt['label']!,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                  color: isSelected ? Colors.white : const Color(0xFFC7BED2),
                ),
              ),
              selectedColor: BhojanColors.primary,
              backgroundColor: const Color(0xFF281C38),
              checkmarkColor: BhojanColors.goldAccent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: isSelected
                      ? BhojanColors.goldAccent.withValues(alpha: 0.8)
                      : const Color(0xFF45355B),
                  width: 0.8,
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              onSelected: (_) => onLanguageSelected(opt['code']!),
            ),
          );
        }).toList(),
      ),
    );
  }
}
