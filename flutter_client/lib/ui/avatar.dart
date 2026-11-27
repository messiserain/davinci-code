import 'package:flutter/material.dart';

/// 이미지 파일 없이 코드로 그리는 아바타 (동그란 얼굴). 이미지와 음성은 GitHub에 올리지 않는 팀 규칙 때문.
class Avatar extends StatelessWidget {
  final Color color;
  final double size;
  final bool dim;

  const Avatar({super.key, required this.color, this.size = 56, this.dim = false});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: Size.square(size), painter: _FacePainter(dim ? Colors.grey : color));
  }
}

class _FacePainter extends CustomPainter {
  final Color color;
  _FacePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    canvas.drawCircle(c, r, Paint()..color = color);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.08,
    );
    final eye = Paint()..color = const Color(0xFF1F2933);
    canvas.drawCircle(Offset(r * 0.68, r * 0.85), r * 0.11, eye);
    canvas.drawCircle(Offset(r * 1.32, r * 0.85), r * 0.11, eye);
    final mouth = Paint()
      ..color = const Color(0xFF1F2933)
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.08
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(Rect.fromCircle(center: Offset(r, r * 1.12), radius: r * 0.36), 0.35, 2.4, false, mouth);
    final cheek = Paint()..color = Colors.white.withValues(alpha: 0.35);
    canvas.drawCircle(Offset(r * 0.45, r * 1.2), r * 0.12, cheek);
    canvas.drawCircle(Offset(r * 1.55, r * 1.2), r * 0.12, cheek);
  }

  @override
  bool shouldRepaint(_FacePainter old) => old.color != color;
}

/// 이모티콘 6개 (서버의 EMOJI 코드 0~5와 같은 순서)
const emojiIcons = [
  (Icons.thumb_up_alt_rounded, '좋아요'),
  (Icons.sentiment_very_satisfied_rounded, 'ㅋㅋㅋ'),
  (Icons.sentiment_dissatisfied_rounded, '아깝다'),
  (Icons.favorite_rounded, '고마워'),
  (Icons.celebration_rounded, '축하해'),
  (Icons.waving_hand_rounded, '안녕'),
];
