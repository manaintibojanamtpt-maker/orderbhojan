import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../data/services/home_hero_service.dart';

class DynamicHomeHeroBanner extends StatefulWidget {
  final HomeHeroConfig config;

  const DynamicHomeHeroBanner({
    super.key,
    required this.config,
  });

  @override
  State<DynamicHomeHeroBanner> createState() => _DynamicHomeHeroBannerState();
}

class _DynamicHomeHeroBannerState extends State<DynamicHomeHeroBanner> {
  late final PageController _pageController;
  int _currentPage = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.config.slides.length <= 1) return;
    _timer = Timer.periodic(
      Duration(milliseconds: widget.config.rotationIntervalMs),
      (timer) {
        if (!mounted || !_pageController.hasClients) return;
        final nextPage = (_currentPage + 1) % widget.config.slides.length;
        _pageController.animateToPage(
          nextPage,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
        );
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slides = widget.config.slides;
    if (slides.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: BhojanDimens.space16,
        vertical: BhojanDimens.space8,
      ),
      child: Column(
        children: [
          SizedBox(
            height: (168.0 * (MediaQuery.textScalerOf(context).scale(1.0) > 1.0 ? (1.0 + (MediaQuery.textScalerOf(context).scale(1.0) - 1.0) * 0.6) : 1.0)).clamp(168.0, 240.0),
            child: PageView.builder(
              controller: _pageController,
              itemCount: slides.length,
              onPageChanged: (page) => setState(() => _currentPage = page),
              itemBuilder: (context, index) {
                final slide = slides[index];
                return _buildSlideCard(slide);
              },
            ),
          ),
          if (slides.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                slides.length,
                (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: _currentPage == i ? 16 : 6,
                  height: 5,
                  decoration: BoxDecoration(
                    color: _currentPage == i
                        ? BhojanColors.primary
                        : BhojanColors.outline.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSlideCard(HomeHeroSlide slide) {
    return InkWell(
      onTap: () {
        if (slide.ctaPath != null && slide.ctaPath!.isNotEmpty) {
          if (slide.ctaPath!.startsWith('/')) {
            context.push(slide.ctaPath!);
          } else {
            context.push('/${slide.ctaPath!}');
          }
        } else if (slide.restaurantSlug != null) {
          context.push('/restaurant/${slide.restaurantSlug}');
        }
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(BhojanDimens.space16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [
              BhojanColors.primary,
              BhojanColors.primaryDark,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: BhojanColors.primary.withValues(alpha: 0.22),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                  if (slide.offerBadge != null && slide.offerBadge!.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: BhojanColors.goldAccent.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: BhojanColors.goldAccent.withValues(alpha: 0.5),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.workspace_premium,
                              size: 13, color: BhojanColors.goldAccent),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              slide.offerBadge!,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: BhojanColors.goldAccent,
                                letterSpacing: 0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  Text(
                    slide.headline,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.15,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    slide.subline,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFFE7EFEA),
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (slide.cta != null && slide.cta!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: BhojanColors.goldAccent,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        slide.cta!,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: BhojanColors.primaryDark,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (slide.imageUrl != null && slide.imageUrl!.isNotEmpty) ...[
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  slide.imageUrl!,
                  width: 104,
                  height: 104,
                  fit: BoxFit.cover,
                  cacheWidth: 300,
                  cacheHeight: 300,
                  errorBuilder: (_, __, ___) => Container(
                    width: 104,
                    height: 104,
                    color: Colors.white.withValues(alpha: 0.1),
                    child: const Icon(Icons.restaurant, color: Colors.white70, size: 36),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
