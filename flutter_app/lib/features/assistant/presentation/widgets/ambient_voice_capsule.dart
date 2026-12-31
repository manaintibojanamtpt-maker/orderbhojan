import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../../app/routes/app_router.dart';
import '../../services/voice_action_coordinator.dart';
import 'voice_assistant_sheet.dart';

class AmbientVoiceCapsule extends StatefulWidget {
  final VoiceActionState state;
  final VoidCallback? onMinimize;

  const AmbientVoiceCapsule({
    super.key,
    required this.state,
    this.onMinimize,
  });

  @override
  State<AmbientVoiceCapsule> createState() => _AmbientVoiceCapsuleState();
}

class _AmbientVoiceCapsuleState extends State<AmbientVoiceCapsule>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _showEndConversationDialog(BuildContext context) {
    final navContext = BhojanRouter.rootNavigatorKey.currentContext ?? context;
    showDialog(
      context: navContext,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E1724),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        contentPadding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        title: const Center(
          child: Text(
            'End conversation?',
            style: TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
            ),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'You can switch it back on from the home page',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFFB3A8BA),
                fontSize: 14,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  VoiceActionCoordinator.instance.endSession();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2E2236),
                  foregroundColor: const Color(0xFFFF6B6B),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: Color(0x33FF6B6B), width: 0.8),
                  ),
                ),
                child: const Text(
                  'Yes, end conversation',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                style: TextButton.styleFrom(
                  backgroundColor: const Color(0xFF261D2D),
                  foregroundColor: const Color(0xFFFF8B94),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'No, go back',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _resolveLabel(VoiceActionState state) {
    switch (state.state) {
      case VoiceCapsuleState.connecting:
        return 'Connecting...';
      case VoiceCapsuleState.listening:
        return state.livePartialTranscript.isNotEmpty
            ? state.livePartialTranscript
            : 'Listening...';
      case VoiceCapsuleState.processing:
        return 'Thinking...';
      case VoiceCapsuleState.speaking:
        return state.assistantReply.isNotEmpty
            ? state.assistantReply
            : 'Speaking...';
      case VoiceCapsuleState.muted:
        return 'Muted';
      case VoiceCapsuleState.error:
        return state.errorMessage?.isNotEmpty == true
            ? state.errorMessage!
            : 'Tap mic to retry';
      case VoiceCapsuleState.idle:
        return 'Listening...';
    }
  }

  @override
  Widget build(BuildContext context) {
    final coordinator = VoiceActionCoordinator.instance;
    final state = widget.state;
    final isMuted = state.state == VoiceCapsuleState.muted;
    final isListening = state.state == VoiceCapsuleState.listening;
    final isSpeaking = state.state == VoiceCapsuleState.speaking;
    final isError = state.state == VoiceCapsuleState.error;
    final maxWidth = (MediaQuery.sizeOf(context).width - 32).clamp(220.0, 360.0);
    final label = _resolveLabel(state);

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Material(
          color: Colors.transparent,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth, minWidth: 210),
            child: AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                final pulse = (isListening || isSpeaking)
                    ? _pulseController.value
                    : 0.0;
                return Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF7C3AED)
                            .withValues(alpha: 0.28 + (pulse * 0.16)),
                        blurRadius: 16 + (pulse * 4),
                        offset: const Offset(0, 4),
                      ),
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: child,
                );
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xD4634BB0),
                          Color(0xDE3D2C7A),
                          Color(0xD9281D52),
                        ],
                      ),
                      border: Border.all(
                        color: isError
                            ? const Color(0x99FBBF24)
                            : const Color(0x99C4B5FD),
                        width: 1.1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Flexible(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              VoiceAssistantSheet.show(
                                context,
                                kitchenId: state.activeKitchenId,
                                kitchenName: state.activeKitchenName,
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                label,
                                maxLines: isSpeaking || isError ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: isError
                                      ? const Color(0xFFFDE68A)
                                      : Colors.white.withValues(alpha: 0.96),
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  height: 1.25,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Circular Frosted Mic Button
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (isError) {
                              coordinator.startVoiceSession(
                                kitchenId: state.activeKitchenId,
                                kitchenName: state.activeKitchenName,
                              );
                            } else {
                              coordinator.toggleMute();
                            }
                          },
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isMuted
                                  ? const Color(0x4DFF5252)
                                  : Colors.white.withValues(alpha: 0.22),
                              border: Border.all(
                                color: isMuted
                                    ? const Color(0x99FF6B6B)
                                    : Colors.white.withValues(alpha: 0.45),
                                width: 1.0,
                              ),
                            ),
                            child: Center(
                              child: Icon(
                                isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
                                size: 17,
                                color: isMuted
                                    ? const Color(0xFFFF8A8A)
                                    : Colors.white,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Circular Close (X) Button
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _showEndConversationDialog(context),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF140F24).withValues(alpha: 0.58),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.32),
                                width: 0.9,
                              ),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.close_rounded,
                                size: 16,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
