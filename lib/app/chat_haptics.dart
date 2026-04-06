import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// Light feedback for typing / message arrival (no bundled audio assets).
class ChatHaptics {
  ChatHaptics._();

  static void typingTick() {
    if (kIsWeb) return;
    try {
      HapticFeedback.selectionClick();
    } catch (_) {}
  }

  static void messageReceived() {
    if (kIsWeb) return;
    try {
      HapticFeedback.lightImpact();
    } catch (_) {}
  }

  static void softNotify() {
    try {
      SystemSound.play(SystemSoundType.click);
    } catch (_) {}
  }
}
