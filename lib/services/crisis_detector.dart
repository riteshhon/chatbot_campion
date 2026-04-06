import 'dart:math' as math;

/// Lightweight crisis / high-risk language screening (not a substitute for professional triage).
class CrisisAssessment {
  const CrisisAssessment({
    required this.isElevated,
    required this.score,
    required this.matchedTerms,
  });

  final bool isElevated;
  final double score;
  final List<String> matchedTerms;
}

class CrisisDetector {
  static final _patterns = <RegExp>[
    RegExp(
      r"\b(kill\s+myself|end\s+it\s+all|suicid|can't\s+go\s+on|want\s+to\s+die|"
      r"not\s+worth\s+living|better\s+off\s+dead|hurt\s+myself|self[- ]harm|"
      r"no\s+reason\s+to\s+live)\b",
      caseSensitive: false,
    ),
    RegExp(
      r'\b(immediate\s+danger|going\s+to\s+hurt|going\s+to\s+kill)\b',
      caseSensitive: false,
    ),
  ];

  CrisisAssessment evaluate(String text) {
    final t = text.trim();
    if (t.isEmpty) {
      return const CrisisAssessment(
        isElevated: false,
        score: 0,
        matchedTerms: [],
      );
    }
    final matches = <String>[];
    for (final p in _patterns) {
      final m = p.firstMatch(t);
      if (m != null) {
        matches.add(m.group(0) ?? m.input);
      }
    }
    final score = math.min(1.0, matches.length * 0.45 + (t.length > 200 ? 0.05 : 0));
    final elevated = matches.isNotEmpty || score > 0.7;
    return CrisisAssessment(
      isElevated: elevated,
      score: score,
      matchedTerms: matches,
    );
  }
}
