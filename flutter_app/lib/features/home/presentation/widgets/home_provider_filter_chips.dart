import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/provider_filter.dart';

class HomeProviderFilterChips extends StatelessWidget {
  final HomeProviderFilter activeFilter;
  final ValueChanged<HomeProviderFilter> onFilterChanged;

  const HomeProviderFilterChips({
    super.key,
    required this.activeFilter,
    required this.onFilterChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            _buildChip(
              context: context,
              filter: HomeProviderFilter.all,
              label: 'All Food',
              isSelected: activeFilter == HomeProviderFilter.all,
            ),
            const SizedBox(width: 8),
            _buildChip(
              context: context,
              filter: HomeProviderFilter.kitchens,
              label: 'Home Kitchens',
              badge: 'Direct',
              badgeColor: BhojanColors.vegGreen,
              isSelected: activeFilter == HomeProviderFilter.kitchens,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChip({
    required BuildContext context,
    required HomeProviderFilter filter,
    required String label,
    String? badge,
    Color? badgeColor,
    required bool isSelected,
    Color? selectedColor,
  }) {
    final activeColor = selectedColor ?? BhojanColors.oliveGreen;

    return Semantics(
      button: true,
      selected: isSelected,
      label: '$label filter chip',
      child: InkWell(
        onTap: () => onFilterChanged(filter),
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? activeColor : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isSelected ? Colors.transparent : BhojanColors.outline,
              width: 0.8,
            ),
            boxShadow: [
              BoxShadow(
                color: isSelected
                    ? activeColor.withValues(alpha: 0.25)
                    : Colors.black.withValues(alpha: 0.03),
                blurRadius: isSelected ? 6 : 3,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isSelected ? Colors.white : BhojanColors.onSurface,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.25)
                        : (badgeColor ?? BhojanColors.vegGreen)
                            .withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: isSelected
                          ? Colors.white
                          : (badgeColor ?? BhojanColors.vegGreen),
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
