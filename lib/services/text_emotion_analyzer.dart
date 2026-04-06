import 'dart:math' as math;

import '../models/avatar_emotion_state.dart';
import '../models/primary_emotion.dart';

/// Heuristic emotion model from text: lexicon, length, repetition, valence.
/// Output is [AvatarEmotionState] for parity with video/avatar consumers.
class TextEmotionAnalyzer {
  static const _negative = {
    'hate', 'awful', 'terrible', 'hopeless', 'anxious', 'panic', 'worried',
    'scared', 'afraid', 'depressed', 'sad', 'cry', 'crying', 'useless',
    'lonely', 'alone', 'worthless', 'exhausted', 'drained', 'angry', 'furious',
    'hurt', 'pain', 'nightmare', 'stress', 'stressed', 'overwhelmed',
  };

  static const _positive = {
    'happy', 'grateful', 'great', 'good', 'relieved', 'excited', 'calm',
    'peaceful', 'hopeful', 'better', 'love', 'thanks', 'thankful', 'joy',
  };

  static const _anger = {
    'hate', 'furious', 'angry', 'rage', 'unfair', 'annoyed', 'mad',
  };

  static const _fear = {
    'afraid', 'scared', 'panic', 'anxious', 'worried', 'nervous', 'stress',
  };

  AvatarEmotionState analyze(String text, {List<String>? recentUserStubs}) {
    final signals = <String>[];
    final lower = text.toLowerCase();
    final words = RegExp(r"[a-zA-Z']+")
        .allMatches(lower)
        .map((m) => m.group(0)!)
        .toList();
    final wordCount = words.length;

    if (wordCount == 0) {
      return const AvatarEmotionState(
        primary: PrimaryEmotion.neutral,
        intensity: 0.2,
        valence: 0,
        arousal: 0.2,
      );
    }

    // Sentence length (fragment vs rambling).
    final sentences = text.split(RegExp(r'[.!?]+\s*')).where((s) => s.trim().isNotEmpty).length;
    final avgWordsPerSentence = wordCount / math.max(1, sentences);
    if (avgWordsPerSentence < 4 && wordCount >= 3) {
      signals.add('short_sentences');
    }
    if (avgWordsPerSentence > 22) {
      signals.add('long_ruminating');
    }

    // Repetition (words and bigrams).
    final freq = <String, int>{};
    for (final w in words) {
      freq[w] = (freq[w] ?? 0) + 1;
    }
    var maxRep = 0;
    for (final e in freq.entries) {
      if (e.value > maxRep) maxRep = e.value;
    }
    final repeatRatio = maxRep / wordCount;
    if (maxRep >= 3 && repeatRatio >= 0.2) {
      signals.add('repetition');
    }

    // Cross-turn repetition (short-term context).
    if (recentUserStubs != null && recentUserStubs.isNotEmpty) {
      final overlap = recentUserStubs.where((s) {
        final sw = s.toLowerCase().split(RegExp(r'\s+'));
        return sw.any((w) => w.length > 3 && lower.contains(w));
      }).length;
      if (overlap >= 2) {
        signals.add('cross_turn_echo');
      }
    }

    var negHits = 0;
    var posHits = 0;
    var angerHits = 0;
    var fearHits = 0;
    for (final w in words) {
      if (_negative.contains(w)) negHits++;
      if (_positive.contains(w)) posHits++;
      if (_anger.contains(w)) angerHits++;
      if (_fear.contains(w)) fearHits++;
    }

    final negDensity = negHits / wordCount;
    final posDensity = posHits / wordCount;

    if (negDensity > 0.08) signals.add('negative_lexicon');
    if (posDensity > 0.08) signals.add('positive_lexicon');
    if (angerHits >= 2 || (angerHits >= 1 && negDensity > 0.05)) {
      signals.add('anger_markers');
    }
    if (fearHits >= 2 || (fearHits >= 1 && negDensity > 0.05)) {
      signals.add('fear_markers');
    }

    // Valence / arousal estimates.
    var valence = (posDensity - negDensity) * 1.8;
    valence = valence.clamp(-1.0, 1.0);

    var arousal = 0.25 + negDensity * 0.9 + math.min(0.35, repeatRatio);
    if (signals.contains('short_sentences')) arousal += 0.15;
    if (signals.contains('long_ruminating')) arousal += 0.1;
    arousal = arousal.clamp(0.0, 1.0);

    PrimaryEmotion primary = PrimaryEmotion.neutral;
    if (signals.contains('anger_markers')) {
      primary = PrimaryEmotion.angry;
    } else if (signals.contains('fear_markers') ||
        signals.contains('negative_lexicon') && valence < -0.2) {
      primary = PrimaryEmotion.anxious;
    } else if (valence < -0.35 ||
        (signals.contains('negative_lexicon') && signals.contains('repetition'))) {
      primary = PrimaryEmotion.distressed;
    } else if (valence < -0.15) {
      primary = PrimaryEmotion.sad;
    } else if (valence > 0.25 && signals.contains('positive_lexicon')) {
      primary = PrimaryEmotion.happy;
    } else if (valence >= 0 && arousal < 0.35 && !signals.contains('negative_lexicon')) {
      primary = PrimaryEmotion.calm;
    }

    if (signals.contains('long_ruminating') && primary == PrimaryEmotion.neutral) {
      primary = PrimaryEmotion.anxious;
    }

    var intensity = (arousal * 0.55 + math.min(1.0, negDensity * 8 + posDensity * 6)).clamp(
      0.15,
      1.0,
    );
    if (signals.contains('repetition')) intensity = math.min(1.0, intensity + 0.12);

    final blend = <PrimaryEmotion, double>{
      primary: intensity,
    };
    if (fearHits > 0 && primary != PrimaryEmotion.anxious) {
      blend[PrimaryEmotion.anxious] = (blend[PrimaryEmotion.anxious] ?? 0) + 0.25;
    }
    if (angerHits > 0 && primary != PrimaryEmotion.angry) {
      blend[PrimaryEmotion.angry] = (blend[PrimaryEmotion.angry] ?? 0) + 0.2;
    }

    return AvatarEmotionState(
      primary: primary,
      intensity: intensity,
      valence: valence,
      arousal: arousal,
      blendWeights: blend,
      detectedSignals: signals,
    );
  }
}
