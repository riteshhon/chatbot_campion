import 'avatar_emotion_state.dart';

enum MessageRole { user, assistant, system }

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    this.timestamp,
    this.userEmotion,
    this.crisisFlagged = false,
  });

  final MessageRole role;
  final String text;
  final DateTime? timestamp;

  /// Emotion inferred from user text (or attached when sending).
  final AvatarEmotionState? userEmotion;

  /// True when safety layer flagged this user turn.
  final bool crisisFlagged;

  ChatMessage copyWith({
    MessageRole? role,
    String? text,
    DateTime? timestamp,
    AvatarEmotionState? userEmotion,
    bool? crisisFlagged,
  }) {
    return ChatMessage(
      role: role ?? this.role,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
      userEmotion: userEmotion ?? this.userEmotion,
      crisisFlagged: crisisFlagged ?? this.crisisFlagged,
    );
  }
}
