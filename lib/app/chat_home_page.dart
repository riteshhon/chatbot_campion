import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/avatar_emotion_state.dart';
import '../models/chat_message.dart';
import '../models/interaction_mode.dart';
import '../services/conversation_context.dart';
import '../services/crisis_detector.dart';
import '../services/openai_chat_service.dart';
import '../services/text_emotion_analyzer.dart';
import 'chat_haptics.dart';
import 'widgets/companion_avatar.dart';
import 'widgets/typing_dots.dart';

class ChatHomePage extends StatefulWidget {
  const ChatHomePage({super.key});

  @override
  State<ChatHomePage> createState() => _ChatHomePageState();
}

class _ChatHomePageState extends State<ChatHomePage> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _contextStore = ConversationContext(maxTurns: 14);
  final _emotionAnalyzer = TextEmotionAnalyzer();
  final _crisis = CrisisDetector();
  final _rng = math.Random();

  InteractionMode _mode = InteractionMode.chatOnly;
  bool _busy = false;
  bool _companionTyping = false;
  String? _error;
  String _apiKey = OpenAIChatService.configuredKey;
  String _baseUrl = OpenAIChatService.configuredBaseUrl.isEmpty
      ? 'https://api.openai.com/v1'
      : OpenAIChatService.configuredBaseUrl;
  OpenAIChatService? _openai;

  AvatarEmotionState? _lastUserEmotion;
  bool _crisisBannerDismissed = false;

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    _openai?.dispose();
    super.dispose();
  }

  OpenAIChatService _service() {
    return _openai ??= OpenAIChatService(apiKey: _apiKey, baseUrl: _baseUrl);
  }

  int _thinkingDelayMs(String userRaw, String reply) {
    final u = (userRaw.length * 22).clamp(0, 1200);
    final r = (reply.length * 14).clamp(0, 1000);
    return (700 + u * 0.32 + r * 0.22).round().clamp(1000, 3000);
  }

  List<String> _splitIntoChatParts(String reply) {
    final trimmed = reply.trim();
    if (trimmed.isEmpty) return [''];
    final sentences = trimmed
        .split(RegExp(r'(?<=[.!?…])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (sentences.length >= 2 && trimmed.length > 85 && _rng.nextDouble() < 0.48) {
      return [sentences.first, sentences.skip(1).join(' ')];
    }
    return [trimmed];
  }

  Future<void> _streamAssistantAtIndex(int index, String full) async {
    final words = full.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) {
      final m = _contextStore.messages[index];
      _contextStore.replaceAt(index, m.copyWith(text: full));
      setState(() {});
      return;
    }
    final buf = StringBuffer();
    for (var j = 0; j < words.length; j++) {
      if (j > 0) buf.write(' ');
      buf.write(words[j]);
      final m = _contextStore.messages[index];
      _contextStore.replaceAt(index, m.copyWith(text: buf.toString()));
      setState(() {});
      _scrollToEnd();
      final w = words[j];
      final ms = (40 + w.length * 9 + _rng.nextInt(32)).clamp(30, 145);
      if (j % 3 == 0) ChatHaptics.typingTick();
      await Future<void>.delayed(Duration(milliseconds: ms));
      if (!mounted) return;
    }
  }

  Future<void> _deliverAssistantReply(String reply) async {
    final parts = _splitIntoChatParts(reply);
    for (var i = 0; i < parts.length; i++) {
      if (i > 0) {
        setState(() => _companionTyping = true);
        _scrollToEnd();
        await Future<void>.delayed(Duration(milliseconds: 620 + _rng.nextInt(720)));
        if (!mounted) return;
        setState(() => _companionTyping = false);
      }
      _contextStore.add(ChatMessage(
        role: MessageRole.assistant,
        text: '',
        timestamp: DateTime.now(),
      ));
      setState(() {});
      _scrollToEnd();
      final idx = _contextStore.messages.length - 1;
      await _streamAssistantAtIndex(idx, parts[i]);
      if (!mounted) return;
      ChatHaptics.messageReceived();
      ChatHaptics.softNotify();
      if (i < parts.length - 1) {
        await Future<void>.delayed(Duration(milliseconds: 160 + _rng.nextInt(240)));
      }
    }
  }

  Future<void> _send() async {
    final raw = _textController.text.trim();
    if (raw.isEmpty || _busy) return;

    setState(() {
      _error = null;
      _busy = true;
      _companionTyping = true;
    });

    final recent = _contextStore.recentUserTextStubs();
    final emotion = _emotionAnalyzer.analyze(raw, recentUserStubs: recent);
    final crisis = _crisis.evaluate(raw);
    final userMsg = ChatMessage(
      role: MessageRole.user,
      text: raw,
      timestamp: DateTime.now(),
      userEmotion: emotion,
      crisisFlagged: crisis.isElevated,
    );

    setState(() {
      _contextStore.add(userMsg);
      _lastUserEmotion = emotion;
      _crisisBannerDismissed = false;
      _textController.clear();
    });
    _scrollToEnd();

    if (_apiKey.isEmpty) {
      setState(() {
        _busy = false;
        _companionTyping = false;
        _error = 'Add your OpenAI API key via Settings (or --dart-define=OPENAI_API_KEY).';
      });
      return;
    }

    try {
      final history = _buildApiHistory();
      final reply = await _service().generateReply(
        history: history,
        userEmotion: emotion,
        crisisElevated: crisis.isElevated,
      );
      if (!mounted) return;

      await Future<void>.delayed(Duration(milliseconds: _thinkingDelayMs(raw, reply)));
      if (!mounted) return;

      setState(() => _companionTyping = false);
      await _deliverAssistantReply(reply);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _companionTyping = false;
        });
        _scrollToEnd();
      }
    }
  }

  List<Map<String, String>> _buildApiHistory() {
    final out = <Map<String, String>>[];
    for (final m in _contextStore.messages) {
      if (m.role == MessageRole.user) {
        out.add({'role': 'user', 'content': m.text});
      } else if (m.role == MessageRole.assistant && m.text.isNotEmpty) {
        out.add({'role': 'assistant', 'content': m.text});
      }
    }
    return out;
  }

  bool get _showCrisisBanner {
    if (_crisisBannerDismissed) return false;
    for (final m in _contextStore.messages.reversed) {
      if (m.role == MessageRole.user) {
        return m.crisisFlagged;
      }
    }
    return false;
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 100,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _openSettings() {
    final keyCtrl = TextEditingController(text: _apiKey);
    final baseCtrl = TextEditingController(text: _baseUrl);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final t = Theme.of(ctx);
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 8,
            bottom: MediaQuery.paddingOf(ctx).bottom + 20 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Connection', style: t.textTheme.titleMedium),
              const SizedBox(height: 12),
              TextField(
                controller: keyCtrl,
                decoration: const InputDecoration(
                  labelText: 'OpenAI API key',
                  border: OutlineInputBorder(),
                ),
                obscureText: true,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: baseCtrl,
                decoration: const InputDecoration(
                  labelText: 'Base URL (HTTPS proxy on web)',
                  border: OutlineInputBorder(),
                  hintText: 'https://api.openai.com/v1',
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  setState(() {
                    _openai?.dispose();
                    _openai = null;
                    _apiKey = keyCtrl.text.trim();
                    _baseUrl = baseCtrl.text.trim().isEmpty
                        ? 'https://api.openai.com/v1'
                        : baseCtrl.text.trim();
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mood = companionMoodFrom(_lastUserEmotion);
    final avatarSize = _mode == InteractionMode.videoCompanion ? 88.0 : 56.0;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: false,
      appBar: AppBar(
        title: const Text('Pyro-Morph'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune),
            onPressed: _openSettings,
            tooltip: 'Settings',
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(120),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CompanionAvatar(
                      mood: mood,
                      thinking: _companionTyping || _busy,
                      size: avatarSize,
                      showLabel: _mode == InteractionMode.videoCompanion,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_mode == InteractionMode.chatOnly)
                            Text(
                              'Here with you',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          if (_mode == InteractionMode.videoCompanion && _lastUserEmotion != null)
                            Text(
                              '${_lastUserEmotion!.primary.name} · '
                              'intensity ${_lastUserEmotion!.intensity.toStringAsFixed(2)}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary.withValues(alpha: 0.85),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SegmentedButton<InteractionMode>(
                  segments: const [
                    ButtonSegment(
                      value: InteractionMode.chatOnly,
                      label: Text('Chat'),
                      icon: Icon(Icons.chat_bubble_outline, size: 18),
                    ),
                    ButtonSegment(
                      value: InteractionMode.videoCompanion,
                      label: Text('Presence'),
                      icon: Icon(Icons.face_outlined, size: 18),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
              ],
            ),
          ),
        ),
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              theme.colorScheme.surface,
              Color.lerp(theme.colorScheme.surface, const Color(0xFF1A1033), 0.35)!,
            ],
          ),
        ),
        child: Column(
          children: [
            if (_showCrisisBanner)
              MaterialBanner(
                content: const Text(
                  'This message may indicate urgent risk. If you or someone else is unsafe, '
                  'contact local emergency services or a crisis hotline now.',
                ),
                backgroundColor: theme.colorScheme.errorContainer.withValues(alpha: 0.9),
                leading: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
                actions: [
                  TextButton(
                    onPressed: () => setState(() => _crisisBannerDismissed = true),
                    child: const Text('Dismiss'),
                  ),
                ],
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
                itemCount: _contextStore.messages.length + (_companionTyping ? 1 : 0),
                itemBuilder: (ctx, i) {
                  final isTypingSlot = _companionTyping && i == _contextStore.messages.length;
                  final unevenBottom = 6.0 + (i % 4) * 3.0 + (i % 2) * 1.5;

                  if (isTypingSlot) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: unevenBottom, left: 2 + (i % 3) * 5.0),
                        child: const TypingDots(),
                      ),
                    );
                  }

                  final m = _contextStore.messages[i];
                  return _BubbleEntrance(
                    key: ValueKey('${m.timestamp?.millisecondsSinceEpoch}-$i-${m.role}'),
                    child: Padding(
                      padding: EdgeInsets.only(bottom: unevenBottom),
                      child: _MessageBubble(message: m, index: i),
                    ),
                  );
                },
              ),
            ),
            _Composer(
              controller: _textController,
              enabled: !_busy,
              onSend: _send,
            ),
          ],
        ),
      ),
    );
  }
}

