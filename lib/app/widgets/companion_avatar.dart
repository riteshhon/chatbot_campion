import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/avatar_emotion_state.dart';
import '../../models/primary_emotion.dart';

/// Maps detailed labels to a simple expression for the on-screen companion.
enum CompanionMood { happy, neutral, sad, concerned }

CompanionMood companionMoodFrom(AvatarEmotionState? e) {
  if (e == null) return CompanionMood.neutral;
  switch (e.primary) {
    case PrimaryEmotion.happy:
      return CompanionMood.happy;
    case PrimaryEmotion.sad:
      return CompanionMood.sad;
    case PrimaryEmotion.anxious:
    case PrimaryEmotion.distressed:
    case PrimaryEmotion.angry:
      return CompanionMood.concerned;
    case PrimaryEmotion.neutral:
    case PrimaryEmotion.calm:
    case PrimaryEmotion.surprised:
      return CompanionMood.neutral;
  }
}

class CompanionAvatar extends StatefulWidget {
  const CompanionAvatar({
    super.key,
    required this.mood,
    required this.thinking,
    this.size = 72,
    this.showLabel = true,
  });

  final CompanionMood mood;
  final bool thinking;
  final double size;
  final bool showLabel;

  @override
  State<CompanionAvatar> createState() => _CompanionAvatarState();
}

class _CompanionAvatarState extends State<CompanionAvatar> with TickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..repeat(reverse: true);

  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
  );

  late final AnimationController _tilt = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  Timer? _blinkTimer;

  @override
  void initState() {
    super.initState();
    if (widget.thinking) {
      _tilt.value = 1;
    }
    _scheduleBlink();
  }

  void _scheduleBlink() {
    _blinkTimer?.cancel();
    _blinkTimer = Timer(Duration(milliseconds: 2000 + math.Random().nextInt(3500)), () {
      if (!mounted) return;
      _blink.forward(from: 0).then((_) {
        if (mounted) _blink.reverse();
      });
      _scheduleBlink();
    });
  }

  @override
  void didUpdateWidget(CompanionAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.thinking != widget.thinking) {
      if (widget.thinking) {
        _tilt.forward();
      } else {
        _tilt.reverse();
      }
    }
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _breath.dispose();
    _blink.dispose();
    _tilt.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedBuilder(
          animation: Listenable.merge([_breath, _blink, _tilt]),
          builder: (context, _) {
            final breathScale = 1.0 + (_breath.value * 0.035);
            final tiltRad = widget.thinking ? 0.065 * _tilt.value : 0.0;
            return Transform.rotate(
              angle: tiltRad,
              child: Transform.scale(
                scale: breathScale,
                child: CustomPaint(
                  size: Size(widget.size, widget.size),
                  painter: _FacePainter(
                    mood: widget.mood,
                    blinkT: _blink.value,
                    thinking: widget.thinking,
                  ),
                ),
              ),
            );
          },
        ),
        if (widget.showLabel) ...[
          const SizedBox(height: 6),
          Text(
            widget.thinking ? '…' : 'Pyro-Morph',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ],
    );
  }
}

class _FacePainter extends CustomPainter {
  _FacePainter({
    required this.mood,
    required this.blinkT,
    required this.thinking,
  });

  final CompanionMood mood;
  final double blinkT;
  final bool thinking;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2;

    final skin = switch (mood) {
      CompanionMood.happy => const Color(0xFFE8D4A8),
      CompanionMood.sad => const Color(0xFFD4C4E8),
      CompanionMood.concerned => const Color(0xFFD8C8DC),
      CompanionMood.neutral => const Color(0xFFE0D0E8),
    };

    final facePaint = Paint()..color = skin;
    canvas.drawCircle(c, r * 0.92, facePaint);

    // Cheek tint
    final blush = Paint()
      ..color = switch (mood) {
        CompanionMood.happy => Colors.pink.shade100.withValues(alpha: 0.35),
        CompanionMood.sad => Colors.indigo.shade100.withValues(alpha: 0.2),
        CompanionMood.concerned => Colors.purple.shade100.withValues(alpha: 0.25),
        CompanionMood.neutral => Colors.purple.shade50.withValues(alpha: 0.2),
      };
    canvas.drawCircle(Offset(c.dx - r * 0.38, c.dy + r * 0.12), r * 0.12, blush);
    canvas.drawCircle(Offset(c.dx + r * 0.38, c.dy + r * 0.12), r * 0.12, blush);

    // Eyes
    final eyeY = c.dy - r * 0.14;
    final eyeXo = r * 0.28;
    final eyeH = r * 0.14 * (1 - blinkT * 0.92);
    final eyeW = r * 0.1;
    final eyePaint = Paint()..color = const Color(0xFF2A2438);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(c.dx - eyeXo, eyeY), width: eyeW, height: math.max(eyeH, r * 0.02)),
        Radius.circular(eyeW / 2),
      ),
      eyePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(c.dx + eyeXo, eyeY), width: eyeW, height: math.max(eyeH, r * 0.02)),
        Radius.circular(eyeW / 2),
      ),
      eyePaint,
    );

    // Mouth
    final mouthPaint = Paint()
      ..color = const Color(0xFF4A3F5C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.045
      ..strokeCap = StrokeCap.round;

    final mouthY = c.dy + r * 0.28;
    switch (mood) {
      case CompanionMood.happy:
        canvas.drawArc(
          Rect.fromCenter(center: Offset(c.dx, mouthY - r * 0.05), width: r * 0.55, height: r * 0.35),
          0.15 * math.pi,
          0.7 * math.pi,
          false,
          mouthPaint,
        );
        break;
      case CompanionMood.sad:
        canvas.drawArc(
          Rect.fromCenter(center: Offset(c.dx, mouthY + r * 0.12), width: r * 0.5, height: r * 0.28),
          1.15 * math.pi,
          0.7 * math.pi,
          false,
          mouthPaint,
        );
        break;
      case CompanionMood.concerned:
        final path = Path()
          ..moveTo(c.dx - r * 0.22, mouthY)
          ..quadraticBezierTo(c.dx, mouthY + r * 0.08, c.dx + r * 0.22, mouthY);
        canvas.drawPath(path, mouthPaint);
        break;
      case CompanionMood.neutral:
        canvas.drawLine(
          Offset(c.dx - r * 0.2, mouthY),
          Offset(c.dx + r * 0.2, mouthY),
          mouthPaint,
        );
        break;
    }

    if (thinking) {
      final dot = Paint()..color = const Color(0xFF7C6F9E).withValues(alpha: 0.8);
      canvas.drawCircle(Offset(c.dx + r * 0.55, c.dy - r * 0.55), r * 0.06, dot);
      canvas.drawCircle(Offset(c.dx + r * 0.72, c.dy - r * 0.52), r * 0.045, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _FacePainter oldDelegate) =>
      oldDelegate.mood != mood || oldDelegate.blinkT != blinkT || oldDelegate.thinking != thinking;
}
