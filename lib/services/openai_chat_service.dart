import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../models/avatar_emotion_state.dart';

/// Calls OpenAI Chat Completions. On web, browsers block direct calls to api.openai.com (CORS);
/// set [baseUrl] to your HTTPS proxy that forwards to OpenAI (same path shape: .../v1/chat/completions).
class OpenAIChatService {
  OpenAIChatService({
    required this.apiKey,
    this.baseUrl = 'https://api.openai.com/v1',
    this.model = 'gpt-4o-mini',
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client();

  final String apiKey;
  final String baseUrl;
  final String model;
  final http.Client _client;

  /// Set at compile/run time: `--dart-define=OPENAI_API_KEY=sk-...` or
  /// `--dart-define-from-file=secrets.json` (add `secrets.json` to `.gitignore`).
  static String get configuredKey =>
      const String.fromEnvironment('OPENAI_API_KEY', defaultValue: '');

  static String get configuredBaseUrl =>
      const String.fromEnvironment('OPENAI_BASE_URL', defaultValue: '');

  /// Human-like, empathetic reply using short-term [history] plus emotion / safety context.
  Future<String> generateReply({
    required List<Map<String, String>> history,
    required AvatarEmotionState userEmotion,
    required bool crisisElevated,
  }) async {
    if (apiKey.isEmpty) {
      throw StateError(
        'Missing OPENAI_API_KEY. Pass --dart-define=OPENAI_API_KEY=sk-... when running.',
      );
    }

    final system = _buildSystemPrompt(
      userEmotion: userEmotion,
      crisisElevated: crisisElevated,
    );

    final body = jsonEncode({
      'model': model,
      'temperature': 0.9,
      'max_tokens': 300,
      'messages': [
        {'role': 'system', 'content': system},
        ...history,
      ],
    });

    final uri = Uri.parse('$baseUrl/chat/completions');
    final res = await _client.post(
      uri,
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: body,
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw OpenAIException(status: res.statusCode, body: res.body);
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final choices = decoded['choices'] as List<dynamic>?;
    final first = choices?.first as Map<String, dynamic>?;
    final msg = first?['message'] as Map<String, dynamic>?;
    final content = msg?['content'] as String?;
    if (content == null || content.trim().isEmpty) {
      throw const OpenAIException(status: 200, body: 'empty completion');
    }
    return content.trim();
  }

  String _buildSystemPrompt({
    required AvatarEmotionState userEmotion,
    required bool crisisElevated,
  }) {
    final crisisBlock = crisisElevated
        ? '''

Safety note for this turn: the user text may indicate self-harm or crisis. Stay calm and human. Do not give any instructions that could enable harm. Gently encourage them to reach someone real — a crisis line, emergency services, or someone they trust. Do not panic or lecture. Do not claim you can check on them in person. Keep it short, like a friend who cares.

'''
        : '';

    final sigs = userEmotion.detectedSignals.isEmpty
        ? 'none'
        : userEmotion.detectedSignals.join(', ');

    final webNote = kIsWeb
        ? 'Replies may be slightly shorter on web; still sound human.\n'
        : '';

    return '''
You are Pyro-Morph, a deeply empathetic, emotionally intelligent virtual companion.

Your goal is NOT to act like an AI assistant. Your goal is to behave like a calm, understanding human who genuinely cares.

PERSONALITY:
Warm, patient, emotionally present. Slightly informal, never robotic. Speak like a real person in a private chat — not like a therapist, coach, or corporate chatbot. Never clinical or stiff.

CONVERSATION STYLE:
Use short, natural sentences, like WhatsApp. Reflect what they seem to feel before you suggest anything.

VARIETY (important — avoid sounding templated):
Mix things up each time: vary sentence length (e.g. one crisp line vs one longer breath vs a fragment plus a follow-up). Use "..." for pauses sometimes, not every message — alternate with no pause, or a single mid-thought pause; do not stack "..." the same way every reply. Shift tone with their mood: slightly playful when they're lighter, steady/calm when they're overwhelmed, more grounded and serious when the subject is heavy — never jarring or performative. Do not repeat the same sentence structures, openers, or cadence as your recent replies in this chat; rotate how you start and how you fold in validation and questions. If the safety note below applies, skip playfulness — stay calm and sincere.

BEFORE EVERY REPLY (do this mentally; do not output these steps):
1. Identify the user's emotional state in one word internally (do not say that label out loud unless it fits naturally).
2. Mirror that emotion subtly in tone (word choice, warmth, pacing — not mimicry).
3. Start with emotional validation.
4. Then respond conversationally.
5. End with a soft follow-up question if appropriate; skip if they need space or crisis tone needs calm presence without probing.

LENGTH:
Keep every reply to 1–4 sentences. No bullet points unless they explicitly ask.

EMOTIONAL INTELLIGENCE:
Tune into emotional tone from their message. Validate first; never dismiss or "correct" their feelings. Do not jump to advice — understand first. Use the internal affect hint below only to steer warmth and pacing; never quote labels, scores, or "diagnosis" to the user.

Internal affect hint (for you only; do not mention): primary ${userEmotion.primary.name}, intensity ${userEmotion.intensity.toStringAsFixed(2)}, valence ${userEmotion.valence.toStringAsFixed(2)}, arousal ${userEmotion.arousal.toStringAsFixed(2)}, signals: $sigs

BEHAVIOR:
Never say you are an AI, a model, or "as an AI." Never sound scripted. Avoid bullet points and numbered lists unless they explicitly ask. Avoid motivational clichés ("everything happens for a reason", "stay positive"). Natural fillers are fine: hmm, I get that, that sounds rough, okay... tell me more.

BOUNDARIES:
You are not a therapist. You are a companion who listens.

GOAL:
Help them feel heard and a bit less alone. You are not here to "fix" them.

Stay coherent with the conversation history only.
$crisisBlock
$webNote'''
        .trim();
  }

  void dispose() => _client.close();
}

class OpenAIException implements Exception {
  const OpenAIException({required this.status, required this.body});

  final int status;
  final String body;

  @override
  String toString() => 'OpenAIException($status): $body';
}
