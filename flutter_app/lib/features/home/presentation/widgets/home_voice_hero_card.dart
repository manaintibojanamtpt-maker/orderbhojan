import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../assistant/services/voice_action_coordinator.dart';

class HomeVoiceHeroCard extends StatelessWidget {
  const HomeVoiceHeroCard({super.key});

  static const List<Map<String, String>> _samplePrompts = [
    {'label': 'Biryani under 200', 'lang': 'en'},
    {'label': 'Pure veg thali', 'lang': 'en'},
    {'label': 'Home meals near me', 'lang': 'en'},
    {'label': '2 Masala Dosa add cheyi', 'lang': 'te'},
  ];

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        VoiceActionCoordinator.instance.startVoiceSession();
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: BhojanColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: BhojanColors.outline, width: 0.8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: AI Voice Ordering Badge + Language support
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFC8019).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFFC8019).withValues(alpha: 0.25),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE8720C),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'AI VOICE ORDERING',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFE8720C),
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Text(
                  'తెలుగు · हिंदी · English',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: BhojanColors.textMuted,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Title & CTA Button Row
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 280 ||
                    MediaQuery.textScalerOf(context).scale(1.0) > 1.2;
                if (isNarrow) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(
                              color: BhojanColors.lightGreenWash,
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.mic_rounded,
                                size: 20,
                                color: BhojanColors.oliveGreen,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Order with Voice',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: BhojanColors.onSurface,
                                    letterSpacing: -0.2,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Speak naturally — order in 3 languages',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: BhojanColors.textMuted,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        onPressed: () {
                          VoiceActionCoordinator.instance.startVoiceSession();
                        },
                        icon: const Icon(Icons.mic, size: 16, color: Colors.white),
                        label: const Text(
                          'Tap to speak',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE8720C),
                          foregroundColor: Colors.white,
                          elevation: 1,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: BhojanColors.lightGreenWash,
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.mic_rounded,
                          size: 22,
                          color: BhojanColors.oliveGreen,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Order with Voice',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: BhojanColors.onSurface,
                              letterSpacing: -0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Speak naturally — order in Telugu, Hindi or English',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: BhojanColors.textMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          VoiceActionCoordinator.instance.startVoiceSession();
                        },
                        icon: const Icon(Icons.mic, size: 16, color: Colors.white),
                        label: const Text(
                          'Tap to speak',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFE8720C),
                          foregroundColor: Colors.white,
                          elevation: 1,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 12),
            const Divider(height: 1, color: BhojanColors.outline),
            const SizedBox(height: 10),

            // Quick voice prompt suggestions
            const Text(
              'Try saying:',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: BhojanColors.textMuted,
              ),
            ),
            const SizedBox(height: 6),

            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _samplePrompts.map((p) {
                return InkWell(
                  onTap: () {
                    VoiceActionCoordinator.instance.startVoiceSession();
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: BhojanColors.scaffoldBackground,
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: BhojanColors.outline, width: 0.6),
                    ),
                    child: Text(
                      p['label']!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: BhojanColors.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
