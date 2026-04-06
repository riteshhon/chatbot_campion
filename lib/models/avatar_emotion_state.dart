import 'dart:convert';

import 'primary_emotion.dart';

/// Serializable state for avatar / video rigs: primary feeling, intensity, PAD-style axes.
class AvatarEmotionState {
  const AvatarEmotionState({
    required this.primary,
    required this.intensity,
    required this.valence,
    required this.arousal,
    this.blendWeights = const {},
    this.detectedSignals = const [],
  });

  /// Dominant label for lips/eyes/brow rigs.
  final PrimaryEmotion primary;

  /// 0–1 strength of the primary expression.
  final double intensity;

  /// −1 (very negative affect) … +1 (very positive).
  final double valence;

  /// 0–1 activation / energy (low = subdued, high = agitated or excited).
  final double arousal;

  /// Optional multi-label weights for blendshapes (sums need not be 1; consumer can normalize).
  final Map<PrimaryEmotion, double> blendWeights;

  /// Human-readable reasons (debug / UX), e.g. "repetition", "negative_lexicon".
  final List<String> detectedSignals;

  Map<String, dynamic> toJson() => {
        'primary': primary.name,
        'intensity': intensity,
        'valence': valence,
        'arousal': arousal,
        'blendWeights':
            blendWeights.map((k, v) => MapEntry(k.name, v)),
        'detectedSignals': detectedSignals,
      };

  String toJsonString() => jsonEncode(toJson());

  static AvatarEmotionState fromJson(Map<String, dynamic> json) {
    final blends = <PrimaryEmotion, double>{};
    final raw = json['blendWeights'];
    if (raw is Map) {
      for (final e in raw.entries) {
        final key = _emotionByName(e.key.toString());
        if (key != null && e.value is num) {
          blends[key] = (e.value as num).toDouble();
        }
      }
    }
    final primaryName = json['primary'] as String? ?? 'neutral';
    return AvatarEmotionState(
      primary: _emotionByName(primaryName) ?? PrimaryEmotion.neutral,
      intensity: (json['intensity'] as num?)?.toDouble() ?? 0.5,
      valence: (json['valence'] as num?)?.toDouble() ?? 0,
      arousal: (json['arousal'] as num?)?.toDouble() ?? 0.3,
      blendWeights: blends,
      detectedSignals: (json['detectedSignals'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

PrimaryEmotion? _emotionByName(String name) {
  for (final p in PrimaryEmotion.values) {
    if (p.name == name) return p;
  }
  return null;
}
