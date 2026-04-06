import 'package:campion_chatbot/models/primary_emotion.dart';
import 'package:campion_chatbot/services/text_emotion_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('negative + repetition leans distressed or anxious', () {
    final a = TextEmotionAnalyzer();
    final s = a.analyze(
      'I feel awful and awful and awful. I cannot sleep. This is hopeless.',
    );
    expect(
      s.primary == PrimaryEmotion.distressed ||
          s.primary == PrimaryEmotion.anxious ||
          s.primary == PrimaryEmotion.sad,
      isTrue,
    );
    expect(s.detectedSignals, isNotEmpty);
  });

  test('positive lexicon yields happier lean', () {
    final a = TextEmotionAnalyzer();
    final s = a.analyze('I am so grateful today. Feeling calm and peaceful.');
    expect(s.valence, greaterThan(0));
  });
}