class _BubbleEntrance extends StatefulWidget {
  const _BubbleEntrance({super.key, required this.child});

  final Widget child;

  @override
  State<_BubbleEntrance> createState() => _BubbleEntranceState();
}

class _BubbleEntranceState extends State<_BubbleEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 340),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: _c, curve: Curves.easeOutCubic),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.06),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutCubic)),
        child: widget.child,
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.index});

  final ChatMessage message;
  final int index;

  static const _radius = 22.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.role == MessageRole.user;
    final align = isUser ? Alignment.centerRight : Alignment.centerLeft;
    final maxW = MediaQuery.sizeOf(context).width *
        (isUser ? 0.78 : 0.82 + (index % 3) * 0.02);

    final bg = isUser
        ? Color.lerp(theme.colorScheme.primaryContainer, const Color(0xFF4A3D7A), 0.25)!
        : theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.92);
    final fg = isUser
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface.withValues(alpha: 0.95);

    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(_radius),
      topRight: const Radius.circular(_radius),
      bottomLeft: Radius.circular(isUser ? _radius : 6),
      bottomRight: Radius.circular(isUser ? 6 : _radius),
    );

    return Align(
      alignment: align,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: borderRadius,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message.text.isEmpty ? '\u200B' : message.text,
                  style: TextStyle(color: fg, height: 1.38, fontSize: 15.5),
                ),
                if (isUser && message.userEmotion != null) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _SoftChip(label: message.userEmotion!.primary.name),
                      _SoftChip(label: '· ${message.userEmotion!.intensity.toStringAsFixed(2)}'),
                      if (message.crisisFlagged)
                        _SoftChip(
                          label: 'care',
                          icon: Icons.favorite_border_rounded,
                          emphasize: true,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SoftChip extends StatelessWidget {
  const _SoftChip({required this.label, this.icon, this.emphasize = false});

  final String label;
  final IconData? icon;
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Chip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      avatar: icon != null
          ? Icon(icon, size: 16, color: emphasize ? theme.colorScheme.tertiary : null)
          : null,
      label: Text(label, style: theme.textTheme.labelSmall),
      backgroundColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
      side: BorderSide.none,
      padding: EdgeInsets.zero,
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                style: theme.textTheme.bodyLarge,
                decoration: InputDecoration(
                  hintText: 'Message…',
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.85),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(26),
                    borderSide: BorderSide(color: theme.colorScheme.outline.withValues(alpha: 0.3)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(26),
                    borderSide: BorderSide(color: theme.colorScheme.outline.withValues(alpha: 0.25)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(26),
                    borderSide: BorderSide(color: theme.colorScheme.primary.withValues(alpha: 0.65)),
                  ),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                ),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: enabled ? onSend : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                shape: const CircleBorder(),
              ),
              child: const Icon(Icons.send_rounded, size: 22),
            ),
          ],
        ),
      ),
    );
  }
}
