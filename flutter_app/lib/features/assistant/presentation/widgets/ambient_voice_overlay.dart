import 'package:flutter/material.dart';
import '../../../../app/routes/app_router.dart';
import '../../services/voice_action_coordinator.dart';
import 'ambient_voice_capsule.dart';

/// Root overlay widget providing persistent ambient voice capsule across all screens
/// with smart transactional route avoidance on /cart and /checkout to never obscure headers.
class AmbientVoiceOverlay extends StatefulWidget {
  final Widget child;

  const AmbientVoiceOverlay({
    super.key,
    required this.child,
  });

  @override
  State<AmbientVoiceOverlay> createState() => _AmbientVoiceOverlayState();
}

class _AmbientVoiceOverlayState extends State<AmbientVoiceOverlay> {
  bool _isManuallyMinimized = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: BhojanRouter.router.routeInformationProvider,
      builder: (context, _) {
        final path = BhojanRouter.router.routeInformationProvider.value.uri.path;
        final isTransactional = path == '/cart' || path == '/checkout' || path.startsWith('/checkout');
        final isDetailOrSearch = path.startsWith('/dish/') ||
            path.startsWith('/restaurant/') ||
            path.startsWith('/tracking/') ||
            path == '/search';
        final isSplash = path == '/splash';

        return Stack(
          children: [
            widget.child,

            StreamBuilder<VoiceActionState>(
              stream: VoiceActionCoordinator.instance.stateStream,
              initialData: VoiceActionCoordinator.instance.currentState,
              builder: (context, snapshot) {
                final state = snapshot.data ?? VoiceActionCoordinator.instance.currentState;

                // Never display voice capsule on splash screen
                // On transactional and detail routes, auto-avoid if idle/muted to keep headers unobstructed
                final shouldShow = !isSplash && state.isVisible &&
                    (!isTransactional ||
                        state.state == VoiceCapsuleState.speaking ||
                        state.state == VoiceCapsuleState.listening ||
                        state.state == VoiceCapsuleState.processing);

                final isCompact = isTransactional || isDetailOrSearch || _isManuallyMinimized;

                return Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: SafeArea(
                    bottom: false,
                    child: IgnorePointer(
                      ignoring: !shouldShow,
                      child: AnimatedSlide(
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        offset: shouldShow ? Offset.zero : const Offset(0, -1.3),
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 240),
                          opacity: shouldShow ? 1.0 : 0.0,
                          child: shouldShow
                              ? (isCompact
                                  ? _buildCompactPill(state)
                                  : AmbientVoiceCapsule(
                                      state: state,
                                      onMinimize: () {
                                        setState(() => _isManuallyMinimized = true);
                                      },
                                    ))
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildCompactPill(VoiceActionState state) {
    final coordinator = VoiceActionCoordinator.instance;
    final isSpeaking = state.state == VoiceCapsuleState.speaking;
    final isListening = state.state == VoiceCapsuleState.listening;

    final label = isSpeaking
        ? (state.assistantReply.isNotEmpty ? state.assistantReply : 'Speaking...')
        : (isListening
            ? (state.livePartialTranscript.isNotEmpty
                ? state.livePartialTranscript
                : 'Listening...')
            : (state.spokenText.isNotEmpty ? state.spokenText : 'Voice Assistant'));

    return Semantics(
      label: 'Voice Assistant capsule: $label',
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1724),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: const Color(0xFF8B5CF6).withValues(alpha: 0.5),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(
              isSpeaking
                  ? Icons.graphic_eq
                  : (isListening ? Icons.mic : Icons.auto_awesome),
              color: const Color(0xFFC084FC),
              size: 16,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (_isManuallyMinimized)
              Semantics(
                button: true,
                label: 'Expand voice assistant capsule',
                child: GestureDetector(
                  onTap: () => setState(() => _isManuallyMinimized = false),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.expand_more, color: Colors.white70, size: 20),
                  ),
                ),
              ),
            Semantics(
              button: true,
              label: 'Close voice assistant session',
              child: GestureDetector(
                onTap: () => coordinator.endSession(),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Icon(Icons.close, color: Colors.white70, size: 18),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
