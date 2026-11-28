import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/routes/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../search/domain/models/search_result.dart';
import '../../../search/presentation/bloc/search_bloc.dart';
import '../../../search/presentation/bloc/search_event.dart';
import '../../../search/presentation/bloc/search_state.dart';

class KitchenDiscoveryScreen extends StatefulWidget {
  final String? initialQuery;

  const KitchenDiscoveryScreen({super.key, this.initialQuery});

  @override
  State<KitchenDiscoveryScreen> createState() => _KitchenDiscoveryScreenState();
}

class _KitchenDiscoveryScreenState extends State<KitchenDiscoveryScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery != null && widget.initialQuery!.isNotEmpty) {
      _searchController.text = widget.initialQuery!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        context
            .read<SearchBloc>()
            .add(SearchQuerySubmitted(widget.initialQuery!));
      });
    }
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        if (query.trim().isEmpty) {
          context.read<SearchBloc>().add(const ClearSearchQuery());
        } else {
          context.read<SearchBloc>().add(SearchQuerySubmitted(query));
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BhojanColors.scaffoldBackground,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 16,
        title: _buildSearchBar(),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline_rounded, color: BhojanColors.onSurface),
            tooltip: 'Profile & Settings',
            onPressed: () => context.push(AppRoutes.profile),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: BlocBuilder<SearchBloc, SearchState>(
              builder: (context, state) {
                if (state is SearchLoading) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: BhojanColors.primary,
                    ),
                  );
                }

                if (state is SearchError) {
                  return _buildErrorState(state.message);
                }

                if (state is SearchEmpty) {
                  return _buildEmptyState(state.query);
                }

                if (state is SearchLoaded) {
                  final items = state.displayedResults;
                  if (items.isEmpty) {
                    return _buildEmptyState(state.query);
                  }

                  final hasPartial = state.response.hasPartialFailure;
                  final partialMsg = state.response.isDirectFailed
                      ? 'Direct kitchen results unavailable: ${state.response.directErrorMessage ?? 'Network error'}'
                      : null;

                  return ListView(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    children: [
                      if (hasPartial && partialMsg != null)
                        _buildPartialErrorBanner(partialMsg),
                      ...items.map((item) => _buildResultCard(context, item)),
                    ],
                  );
                }

                return _buildInitialPrompt();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: BhojanColors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        autofocus: widget.initialQuery == null || widget.initialQuery!.isEmpty,
        style: const TextStyle(
          fontSize: 14,
          color: BhojanColors.onSurface,
        ),
        decoration: InputDecoration(
          hintText: 'Search dishes or kitchens...',
          hintStyle: const TextStyle(
            fontSize: 14,
            color: BhojanColors.onSurfaceVariant,
          ),
          prefixIcon: const Icon(
            Icons.search,
            color: BhojanColors.onSurfaceVariant,
            size: 20,
          ),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(
                    Icons.clear,
                    size: 18,
                    color: BhojanColors.onSurfaceVariant,
                  ),
                  onPressed: () {
                    _searchController.clear();
                    context.read<SearchBloc>().add(const ClearSearchQuery());
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );
  }

  Widget _buildFilterBar() {
    return BlocBuilder<SearchBloc, SearchState>(
      builder: (context, state) {
        return Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildSegmentChip(
                  label: 'All Food',
                  isSelected: state.providerFilter == null,
                  onTap: () => context.read<SearchBloc>().add(
                        const SearchProviderFilterChanged(null),
                      ),
                ),
                const SizedBox(width: 8),
                _buildSegmentChip(
                  label: 'Direct Kitchens',
                  isSelected: state.providerFilter == SearchProvider.direct,
                  onTap: () => context.read<SearchBloc>().add(
                        const SearchProviderFilterChanged(SearchProvider.direct),
                      ),
                ),
                const SizedBox(width: 12),
                Container(
                  height: 20,
                  width: 1,
                  color: BhojanColors.outline,
                ),
                const SizedBox(width: 12),
                FilterChip(
                  label: Text(
                    'Pure Veg',
                    style: TextStyle(
                      fontSize: 12,
                      color: state.vegOnly
                          ? BhojanColors.vegGreen
                          : BhojanColors.onSurfaceVariant,
                      fontWeight:
                          state.vegOnly ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                  selected: state.vegOnly,
                  onSelected: (selected) {
                    context
                        .read<SearchBloc>()
                        .add(SearchDietaryFilterToggled(selected));
                  },
                  backgroundColor: BhojanColors.surfaceContainerLow,
                  selectedColor: BhojanColors.vegGreenContainer,
                  side: BorderSide(
                    color: state.vegOnly
                        ? BhojanColors.vegGreen
                        : BhojanColors.outline,
                  ),
                  avatar: Icon(
                    Icons.eco,
                    size: 16,
                    color: state.vegOnly
                        ? BhojanColors.vegGreen
                        : BhojanColors.onSurfaceVariant,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSegmentChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? BhojanColors.primary : BhojanColors.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isSelected ? Colors.white : BhojanColors.onSurface,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  Widget _buildPartialErrorBanner(String error) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: BhojanColors.goldContainer,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: BhojanColors.goldAccent),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 16, color: BhojanColors.goldDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              error,
              style: const TextStyle(
                fontSize: 12,
                color: BhojanColors.goldDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultCard(BuildContext context, SearchResultItem item) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: BhojanColors.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          context.push(item.destinationRoute);
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 72,
                  height: 72,
                  color: BhojanColors.surfaceContainer,
                  child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                      ? Image.network(
                          item.imageUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.restaurant,
                            color: BhojanColors.textMuted,
                            size: 32,
                          ),
                        )
                      : const Icon(
                          Icons.restaurant,
                          color: BhojanColors.textMuted,
                          size: 32,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _buildProviderBadge(item),
                        const Spacer(),
                        if (item.rating != null)
                          Row(
                            children: [
                              const Icon(
                                Icons.star,
                                size: 14,
                                color: BhojanColors.goldAccent,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                item.rating!.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: BhojanColors.onSurface,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: BhojanColors.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (item.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: BhojanColors.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (item.costOrPrice.isNotEmpty)
                          Text(
                            item.costOrPrice,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: BhojanColors.primary,
                            ),
                          ),
                        if (item.cuisineTags.isNotEmpty) ...[
                          if (item.costOrPrice.isNotEmpty)
                            const SizedBox(width: 8),
                          Text(
                            item.cuisineTags.join(', '),
                            style: const TextStyle(
                              fontSize: 12,
                              color: BhojanColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProviderBadge(SearchResultItem item) {
    Color bg;
    Color text;
    String label = item.providerBadgeText;

    if (item.isSimulated) {
      bg = BhojanColors.goldContainer;
      text = BhojanColors.goldDark;
      label = '[SIMULATED]';
    } else if (item.provider == SearchProvider.direct) {
      bg = BhojanColors.primaryContainer;
      text = BhojanColors.primary;
    } else {
      bg = BhojanColors.terracottaContainer;
      text = BhojanColors.terracotta;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: text,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  Widget _buildInitialPrompt() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.search, size: 56, color: BhojanColors.textMuted),
            SizedBox(height: 12),
            Text(
              'Search for food and kitchens',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: BhojanColors.onSurface,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Find authentic home-cooked meals from Direct Kitchens.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: BhojanColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String query) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.restaurant_menu,
                size: 56, color: BhojanColors.textMuted),
            const SizedBox(height: 12),
            Text(
              'No results for "$query"',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: BhojanColors.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Try searching for another dish, cuisine, or change the provider filter.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: BhojanColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                size: 56, color: BhojanColors.terracotta),
            const SizedBox(height: 12),
            const Text(
              'Search Failed',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: BhojanColors.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              error,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: BhojanColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () {
                final query = _searchController.text.trim();
                if (query.isNotEmpty) {
                  context.read<SearchBloc>().add(SearchQuerySubmitted(query));
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: BhojanColors.primary),
              child:
                  const Text('Try Again', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}
