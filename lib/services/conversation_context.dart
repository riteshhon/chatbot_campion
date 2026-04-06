import '../models/chat_message.dart';

/// Short-term rolling context for the model and for cross-turn emotion cues.
class ConversationContext {
  ConversationContext({this.maxTurns = 12});

  final int maxTurns;
  final List<ChatMessage> _messages = [];

  List<ChatMessage> get messages => List.unmodifiable(_messages);

  void add(ChatMessage m) {
    _messages.add(m);
    while (_messages.length > maxTurns) {
      _messages.removeAt(0);
    }
  }

  void replaceAt(int index, ChatMessage m) {
    if (index < 0 || index >= _messages.length) return;
    _messages[index] = m;
  }

  /// Short snippets of recent user text for repetition / persistence analysis.
  List<String> recentUserTextStubs({int lastN = 4}) {
    final out = <String>[];
    for (final m in _messages.reversed) {
      if (m.role == MessageRole.user) {
        final t = m.text.trim();
        if (t.length > 160) {
          out.add(t.substring(0, 160));
        } else {
          out.add(t);
        }
        if (out.length >= lastN) break;
      }
    }
    return out;
  }

  void clear() => _messages.clear();
}
